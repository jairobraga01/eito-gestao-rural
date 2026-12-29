import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/retrospectiva.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../marca.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/logo_eito.dart';
import '../widgets/tela_escura.dart';

/// Os números do ano numa imagem para mandar no WhatsApp.
class RetrospectivaPage extends StatefulWidget {
  const RetrospectivaPage({super.key, this.ano});
  final int? ano;

  @override
  State<RetrospectivaPage> createState() => _RetrospectivaPageState();
}

class _RetrospectivaPageState extends State<RetrospectivaPage> {
  final _cartao = GlobalKey();
  late int ano = widget.ano ?? anoDaRetrospectiva(DateTime.now());
  bool nome = true, dinheiro = false, mandando = false;

  Future<Uint8List> _imagem() async {
    final img = await (_cartao.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 3);
    return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }

  Future<void> _mandar() async {
    setState(() => mandando = true);
    try {
      final arquivo = 'retrospectiva-$ano.png', bytes = await _imagem();
      if (await compartilharBytes(arquivo, bytes, 'image/png')) return;
      final baixou = baixarBytes(arquivo, bytes, 'image/png');
      if (mounted) avisar(context, baixou ? 'Imagem baixada. Anexe na conversa do WhatsApp.' : 'Neste aparelho não dá para mandar a imagem.');
    } finally {
      if (mounted) setState(() => mandando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final corrente = ano >= DateTime.now().year;
    return Scaffold(
      appBar: AppBar(title: const Text('Retrospectiva do ano')),
      body: AoMudar<List<NumeroDoAno>>(
        carregar: () async => retrospectiva(ano),
        builder: (context, l) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          Row(children: [
            IconButton(tooltip: 'Ano anterior', onPressed: () => setState(() => ano--), icon: const Icon(Icons.chevron_left)),
            Expanded(child: Text('$ano', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900))),
            IconButton(tooltip: 'Próximo ano', onPressed: corrente ? null : () => setState(() => ano++), icon: const Icon(Icons.chevron_right)),
          ]),
          if (l.isEmpty)
            Padding(padding: const EdgeInsets.all(24), child: Text('Nada lançado em $ano nesta fazenda.', textAlign: TextAlign.center))
          else ...[
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: SemEscurecer(
                  child: RepaintBoundary(
                    key: _cartao,
                    // A imagem sai igual em qualquer aparelho, mesmo com a letra grande ligada.
                    child: MediaQuery.withNoTextScaling(
                      child: _Cartao(ano, nome ? txt(Db.prop.value?['nome']) : '', [for (final n in l) if (dinheiro || !n.dinheiro) n]),
                    ),
                  ),
                ),
              ),
            ),
            SwitchListTile(value: nome, onChanged: (v) => setState(() => nome = v), title: const Text('Mostrar o nome da fazenda')),
            if (l.any((n) => n.dinheiro)) SwitchListTile(value: dinheiro, onChanged: (v) => setState(() => dinheiro = v), title: const Text('Mostrar o dinheiro das vendas')),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B8A4B), foregroundColor: Colors.white),
              icon: const Icon(Icons.send),
              label: const Text('Mandar pelo WhatsApp'),
              onPressed: mandando ? null : _mandar,
            ),
            if (corrente) const Padding(padding: EdgeInsets.only(top: 8), child: Text('O ano ainda não acabou: os números vão até hoje.', textAlign: TextAlign.center)),
          ],
        ]),
      ),
    );
  }
}

class _Cartao extends StatelessWidget {
  const _Cartao(this.ano, this.fazenda, this.numeros);
  final int ano;
  final String fazenda;
  final List<NumeroDoAno> numeros;

  static const _icones = {
    'nascimentos': Icons.child_friendly_outlined,
    'vendidos': Icons.local_shipping_outlined,
    'comprados': Icons.add_circle_outline,
    'pesagens': Icons.monitor_weight_outlined,
    'doses': Icons.vaccines_outlined,
    'chuva': Icons.water_drop_outlined,
    'receita': Icons.payments_outlined,
  };

  String _valor(NumeroDoAno n) => n.dinheiro ? moeda(n.valor.roundToDouble()).replaceAll(',00', '') : num1(n.valor.roundToDouble()).replaceAll(',0', '');

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Cores.olivaEscuro, Cores.oliva])),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('MEU ANO NO CAMPO', style: TextStyle(fontSize: 14, letterSpacing: 2, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: .85))),
            Text('$ano', style: const TextStyle(fontSize: 64, height: 1.05, fontWeight: FontWeight.w900, color: Cores.laranja)),
            if (fazenda.isNotEmpty) Text(fazenda, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (_, c) => Wrap(spacing: 10, runSpacing: 10, children: [
                for (final (i, n) in numeros.indexed)
                  Container(
                    // Número ímpar de quadros: o último ocupa a linha toda.
                    width: numeros.length.isOdd && i == numeros.length - 1 ? c.maxWidth : (c.maxWidth - 10) / 2,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(14)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(_icones[n.chave], color: Cores.laranja, size: 24),
                      const SizedBox(height: 4),
                      FittedBox(child: Text(_valor(n), style: const TextStyle(fontSize: 28, height: 1.1, fontWeight: FontWeight.w900))),
                      FittedBox(fit: BoxFit.scaleDown, child: Text(n.texto, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(height: 20),
            const Row(children: [
              LogoEito(tamanho: 44),
              SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(Marca.nome, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  Text('eitogestao.com.br', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ]),
              ),
            ]),
          ]),
        ),
      );
}
