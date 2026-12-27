// Contas a pagar e a receber e exportações (contador, LCDPR e GTA).
import 'dart:async' show StreamSubscription;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:url_launcher/url_launcher.dart';

import '../dados/cadastro_participante.dart';
import '../dados/caixa.dart';
import '../dados/contas_extras.dart';
import '../dados/db.dart';
import '../dados/documentos_fazenda.dart' show contasComAnexo;
import '../dados/ficha_conta.dart';
import '../dados/financeiro.dart';
import '../dados/funcionarios.dart' show ehPrestador, excluirPagamento, funcionarios, pagamentoDePrestador, pessoasDaFazenda, prestadores, servicoLimpeza, vinculoPrestador;
import '../dados/indicadores.dart' show colunasSidago;
import '../dados/maquinas.dart' show excluirManutencao;
import '../dados/preco_alto.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../dispositivos/barras_stub.dart' if (dart.library.js_interop) '../dispositivos/barras_web.dart';
import '../util/util.dart';
import 'anexos.dart' show DocumentosContaPage;
import 'aviso_preco.dart';
import 'base.dart';
import 'caixa.dart' show ContasFixasPage, DespesasSemNotaPage, QuemMeDevePage;
import 'conta_colada.dart' show EscolhaCadastro;
import 'contas_extras.dart';
import 'custos.dart' show CustoFormPage;
import 'entradas.dart' show EntradaFormPage, excluirCompra;
import 'funcionarios.dart' show FuncionarioPage;
import 'imposto_renda.dart';
import 'maquinas.dart' show MaquinaPage;
import 'pagamentos_conferir.dart';
import 'vendas.dart' show SaidaFormPage, excluirVenda;

/// Baixa o arquivo; se o navegador não deixar, copia o texto.
Future<void> entregarArquivo(BuildContext context, String nome, String conteudo, {String tipo = 'text/csv'}) async {
  if (baixarArquivo(nome, conteudo, tipo: tipo)) {
    avisar(context, 'Arquivo $nome baixado.');
    return;
  }
  await Clipboard.setData(ClipboardData(text: conteudo));
  if (context.mounted) avisar(context, 'Não deu para baixar; o conteúdo foi copiado.');
}

// ======================= Contas a pagar e receber (resumo) =======================

/// Resumo de dívidas e créditos: o que a fazenda deve, o que tem a receber,
/// atrasos, próximos 30 dias, com quem e as dívidas e financiamentos.
class ResumoContasPage extends StatelessWidget {
  const ResumoContasPage({super.key});

  @override
  Widget build(BuildContext context) {
    void abrir(Widget p) => Navigator.push(context, MaterialPageRoute(builder: (_) => p));
    final hoje = hojeIso();
    return Pagina(
      titulo: 'Contas a pagar e receber',
      corpo: AoMudar<ResumoContas>(
        carregar: () async => resumoContas(hoje),
        builder: (context, r) {
          Widget kpi(String t, double v, IconData i, Color c, VoidCallback? toque) =>
              Expanded(child: Kpi(t, moeda(v), icone: i, cor: c, onTap: toque));
          Widget titulo(String t) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
                child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              );
          Widget pessoas(List<(String, double)> l, Color cor) => Column(children: [
                for (final (nome, v) in l)
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.person_outline, color: cor),
                    title: Text(nome),
                    trailing: Text(moeda(v), style: TextStyle(fontWeight: FontWeight.w700, color: cor)),
                  ),
              ]);
          final positivo = r.saldo >= 0;
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(children: [
                kpi('Devo (contas)', r.aPagar, Icons.call_made, Colors.red, () => Nav.ir(secDespesas)),
                kpi('Tenho a receber', r.aReceber, Icons.call_received, Colors.green, () => Nav.ir(secReceitas)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
              child: Row(children: [
                kpi('Dívidas no banco', r.dividas, Icons.account_balance_outlined, const Color(0xFF6A1B9A),
                    podeVer(secDividas) ? () => Nav.ir(secDividas) : null),
                kpi(positivo ? 'Sobra no fim' : 'Falta no fim', r.saldo.abs(),
                    positivo ? Icons.thumb_up_alt_outlined : Icons.warning_amber, positivo ? Colors.green : Colors.red, null),
              ]),
            ),
            if (r.nAtrasadoPagar > 0)
              _Faixa(Icons.alarm, const Color(0xFFC62828), '${r.nAtrasadoPagar} despesa(s) atrasada(s): ${moeda(r.atrasadoPagar)}',
                  () => Nav.ir(secDespesas)),
            if (r.nAtrasadoReceber > 0)
              _Faixa(Icons.alarm, const Color(0xFFE65100),
                  '${r.nAtrasadoReceber} receita(s) atrasada(s) para cobrar: ${moeda(r.atrasadoReceber)}', () => Nav.ir(secReceitas)),
            if (r.proximaDivida != null)
              _Faixa(Icons.event, const Color(0xFF6A1B9A), 'Próxima parcela de dívida: ${br(r.proximaDivida)}',
                  () => Nav.ir(secDividas)),
            titulo('Próximos 30 dias'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                kpi('Vou pagar', r.pagar30, Icons.call_made, Colors.red, null),
                kpi('Vou receber', r.receber30, Icons.call_received, Colors.green, null),
              ]),
            ),
            if (r.proximas.isNotEmpty) titulo('Próximos vencimentos'),
            for (final c in r.proximas)
              ListTile(
                dense: true,
                leading: Icon(c['tipo'] == 'Receita' ? Icons.call_received : Icons.call_made,
                    color: c['tipo'] == 'Receita' ? Colors.green : Colors.red),
                title: Text(txt(c['descricao']).isEmpty ? txt(c['categoria']) : txt(c['descricao'])),
                subtitle: Text([
                  'Vence ${br(c['vencimento'])}',
                  if (atrasada(c, hoje)) 'ATRASADA',
                  if (txt(c['participante']).isNotEmpty) txt(c['participante']),
                ].join(' · ')),
                trailing: Text(moeda(c['valor'] as num?), style: const TextStyle(fontWeight: FontWeight.w700)),
                onTap: () => abrir(ContaFormPage(conta: c)),
              ),
            if (r.devo.isNotEmpty) ...[titulo('A quem devo mais'), pessoas(r.devo, Colors.red)],
            if (r.meDevem.isNotEmpty) ...[titulo('Quem me deve mais'), pessoas(r.meDevem, Colors.green)],
            titulo('Ir para'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                ActionChip(avatar: const Icon(Icons.payments_outlined), label: const Text(grupoDespesas), onPressed: () => Nav.ir(secDespesas)),
                ActionChip(avatar: const Icon(Icons.savings_outlined), label: const Text(grupoReceitas), onPressed: () => Nav.ir(secReceitas)),
                ActionChip(
                    avatar: const Icon(Icons.calendar_month), label: const Text('Calendário'), onPressed: () => abrir(const CalendarioContasPage())),
                ActionChip(
                    avatar: const Icon(Icons.account_balance), label: const Text('Saldos'), onPressed: () => abrir(const SaldosPage())),
              ]),
            ),
            if (r.aPagar == 0 && r.aReceber == 0 && r.dividas == 0)
              const Vazio('Nada em aberto. Lance em Despesas ou em Receitas.', icone: Icons.check_circle_outline),
          ]);
        },
      ),
    );
  }
}

// ======================= Despesas e Receitas =======================

/// Lista e lançamento de despesas ([tipo] 'Despesa') ou receitas ('Receita').
class ContasPage extends StatefulWidget {
  const ContasPage({super.key, this.tipo = 'Despesa'});
  final String tipo;

  @override
  State<ContasPage> createState() => _ContasPageState();
}

class _ContasPageState extends State<ContasPage> {
  final double? _arroba = arrobaDeReferencia();
  String filtro = 'todas'; // todas, aberto, pagas
  bool procurando = false; // busca, período e categoria à mostra
  bool get receita => widget.tipo == 'Receita';
  final busca = TextEditingController();
  String? categoria;
  String? grupo; // null = tudo; ver [grupoDaConta]
  String periodo = 'tudo'; // tudo, mes, mes_passado, ano
  final selecionadas = <int>{};
  final _mesesNaTela = {true: 6, false: 6}; // pagas e em aberto
  Set<int> _comAnexo = const {};
  StreamSubscription<Set<int>>? _anexos;

