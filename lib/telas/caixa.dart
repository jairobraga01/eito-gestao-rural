// Telas do caixa e das análises do financeiro (fazenda aberta): fluxo de caixa,
// simulação, fazendas lado a lado, conferir com o banco, empréstimo entre
// fazendas, retirada, análises de despesas, quem me deve, contas fixas,
// funcionários, despesas sem nota, etiquetas, notas em lote e relatórios.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/caixa.dart';
import '../dados/contas_extras.dart';
import '../dados/db.dart';
import '../dados/documentos_fazenda.dart' show documentosDaConta, guardarDocumentoConta;
import '../dados/financeiro.dart';
import '../dados/nota_compra.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../util/util.dart';
import 'base.dart' show Pagina;
import 'financeiro.dart' show ContaFormPage;

void _abrir(BuildContext context, Widget p) => Navigator.push(context, MaterialPageRoute(builder: (_) => p));

Future<void> _whats(String texto, {String? fone}) =>
    launchUrl(Uri.parse('https://wa.me/${fone ?? ''}?text=${Uri.encodeComponent(texto)}'), mode: LaunchMode.externalApplication);

const _verde = Color(0xFF2E7D32), _vermelho = Color(0xFFC62828), _azul = Color(0xFF1565C0);

String _desc(Reg c) => txt(c['descricao']).isEmpty ? txt(c['categoria']) : txt(c['descricao']);

// ---------- Cartões do Saldo em Caixa: aviso, reserva, fixas atrasadas e atalhos ----------

/// Avisos que aparecem no topo do Saldo em Caixa.
class AvisosDoCaixa extends StatelessWidget {
  const AvisosDoCaixa({super.key});

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    final neg = quandoFicaNegativo(hoje);
    final folego = mesesDeFolego(hoje);
    final meta = metaReservaMeses();
    final fixas = fixasAtrasadas(hoje);
    final deve = saldoEntreFazendas();
    Widget faixa(IconData i, Color cor, String t, VoidCallback onTap) => Card(
          color: cor.withValues(alpha: .1),
          child: ListTile(
            leading: Icon(i, color: cor),
            title: Text(t, style: TextStyle(color: cor, fontWeight: FontWeight.w600)),
            trailing: Icon(Icons.chevron_right, color: cor),
            onTap: onTap,
          ),
        );
    return Column(children: [
      if (neg != null)
        faixa(
          Icons.warning_amber_rounded,
          _vermelho,
          neg.dias == 0
              ? 'O caixa já está negativo. Veja o que entra nos próximos dias.'
              : 'Em ${neg.dias} dia(s), no dia ${br(neg.data)}, o caixa fica negativo (${moeda(neg.saldo)}).',
          () => _abrir(context, const FluxoCaixaMensalPage()),
        ),
      if (folego != null)
        faixa(
          Icons.savings_outlined,
          folego >= meta ? _verde : const Color(0xFFE65100),
          'O caixa aguenta ${num1(math.max(0, folego))} mês(es) de despesas · meta: $meta',
          () => _meta(context),
        ),
      if (fixas.isNotEmpty)
        faixa(Icons.event_repeat, const Color(0xFFE65100),
            '${fixas.length} conta(s) fixa(s) do mês ainda não lançada(s): ${fixas.map((f) => txt(f.fixa['descricao'])).join(', ')}',
            () => _abrir(context, const ContasFixasPage())),
      for (final e in deve.entries)
        faixa(Icons.swap_horiz, _azul,
            e.value > 0 ? '${nomeFazenda(e.key)} deve ${moeda(e.value)} a esta fazenda' : 'Esta fazenda deve ${moeda(-e.value)} a ${nomeFazenda(e.key)}',
            () => _abrir(context, const EntreFazendasPage())),
    ]);
  }

  Future<void> _meta(BuildContext context) async {
    var m = metaReservaMeses();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Meta de reserva de caixa'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Despesa média: ${moeda(despesaMediaMensal(hojeIso()))} por mês (últimos 3 meses).'),
            const SizedBox(height: 8),
            Text('Guardar $m mês(es) de despesas', style: const TextStyle(fontWeight: FontWeight.w700)),
            Slider(value: m.toDouble(), min: 1, max: 12, divisions: 11, label: '$m', onChanged: (v) => set(() => m = v.round())),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salvar')),
          ],
        ),
      ),
    );
    if (ok == true) await salvarMetaReserva(m);
  }
}

/// Grade de atalhos do caixa e das análises (no fim do Saldo em Caixa).
class AtalhosDoCaixa extends StatelessWidget {
  const AtalhosDoCaixa({super.key});

  @override
  Widget build(BuildContext context) {
    final varias = Db.registros('propriedades').length > 1;
    final itens = <(IconData, Color, String, VoidCallback)>[
      (Icons.waterfall_chart, _azul, 'Fluxo de Caixa', () => _abrir(context, const FluxoCaixaMensalPage())),
      (Icons.science_outlined, const Color(0xFF6A1B9A), 'Simular antes de lançar', () => _abrir(context, const FluxoCaixaMensalPage(simular: true))),
      if (varias) (Icons.view_column_outlined, const Color(0xFF00695C), 'Fazendas lado a lado', () => _abrir(context, const FazendasLadoPage())),
      if (varias) (Icons.swap_horiz, _azul, 'Empréstimo entre fazendas', () => _abrir(context, const EntreFazendasPage())),
      (Icons.account_balance_outlined, const Color(0xFF37474F), 'Conferir com o banco', () => _abrir(context, const ConferirBancoPage())),
      (Icons.person_outline, const Color(0xFF8D6E63), 'Retirada do produtor', () => lancarRetiradaDialogo(context)),
      (Icons.pie_chart_outline, const Color(0xFFE65100), 'Para onde vai o dinheiro', () => _abrir(context, const AnaliseDespesasPage())),
      (Icons.event_repeat, const Color(0xFF5D4037), 'Contas fixas do mês', () => _abrir(context, const ContasFixasPage())),
      (Icons.call_received, _verde, 'Quem me deve', () => _abrir(context, const QuemMeDevePage())),
      (Icons.badge_outlined, const Color(0xFF455A64), 'Conta dos funcionários', () => _abrir(context, const FuncionariosContaPage())),
      (Icons.receipt_outlined, _vermelho, 'Despesas sem nota', () => _abrir(context, const DespesasSemNotaPage())),
      (Icons.sell_outlined, const Color(0xFF283593), 'Etiquetas', () => _abrir(context, const EtiquetasPage())),
      (Icons.photo_library_outlined, const Color(0xFF00838F), 'Lançar notas em lote', () => _abrir(context, const NotasEmLotePage())),
      (Icons.summarize_outlined, const Color(0xFF2F6A40), 'Relatórios e fechamentos', () => _abrir(context, const RelatoriosCaixaPage())),
    ];
    return LayoutBuilder(builder: (context, c) {
      final col = c.maxWidth >= 600 ? 3 : 2;
      final w = (c.maxWidth - 8 * (col - 1)) / col;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (i, cor, t, f) in itens)
          SizedBox(
            width: w,
            child: Material(
              color: cor.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: f,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  child: Row(children: [
                    Icon(i, color: cor),
                    const SizedBox(width: 8),
                    Expanded(child: Text(t, style: TextStyle(color: cor, fontWeight: FontWeight.w700, fontSize: 13))),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}

// ---------- 15. Assistente do saldo inicial ----------

Future<void> assistenteSaldoInicial(BuildContext context) async {
  final nomes = contasDeDinheiro();
  final ctl = {for (final k in nomes.keys) k: TextEditingController()};
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Saldo inicial · ${nomeFazenda()}'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Quanto dinheiro esta fazenda tinha antes do primeiro lançamento no Eito? '
              'Assim o Saldo em Caixa bate com o que você tem. Pode deixar em branco o que não souber.'),
          for (final e in nomes.entries)
            TextField(
              controller: ctl[e.key],
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              decoration: InputDecoration(labelText: e.value, prefixText: r'R$ '),
            ),
          if (nomes.length == 1)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Tem conta no banco? Cadastre em Arquivos para o contador › Dados do LCDPR e ela aparece aqui.',
                  style: TextStyle(fontSize: 12)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Depois')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salvar')),
      ],
    ),
  );
  final valores = {for (final e in ctl.entries) if (lerNumero(e.value.text) != null) e.key: lerNumero(e.value.text)!};
  for (final c in ctl.values) {
    c.dispose();
  }
  if (ok == true) await concluirAssistenteSaldo(valores);
}

