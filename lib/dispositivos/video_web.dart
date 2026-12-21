import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Abre o vídeo numa janela por cima da tela (window.eitoVideo, no index.html).
/// Devolve falso se não deu, para quem chama abrir a página do vídeo.
bool abrirJanelaVideo(String endereco, String titulo) {
  try {
    final ponte = globalContext['eitoVideo'] as JSObject?;
    if (ponte == null) return false;
    return ponte.callMethod<JSBoolean>('abrir'.toJS, endereco.toJS, titulo.toJS).toDart;
  } catch (_) {
    return false;
  }
}