  @override
  void initState() {
    super.initState();
    // Gado comprado e vendido aparecem aqui sem precisar "trazer".
    sincronizarGadoNasContas().then((n) {
      if (n > 0 && mounted) setState(() {});
    }).ignore();
    // Quem não pode ver os anexos fica sem o clipe, sem erro na tela.
    _anexos = contasComAnexo().listen((x) {
      if (mounted) setState(() => _comAnexo = x);
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _anexos?.cancel();
    busca.dispose();
    super.dispose();
  }

  (String?, String?) _datas(String hoje) {
    final d = DateTime.parse(hoje);
    String m(DateTime x) => '${x.year}-${x.month.toString().padLeft(2, '0')}';
    return switch (periodo) {
      'mes' => ('${m(d)}-01', '${m(d)}-31'),
      'mes_passado' => ('${m(DateTime(d.year, d.month - 1))}-01', '${m(DateTime(d.year, d.month - 1))}-31'),
      'ano' => ('${d.year}-01-01', '${d.year}-12-31'),
      _ => (null, null),
    };
  }

  void _abrir(Widget p) => Navigator.push(context, MaterialPageRoute(builder: (_) => p));

  Future<void> _repetirUltimo() async {
    final todas = [...Db.registros('contas').where((c) => c['propriedade_id'] == Db.pid)]
      ..sort((a, b) => '${b['criado_em'] ?? b['id']}'.compareTo('${a['criado_em'] ?? a['id']}'));
    if (todas.isEmpty) {
      avisar(context, 'Ainda não há conta para repetir.');
      return;
    }
    _abrir(ContaFormPage(modelo: todas.first));
  }

  /// Avisa o que foi feito, com o botão de voltar atrás por alguns segundos.
  void _avisarComVolta(String msg, ComoEstava antes) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 8),
        persist: false,
        action: SnackBarAction(label: 'DESFAZER', textColor: const Color(0xFFFFD600), onPressed: () => voltarComoEstava(antes)),
      ));
  }

  Future<void> _pagarSelecionadas(List<Reg> escolhidas) async {
    if (escolhidas.any(contaTravada)) {
      avisar(context, 'Há conta de mês fechado na seleção. Reabra o mês em Ajustes das contas.');
      return;
    }
    final total = escolhidas.fold<double>(0, (s, c) => s + ((c['valor'] as num?)?.toDouble() ?? 0));
    if (!await confirmar(context, 'Dar baixa em ${escolhidas.length} conta(s)?', 'Total ${moeda(total)}, com a data de hoje.',
        ok: 'Dar baixa')) {
      return;
    }
    final antes = await darBaixaComVolta(escolhidas, hojeIso());
    if (!mounted) return;
    setState(selecionadas.clear);
    _avisarComVolta('${escolhidas.length} conta(s) baixada(s).', antes);
  }

  Future<void> _arrumarSelecionadas(List<Reg> escolhidas) async {
    final r = await showDialog<(String?, String?)>(
        context: context, builder: (_) => _ArrumarVarias(quantas: escolhidas.length, receita: receita));
    if (r == null || !mounted) return;
    final f = await arrumarContas(escolhidas, nome: r.$1, categoria: r.$2);
    if (!mounted) return;
    setState(selecionadas.clear);
    final msg = [
      f.mudou == 0 ? 'Nada mudou.' : '${f.mudou} lançamento(s) arrumado(s).',
      if (f.fechadas > 0) '${f.fechadas} de mês fechado ficou como estava.',
      if (f.nomeDeOutraTela > 0) 'O nome de ${f.nomeDeOutraTela} vem de outra tela: troque por lá.',
    ].join(' ');
    f.mudou == 0 ? avisar(context, msg) : _avisarComVolta(msg, f.antes);
  }

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    final largo = MediaQuery.sizeOf(context).width >= 1000;
    final cor = receita ? const Color(0xFF2E7D32) : const Color(0xFFC62828);
    return Pagina(
      titulo: receita ? grupoReceitas : grupoDespesas,
      acoes: [
        PopupMenuButton<String>(
          tooltip: 'Mais',
          onSelected: (v) => switch (v) {
            'conferir' => _abrir(const ConferirPagamentosPage()),
            'varias' => _abrir(const LancarVariasPage()),
            'repetir' => _repetirUltimo(),
            'pix' => lerComprovantePix(context),
            'calendario' => _abrir(const CalendarioContasPage()),
            'cartao' => _abrir(const FaturasPage()),
            'saldos' => _abrir(const SaldosPage()),
            'orcamento' => _abrir(const OrcamentoPage()),
            'atividade' => _abrir(const AtividadesPage()),
            'ajustes' => _abrir(const AjustesContasPage()),
            'exportar' => _abrir(const ExportacoesPage()),
            _ => null,
          },
          itemBuilder: (_) => [
            if (!receita)
              const PopupMenuItem(value: 'conferir', child: ListTile(leading: Icon(Icons.fact_check_outlined), title: Text('Pagamentos para conferir'))),
            ...const [
            PopupMenuItem(value: 'varias', child: ListTile(leading: Icon(Icons.playlist_add), title: Text('Lançar várias de uma vez'))),
            PopupMenuItem(value: 'repetir', child: ListTile(leading: Icon(Icons.replay), title: Text('Repetir o último lançamento'))),
            PopupMenuItem(value: 'pix', child: ListTile(leading: Icon(Icons.pix), title: Text('Ler comprovante do Pix'))),
            PopupMenuItem(value: 'calendario', child: ListTile(leading: Icon(Icons.calendar_month), title: Text('Calendário das contas'))),
            PopupMenuItem(value: 'cartao', child: ListTile(leading: Icon(Icons.credit_card), title: Text('Cartão de crédito'))),
            PopupMenuItem(value: 'saldos', child: ListTile(leading: Icon(Icons.account_balance), title: Text('Saldos e transferências'))),
            PopupMenuItem(value: 'orcamento', child: ListTile(leading: Icon(Icons.pie_chart_outline), title: Text('Orçamento do mês'))),
            PopupMenuItem(value: 'atividade', child: ListTile(leading: Icon(Icons.category_outlined), title: Text('Resultado por atividade'))),
            PopupMenuItem(value: 'ajustes', child: ListTile(leading: Icon(Icons.tune), title: Text('Categorias e fechar o mês'))),
            PopupMenuItem(value: 'exportar', child: ListTile(leading: Icon(Icons.ios_share), title: Text('Arquivos para o contador'))),
            ],
          ],
        ),
      ],
      // No celular o botão fica no alto, para não tampar a lista.
      fab: selecionadas.isNotEmpty || !largo
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              tooltip: receita ? 'Lançar recebimento' : 'Lançar pagamento',
              backgroundColor: cor,
              foregroundColor: Colors.white,
              onPressed: _lancar,
              icon: const Icon(Icons.add),
              label: Text(receita ? 'Lançar recebimento' : 'Lançar pagamento'),
            ),
      corpo: AoMudar<_DadosContas>(
        carregar: () async {
          final base = [
            if (filtro != 'pagas') ...contas(receita: receita, pagas: false),
            if (filtro != 'aberto') ...contas(receita: receita, pagas: true).reversed,
          ];
          final (de, ate) = _datas(hoje);
          double soma(Iterable<Reg> l) => l.fold(0.0, (s, c) => s + ((c['valor'] as num?)?.toDouble() ?? 0));
          final mes = hoje.substring(0, 7);
          bool doTipo(Reg c) => (c['tipo'] == 'Receita') == receita;
          final v = vencimentos(hoje);
          final venc = Vencimentos()
            ..atrasadas.addAll(v.atrasadas.where(doTipo))
            ..hoje.addAll(v.hoje.where(doTipo))
            ..amanha.addAll(v.amanha.where(doTipo));
          return _DadosContas(
            [
              for (final c in filtrarContas(base, texto: busca.text, categoria: categoria, de: de, ate: ate))
                if (grupo == null || grupoDaConta(c) == grupo) c,
            ],
            soma(contas(receita: receita, pagas: false)),
            soma(contas(receita: receita, pagas: true).where((c) => '${c['pago_em'] ?? ''}'.startsWith(mes))),
            venc,
            Db.ehDono ? contasParaAprovar().where(doTipo).toList() : const [],
            receita ? const [] : orcamentoDoMes(mes).where((l) => l.passou).toList(),
            receita || !Db.podeGravar('contas') ? 0 : pagamentosParaConferir().length,
            {for (final x in Db.registros('custos')) if (x['conta_id'] is int) x['conta_id'] as int},
          );
        },
        builder: (context, d) {
          final lista = d.lista;
          final abertas = [for (final c in lista) if (c['pago'] != true) c];
          final pagas = [for (final c in lista) if (c['pago'] == true) c];
          final cats = categoriasDe(receita);
          final totalLista = lista.fold<double>(0, (s, c) => s + ((c['valor'] as num?)?.toDouble() ?? 0));
          return Column(children: [
            // No celular, a barra de cima não tem espaço para o nome da tela.
            if (!largo)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 12, 0),
                child: Row(children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(receita ? grupoReceitas : grupoDespesas,
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: cor)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: receita ? 'Lançar recebimento' : 'Lançar pagamento',
                    child: Material(
                      color: cor,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _lancar,
                        child: const Padding(
                          padding: EdgeInsets.fromLTRB(10, 11, 16, 11),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.add, color: Colors.white),
                            SizedBox(width: 4),
                            Text('Lançar', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            Expanded(
              child: ListView(padding: EdgeInsets.only(bottom: largo ? 88 : 24), children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(children: [
                    Expanded(child: _Quadro(receita ? 'A receber' : 'A pagar', d.aberto, cor)),
                    const SizedBox(width: 10),
                    Expanded(child: _Quadro(receita ? 'Recebido no mês' : 'Pago no mês', d.noMes, const Color(0xFF455A64))),
                  ]),
                ),
                () {
                  final caixa = saldoEmCaixa();
                  return _Faixa(Icons.account_balance_wallet, caixa < 0 ? const Color(0xFFC62828) : const Color(0xFF1565C0),
                      'Saldo em Caixa: ${moeda(caixa)}', () => _abrir(const SaldosPage()));
                }(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(spacing: 10, children: [
                    if (receita)
                      Expanded(child: _Atalho('Quem me deve', Icons.call_received, const Color(0xFF00695C), () => _abrir(const QuemMeDevePage())))
                    else ...[
                      Expanded(child: _Atalho('Contas fixas do mês', Icons.event_repeat, const Color(0xFF5D4037), () => _abrir(const ContasFixasPage()))),
                      Expanded(child: _Atalho('Despesas sem nota', Icons.receipt_outlined, const Color(0xFFAD1457), () => _abrir(const DespesasSemNotaPage()))),
                    ],
                  ]),
                ),
                if (d.venc.total > 0)
                  _Faixa(
                    Icons.alarm,
                    const Color(0xFFC62828),
                    [
                      if (d.venc.atrasadas.isNotEmpty) '${d.venc.atrasadas.length} atrasada(s)',
                      if (d.venc.hoje.isNotEmpty) '${d.venc.hoje.length} vence(m) hoje',
                      if (d.venc.amanha.isNotEmpty) '${d.venc.amanha.length} amanhã',
                    ].join(' · '),
                    () => setState(() {
                      filtro = 'aberto';
                      periodo = 'tudo';
                    }),
                  ),
                if (d.aprovar.isNotEmpty)
                  _Faixa(Icons.how_to_reg, const Color(0xFF1565C0), '${d.aprovar.length} conta(s) esperando sua aprovação',
                      () => _abrir(const AprovarContasPage())),
                if (d.paraConferir > 0)
                  _Faixa(Icons.fact_check_outlined, const Color(0xFF6A1B9A), '${d.paraConferir} pagamento(s) para conferir',
                      () => _abrir(const ConferirPagamentosPage())),
                for (final o in d.orcamento)
                  _Faixa(Icons.pie_chart_outline, const Color(0xFFE65100),
                      '${o.categoria}: ${moeda(o.gasto)} de ${moeda(o.limite)} no mês', () => _abrir(const OrcamentoPage())),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 6, 2),
                  child: Row(children: [
                    Expanded(child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      const ButtonSegment(value: 'todas', label: Text('Todas')),
                      ButtonSegment(value: 'aberto', label: Text(receita ? 'A receber' : 'A pagar')),
                      ButtonSegment(value: 'pagas', label: Text(receita ? 'Recebidas' : 'Pagas')),
                    ],
                    selected: {filtro},
                    onSelectionChanged: (s) => setState(() {
                      filtro = s.first;
                      selecionadas.clear();
                    }),
                    )),
                    IconButton(
                      tooltip: procurando ? 'Fechar a busca' : 'Procurar e filtrar',
                      color: cor,
                      icon: Icon(procurando ? Icons.search_off : Icons.search),
                      onPressed: () => setState(() {
                        procurando = !procurando;
                        if (procurando) return;
                        // Fechada, a busca não pode continuar escondendo contas.
                        busca.clear();
                        categoria = null;
                        periodo = 'tudo';
                      }),
                    ),
                  ]),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: Row(spacing: 6, children: [
                    for (final (nome, icone, cor) in receita ? _gruposEntrada : _gruposSaida)
                      _BotaoGrupo(nome ?? 'Tudo', icone, cor, aceso: grupo == null || grupo == nome, marcado: grupo == nome,
                          onTap: () => setState(() {
                                grupo = nome;
                                selecionadas.clear();
                              })),
                  ]),
                ),
                if (procurando) Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: TextField(
                    controller: busca,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Procurar por nome, descrição ou valor',
                      isDense: true,
                      suffixIcon: busca.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(busca.clear),
                            ),
                    ),
                  ),
                ),
                if (procurando) SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(children: [
                    for (final (k, nome) in const [('tudo', 'Tudo'), ('mes', 'Este mês'), ('mes_passado', 'Mês passado'), ('ano', 'Este ano')])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(label: Text(nome), selected: periodo == k, onSelected: (_) => setState(() => periodo = k)),
                      ),
                    PopupMenuButton<String>(
                      tooltip: 'Categoria',
                      onSelected: (v) => setState(() => categoria = v == '' ? null : v),
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: '', child: Text('Todas as categorias')),
                        for (final c in cats) PopupMenuItem(value: c, child: Text(c)),
                      ],
                      child: Chip(
                        avatar: const Icon(Icons.filter_list, size: 18),
                        label: Text(categoria ?? 'Categoria'),
                        onDeleted: categoria == null ? null : () => setState(() => categoria = null),
                      ),
                    ),
                  ]),
                ),
                if (busca.text.isNotEmpty || categoria != null || grupo != null || periodo != 'tudo')
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                    child: Text('${lista.length} conta(s) · total ${moeda(totalLista)}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                if (lista.isEmpty)
                  Vazio(receita ? 'Nenhuma receita aqui.' : 'Nenhuma despesa aqui.',
                      icone: Icons.receipt_long_outlined,
                      botao: receita ? 'Lançar recebimento' : 'Lançar pagamento',
                      onBotao: _lancar),
                if (lista.length > 1 && selecionadas.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                    child: Text('Segure num lançamento para marcar vários e ${abertas.length > 1 ? 'dar baixa ou ' : ''}trocar o nome e a categoria.',
                        style: const TextStyle(fontSize: 13)),
                  ),
                if (abertas.isNotEmpty) _TituloLista(receita ? 'A receber' : 'A pagar', abertas.length, cor),
                ..._meses(abertas, hoje, d.noGado),
                if (pagas.isNotEmpty) _TituloLista(receita ? 'Recebidas' : 'Pagas', pagas.length, const Color(0xFF455A64)),
                ..._meses(pagas, hoje, d.noGado),
              ]),
            ),
            if (selecionadas.isNotEmpty) _barraDaSelecao(lista),
          ]);
        },
      ),
    );
  }

  Widget _barraDaSelecao(List<Reg> lista) {
    double soma(List<Reg> l) => l.fold(0, (s, c) => s + ((c['valor'] as num?)?.toDouble() ?? 0));
    final marcadas = [for (final c in lista) if (selecionadas.contains(c['id'])) c];
    final aPagar = [for (final c in marcadas) if (c['pago'] != true) c];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
              child: Text('${marcadas.length} marcado(s) · ${moeda(soma(marcadas))}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            if (marcadas.length < lista.length)
              TextButton(
                  onPressed: () => setState(() => selecionadas.addAll(lista.map((c) => c['id'] as int))), child: const Text('Todos')),
            TextButton(onPressed: () => setState(selecionadas.clear), child: const Text('Cancelar')),
          ]),
          Row(spacing: 8, children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6A1B9A), foregroundColor: Colors.white),
                icon: const Icon(Icons.edit_outlined),
                label: const FittedBox(child: Text('Nome e categoria')),
                onPressed: marcadas.isEmpty ? null : () => _arrumarSelecionadas(marcadas),
              ),
            ),
            if (aPagar.isNotEmpty)
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2E7D32), foregroundColor: Colors.white),
                  icon: const Icon(Icons.done_all),
                  label: FittedBox(child: Text('Dar baixa em ${aPagar.length}')),
                  onPressed: () => _pagarSelecionadas(aPagar),
                ),
              ),
          ]),
        ]),
      ),
    );
  }

  /// Funcionário e máquina são lançados na tela deles, que cuida da conta de
  /// cada um; o resto abre o lançamento comum.
  void _lancar() => switch (grupo) {
        'Funcionários' when podeVer(secFuncionarios) => Nav.ir(secFuncionarios),
        'Prestadores' when podeVer(secPrestadores) => Nav.ir(secPrestadores),
        'Máquinas' when podeVer(secMaquinas) => Nav.ir(secMaquinas),
        'Gado' when podeVer(secEntradas) => Nav.ir(secEntradas),
        'Gado vendido' when podeVer(secVendas) => Nav.ir(secVendas),
        'Arrendamento' when podeVer(secContratos) => Nav.ir(secContratos),
        'Casa' => _abrir(const ContaFormPage(categoria: categoriaCasa)),
        _ => _abrir(ContaFormPage(receita: receita)),
      };

  /// Abre o lançamento para alterar. O que nasceu em outra tela é corrigido
  /// lá: aqui, o valor e a data voltariam ao que está na venda ou na compra.
  Future<void> _alterar(Reg c) async {
    final fonte = c['auto'] == true ? _fonteDaConta(c) : null;
    if (fonte == null) return _abrir(ContaFormPage(conta: c));
    final (nome, icone, tela) = fonte;
    final r = await showModalBottomSheet<Widget>(
      context: context,
      showDragHandle: true,
      builder: (d) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: Icon(icone, color: const Color(0xFF1565C0)),
            title: Text('Alterar em $nome'),
            subtitle: const Text('Valor e data'),
            onTap: () => Navigator.pop(d, tela),
          ),
          ListTile(
            leading: const Icon(Icons.receipt_long_outlined, color: Color(0xFF6A1B9A)),
            title: const Text('Abrir a conta'),
            subtitle: const Text('Banco, nota, categoria e comprovante'),
            onTap: () => Navigator.pop(d, ContaFormPage(conta: c)),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Color(0xFFC62828)),
            title: const Text('Excluir lançamento', style: TextStyle(color: Color(0xFFC62828))),
            subtitle: const Text('Lançado errado? Tire daqui e do caixa'),
            onTap: () {
              Navigator.pop(d);
              excluirLancamento(context, c);
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (r != null && mounted) _abrir(r);
  }

  /// Um cartão por mês, como no Saldo em Caixa. Pagas: o mais novo vem aberto.
  /// Em aberto: vêm abertos o primeiro e os que já venceram ou vencem neste mês.
  /// Na busca vêm todos abertos, para o que foi achado ficar à vista.
  List<Widget> _meses(List<Reg> lista, String hoje, Set<int> noGado) {
    if (lista.isEmpty) return const [];
    final pagas = lista.first['pago'] == true;
    final buscando = busca.text.isNotEmpty || categoria != null || periodo != 'tudo';
    final meses = contasPorMes(lista);
    final limite = buscando ? meses.length : _mesesNaTela[pagas]!;
    return [
      for (final (i, m) in meses.take(limite).indexed)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: CartaoDoMes(
            '${widget.tipo}-${pagas ? 'pagas' : 'aberto'}-${m.mes}${buscando ? '-busca' : ''}',
            nome: m.nome,
            aberto: buscando || i == 0 || (!pagas && m.mes.compareTo(hoje.substring(0, 7)) <= 0),
            resumo: Text(
                '${pagas ? (receita ? 'Recebido' : 'Pago') : (receita ? 'A receber' : 'A pagar')} ${moeda(m.total)}'
                ' · ${m.contas.length} ${m.contas.length == 1 ? 'lançamento' : 'lançamentos'}',
                style: CartaoDoMes.forte.copyWith(color: receita ? Colors.green[800] : Colors.red[800])),
            itens: [
              // Com filtro, o resumo não seria o do mês inteiro.
              if (pagas && !buscando && grupo == null) _resumoDoMes(m, meses, hoje),
              for (final c in m.contas) _itemConta(c, hoje, noGado),
            ],
          ),
        ),
      if (meses.length > limite)
        TextButton.icon(
          icon: const Icon(Icons.expand_more),
          label: Text(pagas ? 'Ver meses mais antigos' : 'Ver os próximos meses'),
          onPressed: () => setState(() => _mesesNaTela[pagas] = limite + 12),
        ),
    ];
  }

  /// Cada categoria do mês, a diferença para o mês anterior e o envio pelo WhatsApp.
  Widget _resumoDoMes(MesDeContas m, List<MesDeContas> meses, String hoje) {
    final anterior = m.mes.isEmpty ? null : meses.where((x) => x.mes == mesMais(m.mes, -1)).firstOrNull;
    final cats = m.categorias;
    final frase = m.mes.isEmpty ? null : comparadoComAnterior(m, anterior, hoje);
    // A casa da fazenda aparece mesmo zerada, para a pessoa saber que a categoria existe.
    final casaZerada = !receita && grupo == null && busca.text.trim().isEmpty && m.contas.any((c) => c['pago'] == true) &&
        cats.every((x) => x.$1 != categoriaCasa);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFCFD8DC)))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
        for (final (nome, valor) in [...cats, if (casaZerada) (categoriaCasa, 0.0)])
          Row(spacing: 8, children: [
            Icon(visualCategoria(nome).$1, size: 20, color: visualCategoria(nome).$2),
            Expanded(child: Text(nome.split(' (').first, maxLines: 1, overflow: TextOverflow.ellipsis)),
            Text(moeda(valor), style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        Row(spacing: 8, children: [
          Expanded(child: frase == null ? const SizedBox.shrink() : Text(frase, style: CartaoDoMes.forte.copyWith(color: CartaoDoMes.azul))),
          if (m.mes.isNotEmpty)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF128C7E),
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              icon: const Icon(Icons.chat_outlined, size: 18),
              label: const Text('WhatsApp'),
              onPressed: () => launchUrl(
                  Uri.parse('https://wa.me/?text=${Uri.encodeComponent(textoDoMes(m, receita: receita, fazenda: nomeFazenda(), hoje: hoje, anterior: anterior))}'),
                  mode: LaunchMode.externalApplication),
            ),
        ]),
      ]),
    );
  }

  Widget _itemConta(Reg c, String hoje, Set<int> noGado) {
    final id = c['id'] as int;
    final receita = c['tipo'] == 'Receita';
    final marcando = selecionadas.isNotEmpty;
    return ListTile(
      selected: selecionadas.contains(id),
      leading: () {
        final (icone, cor) = _visualDaConta(c);
        return Icon(icone, color: cor);
      }(),
      title: Text(txt(c['descricao']).isEmpty ? txt(c['categoria']) : txt(c['descricao'])),
      subtitle: Text([
        c['pago'] == true ? '${receita ? 'Recebido' : 'Pago'} em ${br(c['pago_em'])}' : 'Vence ${br(c['vencimento'])}',
        if (atrasada(c, hoje)) 'ATRASADA',
        if (txt(c['participante']).isNotEmpty) txt(c['participante']),
        if (!receita && txt(c['origem']).isEmpty && c['pessoal'] != true) noGado.contains(id) ? atividadeGado : atividadeDa(c),
        if (c['recorrente'] == true) 'todo mês',
        if (c['aprovar'] == true) 'aguardando aprovação',
        if (c['retirada'] == true) 'retirada' else if (c['pessoal'] == true) 'pessoal',
        if (c['entre_fazendas'] != null) 'entre fazendas',
        if (c['conferido'] == true) 'conferida',
        for (final e in etiquetasDa(c)) '#$e',
        if (emArrobas(c['valor'] as num?, arroba: _arroba) case final a? when a >= 0.1) '≈ ${num1(a)} @',
      ].join(' · ')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (_comAnexo.contains(id))
          const Padding(
            padding: EdgeInsets.only(right: 4),
            child: Icon(Icons.attach_file, size: 18, color: Color(0xFF1565C0), semanticLabel: 'Tem nota ou comprovante'),
          ),
        Text(moeda(c['valor'] as num?), style: const TextStyle(fontWeight: FontWeight.w700)),
        if (c['pago'] == true && !marcando)
          const Icon(Icons.chevron_right, color: Colors.grey)
        else Checkbox(
          value: marcando ? selecionadas.contains(id) : c['pago'] == true,
          onChanged: contaTravada(c)
              ? null
              : (v) async {
                  if (marcando) {
                    setState(() => v == true ? selecionadas.add(id) : selecionadas.remove(id));
                    return;
                  }
                  final antes = await darBaixaComVolta([c], hoje);
                  if (mounted) _avisarComVolta('${receita ? 'Recebido' : 'Pago'} hoje: ${moeda(c['valor'] as num?)}.', antes);
                },
        ),
      ]),
      onLongPress: contaTravada(c) ? null : () => setState(() => selecionadas.add(id)),
      onTap: marcando
          ? () => setState(() => selecionadas.contains(id) ? selecionadas.remove(id) : selecionadas.add(id))
          : () => _alterar(c),
    );
  }
}

