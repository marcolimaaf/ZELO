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
