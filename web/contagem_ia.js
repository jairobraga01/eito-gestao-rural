// Contagem automática de gado no próprio aparelho (sem enviar a foto para fora).
// Usa o TensorFlow.js com o detector COCO-SSD pronto (reconhece "vaca", "cavalo",
// "ovelha"...). As bibliotecas e o modelo (uns 20 MB) só são baixados na primeira
// vez que a pessoa usa; depois ficam guardados e funcionam sem sinal.
(function () {
  var TFJS = 'https://cdn.jsdelivr.net/npm/@tensorflow/tfjs@4.22.0/dist/tf.min.js';
  var COCO = 'https://cdn.jsdelivr.net/npm/@tensorflow-models/coco-ssd@2.2.3/dist/coco-ssd.min.js';
  // O que o modelo pronto costuma confundir com boi visto de cima também conta.
  var CLASSES = { cow: 1, horse: 1, sheep: 1, bear: 1, dog: 1, elephant: 1 };
  var carregados = {};
  var modelo = null;

  function script(src) {
    if (!carregados[src]) {
      carregados[src] = new Promise(function (ok, erro) {
        var s = document.createElement('script');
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
  async function detectar(m, fonte, largura, altura, minimo) {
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
      ctx.drawImage(fonte, p[0], p[1], p[2], p[3], 0, 0, cv.width, cv.height);
      var r = await m.detect(cv, 100, minimo);
      r.forEach(function (d) {
        if (!CLASSES[d.class]) return;
        var b = d.bbox;
        // Caixa do tamanho da foto inteira num recorte: é o fundo, não um boi.
        if (b[2] * b[3] > 0.6 * cv.width * cv.height) return;
        todas.push([p[0] + b[0] / escala, p[1] + b[1] / escala, b[2] / escala, b[3] / escala, d.score]);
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
})();