// ---------- 6. Retirada do produtor ----------

Future<void> lancarRetiradaDialogo(BuildContext context) async {
  final valor = TextEditingController(), obs = TextEditingController();
  var data = hojeIso();
  var conta = 0;
  final nomes = contasDeDinheiro();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) => AlertDialog(
        title: const Text('Retirada do produtor'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Dinheiro tirado para uso pessoal. Sai do caixa da fazenda, mas não entra como despesa nem no LCDPR.',
                style: TextStyle(fontSize: 13)),
            TextField(controller: valor, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Valor', prefixText: r'R$ ')),
            DateField(label: 'Data', value: data, obrigatorio: true, onChanged: (x) => set(() => data = x!)),
            if (nomes.length > 1)
              DropdownButtonFormField<int>(
                initialValue: conta,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Saiu de'),
                items: [for (final e in nomes.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
                onChanged: (v) => set(() => conta = v ?? 0),
              ),
            TextField(controller: obs, textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Para quê (opcional)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Lançar')),
        ],
      ),
    ),
  );
  final v = lerNumero(valor.text);
  final o = nulo(obs.text);
  valor.dispose();
  obs.dispose();
  if (ok != true) return;
  if (v == null || v <= 0) {
    if (context.mounted) avisar(context, 'Informe o valor.');
    return;
  }
  await lancarRetirada(v, data, obs: o == null ? null : '$categoriaRetirada · $o', contaBanco: conta);
  if (context.mounted) avisar(context, 'Retirada de ${moeda(v)} lançada.');
}

// ---------- 1, 16, 17, 26. Fluxo de Caixa ----------

class FluxoCaixaMensalPage extends StatefulWidget {
  const FluxoCaixaMensalPage({super.key, this.simular = false});
  final bool simular;

  @override
  State<FluxoCaixaMensalPage> createState() => _FluxoCaixaMensalPageState();
}

class _FluxoCaixaMensalPageState extends State<FluxoCaixaMensalPage> {
  String modo = 'proximos'; // proximos, ano, safra
  final simulados = <Simulado>[];
  late bool simular = widget.simular;

  String get _inicio {
    final h = hojeIso();
    return switch (modo) {
      'ano' => '${h.substring(0, 4)}-01',
      'safra' => inicioDaSafra(h),
      _ => mesMais(h.substring(0, 7), -2),
    };
  }

