// Service worker do Eito: guarda o próprio app no aparelho para que ele
// abra no curral sem sinal. Os DADOS (animais, pesagens) não passam por aqui:
// quem guarda e sincroniza os dados é o Firestore, com cache próprio.
//
// O número abaixo é trocado a cada publicação por scripts/lista_do_app.py,
// para os aparelhos baixarem o app novo.
const CACHE = 'eito-v1';
// Arquivos do app: {'nome': [impressão digital, tamanho]}. Preenchida na
// publicação por scripts/lista_do_app.py; vazia, o app vem sempre da rede.
const ARQUIVOS = {/* ARQUIVOS_DO_APP */};

// O desenhista das telas (CanvasKit) tem uma versão para o Chrome e outra para
// os demais (Safari do iPhone): baixa só a que usa. O Flutter também olha o
// ImageDecoder, que não existe aqui dentro; todo Chrome atual tem os dois.
const CHROME = typeof Intl.v8BreakIterator !== 'undefined' && typeof Intl.Segmenter !== 'undefined';
const naoUsa = (u) => u.startsWith('canvaskit/') && u.startsWith('canvaskit/chromium/') !== CHROME;
// Sem estes o app não abre: se um falhar, a versão nova espera e a atual continua.
const essencial = (u) => /^(index\.html|main\.dart\.js|flutter_bootstrap\.js|canvaskit\/.*|assets\/(FontManifest|AssetManifest).*|assets\/fonts\/.*)$/.test(u);
const BASE = new URL('./', self.location.href);
const endereco = (u) => new URL(u, BASE).href;
// Nome na lista do arquivo pedido (sem o que vem depois do ?). Null se não é do app.
const nomeDoApp = (url) => {
  if (url.origin !== BASE.origin || !url.pathname.startsWith(BASE.pathname)) return null;
  const n = decodeURIComponent(url.pathname.slice(BASE.pathname.length)) || 'index.html';
  return Object.prototype.hasOwnProperty.call(ARQUIVOS, n) ? n : null;
};

// Scripts do Firebase e fontes vêm de servidores do Google: guardar também,
// senão o app não abre sem internet. Os pedaços do mapa (satélite e ruas) já
// vistos também ficam guardados, para o mapa abrir no pasto sem sinal.
const EXTERNOS = [
  'https://www.gstatic.com',
  'https://fonts.gstatic.com',
  'https://fonts.googleapis.com',
  'https://server.arcgisonline.com',
  'https://tile.openstreetmap.org',
  // Contagem automática do gado: TensorFlow.js e o modelo, baixados no primeiro uso.
  'https://cdn.jsdelivr.net',
  'https://storage.googleapis.com',
];

// Foto, PDF ou texto que chegou pelo "Compartilhar" do celular, até o app ler.
const COMPARTILHADO = 'eito-compartilhado';

async function receberCompartilhado(req) {
  try {
    const dados = await req.formData();
    const arquivo = dados.getAll('arquivo').find((f) => f && f.size > 0);
    const texto = ['titulo', 'texto', 'endereco'].map((k) => dados.get(k)).filter((t) => typeof t === 'string' && t.trim());
    await caches.delete(COMPARTILHADO);
    const c = await caches.open(COMPARTILHADO);
    if (arquivo) {
      const cab = { 'content-type': arquivo.type || 'application/octet-stream', 'x-nome': encodeURIComponent(arquivo.name || 'comprovante') };
      await c.put('/compartilhado/arquivo', new Response(arquivo, { headers: cab }));
    } else if (texto.length) {
      await c.put('/compartilhado/texto', new Response(texto.join('\n')));
    }
  } catch (_) {
    // Sem espaço ou arquivo estragado: a tela abre e a pessoa escolhe o arquivo.
  }
  return Response.redirect('./?atalho=compartilhado', 303);
}

async function digital(dados) {
  const h = new Uint8Array(await crypto.subtle.digest('SHA-256', dados));
  return Array.from(h, (b) => b.toString(16).padStart(2, '0')).join('').slice(0, 32);
}

// Arquivo grande vem em pedaços, guardados um a um: o Firefox encerra a
// instalação em 1 minuto e a próxima tentativa continua de onde parou.
const PEDACO = 512 * 1024;
const pedacos = (u) => {
  const [id, tamanho] = ARQUIVOS[u];
  if (tamanho <= 2 * PEDACO) return [];
  return Array.from({ length: Math.ceil(tamanho / PEDACO) }, (_, i) => ({
    url: endereco('partes/' + id + '-' + i + '.js'),
    tamanho: Math.min(PEDACO, tamanho - i * PEDACO),
  }));
};

