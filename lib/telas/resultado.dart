// Tela "Lucro e prejuízo": resultado do ano ou da safra, mês a mês, com
// gráficos verde e vermelho, onde se perdeu dinheiro, lucro por categoria e
// finalidade, por hectare e UA, arroba produzida, ponto de equilíbrio,
// ranking, capital, bezerro desmamado, caixa previsto e o relatório em PDF.
import 'package:material_ui/material_ui.dart';

import '../dados/resultado.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart';
import 'grafico_lucro.dart';
import 'lucro_cabeca.dart';

class ResultadoPage extends StatefulWidget {
  const ResultadoPage({super.key});

  @override
  State<ResultadoPage> createState() => _ResultadoPageState();
}

class _ResultadoPageState extends State<ResultadoPage> {
  int ano = DateTime.now().year;
  bool safra = false;

  @override
  Widget build(BuildContext context) {
    final periodo = Periodo(ano, safra: safra);
    return Pagina(
      titulo: 'Lucro e prejuízo',
      acoes: [
        IconButton(
          tooltip: 'Relatório em PDF',
          icon: const Icon(Icons.picture_as_pdf_outlined),
          onPressed: () {
            if (!imprimirHtml(htmlResultado(AnaliseLucro(periodo, hoje: hojeIso())))) {
              avisar(context, 'O relatório só abre no navegador.');
            }
          },
        ),
      ],
      corpo: AoMudar<AnaliseLucro>(
        carregar: () async => AnaliseLucro(periodo, hoje: hojeIso()),
        builder: (context, a) => ListView(padding: const EdgeInsets.all(12), children: [
          Row(children: [
            IconButton(
                tooltip: 'Anterior', icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => ano--)),
            Expanded(
              child: Text(periodo.nome,
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            IconButton(
                tooltip: 'Próximo', icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => ano++)),
          ]),
          Center(
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Ano (jan a dez)')),
                ButtonSegment(value: true, label: Text('Safra (jul a jun)')),
              ],
              selected: {safra},
              onSelectionChanged: (s) => setState(() => safra = s.first),
            ),
          ),
          gap,
          _Resumo(a),
          CartaoLucroCabeca(a.vendidos, semConta: a.semConta, periodo: periodo),
          _Cartao('Mês a mês', Icons.bar_chart, [
            GraficoLucro([
              for (final m in a.atual.porMes)
                if (m.receitas != 0 || m.despesas != 0) (rotulo: m.rotulo, valor: m.resultado),
            ]),
            if (a.atual.porMes.every((m) => m.receitas == 0 && m.despesas == 0))
              const Text('Nenhuma venda, compra, custo ou conta paga neste período.'),
          ]),
          _Cartao('Receitas e despesas', Icons.receipt_long, [
            for (final e in a.atual.receitasPorCategoria.entries) Info(e.key, moeda(e.value)),
            if (a.atual.receitasPorCategoria.isNotEmpty) const Divider(),
            for (final e in a.atual.despesasPorCategoria.entries) Info(e.key, '− ${moeda(e.value)}'),
          ]),
          _Cartao('Comparar com ${a.periodo.anterior.nome}', Icons.compare_arrows, [
            _compara('Receitas', a.atual.receitas, a.anterior.receitas),
            _compara('Despesas', a.atual.despesas, a.anterior.despesas, menorMelhor: true),
            _compara('Resultado', a.atual.resultado, a.anterior.resultado),
          ]),
          _Cartao('Onde perdi dinheiro', Icons.trending_down, [
            if (a.perdas.isEmpty)
              const Text('Nenhuma perda encontrada: mortes, condenação, hematomas, quebra acima do normal ou venda abaixo do custo.')
            else ...[
              for (final p in a.perdas)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(p.nome),
                  subtitle: Text(p.detalhe),
                  trailing: Text(moeda(p.valor),
                      style: const TextStyle(color: GraficoLucro.vermelho, fontWeight: FontWeight.w700)),
                ),
              Info('Total', moeda(a.totalPerdas)),
            ],
          ]),
          _Cartao('Lucro por categoria', Icons.category_outlined, _grupos(a.porCategoria)),
          _Cartao('Lucro por finalidade', Icons.flag_outlined, _grupos(a.porFinalidade)),
          _Cartao('Por hectare e por UA', Icons.landscape_outlined, [
            if (a.area <= 0)
              const Text('Preencha a área de pastagem no cadastro da propriedade para ver o lucro por hectare.')
            else
              Info('Por hectare', '${moeda(a.lucroPorHa)}/ha (${num1(a.area)} ha de pasto)'),
            if (a.ua > 0) Info('Por UA', '${moeda(a.lucroPorUa)}/UA (${num1(a.ua)} UA hoje)'),
            if (a.lucroPorHa != null)
              const Text('Compare com o arrendamento da região: se o lucro por hectare for menor, arrendar renderia mais.',
                  style: TextStyle(fontSize: 13)),
          ]),
          _Cartao('Custo da arroba produzida', Icons.scale_outlined, [
            if (a.arroba.custoPorArroba == null)
              const Text('Faltam pesagens: com duas pesagens dos animais o Eito calcula as arrobas produzidas.')
            else ...[
              Info('Custo por @', moeda(a.arroba.custoPorArroba)),
              if (a.arroba.preco != null) Info('Arroba hoje', moeda(a.arroba.preco)),
              Info('Arrobas ganhas', '${num1(a.arroba.arrobas)} @'),
              if (a.arroba.acimaDoPreco)
                const _Alerta('Produzir uma arroba está custando mais do que ela vale. Reveja os custos ou o ganho de peso.')
              else if (a.arroba.preco != null)
                Text('Sobra ${moeda(a.arroba.preco! - a.arroba.custoPorArroba!)} por arroba produzida.',
                    style: const TextStyle(color: GraficoLucro.verde, fontWeight: FontWeight.w600)),
            ],
          ]),
          _Cartao('Ponto de equilíbrio', Icons.balance, [
            if (a.equilibrio.arrobas == null)
              const Text('Sem preço da arroba: lance uma venda por arroba ou a cotação do dia.')
            else ...[
              Info('Despesas', moeda(a.equilibrio.custos)),
              Info('Preço médio', '${moeda(a.equilibrio.precoArroba)}/@'),
              Info('Precisa vender', '${num1(a.equilibrio.arrobas!)} @'
                  '${a.equilibrio.cabecas == null ? '' : ' · cerca de ${a.equilibrio.cabecas} cabeças'}'),
              if (a.equilibrio.falta > 0)
                Info('Falta receber', moeda(a.equilibrio.falta))
              else
                const Text('As receitas já pagaram as despesas do período.',
                    style: TextStyle(color: GraficoLucro.verde, fontWeight: FontWeight.w600)),
            ],
          ]),
          _Cartao('Ranking', Icons.emoji_events_outlined, [
            if (a.lotes.isNotEmpty) ...[
              const Text('Lotes (vendas + valor no pasto − custos)', style: TextStyle(fontWeight: FontWeight.w600)),
              GraficoLucro([for (final l in a.lotes.take(8)) (rotulo: l.nome, valor: l.lucro)]),
              gap,
            ],
            if (a.animais.isNotEmpty) ...[
              const Text('Animais vendidos: os que mais deram lucro', style: TextStyle(fontWeight: FontWeight.w600)),
              for (final x in a.animais.take(5)) _itemRanking(x),
              if (a.animais.length > 5 && a.animais.last.lucro < 0) ...[
                const SizedBox(height: 6),
                const Text('E os que deram prejuízo', style: TextStyle(fontWeight: FontWeight.w600)),
                for (final x in a.animais.reversed.take(5).where((x) => x.lucro < 0)) _itemRanking(x),
              ],
            ],
            if (a.lotes.isEmpty && a.animais.isEmpty) const Text('Sem vendas com custo neste período.'),
          ]),
          _Cartao('Rentabilidade do capital', Icons.savings_outlined, [
            if (a.capital.pct == null)
              const Text('Sem custo dos animais no pasto para comparar.')
            else ...[
              Info('Dinheiro no gado', moeda(a.capital.capital)),
              Info('Rendeu', '${num1(a.capital.pct!)}% no período'),
              Info('Aplicação', '${num1(a.capital.aplicacaoAnoPct)}% ao ano (${numeroBr(a.capital.taxaMesPct, casas: 2)}%/mês)'),
              Text(
                a.capital.ganhouDaAplicacao ? 'O gado rendeu mais do que a aplicação.' : 'A aplicação renderia mais do que o gado.',
                style: TextStyle(
                    color: a.capital.ganhouDaAplicacao ? GraficoLucro.verde : GraficoLucro.vermelho,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ]),
          _Cartao('Custo do bezerro desmamado', Icons.child_care, [
            if (a.bezerro.porBezerro == null)
              const Text('Nenhum bezerro nascido na fazenda chegou à desmama neste período.')
            else ...[
              Info('Por bezerro', moeda(a.bezerro.porBezerro)),
              Info('Desmamados', '${a.bezerro.desmamados}'),
              Info('Custo das vacas', '${moeda(a.bezerro.custoVacas)} (${a.bezerro.vacas} vacas)'),
              const Text('Se o bezerro custa mais do que vale na desmama, compensa mais comprar do que criar.',
                  style: TextStyle(fontSize: 13)),
            ],
          ]),
          _Cartao('Caixa previsto', Icons.account_balance_wallet_outlined, [
            const Text('Contas a receber e a pagar em aberto, parcelas de vendas e compras a prazo e das dívidas.',
                style: TextStyle(fontSize: 13)),
            const SizedBox(height: 6),
            GraficoLucro([for (final m in a.caixa) (rotulo: m.rotulo, valor: m.saldo)]),
            for (final m in a.caixa)
              if (m.entra != 0 || m.sai != 0) Info(m.rotulo, 'entra ${moeda(m.entra)} · sai ${moeda(m.sai)}'),
          ]),
          const SizedBox(height: 40),
        ]),
      ),
    );
  }

