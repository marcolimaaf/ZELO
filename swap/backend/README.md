# Backend da SWAP (Supabase)

Banco Postgres gerenciado pelo Supabase, com autenticação, storage de fotos e API REST automática.
Todas as regras de negócio sensíveis (SwapPoints, taxa por troca, status das trocas, avaliações) ficam **no banco**,
em funções `security definer`. O site e o app nunca escrevem direto nessas tabelas.

## Estrutura

```
supabase/
  migrations/
    20261214000001_waitlist.sql   pré-lançamento: lista de espera, indicações e contato
    20261214000002_core.sql       produto: perfis, casas, trocas, mensagens, pontos, avaliações
    20261214000003_taxa_por_troca.sql  cobrança por troca (sem assinatura) e casas no exterior
  tests/
    stub_supabase.sql             simula o mínimo do Supabase (roles e auth) num Postgres comum
    test_fluxos.sql               62 testes de ponta a ponta das regras de negócio
```

## Colocar no ar (cerca de 10 minutos)

1. Crie uma conta em supabase.com e um projeto novo, região **South America (São Paulo)**, plano Free.
   Guarde a senha do banco num gerenciador de senhas.
2. No projeto, abra **SQL Editor → New query**, cole **todo** o conteúdo de `supabase/setup_completo.sql`
   e clique em **Run**. Deve terminar sem erro ("Success. No rows returned").
3. Em **Project Settings → API Keys**, copie a **Project URL** e a chave pública
   (**anon** ou **publishable**, as duas funcionam).
4. Em `site/assets/swap.js`, preencha:
   ```js
   SWAP.backend = { url: 'https://<ref>.supabase.co', anonKey: '<chave pública>' };
   ```
   A chave pública é pública por desenho: o que protege os dados são as regras de RLS.
   **Nunca** coloque a chave `service_role` ou `secret` no site.
5. Em **Authentication → URL Configuration**, coloque `https://useswap.com.br` como Site URL.
6. Pronto: o pré-cadastro (`cadastro.html`), a Seleção, a comunidade e o contato passam a gravar de verdade.
   Os inscritos aparecem em **Table Editor → waitlist** (dá para exportar em CSV) e as mensagens em
   **Table Editor → contact_messages**.

`setup_completo.sql` é só a junção dos arquivos de `migrations/`, na ordem. Quem usa a CLI pode rodar
`supabase link --project-ref <ref>` e `supabase db push` no lugar dos passos 1 e 2.

## Rotina diária

`run_daily_jobs()` conclui as trocas 48 h depois da saída (pagando os pontos ao anfitrião) e expira
pedidos sem resposta. Agende com `pg_cron` (Database → Extensions → pg_cron):

```sql
select cron.schedule('swap-diario', '15 6 * * *', $$select public.run_daily_jobs()$$);
```

## Regras implementadas

| Regra | Onde |
|---|---|
| Valor da casa em pontos/noite (mesma fórmula do site, conferida nas 16 casas de exemplo) | `home_points_value`, coluna `homes.pts_noite` |
| Bônus: 100 no cadastro, 500 com perfil completo, 400 na primeira troca, 200 por indicação (máx. 10) | `grant_bonus`, `handle_new_user`, `reward_referral` |
| Taxa fixa de R$ 100 por troca (inclusive Seleção); paga por quem viaja; na recíproca, cada lado paga a sua | `exchange_fee_cents`, `start_payment`, tabela `payments` |
| Fundador: primeira troca sem taxa | `start_payment` |
| Troca só é confirmada quando todas as taxas foram pagas | `mark_payment_paid` → `finalize_exchange` |
| Taxa devolvida se o anfitrião cancelar ou se o hóspede cancelar com 14 dias ou mais; com menos de 14 dias, não é devolvida | `cancel_exchange` (status `reembolsar`) |
| Casas no exterior (`pais` ISO, sem UF) | colunas `homes.pais`, `regiao = 'Exterior'` |
| Máximo de 30 noites por troca | `check` em `exchanges` e `request_exchange` |
| Fluxo solicitada → pré-aprovada → (pagamento) → confirmada → concluída | `request_exchange`, `respond_exchange`, `start_payment`, `run_daily_jobs` |
| Pontos ficam reservados na confirmação | `finalize_exchange` |
| Sem dupla reserva da mesma casa (com trava de linha) | `home_is_free` + `for update` |
| Hóspede cancela com menos de 14 dias: anfitrião fica com os pontos | `cancel_exchange` |
| Anfitrião cancela: hóspede recebe estorno | `cancel_exchange` |
| Endereço só aparece ao hóspede depois da confirmação | tabela `home_private` + RLS |
| Anúncio só é publicado pela equipe, após verificação | gatilho `homes_guard` |
| Avaliações duplo-cegas: aparecem quando os dois avaliam ou após 14 dias | `leave_review`, `review_visible` |

## Rodar os testes localmente

```bash
createdb swaptest
cat supabase/tests/stub_supabase.sql supabase/migrations/*.sql supabase/tests/test_fluxos.sql \
  | psql -q -v ON_ERROR_STOP=1 -d swaptest
# termina com: TODOS OS TESTES PASSARAM
```

## Próximas integrações (fora deste repositório)

- **Pagamento da taxa**: Mercado Pago ou Stripe (Pix e cartão). O app chama `start_payment(troca)`, que
  devolve o valor; uma Edge Function cria a cobrança no gateway, e o webhook chama
  `mark_payment_paid(payment_id, ref)` com a `service_role` (e `reward_referral(user)` na primeira troca).
  Pagamentos com status `reembolsar` são estornados pela mesma função.
- **Caução**: pré-autorização no cartão pelo mesmo gateway, ligada a `exchanges.id`.
- **Verificação de identidade**: provedor de KYC (por exemplo, unico, idwall ou Serpro) preenche `profiles.verificado_em`.
- **E-mails transacionais**: Resend ou Amazon SES, disparados por Database Webhooks.
- **Fotos**: bucket `casas` no Storage, com policy de escrita só para o dono da casa.
