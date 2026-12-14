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