  Future<void> _addSimulado() async {
    final desc = TextEditingController(), valor = TextEditingController();
    var data = hojeIso();
    var receita = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('E se...?'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<bool>(
                segments: const [ButtonSegment(value: false, label: Text('Gasto')), ButtonSegment(value: true, label: Text('Entrada'))],
                selected: {receita},
                onSelectionChanged: (s) => set(() => receita = s.first),
              ),
              TextField(controller: desc, textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'O quê', hintText: 'Ex.: comprar 50 bezerros')),
              TextField(controller: valor, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Valor', prefixText: r'R$ ')),
              DateField(label: 'Quando', value: data, obrigatorio: true, onChanged: (x) => set(() => data = x!)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Simular')),
          ],
        ),
      ),
    );
    final v = lerNumero(valor.text);
    if (ok == true && v != null && v > 0) {
      setState(() => simulados.add(Simulado(nulo(desc.text) ?? (receita ? 'Entrada' : 'Gasto'), v, data, receita: receita)));
    }
    desc.dispose();
    valor.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: simular ? 'Simular o caixa' : 'Fluxo de Caixa',
      atalhosTopo: false, // sobra lugar para o nome da tela no celular
      fab: simular
          ? FloatingActionButton.extended(heroTag: null, onPressed: _addSimulado, icon: const Icon(Icons.add), label: const Text('E se...?'))
          : null,
      corpo: AoMudar<List<MesFluxo>>(
        carregar: () async => fluxoDeCaixa(_inicio, hojeIso(), simulados: simular ? simulados : const []),
        builder: (context, meses) {
          final hoje = hojeIso().substring(0, 7);
          final menor = meses.fold<double>(double.infinity, (m, x) => math.min(m, x.saldoFim));
          final maior = meses.fold<double>(1, (m, x) => math.max(m, math.max(x.entradas, x.saidas)));
          final parcelas = parcelasDoFluxo(hojeIso());
          return ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 96), children: [
            Text(nomeFazenda(), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'proximos', label: Text('Próximos')),
                ButtonSegment(value: 'ano', label: Text('Ano')),
                ButtonSegment(value: 'safra', label: Text('Safra jul-jun')),
              ],
              selected: {modo},
              onSelectionChanged: (s) => setState(() => modo = s.first),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Simular antes de lançar'),
              subtitle: const Text('Testa uma compra ou venda sem gravar nada'),
              value: simular,
              onChanged: (v) => setState(() => simular = v),
            ),
            if (simular)
              for (final (i, s) in simulados.indexed)
                Card(
                  color: const Color(0xFFF3E5F5),
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.science_outlined),
                    title: Text(s.descricao),
                    subtitle: Text(br(s.data)),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('${s.receita ? '+' : '−'} ${moeda(s.valor)}'),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => simulados.removeAt(i))),
                    ]),
                  ),
                ),
            Card(
              color: menor < 0 ? const Color(0xFFFFEBEE) : const Color(0xFFE8F5E9),
              child: ListTile(
                leading: Icon(menor < 0 ? Icons.warning_amber_rounded : Icons.check_circle_outline, color: menor < 0 ? _vermelho : _verde),
                title: Text(menor < 0 ? 'O caixa fica negativo em algum mês' : 'O caixa fica positivo em todos os meses'),
                subtitle: Text('Menor saldo: ${moeda(menor)} · saldo no fim: ${moeda(meses.last.saldoFim)}'),
              ),
            ),
            const SizedBox(height: 6),
            const Text('Barras: verde entra, vermelho sai (clarinho = previsto). Linha de baixo: saldo no fim do mês.',
                style: TextStyle(fontSize: 12)),
            for (final m in meses)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: m.mes == hoje ? _azul : const Color(0xFFE0E0E0), width: m.mes == hoje ? 2 : 1),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(nomeDoMes(m.mes), style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (m.mes == hoje) const Text('  (este mês)', style: TextStyle(fontSize: 12)),
                    const Spacer(),
                    Text('saldo ${moeda(m.saldoFim)}',
                        style: TextStyle(fontWeight: FontWeight.w800, color: m.saldoFim < 0 ? _vermelho : _verde)),
                  ]),
                  const SizedBox(height: 4),
                  _Barra(m.entrou, m.aEntrar, maior, _verde),
                  const SizedBox(height: 3),
                  _Barra(m.saiu, m.aSair, maior, _vermelho),
                  const SizedBox(height: 3),
                  Text('Entra ${moeda(m.entradas)}${m.aEntrar > 0 ? ' (previsto ${moeda(m.aEntrar)})' : ''} · '
                      'Sai ${moeda(m.saidas)}${m.aSair > 0 ? ' (previsto ${moeda(m.aSair)})' : ''}',
                      style: const TextStyle(fontSize: 12)),
                ]),
              ),
            if (parcelas.isNotEmpty) ...[
              const Secao('Parcelas de financiamentos (12 meses)'),
              for (final p in parcelas)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.account_balance_outlined),
                  title: Text('${p.credor} · ${br(p.vencimento)}'),
                  subtitle: p.juros == null
                      ? const Text('Informe a taxa de juros na dívida para separar juros e principal')
                      : Text('Juros ${moeda(p.juros)} · principal ${moeda(p.principal)}'),
                  trailing: Text(moeda(p.valor), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
            ],
            const SizedBox(height: 8),
            const Text('Meses passados: o que foi pago e recebido. Daqui para a frente: contas em aberto, parcelas dos '
                'financiamentos, contas fixas e venda prevista do gado (projeção de abate).',
                style: TextStyle(fontSize: 12)),
          ]);
        },
      ),
    );
  }
}

class _Barra extends StatelessWidget {
  const _Barra(this.real, this.previsto, this.maior, this.cor);
  final double real, previsto, maior;
  final Color cor;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        double l(double v) => maior <= 0 ? 0 : (v / maior * w).clamp(0, w);
        return SizedBox(
          height: 10,
          child: Row(children: [
            Container(width: l(real), color: cor),
            Container(width: math.min(l(previsto), w - l(real)), color: cor.withValues(alpha: .35)),
          ]),
        );
      });
}

// ---------- 5. Fazendas lado a lado ----------

class FazendasLadoPage extends StatefulWidget {
  const FazendasLadoPage({super.key});

  @override
  State<FazendasLadoPage> createState() => _FazendasLadoPageState();
}

class _FazendasLadoPageState extends State<FazendasLadoPage> {
  int ano = DateTime.now().year;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Fazendas lado a lado')),
        body: AoMudar<List<ResumoFazenda>>(
          carregar: () async => fazendasLadoALado(ano),
          builder: (context, l) {
            double s(double Function(ResumoFazenda) f) => l.fold(0.0, (a, x) => a + f(x));
            Widget linha(String t, double v, {bool forte = false}) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    Expanded(child: Text(t)),
                    Text(moeda(v),
                        style: TextStyle(fontWeight: forte ? FontWeight.w800 : FontWeight.w500, color: v < 0 ? _vermelho : null)),
                  ]),
                );
            return ListView(padding: const EdgeInsets.all(12), children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => ano--)),
                Text('$ano', style: Theme.of(context).textTheme.titleLarge),
                IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => ano++)),
              ]),
              for (final f in l)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(f.nome, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      linha('Saldo em Caixa hoje', f.saldo, forte: true),
                      linha('Receitas $ano', f.receitas),
                      linha('Despesas $ano', f.despesas),
                      linha('Resultado $ano', f.resultado, forte: true),
                    ]),
                  ),
                ),
              Card(
                color: const Color(0xFFE3F2FD),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Todas juntas', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    linha('Saldo em Caixa', s((x) => x.saldo), forte: true),
                    linha('Receitas $ano', s((x) => x.receitas)),
                    linha('Despesas $ano', s((x) => x.despesas)),
                    linha('Resultado $ano', s((x) => x.resultado), forte: true),
                  ]),
                ),
              ),
              const Text('Empréstimos entre fazendas e contas da casa ficam fora de receitas e despesas.', style: TextStyle(fontSize: 12)),
            ]);
          },
        ),
      );
}

// ---------- 4. Empréstimo entre fazendas ----------

class EntreFazendasPage extends StatelessWidget {
  const EntreFazendasPage({super.key});

