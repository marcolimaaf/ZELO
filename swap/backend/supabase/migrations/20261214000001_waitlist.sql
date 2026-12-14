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
