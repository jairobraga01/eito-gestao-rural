import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import '../dados/contagem_gado.dart';

/// Contagem automática (web/contagem_ia.js) carregada na página?
bool get iaDisponivel => globalContext.has('eitoContarFoto');

String _erro(Object e) => '$e'.contains('sem-internet')
    ? 'Na primeira vez o contador automático precisa de internet para baixar (uns 20 MB). Depois funciona sem sinal.'
    : 'Não consegui contar automaticamente. Conte tocando nos animais.';

/// Animais achados na foto: [centroX, centroY, largura, altura, nota], em fração da foto.
Future<List<List<double>>> contarNaFoto(Uint8List bytes, {double minimo = 0.3, void Function(String, double)? aviso}) async {
  try {
    final cb = ((JSString t, JSNumber p) => aviso?.call(t.toDart, p.toDartDouble)).toJS;
    final r = await globalContext.callMethod<JSPromise<JSString>>('eitoContarFoto'.toJS, bytes.toJS, minimo.toJS, cb).toDart;
    return [
      for (final c in jsonDecode(r.toDart) as List) [for (final v in c as List) (v as num).toDouble()],
    ];
  } catch (e) {
    throw _erro(e);
  }
}

List<int>? _bytesDaImagem(Object? dataUrl) {
  final s = '${dataUrl ?? ''}';
  final i = s.indexOf(',');
  return i < 0 ? null : base64Decode(s.substring(i + 1));
}

/// Abre o vídeo escolhido: duração, tamanho e o primeiro quadro (JPEG) para desenhar a porteira.
Future<({double duracao, List<int> quadro, double largura, double altura})> abrirVideo(String url) async {
  try {
    final r = await globalContext.callMethod<JSPromise<JSString>>('eitoAbrirVideo'.toJS, url.toJS).toDart;
    final m = jsonDecode(r.toDart) as Map;
    return (
      duracao: (m['duracao'] as num).toDouble(),
      quadro: _bytesDaImagem(m['quadro']) ?? const <int>[],
      largura: (m['largura'] as num).toDouble(),
      altura: (m['altura'] as num).toDouble(),
    );
  } catch (_) {
    throw 'Não consegui abrir o vídeo. Tente um vídeo MP4 gravado pelo celular ou pelo drone.';
  }
}

/// Conta os animais que atravessam a linha [linha] = [x1, y1, x2, y2] (frações do quadro).
Future<({int ida, int volta, List<Passagem> passagens})> contarNoVideo(String url, List<double> linha,
    {int fps = 4, double minimo = 0.3, void Function(String, double)? aviso}) async {
  try {
    final cb = ((JSString t, JSNumber p) => aviso?.call(t.toDart, p.toDartDouble)).toJS;
    final op = jsonEncode({'linha': linha, 'fps': fps, 'minimo': minimo});
    final r = await globalContext.callMethod<JSPromise<JSString>>('eitoContarVideo'.toJS, url.toJS, op.toJS, cb).toDart;
    final m = jsonDecode(r.toDart) as Map;
    return (
      ida: (m['ida'] as num).toInt(),
      volta: (m['volta'] as num).toInt(),
      passagens: [
        for (final p in m['passagens'] as List)
          Passagem((p['t'] as num).toDouble(), (p['sentido'] as num).toInt(), _bytesDaImagem(p['foto'])),
      ],
    );
  } catch (e) {
    if ('$e'.contains('parado')) throw 'parado';
    throw _erro(e);
  }
}

void pararVideo() {
  try {
    globalContext.callMethod<JSAny?>('eitoPararVideo'.toJS);
  } catch (_) {}
}