  Future<void> _novo(BuildContext context) async {
    final outras = [for (final p in Db.registros('propriedades')) if ((p['id'] as num).toInt() != Db.pid) p];
    if (outras.isEmpty) return avisar(context, 'Cadastre outra fazenda primeiro.');
    var outra = (outras.first['id'] as num).toInt();
    var emprestar = true;
    var data = hojeIso();
    final valor = TextEditingController(), obs = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Empréstimo entre fazendas'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Esta empresta')),
                  ButtonSegment(value: false, label: Text('Esta recebe')),
                ],
                selected: {emprestar},
                onSelectionChanged: (s) => set(() => emprestar = s.first),
              ),
              DropdownButtonFormField<int>(
                initialValue: outra,
                isExpanded: true,
                decoration: InputDecoration(labelText: emprestar ? 'Para a fazenda' : 'Da fazenda'),
                items: [for (final p in outras) DropdownMenuItem(value: (p['id'] as num).toInt(), child: Text(txt(p['nome'])))],
                onChanged: (v) => set(() => outra = v ?? outra),
              ),
              TextField(controller: valor, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Valor', prefixText: r'R$ ')),
              DateField(label: 'Data', value: data, obrigatorio: true, onChanged: (x) => set(() => data = x!)),
              TextField(controller: obs, textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Para quê (ex.: pagar a ração da outra)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Lançar')),
          ],
        ),
      ),
    );
    final v = lerNumero(valor.text);
    final o = nulo(obs.text);
    valor.dispose();
    obs.dispose();
    if (ok != true || v == null || v <= 0) return;
    await emprestarEntreFazendas(de: emprestar ? Db.pid : outra, para: emprestar ? outra : Db.pid, valor: v, data: data, obs: o);
    if (context.mounted) avisar(context, 'Lançado nas duas fazendas.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Empréstimo entre fazendas')),
        floatingActionButton: FloatingActionButton.extended(
            heroTag: null, onPressed: () => _novo(context), icon: const Icon(Icons.add), label: const Text('Lançar')),
        body: AoMudar<(Map<int, double>, List<Reg>)>(
          carregar: () async => (
            saldoEntreFazendas(),
            [for (final c in contas()) if (c['entre_fazendas'] != null) c].reversed.toList(),
          ),
          builder: (context, d) {
            final (saldo, lista) = d;
            return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 88), children: [
              const Text('Quando uma fazenda paga conta da outra ou empresta dinheiro, lance aqui: sai do caixa de uma e entra '
                  'no da outra, sem virar despesa nem receita (fica fora do resultado, do LCDPR e do IR).',
                  style: TextStyle(fontSize: 13)),
              const SizedBox(height: 8),
              if (saldo.isEmpty) const Card(child: ListTile(leading: Icon(Icons.check_circle_outline), title: Text('Ninguém deve nada a ninguém.'))),
              for (final e in saldo.entries)
                Card(
                  child: ListTile(
                    leading: Icon(Icons.swap_horiz, color: e.value > 0 ? _verde : _vermelho),
                    title: Text(e.value > 0 ? '${nomeFazenda(e.key)} deve a esta fazenda' : 'Esta fazenda deve a ${nomeFazenda(e.key)}'),
                    trailing: Text(moeda(e.value.abs()), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              if (lista.isNotEmpty) const Secao('Lançamentos'),
              for (final c in lista)
                ListTile(
                  dense: true,
                  leading: Icon(c['tipo'] == 'Receita' ? Icons.arrow_downward : Icons.arrow_upward,
                      color: c['tipo'] == 'Receita' ? _verde : _vermelho),
                  title: Text(_desc(c)),
                  subtitle: Text(br(c['pago_em'])),
                  trailing: Text(moeda(c['valor'] as num?)),
                ),
            ]);
          },
        ),
      );
}

// ---------- 3. Conferir com o banco ----------

class ConferirBancoPage extends StatefulWidget {
  const ConferirBancoPage({super.key});

  @override
  State<ConferirBancoPage> createState() => _ConferirBancoPageState();
}

class _ConferirBancoPageState extends State<ConferirBancoPage> {
  int conta = contasDeDinheiro().keys.last;