/// A tela em que a conta automática foi lançada: nome, ícone e o que abrir.
/// Null se o lançamento não existe mais ou a pessoa não vê aquela tela.
(String, IconData, Widget)? _fonteDaConta(Reg c) {
  final partes = txt(c['origem']).split(':');
  final id = partes.length < 2 ? null : int.tryParse(partes[1]);
  if (id == null) return null;
  if (partes[0] == 'saida') {
    final s = Db.registro('saidas', id);
    return s == null || !podeVer(secVendas) ? null : ('Gado vendido', Icons.pets, SaidaFormPage(editar: s));
  }
  if (partes[0] == 'entrada') {
    final e = Db.registro('entradas', id);
    return e == null || !podeVer(secEntradas) ? null : ('Gado comprado', Icons.pets, EntradaFormPage(editar: e));
  }
  final custo = custoDaConta(c);
  if (custo == null) return null;
  bool doCusto(Reg x) => x['custo_id'] == custo['id'];
  final f = Db.registros('pagamentos_func').where(doCusto).firstOrNull?['funcionario_id'];
  if (f is int) {
    if (!podeVer(secFuncionarios)) return null;
    final ficha = Db.registro('funcionarios', f);
    return ficha != null && ehPrestador(ficha)
        ? ('Prestadores', Icons.handyman_outlined, FuncionarioPage(id: f))
        : ('Funcionários', Icons.badge_outlined, FuncionarioPage(id: f));
  }
  final m = Db.registros('manutencoes').where(doCusto).firstOrNull?['maquina_id'];
  if (m is int) return !podeVer(secMaquinas) ? null : ('Máquinas', Icons.agriculture_outlined, MaquinaPage(id: m));
  return ('Custos', Icons.attach_money, CustoFormPage(custo: custo));
}

