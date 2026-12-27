import 'package:material_ui/material_ui.dart';

import '../dados/balanco_rebanho.dart';
import '../dados/indicadores.dart' show colunasSidago;
import '../tema.dart';
import '../util/util.dart';

/// Balanço do rebanho no período (início, entradas, saídas e fim por faixa) e conferência.
class BalancoRebanhoPage extends StatefulWidget {
  const BalancoRebanhoPage({super.key});

  @override
  State<BalancoRebanhoPage> createState() => _BalancoRebanhoPageState();
}

class _BalancoRebanhoPageState extends State<BalancoRebanhoPage> {
  late String de = '${hojeIso().substring(0, 4)}-01-01';
  String ate = hojeIso();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Balanço do rebanho')),
      body: AoMudar<(BalancoRebanho, Conferencia)>(
        carregar: () async => (balancoRebanho(de, ate), conferenciaRebanho(hojeIso())),
        builder: (context, d) {
          final (b, c) = d;
          DataCell n(int v, {bool negrito = false}) => DataCell(Text(v == 0 ? '-' : '$v',
              style: TextStyle(fontWeight: negrito ? FontWeight.w800 : null)));
          final saldo = c.saldoOrgao;
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(child: DateField(label: 'De', value: de, obrigatorio: true, onChanged: (v) => setState(() => de = v ?? de))),
                const SizedBox(width: 8),
                Expanded(child: DateField(label: 'Até', value: ate, obrigatorio: true, onChanged: (v) => setState(() => ate = v ?? ate))),
              ]),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 14,
                headingRowHeight: 40,
                columns: const [
                  DataColumn(label: Text('Faixa')),
                  DataColumn(label: Text('Início'), numeric: true),
                  DataColumn(label: Text('Nasc.'), numeric: true),
                  DataColumn(label: Text('Compras'), numeric: true),
                  DataColumn(label: Text('Outras +'), numeric: true),
                  DataColumn(label: Text('Vendas'), numeric: true),
                  DataColumn(label: Text('Mortes'), numeric: true),
                  DataColumn(label: Text('Outras −'), numeric: true),
                  DataColumn(label: Text('Idade ±'), numeric: true),
                  DataColumn(label: Text('Fim'), numeric: true),
                  DataColumn(label: Text('Órgão'), numeric: true),
                ],
                rows: [
                  for (final col in colunasSidago)
                    () {
                      final l = b.linhas[col]!;
                      final org = saldo?[col];
                      return DataRow(cells: [
                        DataCell(Text(col)),
                        n(l.inicial),
                        n(l.nascimentos),
                        n(l.compras),
                        n(l.outrasEntradas),
                        n(l.vendas),
                        n(l.mortes),
                        n(l.outras),
                        DataCell(Text(l.mudancaFaixa == 0 ? '-' : (l.mudancaFaixa > 0 ? '+${l.mudancaFaixa}' : '${l.mudancaFaixa}'))),
                        n(l.finalCalc, negrito: true),
                        DataCell(Text(org == null ? '' : '$org',
                            style: TextStyle(color: org != null && org != l.finalCalc ? Cores.alerta : null, fontWeight: FontWeight.w700))),
                      ]);
                    }(),
                  DataRow(cells: [
                    const DataCell(Text('Total', style: TextStyle(fontWeight: FontWeight.w800))),
                    n(b.soma((l) => l.inicial), negrito: true),
                    n(b.soma((l) => l.nascimentos), negrito: true),
                    n(b.soma((l) => l.compras), negrito: true),
                    n(b.soma((l) => l.outrasEntradas), negrito: true),
                    n(b.soma((l) => l.vendas), negrito: true),
                    n(b.soma((l) => l.mortes), negrito: true),
                    n(b.soma((l) => l.outras), negrito: true),
                    n(b.soma((l) => l.mudancaFaixa)),
                    n(b.soma((l) => l.finalCalc), negrito: true),
                    DataCell(Text(saldo == null ? '' : '${saldo.values.fold(0, (s, v) => s + v)}',
                        style: const TextStyle(fontWeight: FontWeight.w800))),
                  ]),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Faixas de idade como na declaração de rebanho (M = machos, F = fêmeas). "Idade ±" é quem passou '
                  'para a faixa seguinte no período. "Outras +" é o rebanho que já existia, doação e transferência que chegou; '
                  '"Outras −" é a transferência que saiu, empréstimo e as demais saídas. "Órgão" é o saldo do órgão de defesa digitado em Declaração de rebanho: '
                  'em vermelho onde não bate com o Eito.',
                  style: TextStyle(color: Colors.black54)),
            ),
            if (b.semData > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('${b.semData} animal(is) sem data de entrada ou de saída ficaram fora da conta.',
                    style: const TextStyle(color: Cores.alerta)),
              ),
            const Secao('Conferência com as contagens (últimos 30 dias)'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(c.piquetesContados == 0
                  ? 'Nenhuma contagem de piquete nos últimos 30 dias. Use a Contagem do gado para conferir.'
                  : 'Em ${c.piquetesContados} ${c.piquetesContados == 1 ? 'piquete contado' : 'piquetes contados'}: '
                      '${c.contadoPiquetes} cabeças contadas para ${c.esperadoPiquetes} esperadas pelo Eito'
                      '${c.contadoPiquetes == c.esperadoPiquetes ? ' (bateu).' : ' — diferença de ${c.contadoPiquetes - c.esperadoPiquetes}.'}',
                  style: const TextStyle(fontSize: 16)),
            ),
          ]);
        },
      ),
    );
  }
}