  Future<void> _informar() async {
    final ctl = TextEditingController();
    var data = hojeIso();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Saldo do extrato do banco'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: ctl, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: const InputDecoration(labelText: 'Saldo que o banco mostra', prefixText: r'R$ ')),
            DateField(label: 'Data do extrato', value: data, obrigatorio: true, onChanged: (x) => set(() => data = x!)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Conferir')),
          ],
        ),
      ),
    );
    final v = lerNumero(ctl.text);
    ctl.dispose();
    if (ok == true && v != null) await informarExtrato(conta, v, data);
  }

  @override
  Widget build(BuildContext context) {
    final nomes = contasDeDinheiro();
    return Scaffold(
      appBar: AppBar(title: const Text('Conferir com o banco')),
      body: AoMudar<(Map<int, ({double saldo, String data})>, List<Reg>)>(
        carregar: () async => (extratosInformados(), naoConferidos(conta)),
        builder: (context, d) {
          final (extratos, abertos) = d;
          final ext = extratos[conta];
          final app = ext == null ? null : saldoAte(conta, ext.data);
          final dif = ext == null || app == null ? null : app - ext.saldo;
          return ListView(padding: const EdgeInsets.all(12), children: [
            if (nomes.length > 1)
              DropdownButtonFormField<int>(
                initialValue: conta,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Conta'),
                items: [for (final e in nomes.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
                onChanged: (v) => setState(() => conta = v ?? conta),
              ),
            if (nomes.length == 1)
              const Text('Cadastre a conta do banco em Arquivos para o contador › Dados do LCDPR para conferir cada conta. '
                  'Por enquanto confere o caixa em dinheiro.', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            Card(
              color: dif == null ? null : (dif.abs() < 0.01 ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0)),
              child: ListTile(
                leading: Icon(dif == null ? Icons.account_balance : (dif.abs() < 0.01 ? Icons.check_circle : Icons.error_outline),
                    color: dif == null ? null : (dif.abs() < 0.01 ? _verde : const Color(0xFFE65100))),
                title: Text(ext == null
                    ? 'Digite o saldo do extrato para comparar'
                    : dif!.abs() < 0.01
                        ? 'Bateu com o banco em ${br(ext.data)}'
                        : 'Diferença de ${moeda(dif.abs())} (${dif > 0 ? 'o app tem a mais' : 'o banco tem a mais'})'),
                subtitle: ext == null ? null : Text('Banco: ${moeda(ext.saldo)} · Eito: ${moeda(app)} em ${br(ext.data)}'),
                trailing: TextButton(onPressed: _informar, child: Text(ext == null ? 'Digitar' : 'Atualizar')),
              ),
            ),
            Secao('Falta conferir (${abertos.length})'),
            const Text('Marque o que já aparece no extrato. O que sobrar sem marcar mostra onde está a diferença.',
                style: TextStyle(fontSize: 12)),
            for (final c in abertos)
              CheckboxListTile(
                dense: true,
                value: false,
                onChanged: (_) => marcarConferido(c, true),
                title: Text(_desc(c)),
                subtitle: Text(br(c['pago_em'])),
                secondary: Text('${c['tipo'] == 'Receita' ? '+' : '−'} ${moeda(c['valor'] as num?)}',
                    style: TextStyle(color: c['tipo'] == 'Receita' ? _verde : _vermelho, fontWeight: FontWeight.w700)),
              ),
            if (abertos.isEmpty) const Vazio('Tudo conferido.', icone: Icons.check_circle_outline),
          ]);
        },
      ),
    );
  }
}

// ---------- 7, 8, 9, 14, 18, 19, 27. Para onde vai o dinheiro ----------

class AnaliseDespesasPage extends StatefulWidget {
  const AnaliseDespesasPage({super.key});

  @override
  State<AnaliseDespesasPage> createState() => _AnaliseDespesasPageState();
}

class _AnaliseDespesasPageState extends State<AnaliseDespesasPage> {
  String mes = hojeIso().substring(0, 7);
  bool doAno = false;

  String _pct(double? p) => p == null ? '-' : '${p >= 0 ? '+' : ''}${p.toStringAsFixed(0)}%';

  @override
  Widget build(BuildContext context) {
    final periodo = doAno ? mes.substring(0, 4) : mes;
    final ano = int.parse(mes.substring(0, 4));
    final cats = despesasPorCategoria(periodo);
    final total = cats.values.fold(0.0, (a, b) => a + b);
    final comp = comparativoDoMes(mes);
    final fv = fixoVariavel(periodo);
    final pc = despesaPorCabeca(mes);
    final arroba = arrobaDeReferencia();
    final margem = margemPorAtividade(ano);
    final hoje = hojeIso();
    final cores = [_vermelho, const Color(0xFFE65100), const Color(0xFFF9A825), _verde, _azul, const Color(0xFF6A1B9A), const Color(0xFF00838F), const Color(0xFF5D4037)];
    return Scaffold(
      appBar: AppBar(title: const Text('Para onde vai o dinheiro')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => mes = mesMais(mes, doAno ? -12 : -1))),
          Text(doAno ? mes.substring(0, 4) : nomeDoMes(mes), style: Theme.of(context).textTheme.titleLarge),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => mes = mesMais(mes, doAno ? 12 : 1))),
        ]),
        Center(
          child: SegmentedButton<bool>(
            segments: const [ButtonSegment(value: false, label: Text('Mês')), ButtonSegment(value: true, label: Text('Ano'))],
            selected: {doAno},
            onSelectionChanged: (s) => setState(() => doAno = s.first),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _Mini('Despesas', moeda(total), _vermelho)),
          Expanded(child: _Mini('Por cabeça no mês', pc == null ? '-' : moeda(pc), const Color(0xFF455A64))),
        ]),
        if (arroba != null && total > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Em arrobas: ≈ ${num1(emArrobas(total, arroba: arroba)!)} @ de boi (arroba a ${moeda(arroba)})',
                style: const TextStyle(fontSize: 13)),
          ),
        const Secao('Por categoria'),
        if (cats.isEmpty) const Vazio('Nenhuma despesa paga neste período.'),
        for (final (i, e) in cats.entries.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(e.key)),
                Text('${moeda(e.value)} · ${(e.value / total * 100).toStringAsFixed(0)}%', style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 2),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                    value: e.value / total, minHeight: 8, color: cores[i % cores.length], backgroundColor: const Color(0xFFEEEEEE)),
              ),
            ]),
          ),
        const Secao('Fixo × variável'),
        Row(children: [
          Expanded(child: _Mini('Fixas (salário, arrendamento, impostos)', moeda(fv.fixo), const Color(0xFF5D4037))),
          Expanded(child: _Mini('Variáveis (ração, remédio, outras)', moeda(fv.variavel), const Color(0xFFE65100))),
        ]),
        Text('A fazenda "parada" custa uns ${moeda(custoFixoMensal(hoje))} por mês, fora as parcelas dos financiamentos.',
            style: const TextStyle(fontSize: 13)),
        if (!doAno) ...[
          const Secao('Comparado com antes'),
          const Row(children: [
            Expanded(flex: 3, child: Text('Categoria', style: TextStyle(fontSize: 12))),
            Expanded(flex: 2, child: Text('Este mês', textAlign: TextAlign.right, style: TextStyle(fontSize: 12))),
            Expanded(flex: 2, child: Text('× mês passado', textAlign: TextAlign.right, style: TextStyle(fontSize: 12))),
            Expanded(flex: 2, child: Text('× ano passado', textAlign: TextAlign.right, style: TextStyle(fontSize: 12))),
          ]),
          for (final c in comp)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                Expanded(flex: 3, child: Text(c.categoria, style: const TextStyle(fontSize: 13))),
                Expanded(flex: 2, child: Text(moeda(c.atual), textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
                Expanded(flex: 2, child: Text(_pct(c.pct(c.mesAnterior)), textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 13, color: (c.pct(c.mesAnterior) ?? 0) > 0 ? _vermelho : _verde))),
                Expanded(flex: 2, child: Text(_pct(c.pct(c.anoAnterior)), textAlign: TextAlign.right,
                    style: TextStyle(fontSize: 13, color: (c.pct(c.anoAnterior) ?? 0) > 0 ? _vermelho : _verde))),
              ]),
            ),
        ],
        Secao('Margem por atividade · $ano'),
        if (margem.isEmpty) const Text('Escolha a atividade (cria, recria, engorda, leite) ao lançar as contas para ver a margem de cada uma.',
            style: TextStyle(fontSize: 13)),
        for (final m in margem)
          ListTile(
            dense: true,
            title: Text(m.atividade, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Receitas ${moeda(m.receitas)} · despesas ${moeda(m.despesas)}'),
            trailing: Text('${moeda(m.resultado)}${m.margem == null ? '' : '\n${m.margem!.toStringAsFixed(0)}%'}',
                textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w800, color: m.resultado < 0 ? _vermelho : _verde)),
          ),
      ]),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini(this.titulo, this.valor, this.cor);
  final String titulo, valor;
  final Color cor;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(valor, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: cor))),
            Text(titulo, style: const TextStyle(fontSize: 12)),
          ]),
        ),
      );
}

// ---------- 10. Quem me deve ----------

