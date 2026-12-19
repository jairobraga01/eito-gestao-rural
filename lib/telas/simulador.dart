import 'package:material_ui/material_ui.dart';

import '../dados/simulador.dart';
import '../tema.dart';
import '../util/util.dart';

/// Simulador "e se…": muda um número da fazenda e vê o efeito no ano.
class SimuladorPage extends StatefulWidget {
  const SimuladorPage({super.key});

  @override
  State<SimuladorPage> createState() => _SimuladorPageState();
}

class _SimuladorPageState extends State<SimuladorPage> {
  late final Cenario atual = cenarioAtual(hojeIso());
  late Cenario novo = atual;

  Widget _controle(String rotulo, double valor, double min, double max, int div, String Function(double) fmt, void Function(double) muda) {
    final v = valor.clamp(min, max).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$rotulo: ${fmt(valor)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        Slider(value: v, min: min, max: max, divisions: div, label: fmt(v), onChanged: (x) => setState(() => muda(x))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = atual, n = novo;
    TableRow linha(String t, String va, String vn, double dif, {bool menorMelhor = false}) => TableRow(children: [
          Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(t)),
          Text(va, textAlign: TextAlign.right),
          Text(vn, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(dif == 0 ? '' : '${dif > 0 ? '+' : ''}${numeroBr(dif, casas: 0)}%',
              textAlign: TextAlign.right,
              style: TextStyle(
                  color: dif == 0 ? null : ((dif > 0) != menorMelhor ? Cores.sucesso : Cores.alerta), fontWeight: FontWeight.w700)),
        ]);
    double pct(double x, double y) => y == 0 ? 0 : (x - y) / y.abs() * 100;
    return Scaffold(
      appBar: AppBar(title: const Text('Simulador "e se…"'), actions: [
        TextButton(onPressed: () => setState(() => novo = atual), child: const Text('VOLTAR AO ATUAL')),
      ]),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Começa com os números da sua fazenda (pastos, lotação, ganho de peso, arroba e custos lançados). '
              'Mexa nos controles e compare com hoje. Conta simples, de um ano, para comparar caminhos.',
              style: TextStyle(fontSize: 15, height: 1.35)),
        ),
        _controle('Área de pasto', n.areaHa, 1, (a.areaHa * 3).clamp(10, 100000).toDouble(), 100, (x) => '${numeroBr(x, casas: 0)} ha',
            (x) => novo = n.copia(areaHa: x)),
        _controle('Lotação', n.lotacao, 0.2, 6, 58, (x) => '${numeroBr(x)} UA/ha', (x) => novo = n.copia(lotacao: x)),
        _controle('Ganho de peso (GMD)', n.gmd, 0.1, 1.6, 75, (x) => '${numeroBr(x, casas: 2)} kg/dia', (x) => novo = n.copia(gmd: x)),
        _controle('Preço da arroba', n.precoArroba, 150, 500, 70, (x) => 'R\$ ${numeroBr(x, casas: 0)}', (x) => novo = n.copia(precoArroba: x)),
        _controle('Custo por cabeça/mês', n.custoCabMes, 10, 400, 78, (x) => 'R\$ ${numeroBr(x, casas: 0)}', (x) => novo = n.copia(custoCabMes: x)),
        _controle('Rendimento de carcaça', n.rendimento * 100, 45, 60, 30, (x) => '${numeroBr(x)}%', (x) => novo = n.copia(rendimento: x / 100)),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Table(
            columnWidths: const {0: FlexColumnWidth(2.2), 1: FlexColumnWidth(1.4), 2: FlexColumnWidth(1.4), 3: FlexColumnWidth(0.9)},
            children: [
              const TableRow(children: [
                Text(''),
                Text('Hoje', textAlign: TextAlign.right, style: TextStyle(color: Colors.black54)),
                Text('E se…', textAlign: TextAlign.right, style: TextStyle(color: Colors.black54)),
                Text(''),
              ]),
              linha('Cabeças', numeroBr(a.cabecas, casas: 0), numeroBr(n.cabecas, casas: 0), pct(n.cabecas, a.cabecas)),
              linha('Arrobas no ano', numeroBr(a.arrobas, casas: 0), numeroBr(n.arrobas, casas: 0), pct(n.arrobas, a.arrobas)),
              linha('@/ha/ano', numeroBr(a.arrobasPorHa), numeroBr(n.arrobasPorHa), pct(n.arrobasPorHa, a.arrobasPorHa)),
              linha('Faturamento', moeda(a.faturamento), moeda(n.faturamento), pct(n.faturamento, a.faturamento)),
              linha('Custo', moeda(a.custo), moeda(n.custo), pct(n.custo, a.custo), menorMelhor: true),
              linha('Custo por @', moeda(a.custoPorArroba), moeda(n.custoPorArroba), pct(n.custoPorArroba ?? 0, a.custoPorArroba ?? 0),
                  menorMelhor: true),
              linha('Margem', moeda(a.margem), moeda(n.margem), pct(n.margem, a.margem)),
              linha('Margem por ha', moeda(a.margemPorHa), moeda(n.margemPorHa), pct(n.margemPorHa, a.margemPorHa)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('Peso médio do rebanho usado: ${kg(a.pesoMedio)}. Arrobas = ganho de peso vivo × rendimento ÷ 15. '
              'Não entram compra e venda de animais, só a produção do ano.',
              style: const TextStyle(color: Colors.black54)),
        ),
      ]),
    );
  }
}
