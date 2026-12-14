# SWAP · Plano de lançamento

Documento de trabalho. Status em 14/12/2026.

## 1. O que já está pronto

| Item | Onde | Status |
|---|---|---|
| Site completo (21 páginas), no modelo do líder mundial do setor, com identidade própria | `swap/*.html` | Pronto, falta domínio |
| Logo, símbolo, ícones, imagem de compartilhamento, avatar e capa do YouTube | `swap/brand/` | Pronto |
| Banco de dados, regras de negócio e testes | `swap/backend/` | Pronto, falta criar o projeto no Supabase |
| Termos de uso, código de conduta e política de privacidade | `termos.html`, `codigo-de-conduta.html`, `privacidade.html` | **Minutas**: revisar e preencher dados da empresa |
| Fotos reais de casas | — | Em espera (o site usa ilustrações) |

### Como o site espelha o modelo de referência

| Modelo de referência | SWAP |
|---|---|
| Página inicial com busca, vitrine, “como funciona”, dois tipos de troca, categorias, coleção premium | `index.html` |
| Como funciona (benefícios, tipos, jornada, garantias, FAQ) | `como-funciona.html` |
| Assinatura anual com calculadora de economia | `precos.html`: **sem assinatura**, taxa fixa de R$ 100 por troca, paga por quem viaja (fundador: 1ª troca sem taxa) |
| GuestPoints | `swappoints.html` (SwapPoints, mesma lógica, fórmula própria e pública) |
| Garantias (caução, danos, cancelamento, conformidade) | `garantias.html` |
| Collection (casas de alto padrão) | `selecao.html` (SWAP Seleção) |
| Indique um amigo | `indique.html` |
| Busca, anúncio, cadastro em etapas, painel do membro | `buscar.html`, `casa.html`, `cadastro.html`, `painel.html` |
| Destinos, comunidade, aplicativo, dicas, sobre, contato, ajuda | páginas de mesmo nome |

Os textos, as ilustrações e o código são originais: reproduzimos o **modelo de serviço**, não o conteúdo.

## 2. Domínio

Consulta feita no registro.br (RDAP) em 14/12/2026:

| Domínio | Situação |
|---|---|
| swap.com.br | **Registrado** por terceiro (desde 20/01/2022) |
| swaphome.com.br, swapbr.com.br | Registrados |
| **useswap.com.br** | **Livre** (confirmado de novo em 14/12/2026) — **escolhido** |
| swapcasa.com.br | Livre |
| swapcasas.com.br | Livre |
| vaiswap.com.br | Livre |
| swaptrip.com.br | Livre |
| swaplar.com.br, meuswap.com.br | Não foi possível confirmar |

**Decisão:** o domínio principal é **useswap.com.br** (o site já usa o e-mail `contato@useswap.com.br`).
Opcional: registrar também **swapcasa.com.br** como proteção, redirecionando para o principal.
Custo: R$ 40 por ano cada.

Passo a passo (precisa ser feito por você, com CPF ou CNPJ):
1. Entrar em registro.br com sua conta (ou criar uma).
2. Pesquisar `useswap.com.br` → Registrar → titular: o CNPJ da empresa, se já existir; senão, seu CPF
   (dá para transferir para o CNPJ depois).
3. Pagar o boleto ou Pix. A ativação sai em minutos.

### Hospedagem do site

Este repositório já publica o site do escritório em `zelodefesa.com.br` (arquivo `CNAME` na raiz), e o
GitHub Pages aceita **um domínio por repositório**. Opções:

- **Recomendada:** criar um repositório próprio (por exemplo `swap-site`), copiar a pasta `swap/` para a
  raiz dele, criar um arquivo `CNAME` com `useswap.com.br` e ativar o GitHub Pages.
- No registro.br, em DNS, apontar o domínio para o GitHub Pages:
  `A` → 185.199.108.153, 185.199.109.153, 185.199.110.153, 185.199.111.153 e `CNAME www` → `<usuario>.github.io`.
- E-mail `contato@useswap.com.br`: Google Workspace ou Zoho Mail (este tem plano gratuito), com os registros
  MX, SPF, DKIM e DMARC que o provedor indicar.

## 3. Marca no INPI

- “Swap” quer dizer “troca” em inglês. Para serviço de troca de casas, a palavra sozinha tende a ser
  vista como **descritiva** (Lei 9.279/96, art. 124, VI), o que dificulta o registro nominativo.
- Existe uma fintech brasileira chamada **Swap** (serviços financeiros B2B). É outro ramo, mas reforça
  que “Swap” sozinho é fraco como marca exclusiva. Não encontramos plataforma de troca de casas com esse nome.
- **Estratégia:** depositar **marca mista** (logotipo + nome), e avaliar também a nominativa “SWAP Casa”.
- Classes (Classificação de Nice): **43** (reserva e organização de hospedagem), **35** (gestão de plataforma
  de serviços e clube de membros), **42** (plataforma e software online), **9** (aplicativo) e,
  opcionalmente, **39** (organização de viagens).
- Antes do depósito, fazer busca de anterioridade no INPI nas mesmas classes.

## 4. Redes sociais

Não foi possível verificar a disponibilidade dos perfis daqui (as redes bloqueiam consultas automáticas).
Ordem de preferência para tentar, igual em todas as redes:

1. **@useswap** (combina com o domínio)
2. @useswap.br (Instagram e TikTok aceitam ponto)
3. @useswapbr
4. @swapcasa

Use o mesmo nome em Instagram, TikTok, YouTube, Threads, LinkedIn (página da empresa) e X. Quando criar,
preencha `SWAP.cfg.redes` em `swap/assets/swap.js`: os ícones aparecem sozinhos no rodapé do site.