/// Apaga a despesa ou receita [c], perguntando antes. O que nasceu em outra
/// tela é apagado também lá; senão o lançamento voltaria sozinho para o caixa.
/// Devolve se apagou.
Future<bool> excluirLancamento(BuildContext context, Reg c) async {
  if (contaTravada(c)) {
    avisar(context, 'Este mês já foi fechado.');
    return false;
  }
  final partes = txt(c['origem']).split(':');
  final fonte = partes.length < 2 ? null : int.tryParse(partes[1]);
  if (fonte != null && (partes[0] == 'saida' || partes[0] == 'entrada')) {
    final venda = partes[0] == 'saida';
    final tabela = venda ? 'saidas' : 'entradas';
    final gado = Db.registro(tabela, fonte);
    // Uma parcela pode sair sozinha, enquanto sobrar outra da mesma venda.
    final volta = c['auto'] == true || !Db.registros('contas').any((x) => x['id'] != c['id'] && x['origem'] == c['origem']);
    if (gado != null && volta) {
      if (gado[venda ? 'interna_para' : 'interna_de'] != null) {
        avisar(context, 'É gado passado entre as suas fazendas: não dá para excluir por aqui.');
        return false;
      }
      if (!Db.podeGravar(tabela) || !Db.podeGravar('animais')) {
        avisar(context, 'Vem de ${venda ? 'Gado vendido' : 'Gado comprado'}: só quem mexe no gado pode excluir.');
        return false;
      }
      return venda ? excluirVenda(context, gado, comContas: true) : excluirCompra(context, gado, comContas: true);
    }
  }

  final id = c['id'] as int;
  final custo = custoDaConta(c);
  if (custo != null && Db.podeGravar('custos')) {
    bool doCusto(Reg x) => x['custo_id'] == custo['id'];
    final pagamento = Db.registros('pagamentos_func').where(doCusto).firstOrNull;
    final manutencao = Db.registros('manutencoes').where(doCusto).firstOrNull;
    final onde = pagamento != null ? (pagamentoDePrestador(pagamento) ? 'Prestadores de Serviço' : 'Funcionários') : manutencao != null ? 'Máquinas' : 'Custos';
    final r = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Excluir lançamento?'),
        content: Text('Ele também está em $onde.\n\n'
            '"Excluir dos dois" serve para o que foi lançado errado.\n\n'
            '"Só do caixa" serve para o que está repetido: continua em $onde.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(d, 'caixa'), child: const Text('Só do caixa')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC62828), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(d, 'tudo'),
            child: const Text('Excluir dos dois'),
          ),
        ],
      ),
    );
    if (r == null) return false;
    // Primeiro a origem: assim a conta não é criada de novo no meio do caminho.
    if (r == 'caixa') {
      await deixarForaDoCaixa([c]);
    } else if (pagamento != null) {
      await excluirPagamento(pagamento);
    } else if (manutencao != null) {
      await excluirManutencao(manutencao);
    } else {
      await Db.excluir('custos', custo['id'] as int);
    }
    await Db.excluir('contas', id);
    return true;
  }

  final resto = restoDaSerie(c);
  var todas = false;
  if (resto.isNotEmpty) {
    final r = await showDialog<int>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Excluir conta?'),
        content: Text('Ela faz parte de uma série com mais ${resto.length} conta(s) em aberto depois desta.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(d, 1), child: const Text('Só esta')),
          FilledButton(onPressed: () => Navigator.pop(d, 2), child: const Text('Esta e as próximas')),
        ],
      ),
    );
    if (r == null) return false;
    todas = r == 2;
  } else if (!await confirmar(context, 'Excluir conta?', 'Ela sai também do livro caixa.', ok: 'Excluir', lixeira: true)) {
    return false;
  }
  for (final x in [c, if (todas) ...resto]) {
    await ligarCustos(x['id'] as int, {...x, 'tipo': 'Receita'}, const []); // apaga os custos ligados
    await deixarForaDoCaixa([x]); // sem poder mexer nos custos, ao menos não volta sozinha
    await Db.excluir('contas', x['id'] as int);
  }
  return true;
}

/// Nome e categoria para pôr em vários lançamentos. Devolve null no Cancelar;
/// o campo que ficou vazio não muda.
class _ArrumarVarias extends StatefulWidget {
  const _ArrumarVarias({required this.quantas, required this.receita});
  final int quantas;
  final bool receita;

  @override
  State<_ArrumarVarias> createState() => _ArrumarVariasState();
}

class _ArrumarVariasState extends State<_ArrumarVarias> {
  String nome = '';
  String? categoria;

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: Text('Arrumar ${widget.quantas} lançamento(s)'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
          const Text('O que ficar vazio não muda.'),
          Autocomplete<String>(
            optionsBuilder: (t) {
              final q = t.text.trim().toLowerCase();
              return q.length < 2 ? const <String>[] : participantesConhecidos().where((p) => p.toLowerCase().contains(q)).take(6);
            },
            onSelected: (p) => setState(() => nome = p),
            fieldViewBuilder: (context, ctl, foco, _) => TextField(
              controller: ctl,
              focusNode: foco,
              textCapitalization: TextCapitalization.words,
              onChanged: (x) => setState(() => nome = x),
              decoration: InputDecoration(labelText: widget.receita ? 'De quem' : 'Para quem'),
            ),
          ),
          DropdownButtonFormField<String?>(
            initialValue: categoria,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Categoria'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Não mudar')),
              for (final c in categoriasDe(widget.receita)) DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => categoria = v),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(
            onPressed: nome.trim().isEmpty && categoria == null ? null : () => Navigator.pop(context, (nulo(nome), categoria)),
            child: const Text('Trocar'),
          ),
        ],
      );
}

/// Botão colorido para uma tela que ajuda nesta lista.
class _Atalho extends StatelessWidget {
  const _Atalho(this.nome, this.icone, this.cor, this.onTap);
  final String nome;
  final IconData icone;
  final Color cor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: cor,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 6, children: [
              Icon(icone, color: Colors.white, size: 20),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(nome, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ),
        ),
      );
}

class _TituloLista extends StatelessWidget {
  const _TituloLista(this.nome, this.quantas, this.cor);
  final String nome;
  final int quantas;
  final Color cor;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Text('$nome ($quantas)', style: TextStyle(color: cor, fontWeight: FontWeight.w800, fontSize: 16)),
      );
}

class _DadosContas {
  _DadosContas(this.lista, this.aberto, this.noMes, this.venc, this.aprovar, this.orcamento, this.paraConferir, this.noGado);
  final List<Reg> lista;
  final double aberto, noMes;
  final Vencimentos venc;
  final List<Reg> aprovar;
  final List<LinhaOrcamento> orcamento;

  /// Pagamentos de outras telas que esperam conferência.
  final int paraConferir;

  /// Contas divididas no custo do gado.
  final Set<int> noGado;
}

/// Botões de tipo no alto da tela (os nomes são os de [grupoDaConta]).
const _gruposSaida = <(String?, IconData, Color)>[
  (null, Icons.list, Color(0xFF37474F)),
  ('Contas', Icons.receipt_long_outlined, Color(0xFFC62828)),
  ('Casa', Icons.cottage_outlined, Color(0xFF3949AB)),
  ('Funcionários', Icons.badge_outlined, Color(0xFF1565C0)),
  ('Prestadores', Icons.handyman_outlined, Color(0xFF00838F)),
  ('Máquinas', Icons.agriculture_outlined, Color(0xFFE65100)),
  ('Gado', Icons.pets, Color(0xFF6D4C41)),
];
const _gruposEntrada = <(String?, IconData, Color)>[
  (null, Icons.list, Color(0xFF37474F)),
  ('Gado vendido', Icons.pets, Color(0xFF6D4C41)),
  ('Arrendamento', Icons.handshake_outlined, Color(0xFF6A1B9A)),
  ('Outros', Icons.more_horiz, Color(0xFF1565C0)),
];

(IconData, Color) _visualDaConta(Reg c) {
  if (c['pessoal'] == true) return (Icons.home_outlined, const Color(0xFF5D4037));
  if (c['cartao'] != null) return (Icons.credit_card, const Color(0xFF455A64));
  final g = grupoDaConta(c);
  if (g == 'Contas') return visualCategoria(txt(c['categoria']));
  final (_, icone, cor) = [..._gruposSaida, ..._gruposEntrada].firstWhere((x) => x.$1 == g);
  return (icone, cor);
}

class _BotaoGrupo extends StatelessWidget {
  const _BotaoGrupo(this.nome, this.icone, this.cor, {required this.aceso, required this.marcado, required this.onTap});
  final String nome;
  final IconData icone;
  final Color cor;
  final bool aceso, marcado;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final frente = aceso ? Colors.white : cor;
    return Semantics(
      button: true,
      selected: marcado,
      child: Material(
        color: aceso ? cor : cor.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 14, 9),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icone, size: 18, color: frente),
              const SizedBox(width: 6),
              Text(nome, style: TextStyle(color: frente, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Total com a faixa colorida do lado.
class _Quadro extends StatelessWidget {
  const _Quadro(this.titulo, this.valor, this.cor);
  final String titulo;
  final double valor;
  final Color cor;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(
            color: Theme.of(context).cardTheme.color,
            border: Border(left: BorderSide(color: cor, width: 5)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(moeda(valor), style: TextStyle(color: cor, fontSize: 20, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      );
}

/// Etiquetas livres da conta ("reforma do curral", "safra 26/27").
class _CampoEtiquetas extends StatelessWidget {
  const _CampoEtiquetas(this.etiquetas, this.mudou);
  final Set<String> etiquetas;
  final VoidCallback mudou;

  Future<void> _nova(BuildContext context) async {
    final ctl = TextEditingController();
    final usadas = etiquetasUsadas().where((e) => !etiquetas.contains(e)).take(8).toList();
    final nome = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Etiqueta'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: ctl,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Ex.: reforma do curral, safra 26/27'),
            onSubmitted: (v) => Navigator.pop(d, v),
          ),
          if (usadas.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final e in usadas) ActionChip(label: Text(e), onPressed: () => Navigator.pop(d, e)),
            ]),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, ctl.text), child: const Text('Pôr')),
        ],
      ),
    );
    ctl.dispose();
    final n = nome?.trim() ?? '';
    if (n.isNotEmpty) {
      etiquetas.add(n);
      mudou();
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const Text('Etiquetas:'),
          for (final e in etiquetas)
            InputChip(
              label: Text(e),
              onDeleted: () {
                etiquetas.remove(e);
                mudou();
              },
            ),
          ActionChip(avatar: const Icon(Icons.sell_outlined, size: 18), label: const Text('Pôr etiqueta'), onPressed: () => _nova(context)),
        ]),
      );
}

