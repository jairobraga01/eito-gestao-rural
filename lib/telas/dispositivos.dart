import 'package:flutter/material.dart';

import '../dispositivos/conexao_ble.dart';
import '../dispositivos/leitor_teclado.dart';
import '../tema.dart';

/// Como conectar o bastão de brinco eletrônico e a balança, e um teste rápido.
class TelaDispositivos extends StatefulWidget {
  const TelaDispositivos({super.key});

  @override
  State<TelaDispositivos> createState() => _TelaDispositivosState();
}

class _TelaDispositivosState extends State<TelaDispositivos> {
  final List<String> _leituras = [];
  VoidCallback? _cancelar;

  @override
  void initState() {
    super.initState();
    // Enquanto esta tela estiver aberta, as leituras vêm para cá (teste).
    _cancelar = LeitorTeclado.instancia.assinar((t) => setState(() => _leituras.insert(0, t)));
  }

  @override
  void dispose() {
    _cancelar?.call();
    super.dispose();
  }

  bool _conectando = false;
  String? _erroBle;

  Future<void> _conectarBle() async {
    setState(() {
      _conectando = true;
      _erroBle = null;
    });
    try {
      await ConexaoBle.instancia.conectar();
    } catch (e) {
      _erroBle = '$e';
    }
    if (mounted) setState(() => _conectando = false);
  }

  Widget _cartaoBle() {
    final ble = ConexaoBle.instancia;
    return ValueListenableBuilder<String?>(
      valueListenable: ble.conectado,
      builder: (context, nome, _) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Conexão direta (Android e computador)',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
            ble.disponivel
                ? 'Para bastões e balanças com Bluetooth BLE (4.0 ou mais novo). Ligue o aparelho, toque em CONECTAR e '
                    'escolha o nome dele na lista. Não precisa parear antes nem pôr no modo teclado. '
                    'O peso da balança só entra quando estabiliza.'
                : 'Este navegador não tem Bluetooth direto (o Safari do iPhone não tem). '
                    'No iPhone use o modo teclado, logo abaixo. No Android e no computador, abra o Eito pelo Chrome.',
            style: const TextStyle(fontSize: 16, height: 1.35),
          ),
          const SizedBox(height: 10),
          if (nome != null) ...[
            Row(children: [
              const Icon(Icons.bluetooth_connected, color: Cores.sucesso, size: 30),
              const SizedBox(width: 8),
              Expanded(child: Text('Conectado: $nome', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
              TextButton(onPressed: () => setState(ble.desconectar), child: const Text('DESCONECTAR')),
            ]),
            ValueListenableBuilder<String?>(
              valueListenable: ble.ultimaLinha,
              builder: (context, l, _) => l == null
                  ? const SizedBox.shrink()
                  : Text('Recebendo: $l', style: const TextStyle(color: Colors.black54, fontFamily: 'monospace')),
            ),
          ] else if (ble.disponivel)
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), backgroundColor: Cores.azul),
              onPressed: _conectando ? null : _conectarBle,
              icon: _conectando
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                  : const Icon(Icons.bluetooth_searching),
              label: const Text('CONECTAR BASTÃO OU BALANÇA'),
            ),
          if (_erroBle != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_erroBle!, style: const TextStyle(color: Cores.alerta, fontSize: 15)),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const corpo = TextStyle(fontSize: 18, height: 1.35);
    Widget passo(String n, String texto) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
                radius: 16,
                backgroundColor: Cores.azul,
                child: Text(n, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
            const SizedBox(width: 12),
            Expanded(child: Text(texto, style: corpo)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Bastão e balança')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _cartaoBle(),
        const SizedBox(height: 24),
        const Text('Modo teclado (iPhone, Android e computador)', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        passo('1', 'No bastão ou no indicador da balança, ative o modo "teclado" (HID / Keyboard). '
            'O nome muda conforme a marca; está no manual do aparelho.'),
        passo('2', 'No celular ou computador, abra Ajustes › Bluetooth e pareie o aparelho como um teclado.'),
        passo('3', 'Volte ao Eito e faça uma leitura. Ela aparece logo abaixo.'),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: const Text(
            'Por que modo teclado? É o único jeito que funciona no iPhone pelo navegador, '
            'e também funciona no Android e no computador, sem instalar nada. '
            'Com o aparelho pareado, o teclado da tela do iPhone some; isso é normal.',
            style: TextStyle(fontSize: 16, height: 1.35),
          ),
        ),
        const SizedBox(height: 24),
        const Text('Teste de leitura', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (_leituras.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(16)),
            child: const Column(children: [
              Icon(Icons.contactless_outlined, size: 64, color: Cores.laranja),
              SizedBox(height: 8),
              Text('Faça uma leitura com o bastão ou a balança.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 20)),
            ]),
          )
        else
          for (final l in _leituras.take(10))
            Card(
              child: ListTile(
                leading: const Icon(Icons.check_circle, color: Cores.sucesso, size: 30),
                title: Text(l, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              ),
            ),
      ]),
    );
  }
}
