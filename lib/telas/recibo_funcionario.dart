import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/cotacao_compra.dart' show telefoneWhats;
import '../dados/db.dart';
import '../dados/financeiro.dart' show dadosLcdpr;
import '../dados/funcionarios.dart' show ehPrestador, vinculoPrestador;
import '../dados/recibo_funcionario.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../util/util.dart';
import '../widgets/assinatura.dart';
import '../widgets/tela_escura.dart';
import 'financeiro.dart' show DadosLcdprPage;
import 'recibo_venda.dart' show assinaturasGuardadas;

/// Recibo de um pagamento do funcionário ou do prestador: ele assina com o dedo e o recibo vai
/// como foto pelo WhatsApp, ou em PDF.
class ReciboFuncionarioPage extends StatefulWidget {
  const ReciboFuncionarioPage({super.key, required this.funcionario, required this.pagamento});

  final Reg funcionario;

  /// Item de lancamentosDe: da ficha dele (id) ou de Despesas (conta_id).
  final Reg pagamento;

  @override
  State<ReciboFuncionarioPage> createState() => _ReciboFuncionarioPageState();
}

class _ReciboFuncionarioPageState extends State<ReciboFuncionarioPage> {
  final _folha = GlobalKey();
  String? assinatura; // PNG em base64
  bool mandando = false;

  ReciboFuncionario get recibo {
    final l = dadosLcdpr();
    return ReciboFuncionario(widget.funcionario, widget.pagamento,
        pagador: txt(l['nome']), documentoPagador: txt(l['cpf']), fazenda: txt(Db.registro('propriedades', Db.pid)?['nome']));
  }

  late final _quem = ehPrestador(widget.funcionario) ? vinculoPrestador : 'Funcionário';

  int? get _id => (widget.pagamento['id'] ?? widget.pagamento['conta_id']) as int?;

  @override
  void initState() {
    super.initState();
    if (_id case final id?) {
      Db.foto(id).then((g) {
        // O prestador já foi cadastrado como funcionário: vale a assinatura daquela época.
        final g2 = assinaturasGuardadas(g), a = g2[_quem] ?? g2['Funcionário'] ?? g2[vinculoPrestador];
        if (mounted && a != null) setState(() => assinatura = a);
      });
    }
  }

  Future<void> _assinar() async {
    final r = await Navigator.push<Map<String, String>>(
        context, MaterialPageRoute(builder: (_) => AssinaturaPage(quem: [_quem], titulo: 'Assinar o recibo')));
    if (r == null || !mounted) return;
    setState(() => assinatura = r[_quem]);
    // Junto do pagamento, fora das tabelas, como a assinatura da venda.
    if (_id case final id?) await Db.salvarFoto(id, jsonEncode(r));
  }

  Future<Uint8List> _imagem() async {
    final img = await (_folha.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2.5);
    return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }

  Future<void> _mandarFoto() async {
    setState(() => mandando = true);
    try {
      final nome = 'recibo-${recibo.data}.png', bytes = await _imagem();
      if (await compartilharBytes(nome, bytes, 'image/png')) return;
      // Computador: baixa a foto para a pessoa anexar.
      final baixou = baixarBytes(nome, bytes, 'image/png');
      if (mounted) avisar(context, baixou ? 'Recibo baixado. Anexe na conversa do WhatsApp.' : 'Neste aparelho, mande só o texto.');
    } finally {
      if (mounted) setState(() => mandando = false);
    }
  }

  void _mandarTexto() {
    final n = telefoneWhats(txt(widget.funcionario['telefone']));
    launchUrl(Uri.parse('https://wa.me/${n ?? ''}?text=${Uri.encodeComponent(recibo.textoWhatsApp)}'),
        mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Recibo de pagamento')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          SemEscurecer(child: RepaintBoundary(key: _folha, child: _Folha(recibo, assinatura))),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('recibo-assinar'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF283593), foregroundColor: Colors.white),
            icon: const Icon(Icons.draw_outlined),
            label: Text(assinatura == null ? 'Assinar no celular' : 'Assinar de novo'),
            onPressed: _assinar,
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B8A4B), foregroundColor: Colors.white),
            icon: const Icon(Icons.send),
            label: const Text('Mandar o recibo pelo WhatsApp'),
            onPressed: mandando ? null : _mandarFoto,
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC62828), foregroundColor: Colors.white),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('PDF ou imprimir'),
            onPressed: () {
              if (!imprimirHtml(recibo.html(assinatura: assinatura))) avisar(context, 'A impressão só funciona no navegador.');
            },
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            icon: const Icon(Icons.chat_outlined),
            label: const Text('Mandar só o texto'),
            onPressed: _mandarTexto,
          ),
          if (recibo.pagador.isEmpty)
            TextButton.icon(
              icon: const Icon(Icons.badge_outlined),
              label: const Text('Pôr o meu nome e CPF no recibo'),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const DadosLcdprPage()));
                if (mounted) setState(() {});
              },
            ),
        ]),
      );
}

/// O papel do recibo: é o que vai como foto.
class _Folha extends StatelessWidget {
  const _Folha(this.r, this.assinatura);
  final ReciboFuncionario r;
  final String? assinatura;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.black26)),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Color(0xFF222222), fontSize: 16, height: 1.5),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('RECIBO DE PAGAMENTO',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF2E5D34))),
            Text(moeda(r.valor), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Text(r.declaracao),
            const SizedBox(height: 12),
            Text('Data: ${br(r.data)}'),
            const SizedBox(height: 16),
            SizedBox(
              height: 80,
              width: double.infinity,
              child: assinatura == null ? null : Image.memory(base64Decode(assinatura!), fit: BoxFit.contain, gaplessPlayback: true),
            ),
            const Divider(color: Color(0xFF222222), height: 8, thickness: 1),
            Center(child: Text(r.nome, textAlign: TextAlign.center)),
            const SizedBox(height: 12),
            const Text('Gerado pelo Eito Gestão Rural', style: TextStyle(fontSize: 12, color: Color(0xFF777777))),
          ]),
        ),
      );
}