class _Faixa extends StatelessWidget {
  const _Faixa(this.icone, this.cor, this.texto, this.onTap);
  final IconData icone;
  final Color cor;
  final String texto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Material(
          color: cor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                Icon(icone, color: cor),
                const SizedBox(width: 10),
                Expanded(child: Text(texto, style: TextStyle(color: cor, fontWeight: FontWeight.w600))),
                Icon(Icons.chevron_right, color: cor),
              ]),
            ),
          ),
        ),
      );
}

/// Ícone e cor de cada categoria nos botões grandes do lançamento rápido.
(IconData, Color) visualCategoria(String c) => switch (iconesCategoria[c]) {
      'boi' => (Icons.pets, const Color(0xFF6D4C41)),
      'racao' => (Icons.grain, const Color(0xFF8D6E00)),
      'remedio' => (Icons.vaccines, const Color(0xFF00838F)),
      'semen' => (Icons.science_outlined, const Color(0xFFAD1457)),
      'pessoas' => (Icons.groups, const Color(0xFF1565C0)),
      'prestador' => (Icons.handyman_outlined, const Color(0xFF00838F)),
      'bomba' => (Icons.local_gas_station, const Color(0xFFE65100)),
      'pasto' => (Icons.grass, const Color(0xFF2E7D32)),
      'frete' => (Icons.local_shipping_outlined, const Color(0xFFAD1457)),
      'casa' => (Icons.home_work_outlined, const Color(0xFF5D4037)),
      'moradia' => (Icons.cottage_outlined, const Color(0xFF3949AB)),
      'imposto' => (Icons.account_balance, const Color(0xFF455A64)),
      'trator' => (Icons.agriculture, const Color(0xFF558B2F)),
      'vale' => (Icons.payments_outlined, const Color(0xFF6A1B9A)),
      'leite' => (Icons.water_drop_outlined, const Color(0xFF0277BD)),
      'loja' => (Icons.storefront, const Color(0xFF00695C)),
      _ => (Icons.label_outline, const Color(0xFF546E7A)),
    };

class ContaFormPage extends StatefulWidget {
  const ContaFormPage({super.key, this.conta, this.receita = false, this.categoria, this.modelo, this.rascunho, this.textoSalvar = 'Pronto'});
  final Reg? conta;
  final bool receita;

  /// Já escolhida numa conta nova.
  final String? categoria;

  /// Conta usada como modelo (duplicar ou repetir o último lançamento).
  final Reg? modelo;

  /// Despesa lida da foto ou do WhatsApp, ainda não lançada: a ficha abre
  /// preenchida e devolve a [FichaConta] corrigida, sem gravar.
  final FichaConta? rascunho;

  /// Botão de baixo quando há [rascunho].
  final String textoSalvar;

  @override
  State<ContaFormPage> createState() => _ContaFormPageState();
}

class _ContaFormPageState extends State<ContaFormPage> {
  late final c = widget.conta;
  late final f = widget.rascunho;

  /// O que está sendo corrigido: conta já gravada ou rascunho.
  late final Reg? e = c ?? f?.dados;
  late final Reg? m = e ?? widget.modelo;
  late bool receita = m == null ? widget.receita : m!['tipo'] == 'Receita';
  late String? categoria = m?['categoria'] as String? ?? widget.categoria;
  late bool categoriaEscolhida = f != null || widget.categoria != null;
  String? sugerida;
  late final descricao = TextEditingController(text: txt(m?['descricao']));
  late final valor = TextEditingController(text: m?['valor'] is num ? numeroBr((m!['valor'] as num).toDouble(), casas: 2) : '');
  late final participante = TextEditingController(text: txt(m?['participante']));
  late final doc = TextEditingController(text: txt(m?['participante_doc']));
  late final numDoc = TextEditingController(text: txt(e?['num_doc']));
  late final vezes = TextEditingController(text: '${f == null || f!.repetir == 'uma' ? 12 : f!.vezes}');
  late String vencimento = (e?['vencimento'] as String?) ?? hojeIso();
  late bool pago = e?['pago'] == true;
  late String? pagoEm = e?['pago_em'] as String?;
  late int tipoDoc = (m?['tipo_doc'] as int?) ?? 1;
  late String atividade = !receita && (todoGado || lotes.isNotEmpty) ? atividadeGado : atividadeDa(m ?? const {});
  late bool pessoal = f?.pessoal ?? m?['pessoal'] == true;
  late final etiquetas = <String>{...etiquetasDa(m ?? const {})};
  late String? cartao = m?['cartao'] as String?;
  late String dataCompra = (e?['data_compra'] as String?) ?? hojeIso();
  late final Set<int> lotes = {
    ...?f?.lotes,
    for (final x in Db.registros('custos'))
      if (c != null && x['conta_id'] == c!['id'] && x['lote_id'] is int) x['lote_id'] as int,
  };
  /// Custo de todo o rebanho, sem escolher lote.
  late bool todoGado = f?.todoGado ??
      (c != null && Db.registros('custos').any((x) => x['conta_id'] == c!['id'] && x['lote_id'] == null));
  late String repetir = f?.repetir ?? 'uma'; // uma, mes, parcelas
  late bool descontarVale = f?.descontarVale ?? false;
  late String? boleto = f?.dados['boleto'] as String?;
  // Banco apagado nos dados do LCDPR volta para dinheiro (senão o LCDPR sai com conta inexistente).
  late int contaBanco = () {
    final b = (m?['conta_banco'] as int?) ?? 0;
    return contasBancarias().any((x) => x['codigo'] == b) ? b : 0;
  }();

  /// O participante no cadastro, ou a inclusão que vai junto (só em conta nova).
  late Cadastrado? cadastrado = f != null ? f!.cadastrado : acharNoCadastro(participante.text, exato: true);
  late NovoCadastro? novoCadastro = f != null || c != null || cadastrado != null
      ? f?.novoCadastro
      : sugerirCadastro(participante.text, documento: doc.text, receita: receita, texto: _textoCadastro);

  /// A categoria também diz quem recebe: na conta da casa é a companhia ou a diarista.
  String get _textoCadastro => categoria == categoriaCasa ? '$categoriaCasa ${descricao.text}' : descricao.text;

  /// A pessoa tocou em Fornecedor, Funcionário...: a descrição não troca mais.
  bool cadastroEscolhido = false;

  void _buscarCadastro() {
    if (c != null) return;
    cadastrado = acharNoCadastro(participante.text, exato: true);
    novoCadastro = cadastrado != null ? null : sugerirCadastro(participante.text, documento: doc.text, receita: receita, texto: _textoCadastro);
    cadastroEscolhido = false;
    final d = txt(cadastrado?.documento);
    if (d.isNotEmpty && doc.text.trim().isEmpty) doc.text = d;
  }

  /// A categoria mudou: revê a inclusão que a pessoa ainda não escolheu.
  void _acertarCadastro() {
    if (novoCadastro != null && f == null && !cadastroEscolhido) _buscarCadastro();
  }

  void _itemDaCasa(String item) => setState(() {
        descricao.text = item;
        _acertarCadastro();
      });

  /// Muda quando o nome vem dos botões, para o campo mostrar.
  int _nomeEscolhido = 0;

  /// Funcionários ou prestadores para escolher com um toque, conforme a categoria.
  List<String> get _pessoasParaEscolher {
    if (receita || const {cadFuncionario, cadPrestador}.contains(cadastrado?.tipo)) return const [];
    final pessoas = switch (categoria) {
      'Mão de obra' => funcionarios(soAtivos: true),
      vinculoPrestador => prestadores(soAtivos: true),
      'Frete' => [for (final p in prestadores(soAtivos: true)) if (p['funcao'] == 'Fretista') p],
      'Vale / adiantamento' => pessoasDaFazenda(soAtivos: true),
      categoriaCasa => [for (final p in prestadores(soAtivos: true)) if (p['funcao'] == servicoLimpeza) p],
      _ => const <Reg>[],
    };
    return [for (final f in pessoas) txt(f['nome'])];
  }

  bool get travada => contaTravada(c);

  @override
  void dispose() {
    for (final x in [descricao, valor, participante, doc, numDoc, vezes]) {
      x.dispose();
    }
    super.dispose();
  }

  void _sugerir() {
    if (categoriaEscolhida) return;
    // Pagamento a funcionário é mão de obra, e a prestador é Prestador de
    // Serviço, se o texto não disser outra coisa.
    final s = categoriaSugerida(descricao.text, receita: receita, participante: participante.text) ??
        (c == null && !receita ? categoriaDeQuemRecebe(cadastrado, novoCadastro) : null);
    if (s != null && s != categoria || s == null && const {'Mão de obra', vinculoPrestador, 'Frete'}.contains(sugerida)) {
      setState(() {
        categoria = s;
        sugerida = s;
        _acertarCadastro();
      });
    }
  }

  void _completarDoFornecedor(String nome) {
    final u = ultimoDo(nome);
    if (u == null) return;
    setState(() {
      if (doc.text.trim().isEmpty && txt(u['participante_doc']).isNotEmpty) doc.text = txt(u['participante_doc']);
      if (!categoriaEscolhida && categoriasDe(receita).contains(u['categoria'])) {
        categoria = categoriaDoParticipante(u['categoria'] as String, nome);
        sugerida = categoria;
      }
      if (valor.text.trim().isEmpty && u['valor'] is num) valor.text = numeroBr((u['valor'] as num).toDouble(), casas: 2);
      if (txt(u['atividade']).isNotEmpty) atividade = atividadeDa(u);
      if (c == null && lotes.isEmpty && !receita) todoGado = ultimaFoiDoGado(nome) ?? todoGado;
      if (todoGado) atividade = atividadeGado;
    });
  }