// Baixa contando os bytes, para o botão "Atualizar app" mostrar o andamento.
async function baixar(url, aoReceber) {
  // Download parado: 20 segundos sem chegar nada, desiste e tenta de novo.
  const corte = new AbortController();
  let relogio;
  const vivo = () => {
    clearTimeout(relogio);
    relogio = setTimeout(() => corte.abort(), 20000);
  };
  const partes = [];
  let r, chegou = 0;
  vivo();
  try {
    r = await fetch(new Request(url, { cache: 'no-cache' }), { signal: corte.signal });
    if (!r.ok) throw new Error(url + ': ' + r.status);
    const leitor = r.body.getReader();
    for (;;) {
      const { done, value } = await leitor.read();
      if (done) break;
      vivo();
      partes.push(value);
      chegou += value.length;
      aoReceber(value.length);
    }
  } catch (e) {
    aoReceber(-chegou);
    throw e;
  } finally {
    clearTimeout(relogio);
  }
  return { dados: await new Blob(partes).arrayBuffer(), tipo: r.headers.get('content-type') };
}

const TIPOS = { js: 'text/javascript', wasm: 'application/wasm', json: 'application/json', html: 'text/html; charset=utf-8' };

// Guarda o arquivo só se for mesmo o desta versão: pode ter vindo a página do
// Wi-Fi no lugar do app, um arquivo cortado ou de outra versão.
async function guardar(cache, u, dados, tipo) {
  if ((await digital(dados)) !== ARQUIVOS[u][0]) return false;
  await cache.put(endereco(u), new Response(dados, { headers: { 'content-type': tipo || TIPOS[u.split('.').pop()] || 'application/octet-stream' } }));
  return true;
}

// Instala a versão nova inteira antes de trocar: se o aparelho ficar sem
// sinal logo depois da atualização, o app ainda abre. Só baixa o que mudou: o
// que já está no aparelho com a mesma impressão digital é copiado. Se a
// internet cair no meio, o que já chegou fica guardado para a próxima vez.
async function instalar() {
  const nova = await caches.open(CACHE);
  const outras = await Promise.all((await caches.keys()).filter((k) => k !== CACHE && k !== COMPARTILHADO).map((k) => caches.open(k)));
  const faltam = [];
  for (const u of Object.keys(ARQUIVOS)) {
    let tem = false;
    for (const c of [nova, ...outras]) {
      const r = await c.match(endereco(u));
      if (!r || r.type === 'opaque') continue;
      const dados = await r.arrayBuffer();
      if (c === nova ? (await digital(dados)) !== ARQUIVOS[u][0] : !(await guardar(nova, u, dados, r.headers.get('content-type')))) continue;
      tem = true;
      break;
    }
    if (!tem && !naoUsa(u)) faltam.push(u);
  }

  const total = faltam.reduce((s, u) => s + ARQUIVOS[u][1], 0);
  let feito = 0, avisado = 0;
  const avisar = async () => {
    for (const c of await self.clients.matchAll({ includeUncontrolled: true, type: 'window' })) c.postMessage({ eito: 'baixando', feito, total });
  };
  const contar = (n) => {
    feito += n;
    if (n > 0 && Date.now() - avisado > 300) {
      avisado = Date.now();
      avisar();
    }
  };
  // Até três tentativas para cada download.
  const insistir = async (tarefa) => {
    for (let vez = 1; ; vez++) {
      try {
        return await tarefa();
      } catch (e) {
        if (vez === 3) throw e;
        await new Promise((ok) => setTimeout(ok, 1500 * vez));
      }
    }
  };

  // Três downloads por vez, os essenciais primeiro.
  const falhas = [];
  const fila = [];
  for (const u of faltam.sort((a, b) => essencial(b) - essencial(a))) {
    const ps = pedacos(u);
    if (!ps.length) {
      fila.push({ u, baixa: async () => {
        const { dados, tipo } = await baixar(endereco(u), contar);
        if (await guardar(nova, u, dados, tipo)) return;
        contar(-dados.byteLength);
        throw new Error(u + ' veio diferente');
      } });
      continue;
    }
    let restam = 0;
    const juntar = async () => {
      const tudo = await Promise.all(ps.map(async (p) => (await nova.match(p.url)).arrayBuffer()));
      const certo = await guardar(nova, u, await new Blob(tudo).arrayBuffer());
      await Promise.all(ps.map((p) => nova.delete(p.url)));
      if (!certo) falhas.push(u);
    };
    for (const p of ps) {
      if (await nova.match(p.url)) {
        feito += p.tamanho;
        continue;
      }
      restam++;
      fila.push({ u, baixa: async () => {
        const { dados } = await baixar(p.url, contar);
        if (dados.byteLength !== p.tamanho) {
          contar(-dados.byteLength);
          throw new Error(u + ' veio cortado');
        }
        await nova.put(p.url, new Response(dados));
      }, depois: async () => {
        if (--restam === 0) await juntar();
      } });
    }
    if (!restam) await juntar(); // a tentativa anterior parou logo antes de juntar
  }
  await avisar();
  await Promise.all([0, 1, 2].map(async () => {
    while (fila.length) {
      const { u, baixa, depois } = fila.shift();
      try {
        await insistir(baixa);
        if (depois) await depois();
      } catch (e) {
        falhas.push(u);
      }
    }
  }));
  const grave = falhas.find(essencial);
  if (grave) throw new Error('Versão nova incompleta: ' + grave);
}

