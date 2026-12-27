// Atividade rural do Imposto de Renda: os quadros que o contador digita no
// programa da Receita, com a planilha para baixar.
import 'package:material_ui/material_ui.dart';

import '../dados/financeiro.dart' show sincronizarGadoNasContas;
import '../dados/db.dart';
import '../dados/imposto_renda.dart';
import '../tema.dart';
import '../util/util.dart';
import 'financeiro.dart' show DadosLcdprPage, entregarArquivo;

/// Fazendas que entram no LCDPR e no Imposto de Renda: só a aberta (separado)
/// ou junto com as escolhidas. Vale para as duas telas.
final fazendasDeclaracao = ValueNotifier<Set<int>?>(null);

Set<int> fazendasEscolhidas() {
  final ids = {for (final p in Db.registros('propriedades')) if (p['id'] is num) (p['id'] as num).toInt()};
  final s = (fazendasDeclaracao.value ?? {Db.pid}).where(ids.contains).toSet();
  return s.isEmpty ? {Db.pid} : s;
}

/// Escolha das fazendas da declaração (some quando há uma fazenda só).
class EscolherFazendas extends StatelessWidget {
  const EscolherFazendas({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Set<int>?>(
        valueListenable: fazendasDeclaracao,
        builder: (context, _, _) {
          final props = [...Db.registros('propriedades')]..sort((a, b) => txt(a['nome']).compareTo(txt(b['nome'])));
          if (props.length < 2) return const SizedBox.shrink();
          final sel = fazendasEscolhidas();
          return Card(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Fazendas nesta declaração', style: TextStyle(fontWeight: FontWeight.w700)),
                Text(sel.length == 1 ? 'Separada: só esta fazenda. Toque em outra para juntar.' : 'Em conjunto: ${sel.length} fazendas.',
                    style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final p in props)
                    FilterChip(
                      label: Text(txt(p['nome'])),
                      selected: sel.contains((p['id'] as num).toInt()),
                      onSelected: (v) {
                        final id = (p['id'] as num).toInt();
                        final novo = {...sel};
                        v ? novo.add(id) : novo.remove(id);
                        if (novo.isNotEmpty) fazendasDeclaracao.value = novo;
                      },
                    ),
                ]),
              ]),
            ),
          );
        },
      );
}

class ImpostoRendaPage extends StatefulWidget {
  const ImpostoRendaPage({super.key});

  @override
  State<ImpostoRendaPage> createState() => _ImpostoRendaPageState();
}

class _ImpostoRendaPageState extends State<ImpostoRendaPage> {
  // A declaração entregue neste ano é a do ano passado.
  int ano = DateTime.now().year - 1;

