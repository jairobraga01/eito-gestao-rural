import 'package:flutter/foundation.dart';

import 'ble_stub.dart' if (dart.library.js_interop) 'ble_web.dart' as ble;
import 'leitor_teclado.dart';
import 'leitura_serial.dart';

/// Bastão ou balança ligados direto ao Eito, sem modo teclado:
/// - Bluetooth BLE (Web Bluetooth do Chrome, Android e computador);
/// - porta serial (Web Serial do Chrome): Bluetooth clássico SPP no Android
///   e no computador, e cabo USB-serial no computador.
/// As leituras entram no mesmo caminho do modo teclado: todas as telas que já
/// recebem o bastão e a balança passam a receber também daqui.
class ConexaoBle {
  ConexaoBle._();
  static final instancia = ConexaoBle._();

  /// Velocidades mais comuns dos indicadores de balança (no Bluetooth não faz diferença).
  static const velocidades = [1200, 2400, 4800, 9600, 19200, 38400, 57600, 115200];

  /// Nome do aparelho conectado (null = nenhum).
  final conectado = ValueNotifier<String?>(null);

  /// 'ble' ou 'serial' enquanto conectado.
  String? tipo;

  /// 'conectando', 'conectado', 'desconectado'.
  final estado = ValueNotifier<String>('desconectado');

  /// Última linha crua que chegou (para a tela de teste).
  final ultimaLinha = ValueNotifier<String?>(null);

  /// Últimas linhas cruas, a mais nova primeiro (para mandar ao suporte).
  final List<String> linhasCruas = [];
  static const _maxLinhas = 40;

  final _leitura = LeituraSerial();

  bool get disponivel => ble.bleDisponivel;
  bool get serialDisponivel => ble.serialDisponivel;

  void _aoEstado(String e) {
    estado.value = e;
    if (e == 'desconectado') {
      conectado.value = null;
      tipo = null;
    }
  }

  Future<String> conectar() async {
    final nome = await ble.conectarBle(_aoLer, _aoEstado);
    tipo = 'ble';
    conectado.value = nome;
    estado.value = 'conectado';
    return nome;
  }

  Future<String> conectarSerial({int baud = 9600}) async {
    final nome = await ble.conectarSerial(baud, _aoLer, _aoEstado);
    tipo = 'serial';
    conectado.value = nome;
    estado.value = 'conectado';
    return nome;
  }

  Future<bool> reconectar() => ble.reconectarBle();

  void desconectar() {
    if (tipo == 'serial') {
      ble.desconectarSerial();
    } else {
      ble.desconectarBle();
    }
    conectado.value = null;
    tipo = null;
    estado.value = 'desconectado';
  }

  void _aoLer(String linha) {
    receberLinha(linha);
  }

  /// Trata uma linha crua do aparelho (também usado nos testes).
  @visibleForTesting
  void receberLinha(String linha) {
    linhasCruas.insert(0, linha);
    if (linhasCruas.length > _maxLinhas) linhasCruas.removeLast();
    ultimaLinha.value = linha;
    for (final t in _leitura.receberTodas(linha)) {
      LeitorTeclado.instancia.simular(t);
    }
  }
}
