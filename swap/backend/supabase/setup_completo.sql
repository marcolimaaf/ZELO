-- SWAP · banco completo em um arquivo
-- Cole tudo no SQL Editor do Supabase (projeto novo) e clique em Run.
-- Gerado a partir de migrations/ (não edite aqui: edite as migrations e gere de novo com
--   cat migrations/*.sql > setup_completo.sql, mantendo este cabeçalho).


-- ════════ 20261214000001_waitlist.sql ════════
-- SWAP · pré-lançamento: lista de espera (membros fundadores) e mensagens de contato.
-- O site chama estas funções pela API REST do Supabase com a chave pública (anon):
--   POST /rest/v1/rpc/join_waitlist   e   POST /rest/v1/rpc/send_contact
-- As tabelas ficam fechadas por RLS: o público só escreve pelas funções abaixo.

create extension if not exists pgcrypto;

create table public.waitlist (
  id            bigint generated always as identity primary key,
  email         text not null check (email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' and length(email) <= 254),
  nome          text check (length(nome) <= 120),
  cidade        text check (length(cidade) <= 120),
  destino       text check (length(destino) <= 200),
  tem_casa      boolean,
  referral_code text not null unique,
  referred_by   text references public.waitlist (referral_code) on delete set null,
  dados         jsonb not null default '{}'::jsonb check (pg_column_size(dados) <= 8192),
  consent_at    timestamptz not null default now(),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create unique index waitlist_email_key on public.waitlist (lower(email));
create index waitlist_referred_by_idx on public.waitlist (referred_by);

create table public.contact_messages (
  id         bigint generated always as identity primary key,
  nome       text not null check (length(nome) between 1 and 120),
  email      text not null check (email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' and length(email) <= 254),
  assunto    text not null check (length(assunto) <= 80),
  mensagem   text not null check (length(mensagem) between 10 and 5000),
  status     text not null default 'novo' check (status in ('novo', 'respondido', 'arquivado')),
  created_at timestamptz not null default now()
);

alter table public.waitlist enable row level security;
alter table public.contact_messages enable row level security;
-- Nenhuma policy para anon/authenticated: leitura só pelo painel do Supabase (service_role).

create or replace function public.gen_referral_code()
returns text language sql volatile set search_path = public, extensions as $$
  -- 8 caracteres sem 0/O/1/I/L para facilitar o ditado do código
  select string_agg(substr('23456789abcdefghjkmnpqrstuvwxyz', 1 + (get_byte(b, i) % 31), 1), '')
  from gen_random_bytes(8) b, generate_series(0, 7) i;
$$;

-- Posição na fila: ordem de chegada, e cada indicação confirmada sobe 5 posições (até 10 indicações).
create or replace view public.waitlist_ranking with (security_invoker = true) as
select w.id, w.referral_code,
       (select count(*) from public.waitlist r where r.referred_by = w.referral_code) as indicacoes,
       row_number() over (
         order by w.id - 5 * least(10, (select count(*) from public.waitlist r where r.referred_by = w.referral_code)), w.id
       ) as posicao
from public.waitlist w;

create or replace function public.join_waitlist(
  p_email text, p_nome text default null, p_cidade text default null, p_destino text default null,
  p_tem_casa boolean default null, p_ref text default null, p_dados jsonb default '{}'::jsonb)
returns jsonb
language plpgsql security definer set search_path = public, extensions
as $$
declare
  v_row public.waitlist;
  v_ref text := nullif(lower(trim(p_ref)), '');
  v_code text;
  v_pos bigint;
  v_ja boolean := false;
begin
  if p_email is null or p_email !~* '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'E-mail inválido' using errcode = '22023';
  end if;
  if v_ref is not null and not exists (select 1 from waitlist where referral_code = v_ref) then
    v_ref := null;  -- código de convite desconhecido é ignorado, não bloqueia o cadastro
  end if;

  select * into v_row from waitlist where lower(email) = lower(trim(p_email));
  if found then
    v_ja := true;
    update waitlist set
      nome = coalesce(nullif(trim(p_nome), ''), nome),
      cidade = coalesce(nullif(trim(p_cidade), ''), cidade),
      destino = coalesce(nullif(trim(p_destino), ''), destino),
      tem_casa = coalesce(p_tem_casa, tem_casa),
      dados = dados || coalesce(p_dados, '{}'::jsonb),
      updated_at = now()
    where id = v_row.id
    returning * into v_row;
  else
    loop
      v_code := gen_referral_code();
      exit when not exists (select 1 from waitlist where referral_code = v_code);
    end loop;
    insert into waitlist (email, nome, cidade, destino, tem_casa, referral_code, referred_by, dados)
    values (lower(trim(p_email)), nullif(trim(p_nome), ''), nullif(trim(p_cidade), ''), nullif(trim(p_destino), ''),
            p_tem_casa, v_code, v_ref, coalesce(p_dados, '{}'::jsonb))
    returning * into v_row;
  end if;

  select posicao into v_pos from waitlist_ranking where id = v_row.id;
  return jsonb_build_object('position', v_pos, 'referral_code', v_row.referral_code, 'already', v_ja);
end;
$$;

create or replace function public.send_contact(p_nome text, p_email text, p_assunto text, p_mensagem text)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare v_id bigint;
begin
  -- limite simples contra abuso: no máximo 5 mensagens por e-mail por hora
  if (select count(*) from contact_messages where lower(email) = lower(trim(p_email)) and created_at > now() - interval '1 hour') >= 5 then
    raise exception 'Muitas mensagens. Tente de novo mais tarde.' using errcode = 'P0001';
  end if;
  insert into contact_messages (nome, email, assunto, mensagem)
  values (trim(p_nome), lower(trim(p_email)), coalesce(nullif(trim(p_assunto), ''), 'Outro'), trim(p_mensagem))
  returning id into v_id;
  return jsonb_build_object('ok', true, 'id', v_id);
end;
$$;

revoke all on function public.join_waitlist(text, text, text, text, boolean, text, jsonb) from public;
revoke all on function public.send_contact(text, text, text, text) from public;
grant execute on function public.join_waitlist(text, text, text, text, boolean, text, jsonb) to anon, authenticated;
grant execute on function public.send_contact(text, text, text, text) to anon, authenticated;
revoke all on public.waitlist_ranking from anon, authenticated;

-- ════════ 20261214000002_core.sql ════════
-- SWAP · núcleo do produto: perfis, casas, disponibilidade, trocas, mensagens,
-- SwapPoints (com reserva), avaliações duplo-cegas, favoritos, assinaturas e indicações.
-- Regras de negócio sensíveis (pontos, status de troca) só mudam por funções security definer:
-- o cliente nunca escreve direto nessas tabelas.

-- ───────────── Valor da casa em SwapPoints por noite (espelha SWAP.valorNoite em assets/swap.js) ─────────────
create or replace function public.home_points_value(p_camas int, p_banheiros int, p_zona int, p_comodidades text[])
returns int language sql immutable parallel safe as $$
  select least(400, greatest(60, (round((
      50 + 15 * coalesce(p_camas, 0) + 10 * least(coalesce(p_banheiros, 0), 4)
      + (array[0, 30, 60])[least(greatest(coalesce(p_zona, 0), 0), 2) + 1]
      + coalesce((select sum(case c
          when 'wifi' then 5 when 'ar' then 10 when 'piscina' then 25 when 'vista_mar' then 20
          when 'pe_na_areia' then 30 when 'churrasqueira' then 5 when 'lareira' then 10 when 'jacuzzi' then 15
          when 'home_office' then 5 when 'garagem' then 5 else 0 end)
        from unnest(coalesce(p_comodidades, '{}')) c), 0)
    ) / 5.0) * 5)::int));
$$;

-- ───────────── Perfis ─────────────
create table public.profiles (
  id            uuid primary key references auth.users (id) on delete cascade,
  nome          text not null check (length(nome) between 1 and 80),
  cidade        text check (length(cidade) <= 120),
  uf            char(2),
  bio           text check (length(bio) <= 2000),
  idiomas       text[] not null default '{pt}',
  foto_path     text,
  referral_code text unique default public.gen_referral_code(),
  referred_by   uuid references public.profiles (id) on delete set null,
  verificado_em timestamptz,
  created_at    timestamptz not null default now()
);

-- ───────────── Casas ─────────────
create table public.homes (
  id               uuid primary key default gen_random_uuid(),
  owner_id         uuid not null references public.profiles (id) on delete cascade,
  titulo           text not null check (length(titulo) between 5 and 90),
  descricao        text check (length(descricao) <= 5000),
  tipo             text not null check (tipo in ('Casa', 'Apartamento', 'Chalé', 'Sítio', 'Outro')),
  cidade           text not null,
  uf               char(2) not null,
  regiao           text not null check (regiao in ('Nordeste', 'Sudeste', 'Sul', 'Centro-Oeste', 'Norte', 'Exterior')),
  quartos          smallint not null check (quartos between 0 and 30),
  camas            smallint not null check (camas between 1 and 40),
  banheiros        smallint not null check (banheiros between 1 and 20),
  hospedes         smallint not null check (hospedes between 1 and 40),
  zona             smallint not null default 0 check (zona between 0 and 2),  -- 0 comum, 1 procurada, 2 muito procurada
  comodidades      text[] not null default '{}',
  aceita_reciproca boolean not null default true,
  aceita_pontos    boolean not null default true,
  aceita_pet       boolean not null default false,
  regras           text check (length(regras) <= 3000),
  imovel_alugado   boolean not null default false,  -- se true, exige autorização do locador (Lei 8.245/91, art. 13)
  status           text not null default 'rascunho' check (status in ('rascunho', 'em_analise', 'publicada', 'pausada', 'removida')),
  pts_noite        int generated always as (public.home_points_value(camas, banheiros, zona, comodidades)) stored,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  check (aceita_reciproca or aceita_pontos)
);
create index homes_busca_idx on public.homes (status, regiao, uf, cidade);

-- Endereço e instruções de chegada ficam separados: só o dono e o hóspede confirmado veem.
create table public.home_private (
  home_id        uuid primary key references public.homes (id) on delete cascade,
  endereco       text not null,
  cep            text,
  lat            numeric(9, 6),
  lng            numeric(9, 6),
  instrucoes     text,
  autorizacao_locador_path text  -- documento exigido quando homes.imovel_alugado
);

create table public.home_photos (
  id      bigint generated always as identity primary key,
  home_id uuid not null references public.homes (id) on delete cascade,
  path    text not null,  -- caminho no bucket de storage "casas"
  legenda text,
  ordem   smallint not null default 0
);

create table public.availability (
  id      bigint generated always as identity primary key,
  home_id uuid not null references public.homes (id) on delete cascade,
  inicio  date not null,
  fim     date not null,
  tipo    text not null default 'aberta' check (tipo in ('aberta', 'bloqueada')),
  check (fim > inicio)
);

create table public.favorites (
  user_id    uuid not null references public.profiles (id) on delete cascade,
  home_id    uuid not null references public.homes (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, home_id)
);

-- ───────────── Assinaturas ─────────────
create table public.memberships (
  id             bigint generated always as identity primary key,
  user_id        uuid not null references public.profiles (id) on delete cascade,
  plano          text not null check (plano in ('anual', 'selecao')),
  fundador       boolean not null default false,
  inicio         date not null,
  fim            date not null,
  valor_centavos int not null check (valor_centavos >= 0),
  status         text not null default 'ativa' check (status in ('ativa', 'cancelada', 'reembolsada', 'expirada')),
  gateway_ref    text,
  created_at     timestamptz not null default now()
);

create or replace function public.has_active_membership(p_user uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from memberships where user_id = p_user and status = 'ativa' and current_date between inicio and fim);
$$;

-- ───────────── Trocas ─────────────
create table public.exchanges (
  id            uuid primary key default gen_random_uuid(),
  tipo          text not null check (tipo in ('reciproca', 'pontos')),
  home_id       uuid not null references public.homes (id),
  host_id       uuid not null references public.profiles (id),
  guest_id      uuid not null references public.profiles (id),
  guest_home_id uuid references public.homes (id),  -- casa oferecida em troca (recíproca)
  inicio        date not null,
  fim           date not null,
  hospedes      smallint not null check (hospedes >= 1),
  pets          boolean not null default false,
  pts_noite     int not null default 0,
  pts_total     int generated always as (pts_noite * (fim - inicio)) stored,
  status        text not null default 'solicitada' check (status in
                  ('solicitada', 'pre_aprovada', 'confirmada', 'concluida', 'recusada', 'cancelada_hospede', 'cancelada_anfitriao', 'expirada')),
  cancelada_em  timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check (fim > inicio),
  check (fim - inicio <= 30),  -- limite de 30 noites por troca
  check (host_id <> guest_id),
  check (tipo = 'pontos' or guest_home_id is not null)
);
create index exchanges_guest_idx on public.exchanges (guest_id, status);
create index exchanges_host_idx on public.exchanges (host_id, status);
create index exchanges_home_idx on public.exchanges (home_id, inicio, fim);

create table public.messages (
  id           bigint generated always as identity primary key,
  sender_id    uuid not null references public.profiles (id) on delete cascade,
  recipient_id uuid not null references public.profiles (id) on delete cascade,
  exchange_id  uuid references public.exchanges (id) on delete set null,
  body         text not null check (length(body) between 1 and 4000),
  read_at      timestamptz,
  created_at   timestamptz not null default now(),
  check (sender_id <> recipient_id)
);
create index messages_par_idx on public.messages (least(sender_id, recipient_id), greatest(sender_id, recipient_id), created_at);

-- ───────────── SwapPoints: livro-razão (saldo = soma) ─────────────
create table public.points_ledger (
  id          bigint generated always as identity primary key,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  delta       int not null check (delta <> 0),
  motivo      text not null check (motivo in ('cadastro', 'perfil_completo', 'assinatura', 'indicacao', 'hospedagem',
                                              'reserva', 'estorno', 'ajuste')),
  exchange_id uuid references public.exchanges (id),
  nota        text,
  created_at  timestamptz not null default now()
);
create index points_ledger_user_idx on public.points_ledger (user_id, created_at);
-- Um bônus de cada tipo por pessoa (indicação é limitada na função).
create unique index points_bonus_unico on public.points_ledger (user_id, motivo)
  where motivo in ('cadastro', 'perfil_completo', 'assinatura');

create or replace function public.points_balance(p_user uuid default auth.uid())
returns int language sql stable security definer set search_path = public as $$
  select coalesce(sum(delta), 0)::int from points_ledger
  where user_id = p_user and (p_user = auth.uid() or auth.uid() is null);
$$;

-- ───────────── Avaliações (duplo-cegas: aparecem quando os dois avaliam ou após 14 dias) ─────────────
create table public.reviews (
  id          bigint generated always as identity primary key,
  exchange_id uuid not null references public.exchanges (id) on delete cascade,
  author_id   uuid not null references public.profiles (id) on delete cascade,
  target_id   uuid not null references public.profiles (id) on delete cascade,
  nota        smallint not null check (nota between 1 and 5),
  texto       text check (length(texto) <= 2000),
  created_at  timestamptz not null default now(),
  unique (exchange_id, author_id)
);

create table public.referrals (
  referrer_id uuid not null references public.profiles (id) on delete cascade,
  referred_id uuid primary key references public.profiles (id) on delete cascade,
  rewarded_at timestamptz,
  created_at  timestamptz not null default now()
);

-- ───────────── Auditoria simples de atualização ─────────────
create or replace function public.touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end; $$;
create trigger homes_touch before update on public.homes for each row execute function public.touch_updated_at();
create trigger exchanges_touch before update on public.exchanges for each row execute function public.touch_updated_at();

-- Só a equipe (service_role) publica um anúncio, depois da verificação de endereço.
create or replace function public.homes_guard_status() returns trigger language plpgsql as $$
begin
  if current_user in ('anon', 'authenticated') and new.status = 'publicada'
     and (tg_op = 'INSERT' or old.status <> 'publicada') then
    raise exception 'A publicação do anúncio é feita pela equipe SWAP após a verificação.' using errcode = '42501';
  end if;
  return new;
end; $$;
create trigger homes_guard before insert or update on public.homes for each row execute function public.homes_guard_status();

-- ───────────── RLS ─────────────
alter table public.profiles      enable row level security;
alter table public.homes         enable row level security;
alter table public.home_private  enable row level security;
alter table public.home_photos   enable row level security;
alter table public.availability  enable row level security;
alter table public.favorites     enable row level security;
alter table public.memberships   enable row level security;
alter table public.exchanges     enable row level security;
alter table public.messages      enable row level security;
alter table public.points_ledger enable row level security;
alter table public.reviews       enable row level security;
alter table public.referrals     enable row level security;

create policy perfis_leitura on public.profiles for select to authenticated using (true);
create policy perfis_proprio_ins on public.profiles for insert to authenticated with check (id = auth.uid());
create policy perfis_proprio_upd on public.profiles for update to authenticated using (id = auth.uid())
  with check (id = auth.uid());

create policy casas_leitura on public.homes for select to anon, authenticated using (status = 'publicada' or owner_id = auth.uid());
create policy casas_dono_ins on public.homes for insert to authenticated with check (owner_id = auth.uid());
create policy casas_dono_upd on public.homes for update to authenticated using (owner_id = auth.uid()) with check (owner_id = auth.uid());

create policy privado_dono on public.home_private for all to authenticated
  using (exists (select 1 from public.homes h where h.id = home_id and h.owner_id = auth.uid()))
  with check (exists (select 1 from public.homes h where h.id = home_id and h.owner_id = auth.uid()));
create policy privado_hospede on public.home_private for select to authenticated
  using (exists (select 1 from public.exchanges e where e.home_id = home_private.home_id and e.guest_id = auth.uid()
                 and e.status = 'confirmada' and current_date <= e.fim));

create policy fotos_leitura on public.home_photos for select to anon, authenticated
  using (exists (select 1 from public.homes h where h.id = home_id and (h.status = 'publicada' or h.owner_id = auth.uid())));
create policy fotos_dono on public.home_photos for all to authenticated
  using (exists (select 1 from public.homes h where h.id = home_id and h.owner_id = auth.uid()))
  with check (exists (select 1 from public.homes h where h.id = home_id and h.owner_id = auth.uid()));

create policy agenda_leitura on public.availability for select to anon, authenticated
  using (exists (select 1 from public.homes h where h.id = home_id and (h.status = 'publicada' or h.owner_id = auth.uid())));
create policy agenda_dono on public.availability for all to authenticated
  using (exists (select 1 from public.homes h where h.id = home_id and h.owner_id = auth.uid()))
  with check (exists (select 1 from public.homes h where h.id = home_id and h.owner_id = auth.uid()));

create policy favoritos_proprios on public.favorites for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy assinatura_propria on public.memberships for select to authenticated using (user_id = auth.uid());
create policy trocas_participantes on public.exchanges for select to authenticated using (auth.uid() in (guest_id, host_id));
create policy pontos_proprios on public.points_ledger for select to authenticated using (user_id = auth.uid());
create policy indicacoes_proprias on public.referrals for select to authenticated using (auth.uid() in (referrer_id, referred_id));

create policy msgs_leitura on public.messages for select to authenticated using (auth.uid() in (sender_id, recipient_id));
create policy msgs_envio on public.messages for insert to authenticated with check (sender_id = auth.uid() and read_at is null);
create policy msgs_lida on public.messages for update to authenticated using (recipient_id = auth.uid()) with check (recipient_id = auth.uid());

-- (função security definer evita recursão da policy ao consultar a própria tabela)
create or replace function public.review_visible(p_exchange uuid, p_author uuid, p_target uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p_author = auth.uid()
      or exists (select 1 from reviews r where r.exchange_id = p_exchange and r.author_id = p_target)
      or exists (select 1 from exchanges e where e.id = p_exchange and e.fim + 14 <= current_date);
$$;
create policy avaliacoes_leitura on public.reviews for select to anon, authenticated
  using (public.review_visible(exchange_id, author_id, target_id));

-- O cliente não altera trocas, pontos nem avaliações diretamente.
revoke insert, update, delete on public.exchanges, public.points_ledger, public.reviews, public.referrals, public.memberships from anon, authenticated;
revoke update on public.messages from anon, authenticated;
grant update (read_at) on public.messages to authenticated;  -- destinatário só marca como lida
revoke all on public.home_private from anon;

-- ───────────── Funções de negócio ─────────────
create or replace function public.grant_bonus(p_user uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v int := case p_motivo when 'cadastro' then 100 when 'perfil_completo' then 500 when 'assinatura' then 400 end;
begin
  if v is null then raise exception 'Bônus desconhecido: %', p_motivo; end if;
  insert into points_ledger (user_id, delta, motivo) values (p_user, v, p_motivo) on conflict do nothing;
end; $$;

-- Novo usuário do Supabase Auth: cria o perfil e dá os pontos de boas-vindas.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_ref uuid;
begin
  select id into v_ref from profiles where referral_code = lower(new.raw_user_meta_data ->> 'ref');
  insert into profiles (id, nome, referred_by)
  values (new.id, coalesce(nullif(new.raw_user_meta_data ->> 'nome', ''), split_part(new.email, '@', 1)), v_ref);
  perform grant_bonus(new.id, 'cadastro');
  if v_ref is not null then insert into referrals (referrer_id, referred_id) values (v_ref, new.id); end if;
  return new;
end; $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

-- Recompensa de indicação quando a pessoa indicada assina (até 10 por membro).
create or replace function public.reward_referral(p_referred uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_referrer uuid;
begin
  select referrer_id into v_referrer from referrals where referred_id = p_referred and rewarded_at is null for update;
  if v_referrer is null then return; end if;
  if (select count(*) from referrals where referrer_id = v_referrer and rewarded_at is not null) < 10 then
    insert into points_ledger (user_id, delta, motivo, nota) values (v_referrer, 200, 'indicacao', p_referred::text);
  end if;
  update referrals set rewarded_at = now() where referred_id = p_referred;
end; $$;

create or replace function public.home_is_free(p_home uuid, p_inicio date, p_fim date, p_ignorar uuid default null)
returns boolean language sql stable security definer set search_path = public as $$
  select not exists (select 1 from exchanges e where e.home_id = p_home and e.status = 'confirmada'
                       and e.id is distinct from p_ignorar and daterange(e.inicio, e.fim) && daterange(p_inicio, p_fim))
     and not exists (select 1 from availability a where a.home_id = p_home and a.tipo = 'bloqueada'
                       and daterange(a.inicio, a.fim) && daterange(p_inicio, p_fim));
$$;

create or replace function public.request_exchange(
  p_home uuid, p_inicio date, p_fim date, p_hospedes int, p_tipo text,
  p_guest_home uuid default null, p_pets boolean default false, p_mensagem text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare h homes; v_id uuid; v_me uuid := auth.uid();
begin
  if v_me is null then raise exception 'Entre na sua conta.' using errcode = '42501'; end if;
  select * into h from homes where id = p_home and status = 'publicada';
  if not found then raise exception 'Casa indisponível.'; end if;
  if h.owner_id = v_me then raise exception 'Você não pode pedir a própria casa.'; end if;
  if p_inicio < current_date then raise exception 'A data de chegada já passou.'; end if;
  if p_fim - p_inicio > 30 then raise exception 'Cada troca pode ter no máximo 30 noites.'; end if;
  if p_hospedes > h.hospedes then raise exception 'A casa recebe até % pessoas.', h.hospedes; end if;
  if p_pets and not h.aceita_pet then raise exception 'Esta casa não aceita animais.'; end if;
  if p_tipo = 'pontos' and not h.aceita_pontos then raise exception 'Esta casa não aceita SwapPoints.'; end if;
  if p_tipo = 'reciproca' then
    if not h.aceita_reciproca then raise exception 'Esta casa não aceita troca recíproca.'; end if;
    if not exists (select 1 from homes where id = p_guest_home and owner_id = v_me and status = 'publicada') then
      raise exception 'Informe uma casa sua publicada para a troca recíproca.';
    end if;
  end if;
  if not home_is_free(p_home, p_inicio, p_fim) then raise exception 'A casa já está ocupada nessas datas.'; end if;
  if p_tipo = 'pontos' and points_balance(v_me) < h.pts_noite * (p_fim - p_inicio) then
    raise exception 'Saldo de SwapPoints insuficiente.';
  end if;

  insert into exchanges (tipo, home_id, host_id, guest_id, guest_home_id, inicio, fim, hospedes, pets, pts_noite)
  values (p_tipo, p_home, h.owner_id, v_me, case when p_tipo = 'reciproca' then p_guest_home end,
          p_inicio, p_fim, p_hospedes, p_pets, case when p_tipo = 'pontos' then h.pts_noite else 0 end)
  returning id into v_id;
  if nullif(trim(p_mensagem), '') is not null then
    insert into messages (sender_id, recipient_id, exchange_id, body) values (v_me, h.owner_id, v_id, trim(p_mensagem));
  end if;
  return v_id;
end; $$;

-- Anfitrião pré-aprova ou recusa.
create or replace function public.respond_exchange(p_id uuid, p_aceitar boolean)
returns text language plpgsql security definer set search_path = public as $$
declare e exchanges;
begin
  select * into e from exchanges where id = p_id for update;
  if not found or e.host_id is distinct from auth.uid() then raise exception 'Troca não encontrada.' using errcode = '42501'; end if;
  if e.status <> 'solicitada' then raise exception 'Este pedido já foi respondido.'; end if;
  update exchanges set status = case when p_aceitar then 'pre_aprovada' else 'recusada' end where id = p_id;
  return case when p_aceitar then 'pre_aprovada' else 'recusada' end;
end; $$;

-- Hóspede confirma: exige assinatura ativa, revalida datas e reserva os pontos.
create or replace function public.confirm_exchange(p_id uuid)
returns text language plpgsql security definer set search_path = public as $$
declare e exchanges;
begin
  select * into e from exchanges where id = p_id for update;
  if not found or e.guest_id is distinct from auth.uid() then raise exception 'Troca não encontrada.' using errcode = '42501'; end if;
  if e.status <> 'pre_aprovada' then raise exception 'A troca precisa estar pré-aprovada.'; end if;
  if not has_active_membership(e.guest_id) then raise exception 'Assinatura necessária para confirmar trocas.'; end if;
  perform 1 from homes where id = e.home_id for update;  -- serializa confirmações da mesma casa
  if not home_is_free(e.home_id, e.inicio, e.fim, e.id) then raise exception 'A casa foi ocupada nessas datas.'; end if;
  if e.tipo = 'pontos' then
    perform 1 from profiles where id = e.guest_id for update;  -- serializa gastos do mesmo membro
    if points_balance(e.guest_id) < e.pts_total then raise exception 'Saldo de SwapPoints insuficiente.'; end if;
    insert into points_ledger (user_id, delta, motivo, exchange_id) values (e.guest_id, -e.pts_total, 'reserva', e.id);
  end if;
  update exchanges set status = 'confirmada' where id = p_id;
  return 'confirmada';
end; $$;

-- Cancelamento: anfitrião cancela → hóspede recebe os pontos de volta.
-- Hóspede cancela com menos de 14 dias → anfitrião fica com os pontos; com mais → estorno.
create or replace function public.cancel_exchange(p_id uuid)
returns text language plpgsql security definer set search_path = public as $$
declare e exchanges; v_me uuid := auth.uid(); v_status text;
begin
  select * into e from exchanges where id = p_id for update;
  if not found or v_me not in (e.guest_id, e.host_id) then raise exception 'Troca não encontrada.' using errcode = '42501'; end if;
  if e.status not in ('solicitada', 'pre_aprovada', 'confirmada') then raise exception 'Esta troca não pode mais ser cancelada.'; end if;
  v_status := case when v_me = e.host_id then 'cancelada_anfitriao' else 'cancelada_hospede' end;
  if e.status = 'confirmada' and e.tipo = 'pontos' then
    if v_me = e.guest_id and e.inicio - current_date < 14 then
      insert into points_ledger (user_id, delta, motivo, exchange_id, nota) values (e.host_id, e.pts_total, 'hospedagem', e.id, 'cancelamento tardio');
    else
      insert into points_ledger (user_id, delta, motivo, exchange_id) values (e.guest_id, e.pts_total, 'estorno', e.id);
    end if;
  end if;
  update exchanges set status = v_status, cancelada_em = now() where id = p_id;
  return v_status;
end; $$;

-- Rotina diária (pg_cron ou Edge Function com service_role): conclui trocas 48 h após a saída e paga o anfitrião;
-- expira pedidos sem resposta há 7 dias.
create or replace function public.run_daily_jobs()
returns jsonb language plpgsql security definer set search_path = public as $$
declare n_conc int; n_exp int;
begin
  with c as (
    update exchanges set status = 'concluida' where status = 'confirmada' and fim + 2 <= current_date returning *
  ), p as (
    insert into points_ledger (user_id, delta, motivo, exchange_id)
    select host_id, pts_total, 'hospedagem', id from c where tipo = 'pontos' and pts_total > 0 returning 1
  ) select count(*) into n_conc from c;
  update exchanges set status = 'expirada'
   where status in ('solicitada', 'pre_aprovada') and (updated_at < now() - interval '7 days' or inicio <= current_date);
  get diagnostics n_exp = row_count;
  return jsonb_build_object('concluidas', n_conc, 'expiradas', n_exp);
end; $$;

create or replace function public.leave_review(p_exchange uuid, p_nota int, p_texto text default null)
returns void language plpgsql security definer set search_path = public as $$
declare e exchanges; v_me uuid := auth.uid();
begin
  select * into e from exchanges where id = p_exchange;
  if not found or v_me not in (e.guest_id, e.host_id) then raise exception 'Troca não encontrada.' using errcode = '42501'; end if;
  if e.status <> 'concluida' then raise exception 'Só é possível avaliar trocas concluídas.'; end if;
  if current_date > e.fim + 14 then raise exception 'O prazo de 14 dias para avaliar terminou.'; end if;
  insert into reviews (exchange_id, author_id, target_id, nota, texto)
  values (p_exchange, v_me, case when v_me = e.guest_id then e.host_id else e.guest_id end, p_nota, nullif(trim(p_texto), ''));
end; $$;

revoke all on function public.grant_bonus(uuid, text), public.reward_referral(uuid), public.run_daily_jobs(),
  public.handle_new_user() from public, anon, authenticated;
revoke all on function public.request_exchange(uuid, date, date, int, text, uuid, boolean, text), public.respond_exchange(uuid, boolean),
  public.confirm_exchange(uuid), public.cancel_exchange(uuid), public.leave_review(uuid, int, text), public.points_balance(uuid),
  public.home_is_free(uuid, date, date, uuid), public.has_active_membership(uuid) from public, anon;
grant execute on function public.request_exchange(uuid, date, date, int, text, uuid, boolean, text), public.respond_exchange(uuid, boolean),
  public.confirm_exchange(uuid), public.cancel_exchange(uuid), public.leave_review(uuid, int, text), public.points_balance(uuid),
  public.home_is_free(uuid, date, date, uuid) to authenticated;

-- ════════ 20261214000003_taxa_por_troca.sql ════════
-- SWAP · modelo de cobrança por troca (sem assinatura) e casas no exterior.
-- Quem viaja paga uma taxa fixa à plataforma quando a troca é confirmada; na recíproca, cada lado paga a sua.
-- Cancelamento do hóspede com menos de 14 dias: a taxa não é devolvida.
-- Valores em centavos, espelhando SWAP.cfg.taxa em assets/swap.js.

-- ───────────── Sai a assinatura ─────────────
drop function if exists public.has_active_membership(uuid);
drop table if exists public.memberships;

-- ───────────── Casas no exterior ─────────────
alter table public.homes add column pais char(2) not null default 'BR';  -- ISO 3166-1 (BR, PT, AR...)
alter table public.homes alter column uf drop not null;
alter table public.homes alter column uf type text;
alter table public.homes add constraint homes_uf_no_brasil check (pais <> 'BR' or uf is not null);
alter table public.homes add constraint homes_exterior check ((pais = 'BR') = (regiao <> 'Exterior'));
alter table public.homes add column selecao boolean not null default false;  -- casa da SWAP Seleção (definido pela equipe)
alter table public.profiles add column fundador boolean not null default false;  -- definido pela equipe

-- Membro não se marca como Seleção nem como fundador.
create or replace function public.homes_guard_status() returns trigger language plpgsql as $$
begin
  if current_user in ('anon', 'authenticated') then
    if new.status = 'publicada' and (tg_op = 'INSERT' or old.status <> 'publicada') then
      raise exception 'A publicação do anúncio é feita pela equipe SWAP após a verificação.' using errcode = '42501';
    end if;
    if new.selecao and (tg_op = 'INSERT' or not old.selecao) then
      raise exception 'A inclusão na Seleção é feita pela equipe SWAP.' using errcode = '42501';
    end if;
  end if;
  return new;
end; $$;
revoke update on public.profiles from authenticated;
grant update (nome, cidade, uf, bio, idiomas, foto_path) on public.profiles to authenticated;

-- ───────────── Bônus: sai "assinatura", entra "primeira_troca" ─────────────
alter table public.points_ledger drop constraint points_ledger_motivo_check;
alter table public.points_ledger add constraint points_ledger_motivo_check check (motivo in
  ('cadastro', 'perfil_completo', 'primeira_troca', 'indicacao', 'hospedagem', 'reserva', 'estorno', 'ajuste'));
drop index public.points_bonus_unico;
create unique index points_bonus_unico on public.points_ledger (user_id, motivo)
  where motivo in ('cadastro', 'perfil_completo', 'primeira_troca');

create or replace function public.grant_bonus(p_user uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v int := case p_motivo when 'cadastro' then 100 when 'perfil_completo' then 500 when 'primeira_troca' then 400 end;
begin
  if v is null then raise exception 'Bônus desconhecido: %', p_motivo; end if;
  insert into points_ledger (user_id, delta, motivo) values (p_user, v, p_motivo) on conflict do nothing;
end; $$;

-- ───────────── Taxa ─────────────
-- Taxa fixa de R$ 100 por troca, para cada viajante, qualquer que seja a duração (inclusive Seleção).
-- Os parâmetros ficam para permitir variar a taxa no futuro sem mudar quem a chama.
create or replace function public.exchange_fee_cents(p_noites int, p_selecao boolean default false)
returns int language sql immutable parallel safe as $$
  select 10000;
$$;

create table public.payments (
  id             bigint generated always as identity primary key,
  exchange_id    uuid not null references public.exchanges (id) on delete cascade,
  user_id        uuid not null references public.profiles (id) on delete cascade,
  valor_centavos int not null check (valor_centavos >= 0),
  status         text not null default 'pendente' check (status in ('pendente', 'paga', 'isenta', 'reembolsar', 'reembolsada', 'cancelada')),
  gateway_ref    text,
  pago_em        timestamptz,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  unique (exchange_id, user_id)
);
create trigger payments_touch before update on public.payments for each row execute function public.touch_updated_at();
alter table public.payments enable row level security;
create policy pagamentos_proprios on public.payments for select to authenticated using (user_id = auth.uid());
revoke insert, update, delete on public.payments from anon, authenticated;

-- Quem viaja numa troca: o hóspede sempre; o anfitrião também, se for recíproca.
create or replace function public.exchange_travellers(e public.exchanges)
returns uuid[] language sql immutable as $$
  select case when e.tipo = 'reciproca' then array[e.guest_id, e.host_id] else array[e.guest_id] end;
$$;

-- Confirma a troca quando todos os viajantes pagaram (ou são isentos). Uso interno.
create or replace function public.finalize_exchange(p_id uuid)
returns text language plpgsql security definer set search_path = public as $$
declare e exchanges; v uuid;
begin
  select * into e from exchanges where id = p_id for update;
  if e.status <> 'pre_aprovada' then return e.status; end if;
  if exists (select 1 from unnest(exchange_travellers(e)) t(u)
             where not exists (select 1 from payments p where p.exchange_id = e.id and p.user_id = t.u and p.status in ('paga', 'isenta'))) then
    return 'aguardando_pagamento';
  end if;
  perform 1 from homes where id = e.home_id for update;
  if not home_is_free(e.home_id, e.inicio, e.fim, e.id) or (e.tipo = 'pontos' and points_balance(e.guest_id) < e.pts_total) then
    -- não deu para confirmar depois do pagamento: devolve tudo
    update payments set status = case status when 'paga' then 'reembolsar' else 'cancelada' end
     where exchange_id = e.id and status in ('paga', 'isenta');
    update exchanges set status = 'expirada' where id = e.id;
    return 'expirada';
  end if;
  if e.tipo = 'pontos' then
    insert into points_ledger (user_id, delta, motivo, exchange_id) values (e.guest_id, -e.pts_total, 'reserva', e.id);
  end if;
  update exchanges set status = 'confirmada' where id = e.id;
  foreach v in array exchange_travellers(e) loop perform grant_bonus(v, 'primeira_troca'); end loop;
  return 'confirmada';
end; $$;

-- O viajante inicia o pagamento da sua parte depois da pré-aprovação.
-- Retorna o valor a cobrar no gateway; fundador tem a primeira troca isenta.
create or replace function public.start_payment(p_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare e exchanges; v_me uuid := auth.uid(); v_valor int; v_sel boolean; p payments; v_status text;
begin
  select * into e from exchanges where id = p_id for update;
  if not found or not (v_me = any (exchange_travellers(e))) then raise exception 'Troca não encontrada.' using errcode = '42501'; end if;
  if e.status <> 'pre_aprovada' then raise exception 'A troca precisa estar pré-aprovada.'; end if;
  if e.tipo = 'pontos' and points_balance(e.guest_id) < e.pts_total then raise exception 'Saldo de SwapPoints insuficiente.'; end if;
  if not home_is_free(e.home_id, e.inicio, e.fim, e.id) then raise exception 'A casa foi ocupada nessas datas.'; end if;

  select * into p from payments where exchange_id = e.id and user_id = v_me;
  if not found then
    select selecao into v_sel from homes where id = case when v_me = e.guest_id then e.home_id else e.guest_home_id end;
    v_valor := exchange_fee_cents(e.fim - e.inicio, coalesce(v_sel, false));
    if (select fundador from profiles where id = v_me)
       and not exists (select 1 from payments where user_id = v_me and status = 'isenta') then
      insert into payments (exchange_id, user_id, valor_centavos, status) values (e.id, v_me, 0, 'isenta') returning * into p;
    else
      insert into payments (exchange_id, user_id, valor_centavos) values (e.id, v_me, v_valor) returning * into p;
    end if;
  end if;
  v_status := finalize_exchange(e.id);
  return jsonb_build_object('payment_id', p.id, 'valor_centavos', p.valor_centavos, 'status', p.status, 'troca', v_status);
end; $$;

-- Webhook do gateway (service_role): pagamento aprovado.
create or replace function public.mark_payment_paid(p_payment bigint, p_gateway_ref text)
returns text language plpgsql security definer set search_path = public as $$
declare p payments;
begin
  update payments set status = 'paga', gateway_ref = p_gateway_ref, pago_em = now()
   where id = p_payment and status = 'pendente' returning * into p;
  if not found then raise exception 'Pagamento não está pendente.'; end if;
  return finalize_exchange(p.exchange_id);
end; $$;

-- A confirmação agora acontece pelo pagamento; a função antiga só informa o estado.
drop function if exists public.confirm_exchange(uuid);

-- Cancelamento com as regras de pontos e de taxa:
--  anfitrião cancela → tudo devolvido;
--  hóspede cancela com 14 dias ou mais → tudo devolvido;
--  hóspede cancela com menos de 14 dias → a taxa do hóspede fica, pontos vão ao anfitrião; a taxa do anfitrião (recíproca) volta.
create or replace function public.cancel_exchange(p_id uuid)
returns text language plpgsql security definer set search_path = public as $$
declare e exchanges; v_me uuid := auth.uid(); v_status text; v_tardio boolean;
begin
  select * into e from exchanges where id = p_id for update;
  if not found or v_me not in (e.guest_id, e.host_id) then raise exception 'Troca não encontrada.' using errcode = '42501'; end if;
  if e.status not in ('solicitada', 'pre_aprovada', 'confirmada') then raise exception 'Esta troca não pode mais ser cancelada.'; end if;
  v_status := case when v_me = e.host_id then 'cancelada_anfitriao' else 'cancelada_hospede' end;
  v_tardio := e.status = 'confirmada' and v_me = e.guest_id and e.inicio - current_date < 14;
  if e.status = 'confirmada' and e.tipo = 'pontos' then
    if v_tardio then
      insert into points_ledger (user_id, delta, motivo, exchange_id, nota) values (e.host_id, e.pts_total, 'hospedagem', e.id, 'cancelamento tardio');
    else
      insert into points_ledger (user_id, delta, motivo, exchange_id) values (e.guest_id, e.pts_total, 'estorno', e.id);
    end if;
  end if;
  update payments set status = case status when 'paga' then 'reembolsar' when 'pendente' then 'cancelada' else 'cancelada' end
   where exchange_id = e.id and status in ('paga', 'pendente', 'isenta')
     and not (v_tardio and user_id = e.guest_id);
  update exchanges set status = v_status, cancelada_em = now() where id = p_id;
  return v_status;
end; $$;

create or replace function public.run_daily_jobs()
returns jsonb language plpgsql security definer set search_path = public as $$
declare n_conc int; n_exp int;
begin
  with c as (
    update exchanges set status = 'concluida' where status = 'confirmada' and fim + 2 <= current_date returning *
  ), p as (
    insert into points_ledger (user_id, delta, motivo, exchange_id)
    select host_id, pts_total, 'hospedagem', id from c where tipo = 'pontos' and pts_total > 0 returning 1
  ) select count(*) into n_conc from c;
  with x as (
    update exchanges set status = 'expirada'
     where status in ('solicitada', 'pre_aprovada') and (updated_at < now() - interval '7 days' or inicio <= current_date)
    returning id
  ), y as (
    update payments set status = case status when 'paga' then 'reembolsar' else 'cancelada' end
     where exchange_id in (select id from x) and status in ('paga', 'pendente', 'isenta') returning 1
  ) select count(*) into n_exp from x;
  return jsonb_build_object('concluidas', n_conc, 'expiradas', n_exp);
end; $$;

revoke all on function public.finalize_exchange(uuid), public.mark_payment_paid(bigint, text), public.run_daily_jobs() from public, anon, authenticated;
revoke all on function public.start_payment(uuid), public.cancel_exchange(uuid), public.exchange_travellers(public.exchanges) from public, anon;
grant execute on function public.start_payment(uuid), public.cancel_exchange(uuid) to authenticated;
grant execute on function public.exchange_fee_cents(int, boolean) to anon, authenticated;
