# Colocar a SWAP no ar: passo a passo

Tudo o que podia ser feito sem a sua conta, CPF ou cartão já está pronto neste repositório: o site, o banco
de dados, as artes e os textos de lançamento. O que falta são cadastros que só você pode fazer. Siga na
ordem; o total leva cerca de uma hora e meia, mais o tempo de ativação do domínio.

Custo para começar: cerca de R$ 40 por ano (domínio). Hospedagem, e-mail de recebimento e banco de dados
cabem nos planos gratuitos no começo.

## 1. Registrar o domínio (15 min) · registro.br

1. Entre em registro.br com sua conta (ou crie uma, com CPF).
2. Pesquise `useswap.com.br` → **Registrar**.
3. Titular: o CNPJ da SWAP, se já existir; senão, seu CPF (dá para transferir depois).
4. Deixe os servidores DNS como estão por enquanto. Pague por Pix ou boleto.
5. Opcional: registre também `swapcasa.com.br`, como proteção.

## 2. Hospedagem, DNS e e-mail (30 min) · Cloudflare, plano gratuito

A Cloudflare publica o site direto deste repositório privado, cuida do DNS e encaminha o e-mail
`contato@useswap.com.br` para o seu Gmail, tudo sem custo.

**2.1 Colocar o domínio na Cloudflare**
1. Crie uma conta em cloudflare.com.
2. **Add a domain** (ou "Onboard a domain") → `useswap.com.br` → plano **Free**.
3. A Cloudflare mostra **dois nameservers** (algo como `nome.ns.cloudflare.com`). Copie os dois.
4. No registro.br, abra o domínio → **Alterar servidores DNS** → cole os dois → salvar.
   A troca costuma valer em minutos, mas pode levar algumas horas. A Cloudflare avisa por e-mail quando ativar.

**2.2 Publicar o site**
1. No painel da Cloudflare: **Workers & Pages** → **Create** → aba **Pages** → **Connect to Git**
   (ou "Import an existing Git repository").
2. Autorize o GitHub e escolha o repositório **marcolimaaf/useswap**.
3. Configuração do build:
   - Framework preset: **None**
   - Build command: *(deixe vazio)*
   - Build output directory: **`site`**
4. **Save and Deploy**. Em um minuto o site abre num endereço `useswap.pages.dev`.
5. No projeto → **Custom domains** → **Set up a custom domain** → `useswap.com.br`. Repita com
   `www.useswap.com.br`. A Cloudflare cria os registros de DNS e o certificado HTTPS sozinha.

Production branch: deixe a branch principal que a Cloudflare sugerir. Daqui em diante, toda alteração nela é publicada automaticamente.

**2.3 E-mail contato@useswap.com.br**
1. No domínio, na Cloudflare: **Email** → **Email Routing** → **Get started**.
2. Crie o endereço `contato@useswap.com.br` com destino no seu Gmail e confirme o e-mail de verificação.
3. A Cloudflare adiciona os registros MX e SPF. Pronto: o que chegar em contato@ cai no seu Gmail.

Para **responder** como contato@useswap.com.br, mais tarde, use Zoho Mail (tem plano gratuito) ou Google
Workspace. Para começar, receber já basta.

## 3. Banco de dados (10 min) · Supabase, plano gratuito

Siga `backend/README.md`, seção "Colocar no ar". Em resumo:
1. Projeto novo em supabase.com, região São Paulo.
2. **SQL Editor** → cole todo o `backend/supabase/setup_completo.sql` → **Run**.
3. Copie a **Project URL** e a chave pública (**anon** ou **publishable**).
4. No GitHub, abra `site/assets/swap.js`, clique no lápis (editar), preencha a linha
   `SWAP.backend = { url: '...', anonKey: '...' };` e clique em **Commit changes**.
   A Cloudflare publica a mudança em um minuto.
5. **Authentication → URL Configuration** → Site URL: `https://useswap.com.br`.

**Teste:** abra `https://useswap.com.br/cadastro.html`, faça o seu próprio pré-cadastro e confira em
**Table Editor → waitlist** no Supabase. Envie também uma mensagem pelo `contato.html` e veja em
**contact_messages**.

## 4. Redes sociais (20 min)

1. Crie **@useswap** no Instagram (perfil comercial), TikTok e YouTube. Se estiver ocupado, use
   @useswap.br ou @useswapbr, igual em todas.
2. Foto: `site/brand/avatar-1080.png`. Capa do YouTube: `site/brand/youtube-capa.png`.
3. Bio e link: estão em `marketing/KIT_LANCAMENTO.md`, seção 2.
4. Cole os endereços dos perfis em `site/assets/swap.js`, em `redes: { instagram: '', tiktok: '', youtube: '' }`
   (por exemplo `'https://instagram.com/useswap'`). Os ícones aparecem sozinhos no rodapé do site.

## 5. Lançar (2 semanas de campanha)

Siga `marketing/KIT_LANCAMENTO.md`: 9 posts prontos em `marketing/posts/`, legendas, stories, mensagens
de WhatsApp e e-mail, roteiro para convidar donos de casas de veraneio e o calendário dia a dia.

## 6. Antes de abrir as trocas (semanas 2 a 6, em paralelo)

A fase 1 (pré-cadastro de fundadores) não envolve dinheiro nem hospedagem, então pode começar já.
Para abrir as **trocas** (fase 2) ainda é preciso:

- [ ] CNPJ, e razão social, CNPJ, endereço e encarregado (DPO) preenchidos nos termos e na privacidade.
- [ ] Revisão final das minutas (termos, conduta, privacidade).
- [ ] Seguro contratado e limites publicados na página de garantias.
- [ ] Conta no gateway de pagamento (Mercado Pago ou Stripe) para a taxa de R$ 100.
- [ ] Área do membro ligada ao banco: login, anúncio da casa, pedidos, mensagens e pagamento.
      O banco e as regras já estão prontos e testados; falta a parte das telas.

A lista completa, com a base legal, está em `docs/LANCAMENTO.md`, seção 5.