class QuemMeDevePage extends StatelessWidget {
  const QuemMeDevePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Quem me deve')),
        body: AoMudar<List<FaixaAtraso>>(
          carregar: () async => quemMeDeve(hojeIso()),
          builder: (context, faixas) {
            final total = faixas.fold(0.0, (s, f) => s + f.total);
            return ListView(padding: const EdgeInsets.all(12), children: [
              _Mini('Atrasado para receber', moeda(total), total > 0 ? _vermelho : _verde),
              for (final f in faixas)
                if (f.contas.isNotEmpty) ...[
                  Secao('${f.titulo} · ${moeda(f.total)}'),
                  for (final c in f.contas)
                    ListTile(
                      dense: true,
                      title: Text(txt(c['participante']).isEmpty ? _desc(c) : '${txt(c['participante'])} · ${_desc(c)}'),
                      subtitle: Text('Venceu ${br(c['vencimento'])}'),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(moeda(c['valor'] as num?), style: const TextStyle(fontWeight: FontWeight.w700)),
                        IconButton(
                          tooltip: 'Cobrar no WhatsApp',
                          icon: const Icon(Icons.chat_outlined, color: _verde),
                          onPressed: () => _whats(textoCobranca(c, fazenda: nomeFazenda(), hoje: hojeIso()),
                              fone: telefoneDe(txt(c['participante']))),
                        ),
                      ]),
                      onTap: () => _abrir(context, ContaFormPage(conta: c)),
                    ),
                ],
              if (total == 0) const Vazio('Ninguém está atrasado com você.', icone: Icons.check_circle_outline),
            ]);
          },
        ),
      );
}

// ---------- 22. Contas fixas do mês ----------

class ContasFixasPage extends StatefulWidget {
  const ContasFixasPage({super.key});

  @override
  State<ContasFixasPage> createState() => _ContasFixasPageState();
}

class _ContasFixasPageState extends State<ContasFixasPage> {
  String mes = hojeIso().substring(0, 7);

  Future<void> _editar([Reg? f]) async {
    final desc = TextEditingController(text: txt(f?['descricao'])), valor = TextEditingController(text: f == null ? '' : numeroBr((f['valor'] as num).toDouble(), casas: 2));
    final dia = TextEditingController(text: txt(f?['dia'] ?? 10));
    var receita = f?['tipo'] == 'Receita';
    var cat = txt(f?['categoria']).isEmpty ? null : txt(f?['categoria']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) {
          final cats = categoriasDe(receita);
          return AlertDialog(
            title: Text(f == null ? 'Nova conta fixa' : 'Conta fixa'),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SegmentedButton<bool>(
                  segments: const [ButtonSegment(value: false, label: Text('Despesa')), ButtonSegment(value: true, label: Text('Receita'))],
                  selected: {receita},
                  onSelectionChanged: (s) => set(() {
                    receita = s.first;
                    cat = null;
                  }),
                ),
                TextField(controller: desc, textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Nome', hintText: 'Ex.: energia, internet, arrendamento')),
                DropdownButtonFormField<String>(
                  initialValue: cats.contains(cat) ? cat : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                  items: [for (final c in cats) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (v) => set(() => cat = v),
                ),
                TextField(controller: valor, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Valor de costume', prefixText: r'R$ ')),
                TextField(controller: dia, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Vence todo dia')),
              ]),
            ),
            actions: [
              if (f != null)
                TextButton(onPressed: () async {
                  await apagarContaFixa(f['id']!);
                  if (d.mounted) Navigator.pop(d, false);
                }, child: const Text('Apagar')),
              TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salvar')),
            ],
          );
        },
      ),
    );
    if (ok == true && nulo(desc.text) != null && (lerNumero(valor.text) ?? 0) > 0) {
      await salvarContaFixa({
        ...?f,
        'descricao': desc.text.trim(),
        'tipo': receita ? 'Receita' : 'Despesa',
        'categoria': cat ?? categoriasDe(receita).last,
        'valor': lerNumero(valor.text),
        'dia': (int.tryParse(dia.text.trim()) ?? 10).clamp(1, 28),
      });
    }
    desc.dispose();
    valor.dispose();
    dia.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Contas fixas do mês')),
        floatingActionButton: FloatingActionButton.extended(
            heroTag: null, onPressed: _editar, icon: const Icon(Icons.add), label: const Text('Conta fixa')),
        body: AoMudar<List<FixaDoMes>>(
          carregar: () async => fixasDoMes(mes),
          builder: (context, l) => ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 88), children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => mes = mesMais(mes, -1))),
              Text(nomeDoMes(mes), style: Theme.of(context).textTheme.titleLarge),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => mes = mesMais(mes, 1))),
            ]),
            const Text('Energia, internet, salário, arrendamento: cadastre uma vez. Todo mês elas entram no fluxo de caixa como '
                'previstas e o app avisa a que ainda não chegou.', style: TextStyle(fontSize: 13)),
            if (l.isEmpty) const Vazio('Nenhuma conta fixa.', icone: Icons.event_repeat),
            for (final f in l)
              Card(
                child: ListTile(
                  leading: Icon(f.lancada ? Icons.check_circle : Icons.radio_button_unchecked, color: f.lancada ? _verde : const Color(0xFFE65100)),
                  title: Text(txt(f.fixa['descricao'])),
                  subtitle: Text(f.lancada
                      ? 'Lançada · ${f.conta!['pago'] == true ? 'paga' : 'vence ${br(f.conta!['vencimento'])}'}'
                      : 'Ainda não chegou · vence ${br(f.vencimento)}'),
                  trailing: f.lancada
                      ? Text(moeda(f.conta!['valor'] as num?))
                      : FilledButton.tonal(onPressed: () async {
                          final id = await lancarFixa(f);
                          if (context.mounted) _abrir(context, ContaFormPage(conta: Db.registro('contas', id)));
                        }, child: Text('Lançar ${moeda(f.valor)}')),
                  onLongPress: () => _editar(f.fixa),
                  onTap: () => f.lancada ? _abrir(context, ContaFormPage(conta: f.conta)) : _editar(f.fixa),
                ),
              ),
          ]),
        ),
      );
}

// ---------- 21. Conta dos funcionários ----------

class FuncionariosContaPage extends StatefulWidget {
  const FuncionariosContaPage({super.key});

  @override
  State<FuncionariosContaPage> createState() => _FuncionariosContaPageState();
}