**Imagens prontas em `swap/brand/`:** `avatar-1080.png` (foto de perfil, funciona recortada em círculo),
`youtube-capa.png` (2560 × 1440, com conteúdo dentro da área segura), `og.png` (prévia de links).

**Bio sugerida (até 150 caracteres):**
> Troque de casa e viaje pelo Brasil sem pagar hospedagem. 🏡⇄🏖️ Seja membro fundador: link abaixo.

## 5. Antes de abrir as trocas (checklist jurídico e operacional)

- [ ] **CNPJ**: sociedade limitada ou unipessoal; CNAE principal 6319-4/00 (portais e serviços de informação
      na internet) e secundário 7490-1/04 (intermediação de serviços). Avaliar Simples Nacional.
- [ ] **Termos, conduta e privacidade**: revisar as minutas e preencher razão social, CNPJ, endereço e encarregado (DPO).
- [ ] **Natureza jurídica da troca**: hospedagem gratuita entre particulares, sem pagamento entre membros
      (não é locação por temporada, Lei 8.245/91, art. 48). Manter: limite de 30 noites, proibição de cobrança
      entre membros e pontos **sem valor em dinheiro** (não vender nem recomprar pontos, para não caracterizar
      arranjo de pagamento nem moeda).
- [ ] **Imóvel alugado**: exigir autorização escrita do locador (art. 13 da Lei do Inquilinato). O cadastro já pergunta.
- [ ] **Condomínios**: orientar o membro a checar a convenção. Há decisões do STJ permitindo que convenções
      restrinjam hospedagem de curta duração.
- [ ] **CDC**: regras claras de reembolso da taxa (já estão no site e nos termos: devolução integral se o
      anfitrião cancelar ou se o hóspede cancelar com 14 dias ou mais). Retenção da taxa em cancelamento
      do hóspede com menos de 14 dias: aprovada; deixar a regra visível antes do pagamento.
- [ ] **LGPD**: registro das operações de tratamento, contrato com cada fornecedor (Supabase, gateway, KYC, e-mail)
      e consentimento específico se usar biometria na verificação.
- [ ] **Marco Civil**: guardar registros de acesso por 6 meses (art. 15). O Supabase guarda logs; configurar retenção.
- [ ] **Seguro**: fechar a apólice com seguradora parceira **antes da primeira troca** e só então publicar
      limites e franquias na página de garantias. Hoje o site diz, corretamente, que os limites serão publicados.
- [ ] **Gateway**: Mercado Pago ou Stripe para a taxa das trocas (Pix e cartão) e pré-autorização da caução.
- [ ] **Tributos**: ISS sobre a taxa de intermediação no município da sede; emissão de nota fiscal de serviço a cada troca.
- [ ] **Trocas internacionais**: termos em inglês e espanhol, transferência internacional de dados (art. 33 da LGPD) e cobrança de membros estrangeiros (cartão internacional pelo gateway).

## 6. Plano de lançamento (primeiros 90 dias)

A troca de casas só funciona com **oferta de casas nos destinos certos**. Por isso o lançamento é em duas fases.

### Fase 1 · Membros fundadores (semanas 1 a 6)
- Meta: **1.000 fundadores** (o número de vagas configurado no site), com foco em casas no eixo
  **litoral da Bahia ↔ litoral de Santa Catarina** e nas capitais do Sudeste.
- Oferta: primeira troca sem taxa, selo de fundador e posição na fila que sobe com indicações.
- Canais: rede pessoal e familiar, grupos de condomínios de praia, associações de moradores, grupos de
  nômades digitais e de famílias viajantes, e uma lista de 50 pessoas com casa de veraneio convidadas
  pessoalmente.

### Fase 2 · Abertura das trocas (semanas 7 a 12)
- Abrir as trocas por região, quando cada destino tiver pelo menos 20 casas.
- Primeira troca real documentada em vídeo: **Itacimirim ⇄ Praia do Rosa**.

### Conteúdo (Instagram, TikTok, YouTube Shorts)
Três formatos, 4 a 5 publicações por semana:
1. **“Quanto custaria”**: “Uma semana nesta casa em Trancoso custaria R$ 8.000. Pela SWAP, custou R$ 100 de taxa.”
   (sempre com casas e valores reais, nunca inventados).
2. **Bastidores da fundação**: decisões, erros e números reais da fila de fundadores.
3. **Guias curtos**: como preparar a casa, como evitar golpes, o que é troca recíproca.

YouTube longo (1 vídeo a cada 2 semanas): o diário da primeira troca, tour pelas casas fundadoras,
perguntas e respostas sobre segurança.

### Métricas para acompanhar toda semana
- Pré-cadastros e % com casa · casas por destino · taxa de indicação · conversão de pedidos em trocas pagas
  · pedidos de troca por casa · tempo de resposta dos anfitriões.

## 7. Próximos passos que dependem de você

1. Registrar **useswap.com.br** no registro.br (opcional: swapcasa.com.br como proteção).
2. Criar os perfis **@useswap** nas redes (ou o próximo disponível da lista).
3. Abrir o CNPJ e decidir o titular da marca; pedir a busca de anterioridade no INPI.
4. Criar o projeto no Supabase e colar a URL e a chave anon em `swap/assets/swap.js` (ver `backend/README.md`).
5. Revisar as minutas legais.
6. Taxa aprovada: R$ 100 fixos por troca (inclusive Seleção), sem devolução em cancelamento do hóspede com menos
   de 14 dias. Ainda a confirmar: a isenção da primeira troca para fundadores e os valores de caução e de cancelamento, todos centralizados em
   `SWAP.cfg`, no início de `swap/assets/swap.js` (e em `exchange_fee_cents` no backend).
