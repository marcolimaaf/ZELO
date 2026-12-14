-- Testes de ponta a ponta das regras de negócio. Rode com: psql -v ON_ERROR_STOP=1 -f test_fluxos.sql
\set QUIET on
\o /dev/null
create or replace function pg_temp.ok(c boolean, msg text) returns void language plpgsql as $$
begin if not coalesce(c, false) then raise exception 'FALHOU: %', msg; end if; raise notice 'ok  %', msg; end $$;
create or replace function pg_temp.falha(sqltxt text, trecho text, msg text) returns void language plpgsql as $$
begin
  begin execute sqltxt; exception when others then
    if sqlerrm ilike '%' || trecho || '%' then raise notice 'ok  %', msg; return; end if;
    raise exception 'FALHOU: % (erro inesperado: %)', msg, sqlerrm;
  end;
  raise exception 'FALHOU: % (não deu erro)', msg;
end $$;

-- ── lista de espera (anon) ──
set role anon;
select pg_temp.ok((public.join_waitlist('Ana@Exemplo.com', 'Ana', 'Salvador', 'Praia do Rosa', true) ->> 'position')::int = 1, 'primeira inscrição fica em 1º');
select set_config('t.ref', public.join_waitlist('ana@exemplo.com') ->> 'referral_code', false);
select pg_temp.ok((public.join_waitlist('ana@exemplo.com') ->> 'already')::boolean, 'e-mail repetido não duplica');
select pg_temp.ok((public.join_waitlist('bia@exemplo.com', p_ref => current_setting('t.ref')) ->> 'position')::int = 2, 'indicada entra na fila');
select pg_temp.ok(public.join_waitlist('caio@exemplo.com', p_ref => 'naoexiste') ? 'referral_code', 'convite inválido é ignorado');
select pg_temp.falha($$select public.join_waitlist('invalido')$$, 'E-mail inválido', 'e-mail inválido é recusado');
select pg_temp.ok((select count(*) from public.waitlist) = 0, 'anon não lê a lista (RLS)');
select pg_temp.ok((public.send_contact('Ana', 'ana@exemplo.com', 'Imprensa', 'Quero fazer uma pauta.') ->> 'ok')::boolean, 'contato gravado');
reset role; set request.jwt.claim.sub = '';
select pg_temp.ok((select count(*) from waitlist) = 3, '3 pessoas na lista');
select pg_temp.ok((select referred_by from waitlist where email = 'bia@exemplo.com') = current_setting('t.ref'), 'indicação registrada');

-- ── fórmula de pontos (mesmos valores do site) ──
select pg_temp.ok(public.home_points_value(5, 2, 2, '{wifi,ar,piscina,churrasqueira,condominio,criancas,cozinha,garagem}') = 255, 'Itacimirim = 255 pts/noite');
select pg_temp.ok(public.home_points_value(4, 2, 2, '{wifi,vista_mar,lareira,churrasqueira,jardim,pet,cozinha}') = 230, 'Praia do Rosa = 230 pts/noite');
select pg_temp.ok(public.home_points_value(1, 1, 0, '{}') = 75, 'casa simples = 75');
select pg_temp.ok(public.home_points_value(40, 20, 2, '{piscina,pe_na_areia}') = 400, 'teto de 400');

-- ── cadastro via Auth ──
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'marina@x.com', '{"nome":"Marina"}'),
  ('00000000-0000-0000-0000-00000000000b', 'rafael@x.com', '{"nome":"Rafael"}');
