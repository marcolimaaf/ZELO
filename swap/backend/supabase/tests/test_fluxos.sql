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

-- ── troca com SwapPoints: Rafael pede a casa da Marina ──
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.ok((select count(*) from home_private) = 0, 'endereço oculto antes da confirmação');
select pg_temp.falha($$select public.request_exchange('10000000-0000-0000-0000-00000000000a', current_date + 30, current_date + 33, 4, 'pontos')$$, 'insuficiente', 'sem saldo não pede com pontos');
reset role; set request.jwt.claim.sub = '';
select public.grant_bonus('00000000-0000-0000-0000-00000000000b', 'perfil_completo');
select public.grant_bonus('00000000-0000-0000-0000-00000000000b', 'assinatura');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.falha($$select public.request_exchange('10000000-0000-0000-0000-00000000000a', current_date + 30, current_date + 70, 4, 'pontos')$$, '30 noites', 'limite de 30 noites');
select pg_temp.falha($$select public.request_exchange('10000000-0000-0000-0000-00000000000a', current_date + 30, current_date + 33, 9, 'pontos')$$, 'até 6', 'capacidade respeitada');
select pg_temp.falha($$select public.request_exchange('10000000-0000-0000-0000-00000000000b', current_date + 30, current_date + 33, 2, 'pontos')$$, 'própria casa', 'não pede a própria casa');
select set_config('t.ex', public.request_exchange('10000000-0000-0000-0000-00000000000a', current_date + 30, current_date + 33, 4, 'pontos', p_mensagem => 'Oi, Marina!')::text, false);
select pg_temp.falha($$insert into points_ledger (user_id, delta, motivo) values (auth.uid(), 99999, 'ajuste')$$, 'permission denied', 'cliente não cria pontos');
select pg_temp.falha($$update exchanges set status = 'confirmada'$$, 'permission denied', 'cliente não muda status direto');
select pg_temp.falha(format($$select public.confirm_exchange(%L)$$, current_setting('t.ex')), 'pré-aprovada', 'não confirma antes da pré-aprovação');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select pg_temp.ok((select count(*) from messages) = 1, 'anfitriã recebe a mensagem');
select pg_temp.ok(public.respond_exchange(current_setting('t.ex')::uuid, true) = 'pre_aprovada', 'anfitriã pré-aprova');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.falha(format($$select public.confirm_exchange(%L)$$, current_setting('t.ex')), 'Assinatura', 'confirmar exige assinatura');
reset role; set request.jwt.claim.sub = '';
insert into memberships (user_id, plano, fundador, inicio, fim, valor_centavos) values ('00000000-0000-0000-0000-00000000000b', 'anual', true, current_date, current_date + 365, 19500);
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.ok(public.confirm_exchange(current_setting('t.ex')::uuid) = 'confirmada', 'hóspede confirma');
select pg_temp.ok(public.points_balance() = 1000 - 765, 'pontos reservados (3 × 255)');
select pg_temp.ok((select count(*) from home_private) = 1, 'endereço liberado após confirmação');
reset role; set request.jwt.claim.sub = '';
-- outra pessoa não consegue a mesma casa nas mesmas datas
insert into points_ledger (user_id, delta, motivo) values ('00000000-0000-0000-0000-00000000000c', 5000, 'ajuste');
insert into memberships (user_id, plano, inicio, fim, valor_centavos) values ('00000000-0000-0000-0000-00000000000c', 'anual', current_date, current_date + 365, 39000);
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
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

-- ── cancelamentos ──
reset role; set request.jwt.claim.sub = '';
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select set_config('t.ex2', public.request_exchange('10000000-0000-0000-0000-00000000000b', current_date + 5, current_date + 8, 2, 'pontos', p_pets => true)::text, false);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b'; select public.respond_exchange(current_setting('t.ex2')::uuid, true);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c'; select public.confirm_exchange(current_setting('t.ex2')::uuid);
select pg_temp.ok(public.cancel_exchange(current_setting('t.ex2')::uuid) = 'cancelada_hospede', 'hóspede cancela em cima da hora');
reset role; set request.jwt.claim.sub = '';
select pg_temp.ok(exists (select 1 from points_ledger where exchange_id = current_setting('t.ex2')::uuid and user_id = '00000000-0000-0000-0000-00000000000b' and motivo = 'hospedagem'), 'anfitrião fica com os pontos (< 14 dias)');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select set_config('t.ex3', public.request_exchange('10000000-0000-0000-0000-00000000000b', current_date + 40, current_date + 42, 2, 'pontos')::text, false);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b'; select public.respond_exchange(current_setting('t.ex3')::uuid, true);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c'; select public.confirm_exchange(current_setting('t.ex3')::uuid);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.ok(public.cancel_exchange(current_setting('t.ex3')::uuid) = 'cancelada_anfitriao', 'anfitrião cancela');
reset role; set request.jwt.claim.sub = '';
select pg_temp.ok(exists (select 1 from points_ledger where exchange_id = current_setting('t.ex3')::uuid and motivo = 'estorno'), 'hóspede recebe estorno');

-- ── indicação recompensada ao assinar ──
select public.reward_referral('00000000-0000-0000-0000-00000000000c');
select public.reward_referral('00000000-0000-0000-0000-00000000000c');
select pg_temp.ok((select count(*) from points_ledger where motivo = 'indicacao') = 1, 'indicação paga uma única vez');
\o
\echo TODOS OS TESTES PASSARAM
