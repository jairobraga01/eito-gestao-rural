import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Ponte com web/bluetooth_eito.js (Web Bluetooth do Chrome).
JSObject? get _ble => globalContext.has('eitoBle') ? globalContext['eitoBle'] as JSObject : null;

bool get bleDisponivel {
  try {
    return (_ble?.callMethod<JSBoolean>('disponivel'.toJS))?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

bool get bleConectado {
  try {
    return (_ble?.callMethod<JSBoolean>('conectado'.toJS))?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

/// Abre a lista do navegador, conecta e passa a entregar as linhas lidas.
/// Devolve o nome do aparelho; lança a mensagem de erro em texto.
Future<String> conectarBle(void Function(String linha) aoLer, void Function(String estado) aoEstado) async {
  final b = _ble;
  if (b == null) throw 'O Bluetooth direto não carregou. Atualize a página.';
  try {
    final nome = await b
        .callMethod<JSPromise<JSString>>(
          'conectar'.toJS,
          ((JSString t) => aoLer(t.toDart)).toJS,
          ((JSString t) => aoEstado(t.toDart)).toJS,
        )
        .toDart;
    return nome.toDart;
  } catch (e) {
    final s = '$e';
    if (s.contains('cancelled') || s.contains('User cancelled') || s.contains('NotFoundError')) {
      throw 'Nenhum aparelho escolhido.';
    }
    throw s.replaceFirst(RegExp(r'^(Error|NetworkError|NotSupportedError|SecurityError):\s*'), '');
  }
}

Future<bool> reconectarBle() async {
  final b = _ble;
  if (b == null) return false;
  try {
    return (await b.callMethod<JSPromise<JSBoolean>>('reconectar'.toJS).toDart).toDart;
  } catch (_) {
    return false;
  }
}

void desconectarBle() {
  try {
    _ble?.callMethod<JSAny?>('desconectar'.toJS);
  } catch (_) {}
}