  @override
  void initState() {
    super.initState();
    sincronizarGadoNasContas().then((n) {
      if (n > 0 && mounted) setState(() {});
    }).ignore();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Imposto de Renda · Atividade rural'), actions: [
        IconButton(
          tooltip: 'Baixar a planilha',
          icon: const Icon(Icons.download_outlined),
          onPressed: () => entregarArquivo(context, 'IRPF_atividade_rural_$ano.csv', planilhaAtividadeRural(ano, fazendas: fazendasEscolhidas())),
        ),
      ]),
      body: ValueListenableBuilder<Set<int>?>(
        valueListenable: fazendasDeclaracao,
        builder: (context, _, _) => AoMudar<AtividadeRuralIr>(
        key: ValueKey(fazendasEscolhidas().join(',')),
        carregar: () async => atividadeRural(ano, fazendas: fazendasEscolhidas()),
        builder: (context, a) {
          final r = a.rebanho;
          const negrito = TextStyle(fontWeight: FontWeight.w700);
          Widget valor(String rotulo, String v, {bool forte = false}) => ListTile(
                dense: true,
                title: Text(rotulo, style: forte ? negrito : null),
                trailing: Text(v, style: forte ? negrito : null),
              );
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => ano--)),
              Text('Ano-calendário $ano', style: Theme.of(context).textTheme.titleLarge),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => ano++)),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('Declaração de ${ano + 1}. Segue os quadros do programa da Receita.',
                  style: Theme.of(context).textTheme.bodySmall),
            ),
            const EscolherFazendas(),
            if (a.avisos.isNotEmpty)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Conferir antes de declarar', style: negrito),
                    for (final x in a.avisos) Text('• $x'),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DadosLcdprPage())),
                        child: const Text('Dados do produtor e do imóvel'),
                      ),
                    ),
                  ]),
                ),
              ),
            const Secao('Dados e identificação do imóvel'),
            for (final p in a.imoveis)
              ListTile(
                dense: true,
                title: Text(txt(p['nome'])),
                subtitle: Text([
                  'NIRF/CIB ${txt(p['lcdpr_cod_itr']).isEmpty ? '-' : p['lcdpr_cod_itr']}',
                  condicoesExploracao[p['lcdpr_exploracao'] is num ? (p['lcdpr_exploracao'] as num).toInt() : 1] ?? '',
                  if (p['lcdpr_participacao'] is num) 'participação ${num1(p['lcdpr_participacao'] as num)}%',
                ].join(' · ')),
              ),
            const Secao('Receitas e despesas'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Table(
                columnWidths: const {0: FlexColumnWidth(1.2)},
                children: [
                  const TableRow(children: [
                    Text('Mês', style: negrito),
                    Text('Receita', style: negrito, textAlign: TextAlign.right),
                    Text('Despesas', style: negrito, textAlign: TextAlign.right),
                  ]),
                  for (final m in a.meses)
                    TableRow(children: [
                      Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(nomeMes(m.mes))),
                      Text(moeda(m.receita), textAlign: TextAlign.right),
                      Text(moeda(m.despesas), textAlign: TextAlign.right),
                    ]),
                  TableRow(children: [
                    const Text('Total', style: negrito),
                    Text(moeda(a.receitaBruta), style: negrito, textAlign: TextAlign.right),
                    Text(moeda(a.despesas), style: negrito, textAlign: TextAlign.right),
                  ]),
                ],
              ),
            ),
            if (a.investimento > 0) valor('Dos quais investimentos', moeda(a.investimento)),
            const Secao('Apuração do resultado'),
            valor('Receita bruta total', moeda(a.receitaBruta)),
            valor('Despesas de custeio e investimentos', moeda(a.despesas)),
            valor('Resultado I', moeda(a.resultadoReal), forte: true),
            valor('20% da receita bruta', moeda(a.resultadoArbitrado)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                a.receitaBruta <= 0
                    ? 'Sem receita no ano.'
                    : a.compensaArbitrar
                        ? 'O lucro passou de 20% da receita: a opção pelo arbitramento (20%) dá menos imposto, mas perde o prejuízo a compensar.'
                        : 'O resultado real é menor que 20% da receita: declare pelo resultado real.',
              ),
            ),
            const Secao('Movimentação do rebanho (bovinos)'),
            valor('Estoque inicial', '${r.estoqueInicial}'),
            valor('Aquisições no ano', '${r.aquisicoes}'),
            valor('Nascidos no ano', '${r.nascimentos}'),
            if (r.outrasEntradas > 0) valor('Outras entradas', '${r.outrasEntradas}'),
            valor('Consumo e perdas', '${r.consumoPerdas}'),
            if (r.transferidos > 0) valor('Transferidos para outra fazenda sua', '${r.transferidos}'),
            valor('Vendas no ano', '${r.vendas}'),
            valor('Estoque final', '${r.estoqueFinal}', forte: true),
            if (r.semDataDeEntrada > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                    '${r.semDataDeEntrada} animal(is) com origem "Compra" sem data de entrada foram contados no estoque inicial. '
                    'Se algum foi comprado neste ano, preencha a data de entrada no cadastro.',
                    style: const TextStyle(color: Cores.alerta)),
              ),
            const Secao('Bens da atividade rural'),
            if (a.bens.isEmpty)
              const ListTile(dense: true, title: Text('Nenhum bem lançado no Patrimônio.')),
            for (final b in a.bens) valor('${txt(b['nome'])} (${txt(b['tipo'])})', moeda(b['valor'] as num?)),
            const Secao('Dívidas vinculadas à atividade rural'),
            if (a.dividas.isEmpty) const ListTile(dense: true, title: Text('Nenhuma dívida no período.')),
            for (final d in a.dividas)
              ListTile(
                dense: true,
                title: Text(d.discriminacao),
                subtitle: Text('31/12/${ano - 1}: ${moeda(d.saldoAnterior)} · 31/12/$ano: ${moeda(d.saldoAtual)}'
                    ' · pago no ano: ${moeda(d.pagoNoAno)}'),
              ),
          ]);
        },
      ),
      ),
    );
  }
}