class _FuncionariosContaPageState extends State<FuncionariosContaPage> {
  String mes = hojeIso().substring(0, 7);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Conta dos funcionários')),
        body: AoMudar<List<ContaFuncionario>>(
          carregar: () async => contasDosFuncionarios(mes),
          builder: (context, l) {
            final falta = l.fold(0.0, (s, f) => s + math.max(0, f.falta));
            return ListView(padding: const EdgeInsets.all(12), children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => mes = mesMais(mes, -1))),
                Text(nomeDoMes(mes), style: Theme.of(context).textTheme.titleLarge),
                IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => mes = mesMais(mes, 1))),
              ]),
              _Mini('Falta pagar no mês', moeda(falta), falta > 0 ? _vermelho : _verde),
              if (l.isEmpty) const Vazio('Cadastre os funcionários em Funcionários.', icone: Icons.badge_outlined),
              for (final f in l)
                Card(
                  child: ListTile(
                    title: Text(txt(f.funcionario['nome']), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('Salário/diárias ${moeda(f.devido)} · pago ${moeda(f.pago)}'
                        '${f.vales > 0 ? ' · vales em aberto ${moeda(f.vales)}' : ''}'),
                    trailing: Text(f.falta > 0.004 ? 'falta\n${moeda(f.falta)}' : 'em dia',
                        textAlign: TextAlign.right,
                        style: TextStyle(fontWeight: FontWeight.w800, color: f.falta > 0.004 ? _vermelho : _verde)),
                  ),
                ),
            ]);
          },
        ),
      );
}

// ---------- 20. Despesas sem nota ----------

class DespesasSemNotaPage extends StatefulWidget {
  const DespesasSemNotaPage({super.key});

  @override
  State<DespesasSemNotaPage> createState() => _DespesasSemNotaPageState();
}

class _DespesasSemNotaPageState extends State<DespesasSemNotaPage> {
  int ano = DateTime.now().year;

  Future<List<Reg>> _carregar() async {
    final candidatas = despesasSemNota(ano);
    final comAnexo = <int>{};
    for (final c in candidatas.take(200)) {
      try {
        if ((await documentosDaConta(c['id'] as int)).isNotEmpty) comAnexo.add(c['id'] as int);
      } catch (_) {}
    }
    return despesasSemNota(ano, comAnexo: comAnexo);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Despesas sem nota')),
        body: AoMudar<List<Reg>>(
          carregar: _carregar,
          builder: (context, l) {
            final total = l.fold(0.0, (s, c) => s + ((c['valor'] as num?)?.toDouble() ?? 0));
            return ListView(padding: const EdgeInsets.all(12), children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => ano--)),
                Text('$ano', style: Theme.of(context).textTheme.titleLarge),
                IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => ano++)),
              ]),
              _Mini('${l.length} despesa(s) sem número de nota nem anexo', moeda(total), l.isEmpty ? _verde : _vermelho),
              const Text('Peça a nota ou o recibo ao fornecedor antes do LCDPR. Toque para pôr o número ou anexar.',
                  style: TextStyle(fontSize: 13)),
              for (final c in l)
                ListTile(
                  dense: true,
                  title: Text(_desc(c)),
                  subtitle: Text('${br(c['pago_em'])}${txt(c['participante']).isEmpty ? '' : ' · ${txt(c['participante'])}'}'),
                  trailing: Text(moeda(c['valor'] as num?), style: const TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => _abrir(context, ContaFormPage(conta: c)),
                ),
            ]);
          },
        ),
      );
}

// ---------- 30. Etiquetas ----------

class EtiquetasPage extends StatelessWidget {
  const EtiquetasPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Etiquetas')),
        body: AoMudar<Map<String, ({double receitas, double despesas, int qtd})>>(
          carregar: () async => somaPorEtiqueta(),
          builder: (context, m) => ListView(padding: const EdgeInsets.all(12), children: [
            const Text('Ponha etiquetas ao lançar uma conta ("reforma do curral", "safra 26/27") e veja aqui quanto foi gasto em cada uma.',
                style: TextStyle(fontSize: 13)),
            if (m.isEmpty) const Vazio('Nenhuma etiqueta ainda.', icone: Icons.sell_outlined),
            for (final e in m.entries)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.sell_outlined, color: Color(0xFF283593)),
                  title: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${e.value.qtd} lançamento(s) · receitas ${moeda(e.value.receitas)} · despesas ${moeda(e.value.despesas)}'),
                  trailing: Text(moeda(e.value.receitas - e.value.despesas),
                      style: TextStyle(fontWeight: FontWeight.w800, color: e.value.receitas - e.value.despesas < 0 ? _vermelho : _verde)),
                  onTap: () {
                    final h = hojeIso();
                    if (!imprimirHtml(htmlDespesasReceitas(de: '2000-01-01', ate: h, hoje: h, etiqueta: e.key))) {
                      avisar(context, 'O relatório só abre no navegador.');
                    }
                  },
                ),
              ),
          ]),
        ),
      );
}

// ---------- 23. Lançar notas em lote ----------

class _Rascunho {
  _Rascunho(this.descricao, this.valor, this.data, this.categoria, this.arquivo);
  String descricao;
  double? valor;
  String data;
  String categoria;
  bool pago = true;
  final ({String nome, String tipo, Uint8List bytes})? arquivo;
}

class NotasEmLotePage extends StatefulWidget {
  const NotasEmLotePage({super.key});

  @override
  State<NotasEmLotePage> createState() => _NotasEmLotePageState();
}

class _NotasEmLotePageState extends State<NotasEmLotePage> {
  final rascunhos = <_Rascunho>[];
  bool lendo = false, lancando = false;
  String status = '';

  Future<void> _ler() async {
    setState(() => lendo = true);
    try {
      ({String nome, String tipo, Uint8List bytes})? arq;
      final t = await lerNotaDeArquivo(
          aviso: (s) => mounted ? setState(() => status = s) : null, arquivo: (n, tp, b) => arq = (nome: n, tipo: tp, bytes: b));
      if (t == null || !mounted) return;
      final n = lerNotaXml(t) ?? lerNotaTexto(t);
      final total = totalDoDocumento(t, nota: n);
      final desc = n.fornecedor.isNotEmpty ? n.fornecedor : (n.itens.firstOrNull?.descricao ?? 'Nota');
      final cat = categoriaSugerida('$desc ${n.itens.map((i) => i.descricao).join(' ')}', receita: false, participante: n.fornecedor) ??
          categoriasDe(false).last;
      setState(() => rascunhos.add(_Rascunho(desc, total, n.data ?? hojeIso(), cat, arq)));
      if (total == null && mounted) avisar(context, 'Não achei o valor nesta nota: digite na lista.');
    } catch (e) {
      if (mounted) avisar(context, '$e');
    } finally {
      if (mounted) {
        setState(() {
          lendo = false;
          status = '';
        });
      }
    }
  }

