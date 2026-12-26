import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/aparelhos.dart';
import '../dispositivos/conexao_ble.dart';
import '../dispositivos/leitor_teclado.dart';
import '../marca.dart';
import '../tema.dart';

/// Como conectar o bastão de brinco eletrônico e a balança, e um teste rápido.
/// Três caminhos: conexão direta (BLE), porta serial (Bluetooth clássico ou
/// cabo) e modo teclado. A marca escolhida diz qual tentar primeiro.
class TelaDispositivos extends StatefulWidget {
  const TelaDispositivos({super.key});

  @override
  State<TelaDispositivos> createState() => _TelaDispositivosState();
}

class _TelaDispositivosState extends State<TelaDispositivos> {
  static const _chaveAparelho = 'aparelho_marca';
  static const _chaveBaud = 'aparelho_baud';

  final List<String> _leituras = [];
  VoidCallback? _cancelar;
  Aparelho? _aparelho;
  int _baud = 9600;

  bool _conectando = false;
  String? _erro;

  bool get _iphone => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    // Enquanto esta tela estiver aberta, as leituras vêm para cá (teste).
    _cancelar = LeitorTeclado.instancia.assinar((t) => setState(() => _leituras.insert(0, t)));
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        _aparelho = aparelhoPorId(p.getString(_chaveAparelho));
        _baud = p.getInt(_chaveBaud) ?? 9600;
      });
    });
  }

  @override
  void dispose() {
    _cancelar?.call();
    super.dispose();
  }

  Future<void> _escolher(Aparelho? a) async {
    setState(() => _aparelho = a);
    final p = await SharedPreferences.getInstance();
    if (a == null) {
      await p.remove(_chaveAparelho);
    } else {
      await p.setString(_chaveAparelho, a.id);
    }
  }

  Future<void> _conectar(Conexao c) async {
    setState(() {
      _conectando = true;
      _erro = null;
    });
    try {
      if (c == Conexao.serial) {
        await ConexaoBle.instancia.conectarSerial(baud: _baud);
      } else {
        await ConexaoBle.instancia.conectar();
      }
    } catch (e) {
      _erro = '$e';
    }
    if (mounted) setState(() => _conectando = false);
  }

  String get _plataforma => switch (defaultTargetPlatform) {
        TargetPlatform.iOS => 'iPhone/iPad',
        TargetPlatform.android => 'Android',
        TargetPlatform.windows => 'Windows',
        TargetPlatform.macOS => 'Mac',
        TargetPlatform.linux => 'Linux',
        _ => 'outro',
      };

  String _textoSuporte() {
    final c = ConexaoBle.instancia;
    final con = c.conectado.value == null ? null : '${c.tipo == 'serial' ? 'Porta serial, $_baud baud' : 'Conexão direta'} · ${c.conectado.value}';
    return textoTesteSuporte(
      aparelho: _aparelho,
      conexao: con,
      plataforma: _plataforma,
      linhasCruas: c.linhasCruas,
      leituras: _leituras,
    );
  }

  Future<void> _enviarSuporte() async {
    final texto = _textoSuporte();
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.chat, color: Cores.sucesso),
            title: const Text('Mandar pelo WhatsApp'),
            onTap: () {
              Navigator.pop(ctx);
              launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}'), mode: LaunchMode.externalApplication);
            },
          ),
          ListTile(
            leading: const Icon(Icons.email_outlined, color: Cores.azul),
            title: const Text('Mandar por e-mail (${Marca.email})'),
            onTap: () {
              Navigator.pop(ctx);
              launchUrl(Uri(scheme: 'mailto', path: Marca.email, query: _consulta({
                'subject': 'Teste de bastão/balança no Eito',
                'body': texto,
              })));
            },
          ),
          ListTile(
            leading: const Icon(Icons.copy),
            title: const Text('Copiar o texto'),
            onTap: () {
              Clipboard.setData(ClipboardData(text: texto));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Texto copiado.')));
            },
          ),
        ]),
      ),
    );
  }

  static String _consulta(Map<String, String> m) =>
      m.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');

  // ---------------------------------------------------------------- partes

  Widget _cartao({required List<Widget> filhos, bool destaque = false}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: destaque ? Border.all(color: Cores.sucesso, width: 2.5) : null,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: filhos),
      );

  Widget _selo(String t) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: Cores.sucesso, borderRadius: BorderRadius.circular(20)),
        child: Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
      );

  Widget _escolhaAparelho() {
    final a = _aparelho;
    final ordem = ordemDeConexoes(a, iphone: _iphone);
    return _cartao(filhos: [
      const Text('Qual é o seu aparelho?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        initialValue: a?.id,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Marca', border: OutlineInputBorder()),
        items: [
          for (final x in aparelhos) DropdownMenuItem(value: x.id, child: Text(x.marca, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (id) => _escolher(aparelhoPorId(id)),
      ),
      if (a != null) ...[
        const SizedBox(height: 6),
        Text(a.exemplos, style: const TextStyle(color: Colors.black54, fontSize: 15)),
        const SizedBox(height: 10),
        Text('Tente nesta ordem: ${[for (var i = 0; i < ordem.length; i++) '${i + 1}) ${ordem[i].nome}'].join('  ')}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.35)),
        const SizedBox(height: 8),
        for (final d in [...a.dicas, dicaManual])
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('•  ', style: TextStyle(fontSize: 16)),
              Expanded(child: Text(d, style: const TextStyle(fontSize: 16, height: 1.3))),
            ]),
          ),
      ],
      if (_iphone)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('No iPhone o Safari não tem Bluetooth: use o modo teclado.',
              style: TextStyle(fontSize: 15, color: Cores.alerta)),
        ),
    ]);
  }

  Widget _conectado(String nome) {
    final c = ConexaoBle.instancia;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.bluetooth_connected, color: Cores.sucesso, size: 30),
        const SizedBox(width: 8),
        Expanded(child: Text('Conectado: $nome', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
        TextButton(onPressed: () => setState(c.desconectar), child: const Text('DESCONECTAR')),
      ]),
      ValueListenableBuilder<String?>(
        valueListenable: c.ultimaLinha,
        builder: (context, l, _) => l == null
            ? const Text('Faça uma leitura no aparelho.', style: TextStyle(color: Colors.black54))
            : Text('Recebendo: $l', style: const TextStyle(color: Colors.black54, fontFamily: 'monospace')),
      ),
    ]);
  }

  Widget _botao(String texto, IconData icone, VoidCallback? acao) => FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), backgroundColor: Cores.azul),
        onPressed: _conectando ? null : acao,
        icon: _conectando
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
            : Icon(icone),
        label: Text(texto),
      );

  Widget _cartaoDireta(bool primeiro) {
    final c = ConexaoBle.instancia;
    return ValueListenableBuilder<String?>(
      valueListenable: c.conectado,
      builder: (context, nome, _) => _cartao(destaque: primeiro, filhos: [
        if (primeiro) _selo('Tente primeiro'),
        Text(Conexao.direta.nome, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          c.disponivel
              ? 'Para bastões e balanças com Bluetooth BLE (4.0 ou mais novo). Ligue o aparelho, toque em CONECTAR e '
                  'escolha o nome dele na lista. Não precisa parear antes nem pôr no modo teclado. '
                  'O peso da balança só entra quando estabiliza.'
              : 'Este navegador não tem Bluetooth direto (o Safari do iPhone não tem). '
                  'No iPhone use o modo teclado. No Android e no computador, abra o Eito pelo Chrome.',
          style: const TextStyle(fontSize: 16, height: 1.35),
        ),
        const SizedBox(height: 10),
        if (nome != null && c.tipo == 'ble')
          _conectado(nome)
        else if (nome == null && c.disponivel)
          _botao('CONECTAR BASTÃO OU BALANÇA', Icons.bluetooth_searching, () => _conectar(Conexao.direta)),
      ]),
    );
  }

  Widget _cartaoSerial(bool primeiro) {
    final c = ConexaoBle.instancia;
    return ValueListenableBuilder<String?>(
      valueListenable: c.conectado,
      builder: (context, nome, _) => _cartao(destaque: primeiro, filhos: [
        if (primeiro) _selo('Tente primeiro'),
        Text(Conexao.serial.nome, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          c.serialDisponivel
              ? 'Para bastões e indicadores de balança com Bluetooth clássico (no computador aparecem como porta COM) '
                  'e para cabo USB-serial no computador. Pareie o aparelho antes, nos Ajustes › Bluetooth, '
                  'e depois toque em CONECTAR e escolha o nome dele.'
              : 'Este navegador não tem porta serial. Use o Chrome atualizado: versão 137 ou mais nova no Android, '
                  '117 ou mais nova no computador. No iPhone use o modo teclado.',
          style: const TextStyle(fontSize: 16, height: 1.35),
        ),
        const SizedBox(height: 10),
        if (nome != null && c.tipo == 'serial')
          _conectado(nome)
        else if (nome == null && c.serialDisponivel) ...[
          DropdownButtonFormField<int>(
            isExpanded: true,
            initialValue: _baud,
            decoration: const InputDecoration(
              labelText: 'Velocidade (só para cabo; no Bluetooth tanto faz)',
              border: OutlineInputBorder(),
            ),
            items: [for (final v in ConexaoBle.velocidades) DropdownMenuItem(value: v, child: Text('$v'))],
            onChanged: (v) async {
              if (v == null) return;
              setState(() => _baud = v);
              (await SharedPreferences.getInstance()).setInt(_chaveBaud, v);
            },
          ),
          const SizedBox(height: 10),
          _botao('CONECTAR PELA PORTA SERIAL', Icons.cable, () => _conectar(Conexao.serial)),
        ],
      ]),
    );
  }

  Widget _cartaoTeclado(bool primeiro) {
    const corpo = TextStyle(fontSize: 16, height: 1.35);
    Widget passo(String n, String texto) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
                radius: 15,
                backgroundColor: Cores.azul,
                child: Text(n, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
            const SizedBox(width: 12),
            Expanded(child: Text(texto, style: corpo)),
          ]),
        );
    return _cartao(destaque: primeiro, filhos: [
      if (primeiro) _selo('Tente primeiro'),
      Text('${Conexao.teclado.nome} (iPhone, Android e computador)',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      passo('1', 'No bastão ou no indicador da balança, ative o modo "teclado" (HID / Keyboard). '
          'O nome muda conforme a marca; está no manual do aparelho.'),
      passo('2', 'No celular ou computador, abra Ajustes › Bluetooth e pareie o aparelho como um teclado.'),
      passo('3', 'Volte ao Eito e faça uma leitura. Ela aparece no Teste de leitura, logo abaixo.'),
      const Text(
        'É o único jeito que funciona no iPhone pelo navegador. '
        'Com o aparelho pareado, o teclado da tela do iPhone some; isso é normal.',
        style: TextStyle(fontSize: 15, height: 1.35, color: Colors.black54),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final ordem = ordemDeConexoes(_aparelho, iphone: _iphone);
    final todas = [...ordem, for (final c in Conexao.values) if (!ordem.contains(c)) c];
    final destacar = _aparelho != null || _iphone;
    Widget cartaoDe(Conexao c) {
      final primeiro = destacar && c == ordem.first;
      return switch (c) {
        Conexao.direta => _cartaoDireta(primeiro),
        Conexao.serial => _cartaoSerial(primeiro),
        Conexao.teclado => _cartaoTeclado(primeiro),
      };
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Bastão e balança')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _escolhaAparelho(),
        if (_erro != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_erro!, style: const TextStyle(color: Cores.alerta, fontSize: 16)),
          ),
        for (final c in todas) ...[const SizedBox(height: 16), cartaoDe(c)],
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
        const SizedBox(height: 16),
        const Text(
          'Não funcionou? Deixe o aparelho conectado, faça algumas leituras e mande o teste. '
          'Vai junto o que o aparelho transmitiu, para o suporte ajustar o Eito ao seu modelo.',
          style: TextStyle(fontSize: 15, height: 1.35, color: Colors.black54),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _enviarSuporte,
          icon: const Icon(Icons.support_agent),
          label: const Text('ENVIAR TESTE AO SUPORTE'),
        ),
        const SizedBox(height: 24),
      ]),
    );
  }
}
