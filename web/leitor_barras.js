// Lê código de barras (EAN da caixa) ou DataMatrix/QR do frasco pela câmera.
// Usa o leitor do próprio navegador (BarcodeDetector, no Chrome do Android);
// onde não existe (iPhone), baixa a biblioteca ZXing na primeira vez.
(function () {
  var ZXING = 'https://cdn.jsdelivr.net/npm/@zxing/library@0.21.3/umd/index.min.js';
  var carregando = null;

  function carregarZxing() {
    if (window.ZXing) return Promise.resolve();
    if (!carregando) {
      carregando = new Promise(function (ok, erro) {
        var s = document.createElement('script');
        // Se o CDN mudar o arquivo, o navegador não roda (integrity).
        s.integrity = 'sha384-BzBxP10ZE72aitqj5UMmUsbKFliP/DZqA8Wq+BNNhlIJDGoEd1tpkMYXOg9+n6sB';
        s.crossOrigin = 'anonymous';
        s.src = ZXING;
        s.onload = ok;
        s.onerror = function () { carregando = null; s.remove(); erro(new Error('sem-internet')); };
        document.head.appendChild(s);
      });
    }
    return carregando;
  }

  function tela() {
    var fundo = document.createElement('div');
    fundo.style.cssText = 'position:fixed;inset:0;z-index:99999;background:#000;display:flex;flex-direction:column;align-items:center;justify-content:center';
    var video = document.createElement('video');
    video.setAttribute('playsinline', '');
    video.muted = true;
    video.style.cssText = 'width:100%;max-height:75vh;object-fit:cover';
    var mira = document.createElement('div');
    mira.style.cssText = 'position:absolute;left:10%;right:10%;top:40%;height:20%;border:3px solid #FFDF00;border-radius:12px;pointer-events:none';
    var texto = document.createElement('p');
    texto.textContent = 'Aponte para o código de barras do frasco ou da caixa';
    texto.style.cssText = 'color:#fff;font:600 18px system-ui;margin:16px;text-align:center';
    var botao = document.createElement('button');
    botao.textContent = 'CANCELAR';
    botao.style.cssText = 'font:700 18px system-ui;padding:14px 32px;border:0;border-radius:12px;background:#FFDF00;color:#002776';
    fundo.appendChild(video);
    fundo.appendChild(mira);
    fundo.appendChild(texto);
    fundo.appendChild(botao);
    document.body.appendChild(fundo);
    return { fundo: fundo, video: video, texto: texto, botao: botao };
  }

  window.eitoLerBarras = function () {
    return new Promise(function (ok) {
      var t = tela();
      var fluxo = null, parar = false, leitorZx = null;
      function fim(valor) {
        if (parar) return;
        parar = true;
        try { if (leitorZx) leitorZx.reset(); } catch (e) {}
        try { if (fluxo) fluxo.getTracks().forEach(function (k) { k.stop(); }); } catch (e) {}
        t.fundo.remove();
        ok(valor || '');
      }
      t.botao.onclick = function () { fim(''); };
      if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
        t.texto.textContent = 'Este navegador não libera a câmera.';
        return;
      }
      navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' }, audio: false }).then(function (s) {
        fluxo = s;
        t.video.srcObject = s;
        return t.video.play();
      }).then(function () {
        if ('BarcodeDetector' in window) {
          var det = new window.BarcodeDetector({ formats: ['ean_13', 'ean_8', 'code_128', 'data_matrix', 'qr_code', 'upc_a'] });
          (function procurar() {
            if (parar) return;
            det.detect(t.video).then(function (c) {
              if (c && c.length) fim(c[0].rawValue);
              else setTimeout(procurar, 200);
            }).catch(function () { setTimeout(procurar, 400); });
          })();
          return;
        }
        t.texto.textContent = 'Preparando o leitor…';
        carregarZxing().then(function () {
          if (parar) return;
          t.texto.textContent = 'Aponte para o código de barras do frasco ou da caixa';
          leitorZx = new window.ZXing.BrowserMultiFormatReader();
          leitorZx.decodeFromStream(fluxo, t.video, function (r) { if (r) fim(r.getText()); });
        }).catch(function () {
          t.texto.textContent = 'Na primeira vez o leitor precisa de internet para baixar. Depois funciona sem sinal.';
        });
      }).catch(function () {
        t.texto.textContent = 'O navegador não deixou usar a câmera. Libere a câmera para o site.';
      });
    });
  };
})();