select set_config('t.refm', (select referral_code from profiles where nome = 'Marina'), false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000c', 'diego@x.com', jsonb_build_object('nome', 'Diego', 'ref', current_setting('t.refm')));
select pg_temp.ok((select count(*) from profiles) = 3, 'perfis criados pelo gatilho');
select pg_temp.ok(public.points_balance('00000000-0000-0000-0000-00000000000a') = 100, 'boas-vindas = 100 pts');
select pg_temp.ok(exists (select 1 from referrals where referred_id = '00000000-0000-0000-0000-00000000000c'), 'indicação de Diego registrada');
select public.grant_bonus('00000000-0000-0000-0000-00000000000c', 'cadastro');
select pg_temp.ok(public.points_balance('00000000-0000-0000-0000-00000000000c') = 100, 'bônus não se repete');

-- ── casas ──
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
insert into homes (id, owner_id, titulo, tipo, cidade, uf, regiao, quartos, camas, banheiros, hospedes, zona, comodidades)
values ('10000000-0000-0000-0000-00000000000a', auth.uid(), 'Casa de praia em condomínio', 'Casa', 'Itacimirim', 'BA', 'Nordeste', 3, 5, 2, 6, 2, '{wifi,ar,piscina,churrasqueira,garagem}');
insert into home_private values ('10000000-0000-0000-0000-00000000000a', 'Rua das Palmeiras, 10');
select pg_temp.falha($$update homes set status = 'publicada' where id = '10000000-0000-0000-0000-00000000000a'$$, 'equipe SWAP', 'membro não publica o próprio anúncio');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
insert into homes (id, owner_id, titulo, tipo, cidade, uf, regiao, quartos, camas, banheiros, hospedes, zona, comodidades, aceita_pet)
values ('10000000-0000-0000-0000-00000000000b', auth.uid(), 'Casa com vista para a baía', 'Casa', 'Imbituba', 'SC', 'Sul', 3, 4, 2, 6, 2, '{wifi,vista_mar,lareira}', true);
select pg_temp.ok((select count(*) from homes) = 1, 'rascunho alheio fica invisível');
reset role; set request.jwt.claim.sub = '';
update homes set status = 'publicada';  -- equipe aprova
select pg_temp.ok((select pts_noite from homes where id = '10000000-0000-0000-0000-00000000000a') = 255, 'pts_noite calculado na tabela');

-- ── taxa por troca ──
select pg_temp.ok(public.exchange_fee_cents(2) = 4900, 'taxa mínima R$ 49');
select pg_temp.ok(public.exchange_fee_cents(7) = 10500, '7 noites = R$ 105');
select pg_temp.ok(public.exchange_fee_cents(30) = 29000, 'teto de R$ 290');
select pg_temp.ok(public.exchange_fee_cents(2, true) = 15000 and public.exchange_fee_cents(7, true) = 31500, 'taxa Seleção');

-- ── casas no exterior ──
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
insert into homes (owner_id, titulo, tipo, cidade, pais, regiao, quartos, camas, banheiros, hospedes) values (auth.uid(), 'Apartamento em Alfama', 'Apartamento', 'Lisboa', 'PT', 'Exterior', 2, 3, 1, 4);
select pg_temp.ok((select count(*) from homes where pais = 'PT') = 1, 'casa em Portugal aceita sem UF');
select pg_temp.falha($$insert into homes (owner_id, titulo, tipo, cidade, regiao, quartos, camas, banheiros, hospedes) values (auth.uid(), 'Casa sem estado', 'Casa', 'Recife', 'Nordeste', 1, 1, 1, 2)$$, 'homes_uf_no_brasil', 'casa no Brasil exige UF');
select pg_temp.falha($$update homes set selecao = true where pais = 'PT'$$, 'Seleção', 'membro não se coloca na Seleção');
reset role; set request.jwt.claim.sub = '';

-- ── troca com SwapPoints: Rafael pede a casa da Marina ──
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.ok((select count(*) from home_private) = 0, 'endereço oculto antes da confirmação');
select pg_temp.falha($$select public.request_exchange('10000000-0000-0000-0000-00000000000a', current_date + 30, current_date + 33, 4, 'pontos')$$, 'insuficiente', 'sem saldo não pede com pontos');
reset role; set request.jwt.claim.sub = '';
select public.grant_bonus('00000000-0000-0000-0000-00000000000b', 'perfil_completo');
insert into points_ledger (user_id, delta, motivo) values ('00000000-0000-0000-0000-00000000000b', 400, 'ajuste');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.falha($$select public.request_exchange('10000000-0000-0000-0000-00000000000a', current_date + 30, current_date + 70, 4, 'pontos')$$, '30 noites', 'limite de 30 noites');
select pg_temp.falha($$select public.request_exchange('10000000-0000-0000-0000-00000000000a', current_date + 30, current_date + 33, 9, 'pontos')$$, 'até 6', 'capacidade respeitada');
select pg_temp.falha($$select public.request_exchange('10000000-0000-0000-0000-00000000000b', current_date + 30, current_date + 33, 2, 'pontos')$$, 'própria casa', 'não pede a própria casa');
select set_config('t.ex', public.request_exchange('10000000-0000-0000-0000-00000000000a', current_date + 30, current_date + 33, 4, 'pontos', p_mensagem => 'Oi, Marina!')::text, false);
select pg_temp.falha($$insert into points_ledger (user_id, delta, motivo) values (auth.uid(), 99999, 'ajuste')$$, 'permission denied', 'cliente não cria pontos');
select pg_temp.falha($$update exchanges set status = 'confirmada'$$, 'permission denied', 'cliente não muda status direto');
select pg_temp.falha(format($$select public.start_payment(%L)$$, current_setting('t.ex')), 'pré-aprovada', 'não paga antes da pré-aprovação');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select pg_temp.ok((select count(*) from messages) = 1, 'anfitriã recebe a mensagem');
select pg_temp.ok(public.respond_exchange(current_setting('t.ex')::uuid, true) = 'pre_aprovada', 'anfitriã pré-aprova');
select pg_temp.falha(format($$select public.start_payment(%L)$$, current_setting('t.ex')), 'não encontrada', 'anfitriã não paga troca com pontos');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select set_config('t.pg', (public.start_payment(current_setting('t.ex')::uuid) ->> 'payment_id'), false);
select pg_temp.ok((select valor_centavos from payments where id = current_setting('t.pg')::bigint) = 4900 and (select status from exchanges) = 'pre_aprovada', 'taxa de R$ 49 pendente, troca aguarda pagamento');
select pg_temp.ok((public.start_payment(current_setting('t.ex')::uuid) ->> 'payment_id') = current_setting('t.pg'), 'repetir não cria segunda cobrança');
select pg_temp.falha(format($$select public.mark_payment_paid(%s, 'x')$$, current_setting('t.pg')), 'permission denied', 'cliente não marca pagamento como pago');
reset role; set request.jwt.claim.sub = '';
select pg_temp.ok(public.mark_payment_paid(current_setting('t.pg')::bigint, 'gw-1') = 'confirmada', 'pagamento aprovado confirma a troca');
select pg_temp.ok(public.points_balance('00000000-0000-0000-0000-00000000000b') = 1000 - 765 + 400, 'pontos reservados (3 × 255) e bônus da primeira troca');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.ok((select count(*) from home_private) = 1, 'endereço liberado após confirmação');
reset role; set request.jwt.claim.sub = '';
-- outra pessoa não consegue a mesma casa nas mesmas datas
insert into points_ledger (user_id, delta, motivo) values ('00000000-0000-0000-0000-00000000000c', 5000, 'ajuste');
update profiles set fundador = true where id = '00000000-0000-0000-0000-00000000000c';
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select pg_temp.falha($$update profiles set fundador = true where id = auth.uid()$$, 'permission denied', 'membro não se declara fundador');
select pg_temp.falha($$select public.request_exchange('10000000-0000-0000-0000-00000000000a', current_date + 31, current_date + 34, 2, 'pontos')$$, 'ocupada', 'datas sobrepostas bloqueadas');
select pg_temp.ok((select count(*) from exchanges) = 0, 'terceiro não vê trocas alheias');

-- ── conclusão e pagamento ao anfitrião ──
reset role; set request.jwt.claim.sub = '';
update exchanges set inicio = current_date - 6, fim = current_date - 3 where id = current_setting('t.ex')::uuid;
select pg_temp.ok((public.run_daily_jobs() ->> 'concluidas')::int = 1, 'rotina conclui a troca');
select pg_temp.ok(public.points_balance('00000000-0000-0000-0000-00000000000a') = 100 + 765, 'anfitriã recebe 765 pts');

-- ── avaliações duplo-cegas ──
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select public.leave_review(current_setting('t.ex')::uuid, 5, 'Casa linda!');
select pg_temp.falha(format($$select public.leave_review(%L, 4)$$, current_setting('t.ex')), 'duplicate', 'uma avaliação por pessoa');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select pg_temp.ok((select count(*) from reviews) = 0, 'avaliação oculta até a outra parte avaliar');
select public.leave_review(current_setting('t.ex')::uuid, 5, 'Hóspedes ótimos.');
select pg_temp.ok((select count(*) from reviews) = 2, 'as duas aparecem quando ambos avaliam');

-- ── troca recíproca: cada lado paga a sua taxa ──
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select set_config('t.rec', public.request_exchange('10000000-0000-0000-0000-00000000000b', current_date + 60, current_date + 67, 4, 'reciproca', '10000000-0000-0000-0000-00000000000a')::text, false);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b'; select public.respond_exchange(current_setting('t.rec')::uuid, true);
select set_config('t.pr', public.start_payment(current_setting('t.rec')::uuid) ->> 'payment_id', false);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select set_config('t.pm', public.start_payment(current_setting('t.rec')::uuid) ->> 'payment_id', false);
reset role; set request.jwt.claim.sub = '';
select pg_temp.ok((select sum(valor_centavos) from payments where exchange_id = current_setting('t.rec')::uuid) = 2 * 10500, 'duas taxas de R$ 105 (7 noites)');
select pg_temp.ok(public.mark_payment_paid(current_setting('t.pm')::bigint, 'gw-2') = 'aguardando_pagamento', 'um lado pago: ainda aguarda o outro');
select pg_temp.ok(public.mark_payment_paid(current_setting('t.pr')::bigint, 'gw-3') = 'confirmada', 'os dois pagos: troca confirmada');

-- ── cancelamentos ──
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select set_config('t.ex2', public.request_exchange('10000000-0000-0000-0000-00000000000b', current_date + 5, current_date + 8, 2, 'pontos', p_pets => true)::text, false);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b'; select public.respond_exchange(current_setting('t.ex2')::uuid, true);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select pg_temp.ok((public.start_payment(current_setting('t.ex2')::uuid) ->> 'troca') = 'confirmada', 'fundador: primeira troca isenta e confirmada na hora');
select pg_temp.ok(public.cancel_exchange(current_setting('t.ex2')::uuid) = 'cancelada_hospede', 'hóspede cancela em cima da hora');
reset role; set request.jwt.claim.sub = '';
select pg_temp.ok(exists (select 1 from points_ledger where exchange_id = current_setting('t.ex2')::uuid and user_id = '00000000-0000-0000-0000-00000000000b' and motivo = 'hospedagem'), 'anfitrião fica com os pontos (< 14 dias)');
select pg_temp.ok((select status from payments where exchange_id = current_setting('t.ex2')::uuid) = 'isenta', 'isenção usada não volta em cancelamento tardio');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select set_config('t.ex3', public.request_exchange('10000000-0000-0000-0000-00000000000b', current_date + 40, current_date + 42, 2, 'pontos')::text, false);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b'; select public.respond_exchange(current_setting('t.ex3')::uuid, true);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select set_config('t.p3', public.start_payment(current_setting('t.ex3')::uuid) ->> 'payment_id', false);
reset role; set request.jwt.claim.sub = '';
select pg_temp.ok((select valor_centavos from payments where id = current_setting('t.p3')::bigint) = 4900, 'segunda troca do fundador paga taxa');
select public.mark_payment_paid(current_setting('t.p3')::bigint, 'gw-4');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.ok(public.cancel_exchange(current_setting('t.ex3')::uuid) = 'cancelada_anfitriao', 'anfitrião cancela');
reset role; set request.jwt.claim.sub = '';
select pg_temp.ok(exists (select 1 from points_ledger where exchange_id = current_setting('t.ex3')::uuid and motivo = 'estorno'), 'hóspede recebe estorno dos pontos');
select pg_temp.ok((select status from payments where id = current_setting('t.p3')::bigint) = 'reembolsar', 'taxa marcada para reembolso');

-- ── indicação recompensada (na primeira troca da pessoa indicada) ──
select public.reward_referral('00000000-0000-0000-0000-00000000000c');
select public.reward_referral('00000000-0000-0000-0000-00000000000c');
select pg_temp.ok((select count(*) from points_ledger where motivo = 'indicacao') = 1, 'indicação paga uma única vez');
\o
\echo TODOS OS TESTES PASSARAM