  Future<void> _lerBoleto() async {
    final ctl = TextEditingController();
    final lido = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Ler boleto'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Cole a linha digitável (os números do boleto) ou leia o código de barras com a câmera.'),
          const SizedBox(height: 8),
          TextField(controller: ctl, keyboardType: TextInputType.number, maxLines: 2,
              decoration: const InputDecoration(labelText: 'Linha digitável')),
        ]),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Câmera'),
            onPressed: () async {
              final cod = await lerCodigoBarras();
              if (d.mounted) Navigator.pop(d, cod);
            },
          ),
          FilledButton(onPressed: () => Navigator.pop(d, ctl.text), child: const Text('Ler')),
        ],
      ),
    );
    ctl.dispose();
    if (lido == null || !mounted) return;
    final b = lerBoleto(lido);
    if (b == null) {
      avisar(context, 'Não reconheci o boleto. Confira se copiou todos os números.');
      return;
    }
    setState(() {
      receita = false;
      boleto = b.codigo;
      if (b.valor != null) valor.text = numeroBr(b.valor!, casas: 2);
      if (b.vencimento != null) vencimento = b.vencimento!;
      tipoDoc = 2;
    });
    avisar(context, [
      'Boleto lido',
      if (b.valor != null) moeda(b.valor),
      if (b.vencimento != null) 'vence ${br(b.vencimento)}',
    ].join(' · '));
  }

  Future<void> _darBaixa() async {
    final previsto = (c!['valor'] as num).toDouble();
    final ctl = TextEditingController(text: numeroBr(previsto, casas: 2));
    var data = hojeIso();
    var parcial = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) {
          final v = lerNumero(ctl.text) ?? 0;
          final dif = v - previsto;
          return AlertDialog(
            title: Text(receita ? 'Receber' : 'Pagar'),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Previsto: ${moeda(previsto)}'),
              const SizedBox(height: 8),
              TextField(
                controller: ctl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: receita ? 'Valor recebido' : 'Valor pago', prefixText: r'R$ '),
                onChanged: (_) => set(() {}),
              ),
              const SizedBox(height: 8),
              DateField(label: 'Data', value: data, obrigatorio: true, onChanged: (x) => set(() => data = x!)),
              if (dif > 0.004) Text('Juros ou multa de ${moeda(dif)}', style: const TextStyle(color: Colors.red)),
              if (dif < -0.004) ...[
                const SizedBox(height: 6),
                RadioGroup<bool>(
                  groupValue: parcial,
                  onChanged: (x) => set(() => parcial = x ?? false),
                  child: Column(children: [
                    RadioListTile<bool>(
                        dense: true, contentPadding: EdgeInsets.zero, value: false, title: Text('Desconto de ${moeda(-dif)}')),
                    RadioListTile<bool>(
                        dense: true, contentPadding: EdgeInsets.zero, value: true, title: Text('Pagamento parcial: ${moeda(-dif)} fica em aberto')),
                  ]),
                ),
              ],
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
              FilledButton(onPressed: v > 0 ? () => Navigator.pop(d, true) : null, child: const Text('Dar baixa')),
            ],
          );
        },
      ),
    );
    final pagoV = lerNumero(ctl.text);
    ctl.dispose();
    if (ok != true || pagoV == null || !mounted) return;
    await pagarComAjuste(c!, pago: pagoV, data: data, restoAberto: parcial);
    if (mounted) Navigator.pop(context, true);
  }

  /// Fora do gado, a despesa não vai para lote nenhum.
  bool get _noGado => atividade == atividadeGado;

  Future<void> salvar() async {
    if (travada) {
      avisar(context, 'Este mês já foi fechado. Reabra em Categorias e fechar o mês.');
      return;
    }
    final v = lerNumero(valor.text);
    if (v == null || v <= 0) {
      avisar(context, 'Informe o valor.');
      return;
    }
    final cart = cartoes().where((x) => x['nome'] == cartao).firstOrNull;
    final venc = cart != null ? vencimentoNoCartao(cart, dataCompra) : vencimento;
    if (noMesFechado(pago ? (pagoEm ?? hojeIso()) : venc)) {
      avisar(context, 'A data cai num mês já fechado. Escolha outra data ou reabra o mês.');
      return;
    }
    final dados = <String, Object?>{
      'tipo': receita ? 'Receita' : 'Despesa',
      'categoria': categoria ?? categoriasDe(receita).last,
      'descricao': nulo(descricao.text),
      'valor': v,
      'vencimento': venc,
      'pago': cart != null ? false : pago,
      'pago_em': cart == null && pago ? (pagoEm ?? hojeIso()) : null,
      'participante': nulo(participante.text),
      'participante_doc': nulo(doc.text),
      'num_doc': nulo(numDoc.text),
      'tipo_doc': tipoDoc,
      'conta_banco': contaBanco,
      'atividade': atividade == 'Geral' ? null : atividade,
      // Retirada do produtor é sempre "da casa": sai do caixa, fica fora do resultado.
      'pessoal': pessoal || categoria == categoriaRetirada ? true : null,
      'retirada': categoria == categoriaRetirada ? true : null,
      'etiquetas': etiquetas.isEmpty ? null : etiquetas.toList(),
      'cartao': cart?['nome'],
      if (cart != null) 'data_compra': dataCompra,
      if (boleto != null) 'boleto': boleto,
      if (c == null && lancamentoPrecisaAprovar) 'aprovar': true,
    };
    final ficha = FichaConta(
      dados: dados,
      lotes: _noGado ? lotes.toList() : const [],
      todoGado: _noGado && todoGado,
      pessoal: pessoal,
      repetir: repetir,
      vezes: (int.tryParse(vezes.text.trim()) ?? 1).clamp(1, 120),
      descontarVale: descontarVale,
      cadastrado: cadastrado,
      novoCadastro: novoCadastro?..documento = nulo(doc.text) ?? novoCadastro?.documento,
    );
    if (f != null) {
      Navigator.pop(context, ficha);
      return;
    }
    final repetida = c == null
        ? possivelRepetida(ficha.comVales(descontarVale ? valesAbertos(participante.text) : const []))
        : null;
    if (repetida != null && mounted) {
      final seguir = await confirmar(
        context,
        'Parece repetida',
        'Já existe ${txt(repetida['descricao']).isEmpty ? txt(repetida['categoria']) : txt(repetida['descricao'])} '
            'de ${moeda(repetida['valor'] as num?)} em ${br(repetida['pago'] == true ? repetida['pago_em'] : repetida['vencimento'])}'
            '${txt(repetida['participante']).isEmpty ? '' : ' (${txt(repetida['participante'])})'}. Lançar mesmo assim?',
        ok: 'Lançar mesmo assim',
      );
      if (!seguir) return;
    }
    final List<int> ids;
    if (c == null) {
      ids = await ficha.gravar();
    } else {
      final id = c!['id'] as int;
      // Numa conta já lançada também dá para descontar os vales.
      final vales = descontarVale ? valesAbertos(participante.text) : const <Reg>[];
      ids = [await salvarConta(registrarHistorico(c, ficha.comVales(vales)), id: id)];
      if (!receita && !pessoal) {
        await ligarCustos(id, Db.registro('contas', id) ?? {...dados, 'id': id}, ficha.lotes, todoGado: ficha.todoGado);
      }
      if (vales.isNotEmpty) await descontarVales(vales, id, ate: (dados['valor'] as num).toDouble());
    }
    if (!mounted) return;
    if (ids.length > 1) avisar(context, '${ids.length} contas lançadas.');
    if (c == null && lancamentoPrecisaAprovar) avisar(context, 'Lançada. Fica esperando o dono aprovar.');
    Navigator.pop(context, true);
  }

  Future<void> _excluir() async {
    if (await excluirLancamento(context, c!) && mounted) Navigator.pop(context);
  }

  Future<void> _ratearFazendas() async {
    final props = Db.registros('propriedades');
    final escolhidas = {for (final p in props) p['id'] as int};
    var porArea = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Ratear entre fazendas'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final p in props)
                CheckboxListTile(
                  dense: true,
                  value: escolhidas.contains(p['id']),
                  title: Text(txt(p['nome'])),
                  onChanged: (v) => set(() => v == true ? escolhidas.add(p['id'] as int) : escolhidas.remove(p['id'])),
                ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Por cabeça')),
                  ButtonSegment(value: true, label: Text('Por área')),
                ],
                selected: {porArea},
                onSelectionChanged: (s) => set(() => porArea = s.first),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
            FilledButton(onPressed: escolhidas.length < 2 ? null : () => Navigator.pop(d, true), child: const Text('Ratear')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await ratearEntreFazendas(c!, [for (final p in props) if (escolhidas.contains(p['id'])) p['id'] as int], porArea: porArea);
    if (mounted) {
      avisar(context, 'Conta dividida entre ${escolhidas.length} fazendas.');
      Navigator.pop(context, true);
    }
  }

  Future<void> _cobrar() async {
    final fazenda = txt(Db.registro('propriedades', Db.pid)?['nome']);
    final texto = textoCobranca({...?c, 'participante': participante.text}, fazenda: fazenda);
    final fone = telefoneDe(participante.text);
    await launchUrl(Uri.parse('https://wa.me/${fone ?? ''}?text=${Uri.encodeComponent(texto)}'),
        mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final cats = categoriasDe(receita);
    final bancos = contasBancarias();
    final cards = cartoes();
    final vales = !receita && const {'Mão de obra', vinculoPrestador, 'Frete'}.contains(categoria) ? valesAbertos(participante.text) : const <Reg>[];
    final somaVales = somaDosVales(vales);
    final lotesAtivos = [for (final l in Db.registros('lotes')) if (l['propriedade_id'] == Db.pid && l['ativo'] != false) l];
    final cart = cards.where((x) => x['nome'] == cartao).firstOrNull;
    final historico = [for (final h in (c?['historico'] as List?) ?? const []) Map<String, Object?>.from(h as Map)].reversed;
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text(c != null
          ? 'Conta'
          : f != null
              ? (receita ? 'Conferir receita' : 'Conferir despesa')
              : (receita ? 'Nova receita' : 'Nova despesa')), actions: [
        if (c != null)
          IconButton(
            tooltip: 'Duplicar',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ContaFormPage(modelo: c))),
          ),
        if (c != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFC62828), foregroundColor: Colors.white, minimumSize: Size.zero),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Excluir'),
              onPressed: _excluir,
            ),
          ),
      ]),
      bottomNavigationBar: travada ? null : BotaoSalvar(onPressed: salvar, texto: f == null ? 'Salvar' : widget.textoSalvar),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (travada)
          const Card(
            child: ListTile(
              leading: Icon(Icons.lock_outline),
              title: Text('Mês fechado'),
              subtitle: Text('Esta conta está num mês que já foi conferido. Para mudar, reabra o mês.'),
            ),
          ),
        if (c?['aprovar'] == true)
          Card(
            child: ListTile(
              leading: const Icon(Icons.how_to_reg),
              title: const Text('Esperando aprovação do dono'),
              trailing: Db.ehDono
                  ? FilledButton(
                      onPressed: () async {
                        await aprovarConta(c!);
                        if (context.mounted) Navigator.pop(context, true);
                      },
                      child: const Text('Aprovar'))
                  : null,
            ),
          ),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Despesa'), icon: Icon(Icons.call_made)),
            ButtonSegment(value: true, label: Text('Receita'), icon: Icon(Icons.call_received)),
          ],
          selected: {receita},
          onSelectionChanged: (s) => setState(() {
            receita = s.first;
            categoria = null;
            categoriaEscolhida = false;
            sugerida = null;
            _buscarCadastro();
          }),
        ),
        gap,
        // Lançar rápido: um toque na categoria.
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final cat in cats)
            () {
              final (ic, cor) = visualCategoria(cat);
              final sel = categoria == cat;
              return SizedBox(
                width: (MediaQuery.sizeOf(context).width - 32 - 16) / 3,
                child: Material(
                  color: sel ? cor : cor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    key: Key('cat-$cat'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() {
                      categoria = cat;
                      categoriaEscolhida = true;
                      sugerida = null;
                      _acertarCadastro();
                    }),
                    child: Container(
                      height: 78,
                      padding: const EdgeInsets.all(6),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(ic, color: sel ? Colors.white : cor),
                        const SizedBox(height: 4),
                        Text(cat.split(' (').first,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, height: 1.1, fontWeight: FontWeight.w600, color: sel ? Colors.white : cor)),
                      ]),
                    ),
                  ),
                ),
              );
            }(),
        ]),
        if (sugerida != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Categoria sugerida: $sugerida. Toque em outra para trocar.',
                style: const TextStyle(fontSize: 13)),
          ),
        gap,
        TextField(
          key: const Key('conta-valor'),
          controller: valor,
          autofocus: m == null,
          onChanged: receita ? null : (_) => setState(() {}),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            labelText: repetir == 'parcelas' ? 'Valor total *' : 'Valor *',
            prefixText: r'R$ ',
            suffixIcon: receita
                ? null
                : IconButton(tooltip: 'Ler boleto', icon: const Icon(Icons.qr_code_scanner), onPressed: _lerBoleto),
          ),
        ),
        gap,
        if (categoria == categoriaCasa) ...[
          Wrap(spacing: 8, children: [
            for (final item in itensDaCasa)
              ChoiceChip(
                label: Text(item),
                selected: descricao.text == item,
                showCheckmark: false,
                selectedColor: const Color(0xFF3949AB),
                backgroundColor: const Color(0xFF3949AB).withValues(alpha: .10),
                side: BorderSide.none,
                labelStyle: TextStyle(
                    fontWeight: FontWeight.w600, color: descricao.text == item ? Colors.white : const Color(0xFF3949AB)),
                onSelected: (_) => _itemDaCasa(item),
              ),
          ]),
          gap,
        ],
        if (_pessoasParaEscolher.isNotEmpty)
          Wrap(spacing: 8, children: [
            for (final nome in _pessoasParaEscolher)
              ActionChip(
                avatar: const Icon(Icons.person, size: 18, color: Color(0xFF6A1B9A)),
                label: Text(nome),
                onPressed: () {
                  setState(() {
                    participante.text = nome;
                    _nomeEscolhido++;
                    cadastrado = acharNoCadastro(nome, exato: true);
                    _buscarCadastro();
                  });
                  _completarDoFornecedor(nome);
                },
              ),
          ]),
        Autocomplete<String>(
          key: ValueKey('quem-$_nomeEscolhido'),
          initialValue: TextEditingValue(text: participante.text),
          optionsBuilder: (t) {
            final q = t.text.trim().toLowerCase();
            if (q.length < 2) return const Iterable<String>.empty();
            return participantesConhecidos().where((p) => p.toLowerCase().contains(q)).take(8);
          },
          onSelected: (p) {
            participante.text = p;
            setState(_buscarCadastro);
            _completarDoFornecedor(p);
            _sugerir();
          },
          fieldViewBuilder: (context, ctl, foco, _) => TextField(
            controller: ctl,
            focusNode: foco,
            textCapitalization: TextCapitalization.words,
            onChanged: (x) {
              setState(() {
                participante.text = x;
                _buscarCadastro();
              });
              _sugerir();
            },
            onEditingComplete: () => _completarDoFornecedor(ctl.text),
            decoration: InputDecoration(labelText: receita ? 'De quem (comprador, pagador)' : 'Para quem (fornecedor, funcionário, prestador)'),
          ),
        ),
        if (c == null) EscolhaCadastro(cadastrado: cadastrado, novo: novoCadastro, onChanged: () {
            setState(() => cadastroEscolhido = true);
            _sugerir();
          }),
        gap,
        campoTexto(descricao, 'Descrição (histórico)', onChanged: (_) {
          if (novoCadastro != null && c == null && f == null && !cadastroEscolhido) _buscarCadastro();
          _sugerir();
          setState(() {}); // o aviso de preço lê a descrição
        }),
        if (!receita) AvisoPrecoTexto(precoDaDespesa(descricao.text, lerNumero(valor.text), cart != null ? dataCompra : vencimento, ignorarId: c?['id'] as int?)),
        if (vales.isNotEmpty)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Descontar ${vales.length} vale(s) de ${moeda(somaVales)}'),
            subtitle: const Text('O valor pago fica menor e os vales ficam marcados como descontados. O que passar do valor fica para o próximo pagamento.'),
            value: descontarVale,
            onChanged: (v) => setState(() => descontarVale = v),
          ),
        gap,
        if (!receita && cards.isNotEmpty)
          DropdownButtonFormField<String>(
            initialValue: cart?['nome'] as String?,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Forma de pagamento'),
            items: [
              const DropdownMenuItem<String>(value: null, child: Text('Dinheiro, Pix, boleto ou banco')),
              for (final k in cards) DropdownMenuItem(value: k['nome'] as String, child: Text('Cartão ${k['nome']}')),
            ],
            onChanged: (v) => setState(() => cartao = v),
          ),
        if (cart != null) ...[
          gap,
          DateField(label: 'Data da compra', value: dataCompra, obrigatorio: true, onChanged: (x) => setState(() => dataCompra = x!)),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Entra na fatura que vence em ${br(vencimentoNoCartao(cart, dataCompra))}.'),
          ),
        ] else ...[
          gap,
          DateField(label: 'Vencimento', value: vencimento, obrigatorio: true, onChanged: (x) => setState(() => vencimento = x!)),
          if (c == null) ...[
            gap,
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'uma', label: Text('Uma vez')),
                ButtonSegment(value: 'mes', label: Text('Todo mês')),
                ButtonSegment(value: 'parcelas', label: Text('Parcelado')),
              ],
              selected: {repetir},
              onSelectionChanged: (s) => setState(() {
                repetir = s.first;
                vezes.text = repetir == 'parcelas' ? '3' : '12';
                if (repetir != 'uma') pago = false;
              }),
            ),
            if (repetir != 'uma') ...[
              gap,
              TextField(
                controller: vezes,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: repetir == 'parcelas' ? 'Quantas parcelas' : 'Por quantos meses',
                  helperText: repetir == 'parcelas' && (lerNumero(valor.text) ?? 0) > 0
                      ? '${vezes.text}× de ${moeda((lerNumero(valor.text) ?? 0) / ((int.tryParse(vezes.text) ?? 1).clamp(1, 120)))}'
                      : 'Uma conta por mês, a partir do vencimento',
                ),
              ),
            ],
          ],
          if (c == null || c?['pago'] == true)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(receita ? 'Já recebido' : 'Já pago'),
              value: pago,
              onChanged: (v) => setState(() {
                pago = v;
                pagoEm ??= hojeIso();
              }),
            ),
          if (pago)
            DateField(label: receita ? 'Recebido em' : 'Pago em', value: pagoEm, obrigatorio: true, onChanged: (x) => setState(() => pagoEm = x)),
          if (c != null && c?['pago'] != true && !travada) ...[
            gap,
            FilledButton.tonalIcon(
              icon: const Icon(Icons.check_circle_outline),
              label: Text(receita ? 'Receber (com desconto, juros ou parte)' : 'Pagar (com desconto, juros ou parte)'),
              onPressed: _darBaixa,
            ),
          ],
          if (c != null && receita && c?['pago'] != true) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.chat_outlined),
              label: const Text('Cobrar pelo WhatsApp'),
              onPressed: _cobrar,
            ),
          ],
        ],
        const Secao('Onde entra'),
        DropdownButtonFormField<String>(
          key: const Key('atividade'),
          initialValue: atividade,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Atividade'),
          items: [for (final a in atividades) DropdownMenuItem(value: a, child: Text(a))],
          onChanged: (v) => setState(() {
            atividade = v ?? 'Geral';
            // Em Gado, começa por todo o rebanho; tocar num lote troca.
            if (_noGado && lotes.isEmpty) todoGado = true;
          }),
        ),
        if (!receita && !pessoal && _noGado) ...[
          const SizedBox(height: 8),
          const Text('Escolha o lote. O valor entra no custo do gado, dividido pelas cabeças:'),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 4, children: [
            FilterChip(
              label: const Text('Todo o gado'),
              selected: todoGado,
              onSelected: (v) => setState(() {
                todoGado = v;
                if (v) lotes.clear();
              }),
            ),
            for (final l in lotesAtivos)
              FilterChip(
                label: Text(txt(l['nome'])),
                selected: lotes.contains(l['id']),
                onSelected: (v) => setState(() {
                  v ? lotes.add(l['id'] as int) : lotes.remove(l['id']);
                  if (v) todoGado = false;
                }),
              ),
          ]),
        ],
        _CampoEtiquetas(etiquetas, () => setState(() {})),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(receita ? 'Receita pessoal do produtor' : 'Despesa pessoal do produtor'),
          subtitle: const Text('Fica fora do resultado da fazenda e do LCDPR.'),
          value: pessoal,
          onChanged: (v) => setState(() => pessoal = v),
        ),
        if (c != null && Db.registros('propriedades').length > 1 && !travada)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
                icon: const Icon(Icons.call_split), label: const Text('Ratear entre fazendas'), onPressed: _ratearFazendas),
          ),
        if (c != null) ...[
          const SizedBox(height: 4),
          OutlinedButton.icon(
            icon: const Icon(Icons.attach_file),
            label: const Text('Recibo, boleto e comprovante'),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => DocumentosContaPage(contaId: c!['id'] as int))),
          ),
        ],
        const Secao('Para o livro caixa (LCDPR)'),
        campoTexto(doc, 'CPF ou CNPJ', numero: true),
        gap,
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              initialValue: tipoDoc,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Documento'),
              items: [for (final e in tiposDocumento.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => tipoDoc = v ?? 6),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: campoTexto(numDoc, 'Número')),
        ]),
        gap,
        DropdownButtonFormField<int>(
          initialValue: bancos.any((b) => b['codigo'] == contaBanco) ? contaBanco : 0,
          isExpanded: true,
          decoration: InputDecoration(labelText: receita ? 'Recebido em' : 'Pago por'),
          items: [
            const DropdownMenuItem(value: 0, child: Text('Dinheiro (espécie)')),
            for (final b in bancos)
              DropdownMenuItem(value: b['codigo'] as int, child: Text('${b['nome_banco']} · ag. ${b['agencia']} c/c ${b['numero']}')),
          ],
          onChanged: (v) => setState(() => contaBanco = v ?? 0),
        ),
        if (historico.isNotEmpty) ...[
          const Secao('Histórico'),
          for (final h in historico)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text('${br(txt(h['em']).substring(0, 10))} ${txt(h['em']).length > 11 ? txt(h['em']).substring(11) : ''} · ${txt(h['por'])}: ${txt(h['o'])}',
                  style: const TextStyle(fontSize: 13)),
            ),
        ],
      ]),
    ));
  }
}

