import 'package:material_ui/material_ui.dart';

import '../dados/mercado.dart';
import '../dados/troca.dart';
import '../tema.dart';
import '../util/util.dart';

/// Relação de troca: quantos animais de reposição o boi gordo compra.
class TrocaPage extends StatefulWidget {
  const TrocaPage({super.key});

  @override
  State<TrocaPage> createState() => _TrocaPageState();
}

class _TrocaPageState extends State<TrocaPage> {
  final p = padroesTroca();
  late final peso = TextEditingController(text: numeroBr(p.peso, casas: 0));
  late final rend = TextEditingController(text: numeroBr(p.rendimento * 100));
  late final arroba = TextEditingController(text: p.arroba == null ? '' : numeroBr(p.arroba!, casas: 2));
  final reposicao = TextEditingController();
  String tipo = 'Bezerro desmamado';
  String? b3;

  @override
  void initState() {
    super.initState();
    buscarCotacaoB3().then((c) {
      if (c == null || !mounted) return;
      setState(() {
        b3 = '${c.linhas.first.contrato}: R\$ ${numeroBr(c.linhas.first.fechamento, casas: 2)} (${c.atualizado})';
        if (arroba.text.isEmpty) arroba.text = numeroBr(c.linhas.first.fechamento, casas: 2);
      });
    });
  }

  @override
  void dispose() {
    for (final c in [peso, rend, arroba, reposicao]) {
      c.dispose();
    }
    super.dispose();
  }

  ContaTroca? get _conta {
    final pe = lerNumero(peso.text), r = lerNumero(rend.text), a = lerNumero(arroba.text), rep = lerNumero(reposicao.text);
    if (pe == null || r == null || a == null || rep == null || rep <= 0) return null;
    return ContaTroca(pesoBoi: pe, rendimento: r / 100, arroba: a, precoReposicao: rep);
  }

  @override
  Widget build(BuildContext context) {
    final c = _conta;
    final hist = historicoTroca();
    Widget campo(TextEditingController ctl, String rotulo, String sufixo) => TextField(
          controller: ctl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: rotulo, suffixText: sufixo),
          onChanged: (_) => setState(() {}),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Relação de troca')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Quantos animais de reposição um boi gordo compra hoje. Quanto maior, melhor a hora de repor.',
            style: TextStyle(fontSize: 16)),
        gap,
        Row(children: [
          Expanded(child: campo(peso, 'Peso do boi gordo', 'kg')),
          const SizedBox(width: 8),
          Expanded(child: campo(rend, 'Rendimento', '%')),
        ]),
        gap,
        campo(arroba, 'Preço da arroba do boi', 'R\$/@'),
        if (b3 != null)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text('B3 · $b3', style: const TextStyle(color: Colors.black54))),
        gap,
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: tipo,
          decoration: const InputDecoration(labelText: 'Reposição'),
          items: [
            for (final t in const ['Bezerro desmamado', 'Bezerra desmamada', 'Garrote', 'Novilha', 'Boi magro'])
              DropdownMenuItem(value: t, child: Text(t)),
          ],
          onChanged: (v) => setState(() => tipo = v ?? tipo),
        ),
        gap,
        campo(reposicao, 'Preço por cabeça da reposição', 'R\$'),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            const Text('1 BOI GORDO COMPRA', style: TextStyle(color: Colors.white70, letterSpacing: 1)),
            Text(c == null ? '—' : '${numeroBr(c.relacao, casas: 2)} ${tipo.toLowerCase()}${c.relacao >= 2 ? 's' : ''}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
            if (c != null)
              Text('Boi gordo: ${numeroBr(c.arrobasBoi)} @ × R\$ ${numeroBr(c.arroba, casas: 2)} = ${moeda(c.valorBoi)}',
                  style: const TextStyle(color: Colors.white70)),
          ]),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: c == null
              ? null
              : () async {
                  await salvarTroca(hojeIso(), tipo, c);
                  setState(() {});
                  if (context.mounted) avisar(context, 'Guardado no histórico.');
                },
          icon: const Icon(Icons.save),
          label: const Text('GUARDAR NO HISTÓRICO'),
        ),
        if (hist.isNotEmpty) ...[
          const Secao('Histórico'),
          for (final h in hist)
            ListTile(
              dense: true,
              title: Text('${br(h['data'])} · ${txt(h['tipo'])}'),
              subtitle: Text('Arroba R\$ ${numeroBr((h['arroba'] as num).toDouble(), casas: 2)} · '
                  'reposição ${moeda(h['preco_reposicao'] as num)}'),
              trailing: Text(numeroBr((h['relacao'] as num).toDouble(), casas: 2),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
        ],
      ]),
    );
  }
}
