// Contagem automática de gado no próprio aparelho (sem enviar foto ou vídeo para fora).
// Usa o TensorFlow.js com o detector COCO-SSD pronto (reconhece "vaca", "cavalo",
// "ovelha"...). As bibliotecas e o modelo (uns 20 MB) só são baixados na primeira
// vez que a pessoa usa; depois ficam guardados e funcionam sem sinal.
(function () {
  var TFJS = 'https://cdn.jsdelivr.net/npm/@tensorflow/tfjs@4.22.0/dist/tf.min.js';
  var COCO = 'https://cdn.jsdelivr.net/npm/@tensorflow-models/coco-ssd@2.2.3/dist/coco-ssd.min.js';
  var INTEGRIDADE = {};
  INTEGRIDADE[TFJS] = 'sha384-vE8hbVJ4lezako5rlvE7bY0BVzWlFhZncPlckrqNwcUQpVtgbENTgZ8TBbnPjZre';
  INTEGRIDADE[COCO] = 'sha384-7qLdgfEQyO9ZQi9ArRHigK+IBto4XPk468jAqc+fnsXaZIcMAhQeLwzggRK7aESl';
  // O que o modelo pronto costuma confundir com boi visto de cima também conta.
  var CLASSES = { cow: 1, horse: 1, sheep: 1, bear: 1, dog: 1, elephant: 1 };
  var carregados = {};
  var modelo = null;

  function script(src) {
    if (!carregados[src]) {
      carregados[src] = new Promise(function (ok, erro) {
        var s = document.createElement('script');
        // Se o CDN mudar o arquivo, o navegador não roda (integrity).
        if (INTEGRIDADE[src]) { s.integrity = INTEGRIDADE[src]; s.crossOrigin = 'anonymous'; }
        s.src = src;
        s.onload = ok;
        s.onerror = function () { delete carregados[src]; s.remove(); erro(new Error('sem-internet')); };
        document.head.appendChild(s);
      });
    }
    return carregados[src];
  }

  async function carregar(aviso) {
    if (modelo) return modelo;
    if (aviso) aviso('Baixando o contador (só na primeira vez)', 0);
    await script(TFJS);
    await script(COCO);
    if (aviso) aviso('Preparando o contador', 0.1);
    modelo = await window.cocoSsd.load({ base: 'lite_mobilenet_v2' });
    return modelo;
  }

  function iou(a, b) {
    var x1 = Math.max(a[0], b[0]), y1 = Math.max(a[1], b[1]);
    var x2 = Math.min(a[0] + a[2], b[0] + b[2]), y2 = Math.min(a[1] + a[3], b[1] + b[3]);
    var inter = Math.max(0, x2 - x1) * Math.max(0, y2 - y1);
    var menor = Math.min(a[2] * a[3], b[2] * b[3]);
    // Sobre a menor caixa: o mesmo boi visto inteiro e cortado no recorte vira um só.
    return menor > 0 ? inter / menor : 0;
  }

  // Junta caixas repetidas (o mesmo animal achado em dois recortes).
  function juntar(caixas, limite) {
    caixas.sort(function (a, b) { return b[4] - a[4]; });
    var fica = [];
    caixas.forEach(function (c) {
      if (!fica.some(function (f) { return iou(f, c) > limite; })) fica.push(c);
    });
    return fica;
  }

  // Detecta numa imagem/canvas; devolve caixas [x, y, w, h, nota] em pixels da fonte.
  // x0/y0: canto da área olhada (no vídeo, só a faixa em volta da porteira).
  async function detectar(m, fonte, largura, altura, minimo, x0, y0) {
    x0 = x0 || 0;
    y0 = y0 || 0;
    // Recortes sobrepostos: o modelo enxerga 300 px, então boi pequeno some na foto inteira.
    var lado = Math.max(largura, altura);
    var n = lado > 1800 ? 3 : lado > 900 ? 2 : 1;
    var tw = largura / n, th = altura / n;
    var sobra = 0.2;
    var cv = document.createElement('canvas');
    var ctx = cv.getContext('2d');
    var todas = [];
    var pedacos = [[0, 0, largura, altura]];
    if (n > 1) {
      for (var i = 0; i < n; i++) {
        for (var j = 0; j < n; j++) {
          var x = Math.max(0, i * tw - tw * sobra), y = Math.max(0, j * th - th * sobra);
          var w = Math.min(largura - x, tw * (1 + 2 * sobra)), h = Math.min(altura - y, th * (1 + 2 * sobra));
          pedacos.push([x, y, w, h]);
        }
      }
    }
    for (var k = 0; k < pedacos.length; k++) {
      var p = pedacos[k];
      var escala = Math.min(1, 640 / Math.max(p[2], p[3]));
      cv.width = Math.round(p[2] * escala);
      cv.height = Math.round(p[3] * escala);
      ctx.drawImage(fonte, x0 + p[0], y0 + p[1], p[2], p[3], 0, 0, cv.width, cv.height);
      var r = await m.detect(cv, 100, minimo);
      r.forEach(function (d) {
        if (!CLASSES[d.class]) return;
        var b = d.bbox;
        // Caixa do tamanho da foto inteira num recorte: é o fundo, não um boi.
        if (b[2] * b[3] > 0.6 * cv.width * cv.height) return;
        todas.push([x0 + p[0] + b[0] / escala, y0 + p[1] + b[1] / escala, b[2] / escala, b[3] / escala, d.score]);
      });
    }
    return juntar(todas, 0.5);
  }

  function imagemDosBytes(bytes) {
    return new Promise(function (ok, erro) {
      var url = URL.createObjectURL(new Blob([bytes]));
      var img = new Image();
      img.onload = function () { URL.revokeObjectURL(url); ok(img); };
      img.onerror = function () { URL.revokeObjectURL(url); erro(new Error('imagem')); };
      img.src = url;
    });
  }

  // bytes: Uint8Array da foto; minimo: nota mínima (0 a 1); aviso(texto, 0..1).
  // Devolve JSON: [[cx, cy, w, h, nota], ...] em fração da largura/altura da foto.
  window.eitoContarFoto = async function (bytes, minimo, aviso) {
    var m = await carregar(aviso);
    if (aviso) aviso('Procurando os animais', 0.5);
    var img = await imagemDosBytes(bytes);
    var W = img.naturalWidth, H = img.naturalHeight;
    var caixas = await detectar(m, img, W, H, minimo || 0.3);
    return JSON.stringify(caixas.map(function (c) {
      return [(c[0] + c[2] / 2) / W, (c[1] + c[3] / 2) / H, c[2] / W, c[3] / H, c[4]];
    }));
  };
  // ---------- Vídeo da porteira ----------
  // O vídeo é olhado alguns quadros por segundo. Cada animal achado ganha um
  // número e é seguido de um quadro para o outro (pela posição); quando o
  // centro dele atravessa a linha da porteira, conta +1 (num sentido) ou -1
  // (voltou). De cada passagem fica uma foto pequena para a pessoa conferir.

  var parar = false;
  window.eitoPararVideo = function () { parar = true; };

  function abrir(url) {
    return new Promise(function (ok, erro) {
      var v = document.createElement('video');
      v.muted = true;
      v.playsInline = true;
      v.setAttribute('playsinline', '');
      v.preload = 'auto';
      v.onloadedmetadata = function () { ok(v); };
      v.onerror = function () { erro(new Error('video')); };
      v.src = url;
    });
  }

  function irPara(v, t) {
    return new Promise(function (ok) {
      var feito = false;
      function fim() { if (!feito) { feito = true; v.removeEventListener('seeked', fim); ok(); } }
      v.addEventListener('seeked', fim);
      v.currentTime = Math.min(t, Math.max(0, v.duration - 0.05));
      setTimeout(fim, 4000); // alguns aparelhos não avisam: segue assim mesmo
    });
  }

  function quadro(v) {
    var esc = Math.min(1, 1280 / Math.max(v.videoWidth, v.videoHeight));
    var cv = document.createElement('canvas');
    cv.width = Math.round(v.videoWidth * esc);
    cv.height = Math.round(v.videoHeight * esc);
    cv.getContext('2d').drawImage(v, 0, 0, cv.width, cv.height);
    return cv;
  }

  // Primeiro quadro (para desenhar a linha da porteira) e a duração.
  window.eitoAbrirVideo = async function (url) {
    var v = await abrir(url);
    await irPara(v, Math.min(0.5, v.duration / 2));
    var cv = quadro(v);
    return JSON.stringify({ duracao: v.duration, largura: cv.width, altura: cv.height, quadro: cv.toDataURL('image/jpeg', 0.8) });
  };

  function minSeg(t) {
    var m = Math.floor(t / 60), s = Math.floor(t % 60);
    return m + ':' + (s < 10 ? '0' : '') + s;
  }

  // url: endereço do vídeo escolhido; op: {linha: [x1, y1, x2, y2] (frações), fps, minimo}.
  // Devolve JSON {ida, volta, passagens: [{t, sentido (1 ou -1), foto}]}.
  window.eitoContarVideo = async function (url, opJson, aviso) {
    parar = false;
    var op = JSON.parse(opJson);
    var m = await carregar(aviso);
    var v = await abrir(url);
    var fps = op.fps || 4, minimo = op.minimo || 0.3;
    var passo = 1 / fps;
    var primeiro = quadro(v);
    var W = primeiro.width, H = primeiro.height;
    var L = op.linha;
    var ax = L[0] * W, ay = L[1] * H, bx = L[2] * W, by = L[3] * H;
    var dx = bx - ax, dy = by - ay, comp2 = dx * dx + dy * dy;
    // Só a faixa em volta da porteira interessa: mais rápido e acha boi menor.
    var mx = W * 0.2, my = H * 0.2;
    var rx = Math.max(0, Math.min(ax, bx) - mx), ry = Math.max(0, Math.min(ay, by) - my);
    var rw = Math.min(W, Math.max(ax, bx) + mx) - rx, rh = Math.min(H, Math.max(ay, by) + my) - ry;

    function lado(x, y) { var c = dx * (y - ay) - dy * (x - ax); return c > 0 ? 1 : c < 0 ? -1 : 0; }
    function naPorteira(x, y) { var t = ((x - ax) * dx + (y - ay) * dy) / comp2; return t > -0.15 && t < 1.15; }

    var trilhas = [], proximo = 1, ida = 0, volta = 0, passagens = [];
    for (var t = 0; t <= v.duration; t += passo) {
      if (parar) throw new Error('parado');
      await irPara(v, t);
      var cv = quadro(v);
      var caixas = await detectar(m, cv, rw, rh, minimo, rx, ry);
      // Liga cada caixa à trilha mais perto (onde o animal devia estar agora).
      var livres = caixas.map(function (c) { return { x: c[0] + c[2] / 2, y: c[1] + c[3] / 2, w: c[2], h: c[3] }; });
      var pares = [];
      trilhas.forEach(function (tr, i) {
        var px = tr.x + tr.vx, py = tr.y + tr.vy, lim = Math.max(tr.w, tr.h) * 1.2;
        livres.forEach(function (c, j) {
          var d = Math.hypot(c.x - px, c.y - py);
          if (d < lim) pares.push([d, i, j]);
        });
      });
      pares.sort(function (a, b) { return a[0] - b[0]; });
      var usadaT = {}, usadaC = {};
      pares.forEach(function (p) {
        if (usadaT[p[1]] || usadaC[p[2]]) return;
        usadaT[p[1]] = usadaC[p[2]] = true;
        var tr = trilhas[p[1]], c = livres[p[2]];
        tr.vx = (c.x - tr.x) * 0.7 + tr.vx * 0.3;
        tr.vy = (c.y - tr.y) * 0.7 + tr.vy * 0.3;
        tr.x = c.x; tr.y = c.y; tr.w = c.w; tr.h = c.h; tr.sumiu = 0;
        var s = lado(c.x, c.y);
        if (s !== 0 && tr.lado !== 0 && s !== tr.lado && naPorteira(c.x, c.y)) {
          // Entrar no lado para onde a seta da tela aponta (direção (dy, -dx)) conta +1.
          var sentido = s < 0 ? 1 : -1;
          if (sentido > 0) ida++; else volta++;
          // Foto pequena do animal na passagem, para conferir.
          var f = document.createElement('canvas');
          var fw = c.w * 1.6, fh = c.h * 1.6, k = Math.min(1, 140 / Math.max(fw, fh));
          f.width = Math.round(fw * k); f.height = Math.round(fh * k);
          f.getContext('2d').drawImage(cv, c.x - fw / 2, c.y - fh / 2, fw, fh, 0, 0, f.width, f.height);
          passagens.push({ t: t, sentido: sentido, animal: tr.id, foto: f.toDataURL('image/jpeg', 0.7) });
        }
        if (s !== 0) tr.lado = s;
      });
      trilhas.forEach(function (tr, i) { if (!usadaT[i]) { tr.sumiu++; tr.x += tr.vx; tr.y += tr.vy; } });
      trilhas = trilhas.filter(function (tr) { return tr.sumiu <= fps * 1.5; });
      livres.forEach(function (c, j) {
        if (!usadaC[j]) trilhas.push({ id: proximo++, x: c.x, y: c.y, w: c.w, h: c.h, vx: 0, vy: 0, sumiu: 0, lado: lado(c.x, c.y) });
      });
      if (aviso) aviso('Olhando ' + minSeg(t) + ' de ' + minSeg(v.duration) + ' · passaram ' + (ida - volta), t / v.duration);
    }
    v.removeAttribute('src');
    return JSON.stringify({ ida: ida, volta: volta, passagens: passagens });
  };
})();