// ======================= Exportações =======================

class ExportacoesPage extends StatefulWidget {
  const ExportacoesPage({super.key, this.doMenu = false});

  /// Aberta pelo menu lateral (com o menu), ou por cima de outra tela.
  final bool doMenu;

  @override
  State<ExportacoesPage> createState() => _ExportacoesPageState();
}

class _ExportacoesPageState extends State<ExportacoesPage> {
  int ano = DateTime.now().year;

  @override
  void initState() {
    super.initState();
    sincronizarGadoNasContas().ignore(); // livro caixa e LCDPR com o gado
  }

  Future<void> _lcdpr() async {
    final a = gerarLcdpr(ano, fazendas: fazendasEscolhidas());
    if (a.avisos.isNotEmpty) {
      final seguir = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Confira antes de mandar'),
          content: SingleChildScrollView(child: Text(a.avisos.map((x) => '• $x').join('\n'))),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(c, false);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const DadosLcdprPage()));
              },
              child: const Text('Completar dados'),
            ),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Baixar assim')),
          ],
        ),
      );
      if (seguir != true || !mounted) return;
    }
    final cpf = txt(dadosLcdpr()['cpf']).replaceAll(RegExp(r'\D'), '');
    await entregarArquivo(context, 'LCDPR_${cpf.isEmpty ? 'produtor' : cpf}_$ano.txt', a.texto, tipo: 'text/plain');
  }

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icone, String titulo, String sub, VoidCallback onTap) => ListTile(
          leading: Icon(icone),
          title: Text(titulo),
          subtitle: Text(sub),
          trailing: const Icon(Icons.download_outlined),
          onTap: onTap,
        );
    final corpo = ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => ano--)),
          Text('$ano', style: Theme.of(context).textTheme.titleLarge),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => ano++)),
        ]),
        const Secao('Para o contador'),
        item(Icons.menu_book_outlined, 'Livro caixa (planilha)', 'Contas pagas e recebidas no ano, com o saldo',
            () => entregarArquivo(context, 'livro_caixa_$ano.csv', planilhaLivroCaixa(ano))),
        item(Icons.receipt_long_outlined, 'Contas a pagar e receber (planilha)', 'Todas as contas do ano, pagas ou em aberto',
            () => entregarArquivo(context, 'contas_$ano.csv', planilhaContas(ano))),
        item(Icons.pets_outlined, 'Rebanho (planilha)', 'Animais ativos com SISBOV, faixa do SIDAGO e último peso',
            () => entregarArquivo(context, 'rebanho_${hojeIso()}.csv', planilhaRebanho(hojeIso()))),
        const Secao('Receita Federal'),
        const EscolherFazendas(),
        ListTile(
          leading: const Icon(Icons.account_balance_outlined),
          title: const Text('Imposto de Renda · Atividade rural'),
          subtitle: const Text('Receitas e despesas mês a mês, resultado, rebanho, bens e dívidas, como no programa do IRPF'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ImpostoRendaPage())),
        ),
        item(Icons.description_outlined, 'LCDPR (arquivo da Receita)', 'Livro Caixa Digital do Produtor Rural, leiaute 1.3', _lcdpr),
        ListTile(
          leading: const Icon(Icons.badge_outlined),
          title: const Text('Dados do produtor, imóvel e contas bancárias'),
          subtitle: const Text('CPF, CAEPF, NIRF/CIB e endereço que o LCDPR pede'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DadosLcdprPage())),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text('Confira o arquivo no programa do LCDPR da Receita antes de transmitir. '
              'O livro usa as contas marcadas como pagas ou recebidas.'),
        ),
        const Secao('GTA e SISBOV'),
        ListTile(
          leading: const Icon(Icons.local_shipping_outlined),
          title: const Text('Animais para a GTA'),
          subtitle: const Text('Escolha os animais: quantidade por faixa do SIDAGO e planilha com os números'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GtaPage())),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text('A GTA continua sendo emitida no SIDAGO (Agrodefesa). O Eito prepara os números para digitar lá.'),
        ),
      ]);
    return widget.doMenu
        ? Pagina(titulo: 'Arquivos para o contador', corpo: corpo)
        : Scaffold(appBar: AppBar(title: const Text('Exportações')), body: corpo);
  }
}

