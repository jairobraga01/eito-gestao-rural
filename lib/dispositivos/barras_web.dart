import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Ponte com web/leitor_barras.js (câmera + BarcodeDetector ou ZXing).
bool get leitorBarrasDisponivel => globalContext.has('eitoLerBarras');

/// Abre a câmera e devolve o código lido (null se cancelou).
Future<String?> lerCodigoBarras() async {
  try {
    final r = await globalContext.callMethod<JSPromise<JSString>>('eitoLerBarras'.toJS).toDart;
    final t = r.toDart.trim();
    return t.isEmpty ? null : t;
  } catch (_) {
    return null;
  }
}