  Widget _compara(String nome, double atual, double anterior, {bool menorMelhor = false}) {
    final v = variacaoPct(atual, anterior);
    final bom = v == null ? null : (menorMelhor ? v <= 0 : v >= 0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(nome)),
        Text(moeda(atual), style: const TextStyle(fontWeight: FontWeight.w600)),
        SizedBox(
          width: 70,
          child: Text(v == null ? '' : '${v >= 0 ? '+' : ''}${v.toStringAsFixed(0)}%',
              textAlign: TextAlign.right,
              style: TextStyle(color: bom == true ? GraficoLucro.verde : GraficoLucro.vermelho)),
        ),
      ]),
    );
  }

  List<Widget> _grupos(List<GrupoLucro> g) => g.isEmpty
      ? [const Text('Sem vendas com custo neste período.')]
      : [
          GraficoLucro([for (final x in g) (rotulo: x.nome, valor: x.lucro)]),
          for (final x in g)
            Info(x.nome,
                '${x.cabecas} cab. · ${moeda(x.porCabeca)}/cab.${x.margemPct == null ? '' : ' · ${num1(x.margemPct!)}%'}'),
        ];

  Widget _itemRanking(ItemRanking x) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(x.nome),
        subtitle: Text(x.detalhe),
        trailing: Text(moeda(x.lucro),
            style: TextStyle(
                color: x.lucro < 0 ? GraficoLucro.vermelho : GraficoLucro.verde, fontWeight: FontWeight.w700)),
      );
}