// A página manda um recado de tempos em tempos durante a instalação. Receber já
// basta: sem isso o Firefox encerra a instalação em 1 minuto.
self.addEventListener('message', () => {});

self.addEventListener('install', (e) => {
  e.waitUntil(instalar().then(() => self.skipWaiting()));
});

// Antes de apagar a versão antiga, traz dela os mapas já vistos, os scripts
// externos e o que a nova não conseguiu baixar.
self.addEventListener('activate', (e) => {
  e.waitUntil(
    (async () => {
      const nova = await caches.open(CACHE);
      for (const k of await caches.keys()) {
        if (k === CACHE || k === COMPARTILHADO) continue;
        const velha = await caches.open(k);
        for (const req of await velha.keys()) {
          const u = new URL(req.url);
          // Arquivo do app que saiu da lista, ou CanvasKit de outra versão: fica para trás.
          if (u.origin === BASE.origin) {
            const n = nomeDoApp(u);
            if (!n || n.startsWith('canvaskit/')) continue;
          }
          if (!(await nova.match(req))) {
            const r = await velha.match(req);
            if (r) await nova.put(req, r);
          }
        }
        await caches.delete(k);
      }
      await self.clients.claim();
    })()
  );
});

self.addEventListener('fetch', (e) => {
  const req = e.request;
  const url = new URL(req.url);
  if (req.method === 'POST' && url.origin === self.location.origin && url.pathname.endsWith('/compartilhar')) {
    e.respondWith(receberCompartilhado(req));
    return;
  }
  if (req.method !== 'GET') return;

  if (url.origin !== self.location.origin) {
    if (!EXTERNOS.includes(url.origin)) return; // Firestore e login: nunca do cache
    // Arquivos com versão no endereço: usa o guardado; se não tiver, baixa e guarda.
    e.respondWith(
      caches.match(req).then(
        (guardado) =>
          // Guardado sem CORS (opaco) não serve a script com integrity: baixa de novo.
          (guardado && !(guardado.type === 'opaque' && req.mode === 'cors') ? guardado : null) ||
          fetch(req).then((r) => {
            if (r.ok || r.type === 'opaque') {
              const copia = r.clone();
              caches.open(CACHE).then((c) => c.put(req, copia));
            }
            return r;
          })
      )
    );
    return;
  }

  // Vídeo e pedidos com Range: sempre direto da rede. O Safari do iPhone só
  // toca vídeo se receber os pedaços (206); uma resposta inteira do cache
  // deixa o vídeo riscado.
  if (req.headers.has('range') || url.pathname.startsWith('/video/') || /\.(mp4|webm|mov)$/.test(url.pathname)) return;

  // Páginas avulsas (folder, cotação do fornecedor): sempre da rede, sem
  // trocar o app guardado.
  if (/\.html$/.test(url.pathname) && !url.pathname.endsWith('/index.html')) return;

  // Arquivos do app: do aparelho, sem gastar internet ao abrir. A versão nova
  // chega inteira pela instalação deste arquivo (sw.js).
  const nome = nomeDoApp(url);
  if (nome) {
    e.respondWith(
      (async () => {
        const c = await caches.open(CACHE);
        const guardado = await c.match(endereco(nome));
        if (guardado) return guardado;
        const r = await fetch(req);
        if (r.ok && !r.redirected) {
          const dados = await r.clone().arrayBuffer();
          if ((await digital(dados)) === ARQUIVOS[nome][0]) {
            await c.put(endereco(nome), new Response(dados, { headers: { 'content-type': r.headers.get('content-type') || '' } })).catch(() => null);
          }
        }
        return r;
      })()
    );
    return;
  }

  // Outro endereço aberto na barra: da rede; sem sinal, abre o app.
  if (req.mode === 'navigate') {
    e.respondWith(
      fetch(req).catch(async () => (await caches.match(endereco('index.html'))) || Response.error())
    );
    return;
  }

  // Demais arquivos do site: do aparelho na hora e atualiza por trás.
  e.respondWith(
    caches.match(req).then((guardado) => {
      const daRede = fetch(req, { cache: 'no-cache' })
        .then((r) => {
          if (r.ok) {
            const copia = r.clone();
            caches.open(CACHE).then((c) => c.put(req, copia));
          }
          return r;
        })
        .catch(() => guardado);
      return guardado || daRede;
    })
  );
});
