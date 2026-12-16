/* SWAP — componentes compartilhados do site */
(function () {
  const SWAP = (window.SWAP = {});

  /* ── Regras de negócio: altere aqui e o site inteiro acompanha ── */
  SWAP.cfg = {
    // Taxa fixa por troca, paga por quem viaja (na recíproca, cada lado paga a sua). Sem assinatura.
    taxa: { valor: 100 },
    parcelas: 3,
    vagasFundador: 1000,
    pontos: { cadastro: 100, perfilCompleto: 500, primeiraTroca: 400, indicacao: 200, indicacaoMax: 10, noiteMin: 60, noiteMax: 400 },
    caucao: 1500,
    cancelamento: { porNoite: 400, maxNoites: 7, antecedenciaDias: 14 },
    selecao: { valorMinimo: 3000000, caucao: 5000, porNoite: 1000, maxNoites: 14 },
    contato: { email: 'contato@useswap.com.br', whatsapp: '' },
    redes: { instagram: '', tiktok: '', youtube: '' },
  };

  /* ── Backend (Supabase). Preencha após criar o projeto; vazio = modo prévia ── */
  SWAP.backend = { url: '', anonKey: '' };

  const brl = (n) => 'R$ ' + Number(n).toLocaleString('pt-BR', { minimumFractionDigits: 0, maximumFractionDigits: 2 });
  const pts = (n) => Number(n).toLocaleString('pt-BR') + ' pts';
  SWAP.brl = brl;
  /* Taxa da plataforma para uma troca de n noites */
  SWAP.taxa = () => SWAP.cfg.taxa.valor;
  SWAP.pts = pts;
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  SWAP.esc = esc;

  /* ── Comodidades e valor em SwapPoints (mesma fórmula do backend) ── */
  SWAP.comodidades = {
    wifi: ['Wi-Fi', 5], ar: ['Ar-condicionado', 10], piscina: ['Piscina', 25], vista_mar: ['Vista para o mar', 20],
    pe_na_areia: ['Pé na areia', 30], churrasqueira: ['Churrasqueira', 5], lareira: ['Lareira', 10], jacuzzi: ['Hidromassagem', 15],
    home_office: ['Espaço de trabalho', 5], garagem: ['Vaga de garagem', 5], cozinha: ['Cozinha equipada', 0], lavadora: ['Máquina de lavar', 0],
    pet: ['Aceita pets', 0], criancas: ['Ideal para crianças', 0], jardim: ['Jardim ou varanda', 0], condominio: ['Condomínio fechado', 0],
    bicicletas: ['Bicicletas', 0], acessivel: ['Acessível', 0],
  };
  SWAP.valorNoite = function (h) {
    const zona = [0, 30, 60][h.zona || 0];
    let v = 50 + 15 * h.camas + 10 * Math.min(h.banheiros, 4) + zona;
    (h.comod || []).forEach((c) => (v += (SWAP.comodidades[c] || [0, 0])[1]));
    v = Math.round(v / 5) * 5;
    return Math.max(SWAP.cfg.pontos.noiteMin, Math.min(SWAP.cfg.pontos.noiteMax, v));
  };

  /* ── Ilustrações (no lugar das fotos, por enquanto) ── */
  const CEUS = [['#BFE3E8', '#F7EEDC'], ['#FFB79A', '#FCE6C9'], ['#F9D58B', '#FDF3DE'], ['#A9C4E4', '#F5DFD0'], ['#CDE8DA', '#FBF4E6']];
  const PAREDES = ['#FFFFFF', '#F6E7C8', '#F3C7B5', '#D8E8E2', '#F2D492', '#E9DCCB'];
  const TELHADOS = ['#C2573C', '#0F5C4F', '#8A4B2F', '#3E5A73', '#B5452E'];
  let uid = 0;
  function casa(x, y, w, h, rh, parede, telhado, porta, chale) {
    const r = chale ? `${x - 6},${y - h} ${x + w / 2},${y - h - rh * 1.5} ${x + w + 6},${y - h}` : `${x - 8},${y - h} ${x + w / 2},${y - h - rh} ${x + w + 8},${y - h}`;
    const jw = w * 0.2;
    return `<rect x="${x}" y="${y - h}" width="${w}" height="${h}" fill="${parede}"/><polygon points="${r}" fill="${telhado}"/>` +
      `<rect x="${x + w * 0.42}" y="${y - h * 0.55}" width="${w * 0.16}" height="${h * 0.55}" rx="2" fill="${porta}"/>` +
      `<rect x="${x + w * 0.1}" y="${y - h * 0.68}" width="${jw}" height="${jw}" rx="2" fill="#9CC9D6"/>` +
      `<rect x="${x + w * 0.7}" y="${y - h * 0.68}" width="${jw}" height="${jw}" rx="2" fill="#9CC9D6"/>`;
  }
  const coqueiro = (x, y, s) => `<path d="M${x},${y} q${-6 * s},${-40 * s} ${4 * s},${-80 * s}" stroke="#7A5532" stroke-width="${5 * s}" fill="none" stroke-linecap="round"/>` +
    [[-38, -6], [-26, 14], [30, 12], [38, -8], [4, -26]].map(([dx, dy]) => `<path d="M${x + 4 * s},${y - 80 * s} q${dx * s * 0.5},${(dy - 16) * s} ${dx * s},${dy * s + 10 * s}" stroke="#2F7D5B" stroke-width="${6 * s}" fill="none" stroke-linecap="round"/>`).join('');
  const pinheiro = (x, y, s, c) => `<rect x="${x - 2 * s}" y="${y - 10 * s}" width="${4 * s}" height="${10 * s}" fill="#6B4A2D"/>` +
    `<polygon points="${x - 16 * s},${y - 10 * s} ${x},${y - 48 * s} ${x + 16 * s},${y - 10 * s}" fill="${c}"/><polygon points="${x - 12 * s},${y - 28 * s} ${x},${y - 62 * s} ${x + 12 * s},${y - 28 * s}" fill="${c}"/>`;
  const arvore = (x, y, s, c) => `<rect x="${x - 3 * s}" y="${y - 18 * s}" width="${6 * s}" height="${18 * s}" fill="#6B4A2D"/><circle cx="${x}" cy="${y - 30 * s}" r="${18 * s}" fill="${c}"/>`;

  SWAP.cena = function (tipo, v) {
    v = v || 0;
    const id = 'swap-ceu-' + uid++;
    const [c1, c2] = CEUS[v % CEUS.length];
    const parede = PAREDES[(v + 1) % PAREDES.length], telhado = TELHADOS[v % TELHADOS.length], porta = ['#0F5C4F', '#FF6A4D', '#3E5A73', '#8A4B2F'][v % 4];
    let s = `<svg viewBox="0 0 400 300" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><defs><linearGradient id="${id}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${c1}"/><stop offset="1" stop-color="${c2}"/></linearGradient></defs><rect width="400" height="300" fill="url(#${id})"/>`;
    s += `<circle cx="${300 - (v % 3) * 90}" cy="${70 + (v % 2) * 14}" r="${26 + (v % 3) * 4}" fill="#FFE29A" opacity=".95"/>`;
    if (tipo === 'praia') {
      s += `<rect y="172" width="400" height="50" fill="#5FB7B2"/><path d="M0,182 q25,-6 50,0 t50,0 t50,0 t50,0 t50,0 t50,0 t50,0 t50,0" stroke="#fff" stroke-width="2" fill="none" opacity=".6"/>`;
      s += `<path d="M0,214 q100,-18 200,-4 t200,-6 V300 H0Z" fill="#EFD9AE"/>`;
      s += casa(70 + (v % 2) * 150, 250, 120, 62, 34, parede, telhado, porta) + coqueiro(40 + (v % 2) * 300, 262, 1) + coqueiro(330 - (v % 2) * 250, 258, 0.8);
    } else if (tipo === 'serra') {
      s += `<polygon points="-20,200 90,80 190,190 260,110 420,210 420,300 -20,300" fill="#7FA3A0"/><polygon points="-20,230 120,140 240,230 330,160 420,230 420,300 -20,300" fill="#3F7A68"/>`;
      s += `<rect y="240" width="400" height="60" fill="#5E8F5A"/>` + casa(150, 262, 110, 58, 34, '#B5835A', '#4A2F22', porta, true);
      s += pinheiro(60, 268, 1.2, '#1F5641') + pinheiro(105, 262, 0.9, '#2B6A4F') + pinheiro(320, 270, 1.3, '#1F5641') + pinheiro(365, 262, 0.9, '#2B6A4F');
    } else if (tipo === 'cidade') {
      const cores = ['#D8CFC0', '#C9B8A3', '#E5DCCB', '#BFCBC6'];
      [[10, 120, 70], [85, 80, 60], [150, 140, 80], [235, 60, 70], [310, 110, 90]].forEach(([x, top, w], i) => {
        s += `<rect x="${x}" y="${top}" width="${w}" height="${300 - top}" fill="${cores[(i + v) % 4]}"/>`;
        for (let yy = top + 14; yy < 260; yy += 22) for (let xx = x + 10; xx < x + w - 12; xx += 18) s += `<rect x="${xx}" y="${yy}" width="9" height="11" fill="#FFF6DC" opacity=".85"/>`;
      });
      s += `<rect y="262" width="400" height="38" fill="#9AA59F"/>` + arvore(60, 266, 0.9, '#3F7A68') + arvore(340, 266, 0.9, '#3F7A68');
    } else if (tipo === 'historica') {
      const cs = ['#F2D492', '#F3C7B5', '#D8E8E2', '#FFFFFF', '#BFD7EA'];
      for (let i = 0; i < 5; i++) {
        const x = 8 + i * 78;
        s += `<rect x="${x}" y="150" width="76" height="110" fill="${cs[(i + v) % 5]}"/><rect x="${x}" y="142" width="76" height="10" fill="#B5452E"/>`;
        s += `<rect x="${x + 28}" y="205" width="20" height="55" fill="${['#0F5C4F', '#3E5A73', '#8A4B2F'][(i + v) % 3]}"/><rect x="${x + 8}" y="172" width="16" height="22" fill="#0F5C4F"/><rect x="${x + 52}" y="172" width="16" height="22" fill="#0F5C4F"/>`;
      }
      s += `<rect y="260" width="400" height="40" fill="#A89F91"/>` + Array.from({ length: 20 }, (_, i) => `<circle cx="${10 + i * 20}" cy="${272 + (i % 2) * 12}" r="6" fill="#958C7E"/>`).join('');
    } else if (tipo === 'chapada') {
      s += `<polygon points="-10,210 40,120 160,120 200,210" fill="#C98B5E"/><polygon points="180,210 230,95 330,95 420,210" fill="#B5734A"/><rect y="200" width="400" height="100" fill="#8DAA6B"/>`;
      s += `<path d="M0,250 q100,-20 200,0 t200,0" stroke="#5FB7B2" stroke-width="10" fill="none"/>` + casa(220, 245, 100, 52, 30, parede, telhado, porta) + arvore(80, 240, 1, '#4F7F45') + arvore(130, 248, 0.8, '#5E8F5A');
    } else {
      s += `<ellipse cx="80" cy="260" rx="260" ry="90" fill="#9DBB7A"/><ellipse cx="340" cy="270" rx="220" ry="80" fill="#7FA866"/>`;
      s += casa(140 + (v % 2) * 40, 252, 124, 64, 36, parede, telhado, porta) + arvore(70, 258, 1.1, '#3F7A68') + arvore(340, 262, 1.2, '#2F6A55');
      s += Array.from({ length: 9 }, (_, i) => `<rect x="${20 + i * 40}" y="268" width="4" height="22" fill="#fff"/>`).join('') + `<rect x="20" y="274" width="330" height="3" fill="#fff"/>`;
    }
    return s + '</svg>';
  };

  /* ── Anúncios de demonstração (até o lançamento) ── */
  const H = (id, titulo, cidade, uf, regiao, cena, v, tipo, quartos, camas, banheiros, hospedes, zona, comod, troca, anf, desc) =>
    ({ id, titulo, cidade, uf, regiao, cena, v, tipo, quartos, camas, banheiros, hospedes, zona, comod, troca, anf, desc });
  const A = (nome, cidade, cor, trocas, nota, idiomas) => ({ nome, cidade, cor, trocas, nota, idiomas, });
  SWAP.casas = [
    H('itacimirim', 'Casa de praia em condomínio', 'Itacimirim', 'BA', 'Nordeste', 'praia', 0, 'Casa', 3, 5, 2, 6, 2, ['wifi', 'ar', 'piscina', 'churrasqueira', 'condominio', 'criancas', 'cozinha', 'garagem'], ['reciproca', 'pontos'], A('Marina', 'Salvador, BA', '#0F5C4F', 4, 5, 'Português, inglês'), 'Casa térrea a 300 metros da praia, em condomínio com portaria 24h. Varanda com rede, piscina privativa e quintal gramado onde as crianças brincam à vontade.'),
    H('praia-do-rosa', 'Casa com vista para a baía', 'Praia do Rosa', 'SC', 'Sul', 'praia', 1, 'Casa', 3, 4, 2, 6, 2, ['wifi', 'vista_mar', 'lareira', 'churrasqueira', 'jardim', 'pet', 'cozinha'], ['reciproca', 'pontos'], A('Rafael', 'Imbituba, SC', '#FF6A4D', 7, 4.9, 'Português, espanhol'), 'No alto do morro, com deck de madeira de frente para a baía. Trilha de 6 minutos até a areia e lareira para as noites de inverno.'),
    H('trancoso', 'Casa de vila perto do Quadrado', 'Trancoso', 'BA', 'Nordeste', 'historica', 2, 'Casa', 2, 3, 2, 4, 2, ['wifi', 'ar', 'jardim', 'cozinha', 'bicicletas'], ['pontos'], A('Luiza', 'São Paulo, SP', '#3E5A73', 2, 5, 'Português, francês'), 'Casa colorida a cinco minutos a pé do Quadrado, com jardim tropical e bicicletas para descer até a praia dos Coqueiros.'),
    H('gramado', 'Chalé com lareira na serra', 'Gramado', 'RS', 'Sul', 'serra', 3, 'Chalé', 2, 3, 2, 5, 2, ['wifi', 'lareira', 'jacuzzi', 'garagem', 'cozinha', 'criancas'], ['reciproca', 'pontos'], A('Otávio', 'Porto Alegre, RS', '#8A4B2F', 5, 4.8, 'Português, inglês, alemão'), 'Chalé de madeira entre araucárias, a 8 minutos do centro. Banheira de hidromassagem com vista para o vale.'),
    H('floripa', 'Apartamento na Lagoa da Conceição', 'Florianópolis', 'SC', 'Sul', 'cidade', 0, 'Apartamento', 2, 2, 1, 4, 1, ['wifi', 'ar', 'home_office', 'garagem', 'lavadora', 'cozinha'], ['reciproca'], A('Bia', 'Florianópolis, SC', '#0F5C4F', 3, 5, 'Português, inglês'), 'Apartamento claro com escritório e internet de fibra, perto dos restaurantes da Lagoa e a 15 minutos da Joaquina.'),
    H('paraty', 'Sobrado no centro histórico', 'Paraty', 'RJ', 'Sudeste', 'historica', 1, 'Casa', 3, 4, 3, 6, 2, ['wifi', 'ar', 'cozinha', 'jardim'], ['reciproca', 'pontos'], A('Helena', 'Rio de Janeiro, RJ', '#FF6A4D', 9, 4.9, 'Português, inglês, italiano'), 'Sobrado restaurado com pátio interno, a duas quadras do cais. Ideal para explorar as ilhas de barco.'),
    H('campos-do-jordao', 'Casa entre pinheiros', 'Campos do Jordão', 'SP', 'Sudeste', 'serra', 4, 'Casa', 4, 6, 3, 8, 2, ['wifi', 'lareira', 'churrasqueira', 'garagem', 'criancas', 'pet', 'jardim'], ['pontos'], A('Paulo', 'Campinas, SP', '#3E5A73', 6, 4.7, 'Português'), 'Casa ampla com jardim cercado, perfeita para famílias com cachorro. Lareira na sala e churrasqueira coberta.'),
    H('jericoacoara', 'Casa pé na areia', 'Jericoacoara', 'CE', 'Nordeste', 'praia', 2, 'Casa', 2, 3, 2, 5, 2, ['wifi', 'ar', 'pe_na_areia', 'vista_mar', 'cozinha'], ['reciproca', 'pontos'], A('Iara', 'Fortaleza, CE', '#0F5C4F', 1, 5, 'Português, inglês'), 'Saindo da varanda você já pisa na areia. Pôr do sol na duna a 10 minutos de caminhada.'),
    H('sao-paulo', 'Apartamento em Pinheiros', 'São Paulo', 'SP', 'Sudeste', 'cidade', 1, 'Apartamento', 1, 1, 1, 2, 1, ['wifi', 'ar', 'home_office', 'lavadora', 'cozinha'], ['reciproca', 'pontos'], A('Diego', 'São Paulo, SP', '#FF6A4D', 8, 4.9, 'Português, inglês, espanhol'), 'Apartamento silencioso perto do metrô Fradique Coutinho, com mesa de trabalho e muita luz natural.'),
    H('chapada', 'Casa com vista para o Morrão', 'Vale do Capão', 'BA', 'Nordeste', 'chapada', 3, 'Casa', 2, 3, 1, 4, 1, ['wifi', 'jardim', 'cozinha', 'pet'], ['pontos'], A('Caio', 'Lençóis, BA', '#8A4B2F', 3, 4.8, 'Português, inglês'), 'Casa de barro e madeira na vila, perto das trilhas da Cachoeira da Fumaça. Silêncio absoluto e céu estrelado.'),
    H('buzios', 'Casa com piscina em Geribá', 'Búzios', 'RJ', 'Sudeste', 'praia', 3, 'Casa', 4, 6, 4, 8, 2, ['wifi', 'ar', 'piscina', 'churrasqueira', 'garagem', 'condominio', 'criancas'], ['reciproca'], A('Fernanda', 'Niterói, RJ', '#0F5C4F', 5, 5, 'Português, espanhol'), 'Casa em condomínio a 400 metros de Geribá, com piscina e área gourmet. Ótima para duas famílias.'),
    H('tiradentes', 'Casa colonial com quintal', 'Tiradentes', 'MG', 'Sudeste', 'historica', 4, 'Casa', 2, 3, 2, 5, 1, ['wifi', 'lareira', 'jardim', 'cozinha', 'pet'], ['reciproca', 'pontos'], A('Joana', 'Belo Horizonte, MG', '#3E5A73', 4, 4.9, 'Português'), 'Casa de pedra com quintal de jabuticabeiras, a três minutos do Largo das Forras.'),
    H('ilhabela', 'Casa no alto com vista para o canal', 'Ilhabela', 'SP', 'Sudeste', 'praia', 4, 'Casa', 3, 4, 3, 6, 2, ['wifi', 'vista_mar', 'piscina', 'jardim', 'home_office'], ['pontos'], A('Renato', 'Santos, SP', '#FF6A4D', 2, 4.8, 'Português, inglês'), 'Piscina de borda com vista para o canal de São Sebastião. Escritório com fibra para quem trabalha remoto.'),
    H('pipa', 'Bangalô perto da Baía dos Golfinhos', 'Pipa', 'RN', 'Nordeste', 'praia', 0, 'Casa', 1, 2, 1, 3, 2, ['wifi', 'ar', 'jardim', 'cozinha'], ['reciproca', 'pontos'], A('Tainá', 'Natal, RN', '#0F5C4F', 1, 5, 'Português, inglês'), 'Bangalô de casal num jardim com saguis, a 7 minutos a pé do centrinho.'),
    H('alto-paraiso', 'Casa de campo no cerrado', 'Alto Paraíso', 'GO', 'Centro-Oeste', 'campo', 1, 'Casa', 3, 4, 2, 6, 1, ['wifi', 'jardim', 'lareira', 'pet', 'criancas', 'cozinha'], ['reciproca', 'pontos'], A('Lucas', 'Brasília, DF', '#8A4B2F', 3, 4.9, 'Português'), 'Chácara a 5 km da cidade, porta de entrada para a Chapada dos Veadeiros. Horta, redes e lareira.'),
    H('lisboa', 'Apartamento com varanda em Alfama', 'Lisboa', 'Portugal', 'Exterior', 'historica', 2, 'Apartamento', 2, 3, 1, 4, 2, ['wifi', 'home_office', 'lavadora', 'cozinha'], ['reciproca', 'pontos'], A('Inês', 'Lisboa, Portugal', '#3E5A73', 3, 5, 'Português, inglês'), 'Apartamento num prédio antigo restaurado, com varanda virada para o Tejo e o elétrico 28 na esquina.'),
    H('buenos-aires', 'Apartamento clássico em Palermo', 'Buenos Aires', 'Argentina', 'Exterior', 'cidade', 3, 'Apartamento', 2, 2, 2, 4, 2, ['wifi', 'ar', 'home_office', 'lavadora', 'cozinha'], ['reciproca', 'pontos'], A('Martín', 'Buenos Aires, Argentina', '#8A4B2F', 4, 4.9, 'Espanhol, inglês, português'), 'Pé-direito alto, piso de madeira e uma sacada sobre uma rua arborizada, perto dos cafés e das praças de Palermo.'),
    H('jose-ignacio', 'Casa de praia em José Ignacio', 'José Ignacio', 'Uruguai', 'Exterior', 'praia', 1, 'Casa', 3, 4, 2, 6, 2, ['wifi', 'vista_mar', 'churrasqueira', 'lareira', 'jardim', 'cozinha'], ['reciproca'], A('Sofía', 'Montevidéu, Uruguai', '#0F5C4F', 2, 5, 'Espanhol, inglês'), 'Casa de madeira a duas quadras do farol, com parrilla no quintal e lareira para as noites de vento.'),
    H('bonito', 'Casa com quintal perto dos rios', 'Bonito', 'MS', 'Centro-Oeste', 'campo', 2, 'Casa', 2, 3, 2, 5, 1, ['wifi', 'ar', 'churrasqueira', 'jardim', 'garagem'], ['pontos'], A('Ana', 'Campo Grande, MS', '#3E5A73', 2, 5, 'Português, espanhol'), 'Casa térrea com quintal e churrasqueira, ponto de partida para as flutuações no Rio da Prata.'),
  ];
  SWAP.casas.forEach((h) => (h.pts = SWAP.valorNoite(h)));
  SWAP.casa = (id) => SWAP.casas.find((h) => h.id === id);

  /* ── Favoritos (só neste navegador) ── */
  const store = {
    get(k, d) { try { return JSON.parse(localStorage.getItem('swap:' + k)) ?? d; } catch (e) { return d; } },
    set(k, v) { try { localStorage.setItem('swap:' + k, JSON.stringify(v)); } catch (e) {} },
  };
  SWAP.store = store;
  /* Canal de chegada (primeiro toque): ?origem=whatsapp, ?utm_source=instagram ou o site que mandou o visitante */
  (function () {
    if (store.get('canal', null)) return;
    const q = new URLSearchParams(location.search);
    const o = q.get('origem') || q.get('utm_source');
    let ref = '';
    try { ref = document.referrer && new URL(document.referrer).hostname; } catch (e) {}
    const canal = o || (ref && ref !== location.hostname ? ref : '');
    if (canal) store.set('canal', String(canal).slice(0, 60));
  })();
  SWAP.favs = () => store.get('favs', []);
  SWAP.toggleFav = (id) => { const f = SWAP.favs(); const i = f.indexOf(id); i < 0 ? f.push(id) : f.splice(i, 1); store.set('favs', f); return i < 0; };

  const ICO_CORACAO = '<svg viewBox="0 0 24 24"><path d="M12 21s-7.5-4.6-9.5-9.2C1.2 8.6 3.3 5 6.8 5c2 0 3.4 1.1 4.2 2.4.3.5.7.5 1 0C12.8 6.1 14.2 5 16.2 5c3.5 0 5.6 3.6 4.3 6.8C18.5 16.4 12 21 12 21z"/></svg>';
  SWAP.card = function (h, opts) {
    opts = opts || {};
    const fav = SWAP.favs().includes(h.id);
    const tipos = h.troca.map((t) => (t === 'pontos' ? '<span class="tag tag-mata">SwapPoints</span>' : '<span class="tag">Recíproca</span>')).join('');
    return `<a class="card-casa" href="casa.html#${h.id}"><div class="arte">${SWAP.cena(h.cena, h.v)}<div class="tags">${tipos}</div>` +
      `<button class="fav${fav ? ' on' : ''}" data-fav="${h.id}" aria-label="Salvar nos favoritos" aria-pressed="${fav}">${ICO_CORACAO}</button></div>` +
      `<div class="corpo"><div class="local">${esc(h.cidade)}, ${h.uf}</div><h3>${esc(h.titulo)}</h3>` +
      `<div class="meta">${h.tipo} · ${h.quartos} ${h.quartos > 1 ? 'quartos' : 'quarto'} · ${h.camas} ${h.camas > 1 ? 'camas' : 'cama'} · até ${h.hospedes} pessoas</div>` +
      `<div class="pts">${pts(h.pts)} / noite</div></div></a>`;
  };

  /* ── Ícones ── */
  const I = {
    escudo: '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/><path d="M8.5 12l2.5 2.5 4.5-4.5"/>',
    id: '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="9" cy="11" r="2.5"/><path d="M5.5 16.5c.8-1.6 2-2.3 3.5-2.3s2.7.7 3.5 2.3M14 10h4M14 13.5h3"/>',
    casa: '<path d="M3 11l9-7 9 7v9a1 1 0 01-1 1h-5v-6h-6v6H4a1 1 0 01-1-1z"/>',
    troca: '<path d="M7 7h11l-3-3M17 17H6l3 3"/>',
    estrela: '<path d="M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1-4.4-4.3 6.1-.9z"/>',
    fone: '<path d="M5 4h4l2 5-2.5 1.5a11 11 0 005 5L15 13l5 2v4a2 2 0 01-2 2A16 16 0 013 6a2 2 0 012-2"/>',
    calendario: '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/>',
    chave: '<circle cx="8" cy="15" r="4"/><path d="M11 12l9-9M16 7l3 3"/>',
    mensagem: '<path d="M4 5h16v11H9l-5 4z"/>',
    moeda: '<circle cx="12" cy="12" r="9"/><path d="M15 9.5c-.5-1-1.6-1.5-3-1.5-1.7 0-3 .8-3 2s1.3 1.7 3 2 3 .8 3 2-1.3 2-3 2c-1.4 0-2.5-.5-3-1.5M12 6v12"/>',
    folha: '<path d="M5 19c0-8 5-14 15-14 0 10-6 15-14 15M5 19l7-7"/>',
    pessoas: '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.8-3.5 3.3-5.5 6.5-5.5s5.7 2 6.5 5.5"/><circle cx="17" cy="9" r="2.5"/><path d="M16 14.6c2.7.2 4.6 2 5.3 5"/>',
    lupa: '<circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/>',
    presente: '<rect x="3" y="9" width="18" height="12" rx="1"/><path d="M3 13h18M12 9v12M12 9c-2-4-6-4-6-1.5S10 9 12 9zm0 0c2-4 6-4 6-1.5S14 9 12 9z"/>',
    raio: '<path d="M13 2L4 14h7l-1 8 9-12h-7z"/>',
    camera: '<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>',
  };
  SWAP.icone = (n, cls) => `<div class="icone ${cls || ''}"><svg viewBox="0 0 24 24">${I[n] || ''}</svg></div>`;
  SWAP.svgIcone = (n) => `<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${I[n] || ''}</svg>`;

  /* ── Cabeçalho e rodapé ── */
  const NAV = [['como-funciona.html', 'Como funciona?', 'como'], ['precos.html', 'Quanto custa?', 'precos'], ['buscar.html', 'Explorar casas', 'buscar']];
  function header(ativo) {
    return `<div class="wrap"><a class="logo" href="index.html" aria-label="SWAP, página inicial"><img src="brand/logo.svg" alt="SWAP" width="150" height="30"></a>` +
      `<form class="hdr-busca" role="search" data-busca-rapida><svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/></svg><input name="q" placeholder="Para onde você quer ir?" aria-label="Destino"></form>` +
      `<nav class="hdr-nav" aria-label="Principal">${NAV.map(([h, t, k]) => `<a class="n${k === ativo ? ' ativo' : ''}" href="${h}">${t}</a>`).join('')}` +
      `<button class="btn btn-fantasma btn-sm" data-abrir-login>Entrar</button><a class="btn btn-coral btn-sm" href="cadastro.html">Cadastre-se grátis</a>` +
      `<button class="hdr-menu" aria-label="Abrir menu" aria-expanded="false" data-menu><svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2"><path d="M4 7h16M4 12h16M4 17h16"/></svg></button></nav></div>` +
      `<div class="gaveta" data-gaveta>${NAV.map(([h, t]) => `<a href="${h}">${t}</a>`).join('')}<a href="swappoints.html">SwapPoints</a><a href="garantias.html">Garantias</a><a href="selecao.html">SWAP Seleção</a><a href="destinos.html">Destinos</a><a href="ajuda.html">Central de ajuda</a><a href="painel.html">Meu painel (prévia)</a><a href="#" data-abrir-login>Entrar</a><a href="cadastro.html" class="btn btn-coral btn-bloco" style="margin-top:18px;border:0;color:#fff">Cadastre-se grátis</a></div>`;
  }
  const SOCIAL = {
    instagram: '<path d="M12 7a5 5 0 100 10 5 5 0 000-10zm0 8.2a3.2 3.2 0 110-6.4 3.2 3.2 0 010 6.4zM17.3 5.5a1.2 1.2 0 100 2.4 1.2 1.2 0 000-2.4zM12 2.5c-2.6 0-2.9 0-3.9.1C4.6 2.7 2.7 4.6 2.6 8.1c-.1 1-.1 1.3-.1 3.9s0 2.9.1 3.9c.1 3.5 2 5.4 5.5 5.5 1 .1 1.3.1 3.9.1s2.9 0 3.9-.1c3.5-.1 5.4-2 5.5-5.5.1-1 .1-1.3.1-3.9s0-2.9-.1-3.9c-.1-3.5-2-5.4-5.5-5.5-1-.1-1.3-.1-3.9-.1z"/>',
    tiktok: '<path d="M16.6 2h-3.3v13.4a2.9 2.9 0 11-2-2.8V9.2a6.3 6.3 0 105.3 6.2V8.6a7.6 7.6 0 004.4 1.4V6.7a4.4 4.4 0 01-4.4-4.7z"/>',
    youtube: '<path d="M23 7.2a3 3 0 00-2.1-2.1C19 4.6 12 4.6 12 4.6s-7 0-8.9.5A3 3 0 001 7.2 31 31 0 00.5 12 31 31 0 001 16.8a3 3 0 002.1 2.1c1.9.5 8.9.5 8.9.5s7 0 8.9-.5a3 3 0 002.1-2.1 31 31 0 00.5-4.8 31 31 0 00-.5-4.8zM9.7 15V9l5.8 3z"/>',
  };
  function footer() {
    const col = (t, links) => `<div><h4>${t}</h4>${links.map(([h, l]) => `<a href="${h}">${l}</a>`).join('')}</div>`;
    const redes = Object.entries(SWAP.cfg.redes).filter(([, u]) => u);
    return `<div class="wrap"><div class="ftr-top"><div class="ftr-marca"><img src="brand/logo-negativo.svg" alt="SWAP" width="150" height="30"><p>Troca de casas entre pessoas que confiam umas nas outras. Viaje pelo Brasil e pelo mundo sem pagar hospedagem.</p>` +
      (redes.length ? `<div class="ftr-sociais">${redes.map(([k, u]) => `<a href="${esc(u)}" aria-label="${k}"><svg viewBox="0 0 24 24">${SOCIAL[k]}</svg></a>`).join('')}</div>` : `<p class="small" style="margin-top:14px">Redes sociais: em breve.</p>`) + `</div>` +
      col('Empresa', [['sobre.html', 'Sobre nós'], ['sobre.html#impacto', 'Impacto'], ['contato.html#imprensa', 'Imprensa'], ['contato.html#vagas', 'Trabalhe conosco'], ['contato.html#parcerias', 'Parcerias']]) +
      col('Destinos', [['destinos.html#nordeste', 'Nordeste'], ['destinos.html#sudeste', 'Sudeste'], ['destinos.html#sul', 'Sul'], ['destinos.html#centro-oeste', 'Centro-Oeste'], ['destinos.html#norte', 'Norte'], ['destinos.html#mundo', 'Exterior']]) +
      col('Descubra a SWAP', [['como-funciona.html', 'Como funciona?'], ['precos.html', 'Quanto custa?'], ['swappoints.html', 'Como funcionam os SwapPoints?'], ['comunidade.html', 'Comunidade'], ['indique.html', 'Indique um amigo'], ['dicas.html', 'Dicas e guias'], ['app.html', 'Aplicativo']]) +
      col('Suporte', [['ajuda.html', 'Central de ajuda'], ['garantias.html', 'Garantias'], ['ajuda.html#seguranca', 'Segurança e golpes'], ['contato.html', 'Fale conosco']]) +
      col('SWAP Seleção', [['selecao.html', 'O que é a Seleção?'], ['selecao.html#precos', 'Vantagens e preço'], ['selecao.html#garantias', 'Garantias Seleção'], ['selecao.html#elegivel', 'Minha casa é elegível?']]) +
      `</div><div class="ftr-base"><span>© ${new Date().getFullYear()} SWAP. Todos os direitos reservados.</span><nav aria-label="Legal"><a href="termos.html">Termos de uso</a><a href="codigo-de-conduta.html">Código de conduta</a><a href="privacidade.html">Privacidade e cookies</a></nav>` +
      `<div class="ftr-sel"><button type="button" data-idioma>Português (BR)</button><button type="button" data-idioma>R$ BRL</button></div></div></div>`;
  }

  /* ── Modal de login (acesso abre no lançamento) ── */
  function loginModal() {
    const m = document.createElement('div');
    m.className = 'modal';
    m.setAttribute('role', 'dialog');
    m.setAttribute('aria-modal', 'true');
    m.setAttribute('aria-labelledby', 'login-t');
    m.innerHTML = `<div class="modal-caixa"><button class="modal-fechar" data-fechar aria-label="Fechar">×</button><h2 id="login-t" style="font-size:24px">Entrar na SWAP</h2>` +
      `<p style="margin:8px 0 20px">O acesso dos membros abre no lançamento. Quem se cadastra agora entra como <b>membro fundador</b>.</p>` +
      `<form data-login><div class="campo"><label for="lg-e">E-mail</label><input id="lg-e" type="email" required autocomplete="email"></div><div class="campo"><label for="lg-s">Senha</label><input id="lg-s" type="password" required autocomplete="current-password"></div><button class="btn btn-mata btn-bloco">Entrar</button><div data-login-msg></div></form>` +
      `<div class="sep">ou</div><a class="btn btn-coral btn-bloco" href="cadastro.html">Quero ser membro fundador</a></div>`;
    document.body.appendChild(m);
    const fechar = () => m.classList.remove('aberto');
    m.addEventListener('click', (e) => { if (e.target === m || e.target.closest('[data-fechar]')) fechar(); });
    document.addEventListener('keydown', (e) => { if (e.key === 'Escape') fechar(); });
    m.querySelector('[data-login]').addEventListener('submit', (e) => {
      e.preventDefault();
      m.querySelector('[data-login-msg]').innerHTML = '<div class="msg msg-info">Ainda não há contas ativas: o login abre no lançamento. Faça seu pré-cadastro para garantir as condições de fundador.</div>';
    });
    return m;
  }

  /* ── API do backend ── */
  SWAP.api = {
    configurado: () => !!(SWAP.backend.url && SWAP.backend.anonKey),
    async rpc(fn, args) {
      const r = await fetch(SWAP.backend.url.replace(/\/$/, '') + '/rest/v1/rpc/' + fn, {
        method: 'POST',
        // Aceita a chave anon (JWT, começa com eyJ) ou a nova chave publishable (sb_publishable_...), que não vai no Authorization.
        headers: Object.assign({ apikey: SWAP.backend.anonKey, 'Content-Type': 'application/json' },
          /^eyJ/.test(SWAP.backend.anonKey) ? { Authorization: 'Bearer ' + SWAP.backend.anonKey } : {}),
        body: JSON.stringify(args),
      });
      const body = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(body.message || 'Erro ' + r.status);
      return body;
    },
    async entrarNaLista(d) {
      if (!SWAP.api.configurado()) return { previa: true };
      return SWAP.api.rpc('join_waitlist', {
        p_email: d.email, p_nome: d.nome || null, p_cidade: d.cidade || null, p_destino: d.destino || null,
        p_tem_casa: d.temCasa ?? null, p_ref: d.ref || null, p_dados: Object.assign({ canal: store.get('canal', null) }, d.dados || {}),
      });
    },
    async enviarContato(d) {
      if (!SWAP.api.configurado()) return { previa: true };
      return SWAP.api.rpc('send_contact', { p_nome: d.nome, p_email: d.email, p_assunto: d.assunto, p_mensagem: d.mensagem });
    },
  };
  SWAP.refDaUrl = () => { const m = location.hash.match(/^#convite-([a-z0-9]{6,12})$/i); return m ? m[1].toLowerCase() : null; };

  /* ── Comportamentos ── */
  SWAP.abas = function (root) {
    (root || document).querySelectorAll('[role=tablist]').forEach((tl) => {
      const tabs = [...tl.querySelectorAll('[role=tab]')];
      const ativar = (t) => tabs.forEach((x) => { const on = x === t; x.setAttribute('aria-selected', on); x.tabIndex = on ? 0 : -1; document.getElementById(x.getAttribute('aria-controls')).hidden = !on; });
      tabs.forEach((t, i) => {
        t.addEventListener('click', () => ativar(t));
        t.addEventListener('keydown', (e) => { const d = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0; if (d) { const n = tabs[(i + d + tabs.length) % tabs.length]; n.focus(); ativar(n); } });
      });
      ativar(tabs.find((t) => t.getAttribute('aria-selected') === 'true') || tabs[0]);
    });
  };
  SWAP.irParaBusca = function (q) { store.set('q', q || ''); location.href = 'buscar.html'; };

  document.addEventListener('DOMContentLoaded', () => {
    const hdr = document.querySelector('[data-swap-header]');
    if (hdr) { hdr.classList.add('hdr'); hdr.innerHTML = header(hdr.dataset.ativo); }
    const ftr = document.querySelector('[data-swap-footer]');
    if (ftr) { ftr.classList.add('ftr'); ftr.innerHTML = footer(); }
    const modal = loginModal();

    document.addEventListener('click', (e) => {
      const f = e.target.closest('[data-fav]');
      if (f) { e.preventDefault(); const on = SWAP.toggleFav(f.dataset.fav); f.classList.toggle('on', on); f.setAttribute('aria-pressed', on); return; }
      if (e.target.closest('[data-abrir-login]')) { e.preventDefault(); document.querySelector('[data-gaveta]')?.classList.remove('aberta'); modal.classList.add('aberto'); modal.querySelector('input').focus(); return; }
      const mb = e.target.closest('[data-menu]');
      if (mb) { const g = document.querySelector('[data-gaveta]'); const ab = g.classList.toggle('aberta'); mb.setAttribute('aria-expanded', ab); return; }
      const tr = e.target.closest('[data-trilho]');
      if (tr) { const el = document.getElementById(tr.dataset.trilho); el.scrollBy({ left: (tr.dataset.dir === 'prev' ? -1 : 1) * el.clientWidth * 0.8, behavior: 'smooth' }); return; }
      if (e.target.closest('[data-idioma]')) { alertaCurto(e.target.closest('[data-idioma]'), 'Inglês e espanhol chegam com a expansão internacional.'); }
    });
    document.addEventListener('submit', (e) => {
      const f = e.target.closest('[data-busca-rapida]');
      if (f) { e.preventDefault(); SWAP.irParaBusca(new FormData(f).get('q')); }
    });
    window.addEventListener('scroll', () => hdr && hdr.classList.toggle('sujo', scrollY > 8), { passive: true });

    SWAP.abas();
    const io = 'IntersectionObserver' in window ? new IntersectionObserver((es) => es.forEach((x) => { if (x.isIntersecting) { x.target.classList.add('vis'); io.unobserve(x.target); } }), { threshold: 0.12 }) : null;
    document.querySelectorAll('.surge').forEach((el) => (io ? io.observe(el) : el.classList.add('vis')));
    document.querySelectorAll('[data-cfg]').forEach((el) => {
      const [k, fmt] = el.dataset.cfg.split('|');
      const v = k.split('.').reduce((o, p) => (o ? o[p] : undefined), SWAP.cfg);
      if (v !== undefined) el.textContent = fmt === 'brl' ? brl(v) : fmt === 'pts' ? pts(v) : fmt === 'n' ? Number(v).toLocaleString('pt-BR') : v;
    });
  });
  function alertaCurto(el, txt) {
    const t = document.createElement('div');
    t.className = 'msg msg-info';
    t.style.cssText = 'position:fixed;bottom:20px;left:50%;transform:translateX(-50%);z-index:120;box-shadow:var(--sh-lg)';
    t.textContent = txt;
    document.body.appendChild(t);
    setTimeout(() => t.remove(), 3200);
  }
  SWAP.aviso = alertaCurto;
})();