class _Resumo extends StatelessWidget {
  const _Resumo(this.a);
  final AnaliseLucro a;

  @override
  Widget build(BuildContext context) {
    final r = a.atual.resultado;
    final cor = r < 0 ? GraficoLucro.vermelho : GraficoLucro.verde;
    return Card(
      color: cor.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r < 0 ? 'Prejuízo' : 'Lucro', style: TextStyle(color: cor, fontWeight: FontWeight.w700)),
          Text(moeda(r), style: TextStyle(color: cor, fontSize: 28, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Info('Receitas', moeda(a.atual.receitas)),
          Info('Despesas', moeda(a.atual.despesas)),
          if (a.atual.compraDeGado > 0) Info('Compra de gado', moeda(a.atual.compraDeGado)),
        ]),
      ),
    );
  }
}

class _Cartao extends StatelessWidget {
  const _Cartao(this.titulo, this.icone, this.filhos);
  final String titulo;
  final IconData icone;
  final List<Widget> filhos;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icone, color: Cores.olivaEscuro),
              const SizedBox(width: 8),
              Expanded(child: Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 8),
            ...filhos,
          ]),
        ),
      );
}

class _Alerta extends StatelessWidget {
  const _Alerta(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: GraficoLucro.vermelho.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
        child: Row(children: [
          const Icon(Icons.warning_amber, color: GraficoLucro.vermelho),
          const SizedBox(width: 8),
          Expanded(child: Text(texto, style: const TextStyle(color: GraficoLucro.vermelho))),
        ]),
      );
}
