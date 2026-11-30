import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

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
