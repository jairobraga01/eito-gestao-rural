import 'package:flutter/foundation.dart';

import 'ble_stub.dart' if (dart.library.js_interop) 'ble_web.dart' as ble;
import 'leitor_teclado.dart';
import 'leitura_serial.dart';

/// Bastão ou balança ligados direto por Bluetooth BLE (Chrome no Android e no
/// computador). As leituras entram no mesmo caminho do modo teclado: todas as
/// telas que já recebem o bastão e a balança passam a receber também daqui.
class ConexaoBle {
  ConexaoBle._();
  static final instancia = ConexaoBle._();

  /// Nome do aparelho conectado (null = nenhum).
  final conectado = ValueNotifier<String?>(null);

  /// 'conectando', 'conectado', 'desconectado'.
  final estado = ValueNotifier<String>('desconectado');

  /// Última linha crua que chegou (para a tela de teste).
  final ultimaLinha = ValueNotifier<String?>(null);

  final _leitura = LeituraSerial();

  bool get disponivel => ble.bleDisponivel;

  Future<String> conectar() async {
    final nome = await ble.conectarBle(_aoLer, (e) {
      estado.value = e;
      if (e == 'desconectado') conectado.value = null;
    });
    conectado.value = nome;
    estado.value = 'conectado';
    return nome;
  }

  Future<bool> reconectar() => ble.reconectarBle();

  void desconectar() {
    ble.desconectarBle();
    conectado.value = null;
    estado.value = 'desconectado';
  }

  void _aoLer(String linha) {
    ultimaLinha.value = linha;
    final t = _leitura.receber(linha);
    if (t != null) LeitorTeclado.instancia.simular(t);
  }
}
