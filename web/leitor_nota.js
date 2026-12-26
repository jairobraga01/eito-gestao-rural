// Lê o texto de uma nota de compra no próprio aparelho: XML da NF-e, PDF (pdf.js) e foto (Tesseract).
// As bibliotecas só são baixadas quando a pessoa usa a leitura de nota.
(function () {
  // Do mesmo CDN do resto (fica guardado pelo app para usar sem sinal) e com
  // a impressão digital (integrity) do arquivo publicado no npm.
  var PDFJS = 'https://cdn.jsdelivr.net/npm/pdfjs-dist@3.11.174/build/pdf.min.js';
  var PDFJS_WORKER = 'https://cdn.jsdelivr.net/npm/pdfjs-dist@3.11.174/build/pdf.worker.min.js';
  var TESSERACT = 'https://cdn.jsdelivr.net/npm/tesseract.js@5.1.1/dist/tesseract.min.js';
  var INTEGRIDADE = {};
  INTEGRIDADE[PDFJS] = 'sha384-/1qUCSGwTur9vjf/z9lmu/eCUYbpOTgSjmpbMQZ1/CtX2v/WcAIKqRv+U1DUCG6e';
  INTEGRIDADE[TESSERACT] = 'sha384-GJqSu7vueQ9qN0E9yLPb3Wtpd7OrgK8KmYzC8T1IysG1bcvxvIO4qtYR/D3A991F';
  var carregados = {};

  function script(src) {
    if (!carregados[src]) {
      carregados[src] = new Promise(function (ok, erro) {
        var s = document.createElement('script');
        // Se o CDN mudar o arquivo, o navegador não roda (integrity).
        if (INTEGRIDADE[src]) { s.integrity = INTEGRIDADE[src]; s.crossOrigin = 'anonymous'; }
        s.src = src;
        s.onload = ok;
        // Falhou: esquece, para tentar de novo quando voltar o sinal.
        s.onerror = function () { delete carregados[src]; s.remove(); erro(new Error('Sem internet para carregar o leitor.')); };
        document.head.appendChild(s);
      });
    }
    return carregados[src];
  }

  // Junta os pedaços de texto do PDF em linhas, pela posição vertical.
  function linhasDaPagina(itens) {
    var linhas = [];
    itens.forEach(function (it) {
      if (!it.str || !it.str.trim()) return;
      var y = Math.round(it.transform[5] / 3);
      var l = linhas.find(function (x) { return Math.abs(x.y - y) <= 1; });
      if (!l) { l = { y: y, partes: [] }; linhas.push(l); }
      l.partes.push({ x: it.transform[4], t: it.str });
    });
    linhas.sort(function (a, b) { return b.y - a.y; });
    return linhas.map(function (l) {
      l.partes.sort(function (a, b) { return a.x - b.x; });
      return l.partes.map(function (p) { return p.t; }).join(' ');
    });
  }

  async function ocr(imagem, aviso) {
    await script(TESSERACT);
    var r = await window.Tesseract.recognize(imagem, 'por', {
      logger: function (m) { if (aviso && m.status) aviso(m.status, m.progress || 0); },
    });
    return r.data.text;
  }

  async function lerPdf(arquivo, aviso) {
    await script(PDFJS);
    window.pdfjsLib.GlobalWorkerOptions.workerSrc = PDFJS_WORKER;
    var pdf = await window.pdfjsLib.getDocument({ data: await arquivo.arrayBuffer() }).promise;
    var texto = [];
    for (var n = 1; n <= Math.min(pdf.numPages, 6); n++) {
      var p = await pdf.getPage(n);
      var c = await p.getTextContent();
      texto = texto.concat(linhasDaPagina(c.items));
    }
    if (texto.join('').replace(/\s/g, '').length > 80) return texto.join('\n');
    // PDF de imagem (nota escaneada): desenha a página e lê como foto.
    var saida = [];
    for (var k = 1; k <= Math.min(pdf.numPages, 3); k++) {
      var pg = await pdf.getPage(k);
      var vp = pg.getViewport({ scale: 2 });
      var cv = document.createElement('canvas');
      cv.width = vp.width;
      cv.height = vp.height;
      await pg.render({ canvasContext: cv.getContext('2d'), viewport: vp }).promise;
      saida.push(await ocr(cv, aviso));
    }
    return saida.join('\n');
  }

  // arquivo: File escolhido; aviso(status, 0..1) opcional. Devolve o texto da nota.
  window.eitoLerNota = async function (arquivo, aviso) {
    var nome = (arquivo.name || '').toLowerCase();
    if (nome.endsWith('.xml') || arquivo.type === 'text/xml' || arquivo.type === 'application/xml') return await arquivo.text();
    if (nome.endsWith('.pdf') || arquivo.type === 'application/pdf') return await lerPdf(arquivo, aviso);
    return await ocr(arquivo, aviso);
  };

  // Foto da câmera em JPEG com no máximo 1800 px, para guardar no lançamento.
  window.eitoReduzirFoto = async function (arquivo) {
    var img = await createImageBitmap(arquivo);
    var escala = Math.min(1, 1800 / Math.max(img.width, img.height));
    var cv = document.createElement('canvas');
    cv.width = Math.round(img.width * escala);
    cv.height = Math.round(img.height * escala);
    var c = cv.getContext('2d');
    c.fillStyle = '#fff'; // PNG transparente não fica preto
    c.fillRect(0, 0, cv.width, cv.height);
    c.drawImage(img, 0, 0, cv.width, cv.height);
    var blob = await new Promise(function (ok) { cv.toBlob(ok, 'image/jpeg', 0.8); });
    return await blob.arrayBuffer();
  };

  // O que chegou pelo "Compartilhar" do celular, uma vez só: { arquivo } ou { texto }.
  window.eitoCompartilhado = async function () {
    if (!('caches' in window)) return null;
    var c = await caches.open('eito-compartilhado');
    var a = await c.match('/compartilhado/arquivo'), t = await c.match('/compartilhado/texto');
    await caches.delete('eito-compartilhado');
    if (a) {
      var nome = decodeURIComponent(a.headers.get('x-nome') || 'comprovante');
      var b = await a.blob();
      return { arquivo: new File([b], nome, { type: a.headers.get('content-type') || b.type }) };
    }
    return t ? { texto: await t.text() } : null;
  };
})();