// ======================= GTA =======================

class GtaPage extends StatefulWidget {
  const GtaPage({super.key});

  @override
  State<GtaPage> createState() => _GtaPageState();
}

class _GtaPageState extends State<GtaPage> {
  List<Reg> animais = [];

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    final r = resumoGta(animais, hoje);
    return Scaffold(
      appBar: AppBar(title: const Text('Animais para a GTA')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.checklist),
          label: Text(animais.isEmpty ? 'Escolher animais' : '${animais.length} animal(is) – alterar'),
          onPressed: () async {
            final x = await pickAnimais(context, iniciais: [for (final a in animais) a['id'] as int]);
            if (x != null) setState(() => animais = x);
          },
        ),
        if (animais.isNotEmpty) ...[
          const Secao('Quantidade por faixa (como no SIDAGO)'),
          for (final c in colunasSidago)
            if ((r[c] ?? 0) > 0) Info(c, '${r[c]}'),
          Info('Total', '${animais.length}'),
          gap,
          FilledButton.icon(
            icon: const Icon(Icons.download_outlined),
            label: const Text('Baixar planilha dos animais'),
            onPressed: () => entregarArquivo(context, 'gta_$hoje.csv', planilhaRebanho(hoje, animais: animais)),
          ),
          gap,
          OutlinedButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Copiar resumo'),
            onPressed: () async {
              final texto = [
                'Animais para a GTA (${br(hoje)})',
                if (Db.prop.value case final f?) ...[
                  'Propriedade: ${txt(f['nome'])}',
                  if (txt(f['lcdpr_ie']).isNotEmpty) 'Inscrição estadual: ${f['lcdpr_ie']}',
                  if (txt(f['car']).isNotEmpty) 'CAR: ${f['car']}',
                ],
                for (final c in colunasSidago)
                  if ((r[c] ?? 0) > 0) '$c: ${r[c]}',
                'Total: ${animais.length}',
                'Brincos: ${animais.map((a) => txt(a['sisbov']).isEmpty ? a['brinco'] : '${a['brinco']} (${a['sisbov']})').join(', ')}',
              ].join('\n');
              await Clipboard.setData(ClipboardData(text: texto));
              if (context.mounted) avisar(context, 'Resumo copiado.');
            },
          ),
        ],
      ]),
    );
  }
}

// ======================= Dados do LCDPR =======================

class DadosLcdprPage extends StatefulWidget {
  const DadosLcdprPage({super.key});

  @override
  State<DadosLcdprPage> createState() => _DadosLcdprPageState();
}

class _DadosLcdprPageState extends State<DadosLcdprPage> {
  static const _produtor = [
    ('cpf', 'CPF do produtor *'),
    ('nome', 'Nome completo *'),
    ('endereco', 'Endereço *'),
    ('num', 'Número'),
    ('compl', 'Complemento'),
    ('bairro', 'Bairro *'),
    ('uf', 'UF *'),
    ('cod_mun', 'Código IBGE do município *'),
    ('cep', 'CEP *'),
    ('telefone', 'Telefone com DDD'),
    ('email', 'E-mail *'),
    ('contador_nome', 'Contador: nome'),
    ('contador_doc', 'Contador: CPF ou CNPJ'),
    ('contador_crc', 'Contador: CRC'),
    ('contador_email', 'Contador: e-mail'),
    ('contador_fone', 'Contador: telefone'),
  ];
  static const _imovel = [
    ('lcdpr_cod_itr', 'NIRF / CIB do imóvel (Receita)'),
    ('lcdpr_caepf', 'CAEPF'),
    ('lcdpr_ie', 'Inscrição estadual'),
    ('lcdpr_endereco', 'Endereço do imóvel'),
    ('lcdpr_num', 'Número'),
    ('lcdpr_bairro', 'Bairro / localidade'),
    ('lcdpr_uf', 'UF'),
    ('lcdpr_cod_mun', 'Código IBGE do município'),
    ('lcdpr_cep', 'CEP'),
    ('lcdpr_participacao', 'Participação (%)'),
  ];
  static const _exploracoes = {1: 'Própria (individual)', 2: 'Condomínio', 3: 'Arrendada', 4: 'Parceria', 5: 'Comodato', 6: 'Outros'};

  late final Reg d = dadosLcdpr();
  late final Reg p = Db.prop.value ?? const {};
  late final campos = {for (final (k, _) in _produtor) k: TextEditingController(text: txt(d[k]))};
  late final imovel = {
    for (final (k, _) in _imovel)
      k: TextEditingController(text: k == 'lcdpr_participacao' && p[k] == null ? '100' : txt(p[k]))
  };
  late int forma = (d['forma_apur'] as int?) ?? 1;
  late int exploracao = (p['lcdpr_exploracao'] as int?) ?? 1;
  // Código de cada conta (fica igual ao apagar outra) e os campos dela.
  late final bancos = [
    for (final b in contasBancarias())
      (
        (b['codigo'] as int?) ?? 1,
        {for (final k in ['banco', 'nome_banco', 'agencia', 'numero']) k: TextEditingController(text: txt(b[k]))},
      ),
  ];
  // Maior código já usado: conta nova nunca herda o código de uma apagada
  // (os lançamentos da apagada passariam para ela no LCDPR).
  late int ultimoCodigo = bancos.fold<int>((d['ultimo_codigo_banco'] as num?)?.toInt() ?? 0, (m, b) => b.$1 > m ? b.$1 : m);

  @override
  void dispose() {
    for (final c in [...campos.values, ...imovel.values, for (final (_, b) in bancos) ...b.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> salvar() async {
    await salvarDadosLcdpr({
      for (final e in campos.entries) e.key: nulo(e.value.text),
      'forma_apur': forma,
      'ultimo_codigo_banco': ultimoCodigo,
      'contas': [
        for (final (codigo, b) in bancos) {'codigo': codigo, for (final e in b.entries) e.key: nulo(e.value.text)},
      ],
    });
    if (p['id'] != null && Db.podeGravar('propriedades')) {
      await Db.atualizar('propriedades', p['id'] as int, {
        for (final e in imovel.entries)
          e.key: e.key == 'lcdpr_participacao' ? lerNumero(e.value.text) : nulo(e.value.text),
        'lcdpr_exploracao': exploracao,
      });
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dados para o LCDPR')),
      bottomNavigationBar: BotaoSalvar(onPressed: salvar),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Os campos com * são obrigatórios no arquivo da Receita.'),
        const Secao('Produtor'),
        for (final (k, rotulo) in _produtor.take(11)) ...[campoTexto(campos[k]!, rotulo), gap],
        DropdownButtonFormField<int>(
          isExpanded: true,
          initialValue: forma,
          decoration: const InputDecoration(labelText: 'Forma de apuração'),
          items: const [
            DropdownMenuItem(value: 1, child: Text('Livro caixa')),
            DropdownMenuItem(value: 2, child: Text('Lucro presumido (20% da receita)')),
          ],
          onChanged: (v) => setState(() => forma = v ?? 1),
        ),
        Secao('Imóvel: ${txt(p['nome'])}'),
        // O contador vê, mas não muda o cadastro da propriedade (o que digitasse se perderia).
        Text(Db.podeGravar('propriedades')
            ? 'Preencha em cada propriedade (troque a propriedade no topo do app).'
            : 'Só o dono ou o gerente muda os dados do imóvel. Mande para eles o NIRF/CIB, o CAEPF e a IE.'),
        gap,
        AbsorbPointer(
          absorbing: !Db.podeGravar('propriedades'),
          child: Opacity(
            opacity: Db.podeGravar('propriedades') ? 1 : 0.6,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (k, rotulo) in _imovel) ...[campoTexto(imovel[k]!, rotulo, numero: k == 'lcdpr_participacao'), gap],
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: exploracao,
                decoration: const InputDecoration(labelText: 'Tipo de exploração'),
                items: [for (final e in _exploracoes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => setState(() => exploracao = v ?? 1),
              ),
            ]),
          ),
        ),
        Secao('Contas bancárias',
            acao: TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Conta'),
              onPressed: () => setState(() => bancos.add((
                    ++ultimoCodigo,
                    {for (final k in ['banco', 'nome_banco', 'agencia', 'numero']) k: TextEditingController()},
                  ))),
            )),
        for (final (i, (codigo, b)) in bancos.indexed)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                Row(children: [
                  Text('Conta $codigo', style: const TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final n = Db.registros('contas').where((c) => (c['conta_banco'] as num?)?.toInt() == codigo).length;
                      if (n > 0 &&
                          !await confirmar(context, 'Tirar a conta $codigo?',
                              '$n lançamento(s) foram pagos por ela. Eles passam a sair como dinheiro no LCDPR.',
                              ok: 'Tirar')) {
                        return;
                      }
                      setState(() => bancos.removeAt(i));
                    },
                  ),
                ]),
                Row(children: [
                  SizedBox(width: 90, child: campoTexto(b['banco']!, 'Cód. banco', numero: true)),
                  const SizedBox(width: 8),
                  Expanded(child: campoTexto(b['nome_banco']!, 'Banco')),
                ]),
                gap,
                Row(children: [
                  SizedBox(width: 110, child: campoTexto(b['agencia']!, 'Agência', numero: true)),
                  const SizedBox(width: 8),
                  Expanded(child: campoTexto(b['numero']!, 'Conta com dígito')),
                ]),
              ]),
            ),
          ),
        const Secao('Contador (opcional)'),
        for (final (k, rotulo) in _produtor.skip(11)) ...[campoTexto(campos[k]!, rotulo), gap],
      ]),
    );
  }
}
