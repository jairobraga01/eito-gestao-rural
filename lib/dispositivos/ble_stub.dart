/// Fora do navegador não há Web Bluetooth.
bool get bleDisponivel => false;

bool get bleConectado => false;

Future<String> conectarBle(void Function(String linha) aoLer, void Function(String estado) aoEstado) async =>
    throw StateError('Bluetooth direto indisponível neste aparelho.');

Future<bool> reconectarBle() async => false;

void desconectarBle() {}