  Future<void> _lancar() async {
    final prontos = rascunhos.where((r) => (r.valor ?? 0) > 0).toList();
    if (prontos.isEmpty) return avisar(context, 'Nenhuma nota com valor.');
    setState(() => lancando = true);
    for (final r in prontos) {
      final id = await salvarConta({
        'tipo': 'Despesa',
        'categoria': r.categoria,
        'descricao': r.descricao,
        'participante': r.descricao,
        'valor': r.valor,
        'vencimento': r.data,
        'pago': r.pago,
        'pago_em': r.pago ? r.data : null,
        'tipo_doc': 1,
        if (lancamentoPrecisaAprovar) 'aprovar': true,
      });
      if (r.arquivo != null) {
        try {
          await guardarDocumentoConta(id, 'nota', nome: r.arquivo!.nome, tipo: r.arquivo!.tipo, bytes: r.arquivo!.bytes);
        } catch (_) {}
      }
      rascunhos.remove(r);
    }
    if (!mounted) return;
    setState(() => lancando = false);
    avisar(context, '${prontos.length} despesa(s) lançada(s) com a nota anexada.');
  }

  @override
  Widget build(BuildContext context) {
    final cats = categoriasDe(false);
    return Scaffold(
      appBar: AppBar(title: const Text('Lançar notas em lote')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        const Text('Leia uma nota (foto, PDF ou XML) atrás da outra. Cada uma vira uma despesa para conferir aqui; '
            'no fim, lance todas de uma vez com a nota anexada.', style: TextStyle(fontSize: 13)),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: lendo || lancando ? null : _ler,
          icon: const Icon(Icons.add_a_photo_outlined),
          label: Text(lendo ? (status.isEmpty ? 'Lendo…' : status) : rascunhos.isEmpty ? 'Ler a primeira nota' : 'Ler a próxima nota'),
        ),
        for (final (i, r) in rascunhos.indexed)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(children: [
                Row(children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: r.descricao,
                      decoration: InputDecoration(labelText: 'Nota ${i + 1}'),
                      onChanged: (v) => r.descricao = v,
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => setState(() => rascunhos.removeAt(i))),
                ]),
                Row(children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: r.valor == null ? '' : numeroBr(r.valor!, casas: 2),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Valor', prefixText: r'R$ '),
                      onChanged: (v) => r.valor = lerNumero(v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: DateField(label: 'Data', value: r.data, obrigatorio: true, onChanged: (x) => setState(() => r.data = x!))),
                ]),
                DropdownButtonFormField<String>(
                  initialValue: cats.contains(r.categoria) ? r.categoria : cats.last,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Categoria'),
                  items: [for (final c in cats) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (v) => setState(() => r.categoria = v ?? r.categoria),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: r.pago,
                  title: const Text('Já paga'),
                  onChanged: (v) => setState(() => r.pago = v ?? true),
                ),
              ]),
            ),
          ),
        if (rascunhos.isNotEmpty)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _verde),
            onPressed: lancando ? null : _lancar,
            icon: const Icon(Icons.done_all),
            label: Text('Lançar ${rascunhos.length} despesa(s)'),
          ),
      ]),
    );
  }
}

// ---------- 12, 13, 25, 28. Relatórios e fechamentos ----------

class RelatoriosCaixaPage extends StatefulWidget {
  const RelatoriosCaixaPage({super.key});

  @override
  State<RelatoriosCaixaPage> createState() => _RelatoriosCaixaPageState();
}

class _RelatoriosCaixaPageState extends State<RelatoriosCaixaPage> {
  late String de = '${hojeIso().substring(0, 7)}-01';
  String ate = hojeIso();
  String? categoria;
  bool? receita;

  void _imprimir(String html) {
    if (!imprimirHtml(html)) avisar(context, 'O relatório só abre no navegador.');
  }

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    final mesPassado = mesMais(hoje.substring(0, 7), -1);
    final ano = DateTime.now().year;
    final cats = {...categoriasDe(true), ...categoriasDe(false)}.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Relatórios e fechamentos')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text(nomeFazenda(), style: const TextStyle(fontWeight: FontWeight.w700)),
        const Secao('Fechamento do mês no WhatsApp'),
        Wrap(spacing: 8, children: [
          FilledButton.tonalIcon(
              onPressed: () => _whats(textoFechamentoDoMes(mesPassado)),
              icon: const Icon(Icons.chat_outlined),
              label: Text(nomeDoMes(mesPassado))),
          OutlinedButton.icon(
              onPressed: () => _whats(textoFechamentoDoMes(hoje.substring(0, 7))),
              icon: const Icon(Icons.chat_outlined),
              label: Text('${nomeDoMes(hoje.substring(0, 7))} (até hoje)')),
        ]),
        const Secao('Despesas e receitas em PDF'),
        Row(children: [
          Expanded(child: DateField(label: 'De', value: de, obrigatorio: true, onChanged: (x) => setState(() => de = x!))),
          const SizedBox(width: 8),
          Expanded(child: DateField(label: 'Até', value: ate, obrigatorio: true, onChanged: (x) => setState(() => ate = x!))),
        ]),
        DropdownButtonFormField<bool?>(
          initialValue: receita,
          decoration: const InputDecoration(labelText: 'Tipo'),
          items: const [
            DropdownMenuItem(value: null, child: Text('Despesas e receitas')),
            DropdownMenuItem(value: false, child: Text('Só despesas')),
            DropdownMenuItem(value: true, child: Text('Só receitas')),
          ],
          onChanged: (v) => setState(() => receita = v),
        ),
        DropdownButtonFormField<String?>(
          initialValue: categoria,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Categoria'),
          items: [const DropdownMenuItem(value: null, child: Text('Todas')), for (final c in cats) DropdownMenuItem(value: c, child: Text(c))],
          onChanged: (v) => setState(() => categoria = v),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
            onPressed: () => _imprimir(htmlDespesasReceitas(de: de, ate: ate, hoje: hoje, categoria: categoria, receita: receita)),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Gerar PDF')),
        const Secao('Fechamento do ano (para o contador)'),
        Wrap(spacing: 8, children: [
          FilledButton.tonalIcon(
              onPressed: () => _imprimir(htmlFechamentoDoAno(ano - 1, hoje)), icon: const Icon(Icons.picture_as_pdf_outlined), label: Text('${ano - 1}')),
          OutlinedButton.icon(
              onPressed: () => _imprimir(htmlFechamentoDoAno(ano, hoje)), icon: const Icon(Icons.picture_as_pdf_outlined), label: Text('$ano (até hoje)')),
        ]),
        const Secao('Relatório para o banco (crédito rural)'),
        const Text('Saldo, resultado dos dois anos, fluxo de caixa de 12 meses, dívidas e cabeças, num PDF só.', style: TextStyle(fontSize: 13)),
        const SizedBox(height: 6),
        FilledButton.icon(
            onPressed: () => _imprimir(htmlRelatorioBanco(hoje)), icon: const Icon(Icons.account_balance), label: const Text('Gerar para o banco')),
      ]),
    );
  }
}
