import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/estoque.dart' show categoriaInsumo;
import '../dados/formular_racao.dart'
    show Ingrediente, TipoRacao, ingredienteDoInsumo, ingredientes, nucleo, salBranco, ureia;
import '../dados/proteinado.dart';
import '../dados/tipo_da_formula.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart';
import 'batidas.dart' show GerarBatidaPage;
import 'estoque.dart';
import 'formular_racao.dart' show CartaoFormular, quantoSeDa;
import 'partes_racao.dart';

const _outro = 'Outro tipo…';

String _n(Object? v, [int casas = 2]) =>
    v is num ? numeroBr(v.toDouble(), casas: v % 1 == 0 ? 0 : casas) : '';

/// Fórmulas de proteinado (baixo e alto consumo, creep): custo da batida, do quilo e da seca.
class ProteinadoPage extends StatelessWidget {
  const ProteinadoPage({super.key});

  Future<void> _planilha(BuildContext context) async {
    final n = await carregarPlanilhaProteinado();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(n == 0 ? 'As fórmulas prontas já estão aqui.' : '$n fórmula(s) pronta(s) carregada(s).')));
  }

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Fórmulas: Proteinados/Rações',
      acoes: [
        IconButton(
          tooltip: 'Insumos, preços e estoque',
          icon: const Icon(Icons.inventory_2_outlined),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EstoquePage())),
        ),
        PopupMenuButton<String>(
          onSelected: (_) => _planilha(context),
          itemBuilder: (_) => const [PopupMenuItem(value: 'planilha', child: Text('Carregar fórmulas prontas'))],
        ),
      ],
      fab: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Nova fórmula'),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FormulaPage())),
      ),
      corpo: AoMudar<List<Reg>>(
        carregar: () async => formulas(),
        builder: (context, fs) {
          if (fs.isEmpty) {
            return ListView(padding: const EdgeInsets.only(bottom: 88), children: [
              const CartaoFormular(),
              const SizedBox(height: 24),
              const Text('Nenhuma fórmula salva ainda.', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              Center(
                child: FilledButton.icon(
                  icon: const Icon(Icons.table_view),
                  label: const Text('Carregar fórmulas prontas'),
                  onPressed: () => _planilha(context),
                ),
              ),
            ]);
          }
          return ListView(padding: const EdgeInsets.only(bottom: 88), children: const [
            CartaoFormular(),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Text('Suas fórmulas estão dentro de cada ícone.', textAlign: TextAlign.center),
            ),
          ]);
        },
      ),
    );
  }
}

/// Linha dos ingredientes: insumo da fazenda ([id]) ou da tabela do app ([ing]).
class _Item {
  _Item(this.id, this.ing, this.kg, this.usar);
  int? id;
  final Ingrediente? ing;
  final TextEditingController kg;
  bool usar;

  String get nome => ing?.nome ?? nulo(txt(Db.registro('insumos', id)?['nome'])) ?? 'Insumo apagado';
}

/// Monta ou edita a fórmula, com a conta ao vivo e o lançamento da batida em Custos.
class FormulaPage extends StatefulWidget {
  const FormulaPage({super.key, this.formula, this.modelo, this.tipoInicial});
  final Reg? formula;

  /// Fórmula nova copiada desta (sem id).
  final Reg? modelo;
  final String? tipoInicial;

  @override
  State<FormulaPage> createState() => _FormulaPageState();
}

class _FormulaPageState extends State<FormulaPage> {
  Reg? get f => widget.formula;
  /// Batida antiga de outro tamanho abre já em 500 ou 1.000 kg.
  late final Reg? _base = switch (widget.formula ?? widget.modelo) { final Reg b => formulaPadrao(b), _ => null };
  late int batida = _base == null ? 500 : tamanhoPadrao(CalculoFormula(_base).kgBatida);
  late final nome = TextEditingController(text: txt(_base?['nome']));
  late String tipo = _base != null ? tipoFormula(_base) : (widget.tipoInicial ?? tiposProteinado.first);
  /// Tipo do mercado escolhido; null deixa o app deduzir pela receita.
  late String? racao = _base?['racao'] as String?;
  late final consumo = TextEditingController(text: _n(_base?['consumo_g']));
  /// Peso do gado: o guardado ou o usual do tipo de ração.
  late final peso = TextEditingController(text: _n(_base?['peso'] ?? (_base == null ? null : mercadoDaFormula(_base)?.animal)));
  late final cabecas = TextEditingController(text: _n(_base?['cabecas'] ?? 1));
  late final dias = TextEditingController(text: _n(((_base?['meses'] as num?) ?? 4) * 30, 0));
  late final sacos = TextEditingController(text: _n(_base?['saco_qtd']));
  late final precoSaco = TextEditingController(text: _n(_base?['saco_preco']));
  late final maoObra = TextEditingController(text: _n(_base?['mao_obra']));
  late final precoPronta = TextEditingController();
  late final kgPronta = TextEditingController(text: '30');
  late final itens = _montarItens();

  /// Item que acabou de ser marcado: o teclado já abre nos quilos.
  _Item? _novo;

  /// Primeiro o que está na fórmula; depois o que a fazenda tem e a tabela do app.
  List<_Item> _montarItens() {
    final r = [
      for (final it in (_base?['itens'] as List?) ?? const [])
        // 3 casas: 0,125 kg de premix não pode virar 0,13 ao salvar.
        _Item((it as Map)['insumo_id'] as int?, null, TextEditingController(text: _n(it['kg'], 3)), true),
    ];
    final ids = {for (final i in r) i.id};
    final daFazenda = <Ingrediente>{};
    final resto = <_Item>[];
    for (final i in insumos()) {
      final ing = ingredienteDoInsumo(txt(i['nome']));
      if (ing != null) daFazenda.add(ing);
      if (ids.contains(i['id']) || (ing == null && categoriaInsumo(i) != 'Ração e ingredientes')) continue;
      resto.add(_Item(i['id'] as int, null, TextEditingController(), false));
    }
    return [
      ...r,
      ...resto,
      for (final ing in ingredientes)
        if (!daFazenda.contains(ing)) _Item(null, ing, TextEditingController(), false),
    ];
  }

  List<TextEditingController> get _campos => [nome, peso, consumo, cabecas, dias, sacos, precoSaco, maoObra, precoPronta, kgPronta, for (final i in itens) i.kg];

  @override
  void initState() {
    super.initState();
    for (final c in _campos) {
      c.addListener(_mudou);
    }
  }

  @override
  void dispose() {
    for (final c in _campos) {
      c.dispose();
    }
    super.dispose();
  }

  void _mudou() => setState(() {});

  Reg get _dados => {
        'nome': nulo(nome.text) ?? 'Sem nome',
        'tipo': tipo,
        'racao': racao,
        'itens': [
          for (final x in itens)
            if (x.usar && x.id != null && _v(x.kg) > 0) {'insumo_id': x.id, 'kg': _v(x.kg)},
        ],
        'consumo_g': lerNumero(consumo.text) ?? 0,
        if (_v(peso) > 0) 'peso': _v(peso),
        'cabecas': (lerNumero(cabecas.text) ?? 1).round(),
        'meses': _v(dias) / 30,
        'saco_qtd': lerNumero(sacos.text) ?? 0,
        'saco_preco': lerNumero(precoSaco.text) ?? 0,
        'mao_obra': lerNumero(maoObra.text) ?? 0,
      };

  /// O que vai ser guardado: a mistura digitada, ajustada ao tamanho da batida.
  Reg get _prontos => formulaParaBatida(_dados, batida);

  /// Troca o tamanho e refaz os quilos na mesma proporção.
  void _mudarBatida(int kg) {
    final antes = CalculoFormula(_dados).kgBatida;
    setState(() {
      batida = kg;
      if (antes <= 0) return;
      for (final c in [for (final x in itens) x.kg, sacos, maoObra]) {
        if (_v(c) > 0) c.text = _n(_v(c) * kg / antes, 3);
      }
    });
  }

  Future<void> _salvar() async {
    if (f == null) {
      await Db.inserir('formulas', {..._prontos, 'propriedade_id': Db.pid});
    } else {
      await Db.atualizar('formulas', f!['id'] as int, _prontos);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _outroTipo() async {
    final c = TextEditingController();
    final novo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Novo tipo de fórmula'),
        content: campoTexto(c, 'Tipo (ex.: Sal mineral, Engorda)', foco: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, nulo(c.text)), child: const Text('OK')),
        ],
      ),
    );
    c.dispose();
    if (novo != null) setState(() => tipo = novo);
  }

  void _duplicar() => Navigator.pushReplacement(
      context,
      MaterialPageRoute(
          builder: (_) => FormulaPage(modelo: {..._prontos, 'nome': '${nulo(nome.text) ?? 'Fórmula'} (cópia)'})));

  Future<void> _excluir() async {
    // Mostra o que depende dela: as dietas saem junto e o curral fica sem trato com custo.
    final id = f!['id'];
    final dietas = Db.registros('dietas').where((d) => d['formula_id'] == id).length;
    final currais = Db.registros('confinamentos').where((c) => c['formula_id'] == id && c['encerrado'] != true).length;
    if (!await confirmar(
        context,
        'Excluir a fórmula?',
        [
          txt(f!['nome']),
          if (dietas > 0) '$dietas dieta(s) de piquete usam esta fórmula e serão apagadas.',
          if (currais > 0) '$currais curral(is) de confinamento aberto(s) usam esta fórmula: o trato ficará sem custo e sem baixa no estoque.',
        ].join('\n\n'),
        ok: 'Excluir')) {
      return;
    }
    await Db.excluir('formulas', f!['id'] as int);
    if (mounted) Navigator.pop(context);
  }

  /// Abre a tela da batida já com esta fórmula: insumos de fora do estoque, fornecedor e WhatsApp.
  Future<void> _batida() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => GerarBatidaPage(formulaFixa: {...?f, ..._prontos})));
  }

  /// Preço de hoje do insumo, sem sair da fórmula. Ingrediente que a fazenda
  /// ainda não tem entra no cadastro de insumos.
  Future<bool> _preco(_Item x) async {
    final ins = Db.registro('insumos', x.id);
    final kgSaco = (ins?['kg_saco'] as num?)?.toDouble() ?? 0;
    final r = await perguntarPreco(context, x.nome,
        precoKg: precoKgInsumo(ins), kgSaco: kgSaco > 0 ? kgSaco : ((x.ing ?? ingredienteDoInsumo(x.nome))?.kgSaco ?? 50));
    if (r == null) return false;
    x.id ??= await Db.inserir('insumos', {
      'propriedade_id': Db.pid,
      'nome': x.nome,
      'categoria': 'Ração e ingredientes',
      'unidade': 'kg',
      'preco_saco': r.$1,
      'kg_saco': r.$2,
    });
    await lancarPrecoInsumo(x.id!, data: hojeIso(), precoEmbalagem: r.$1, kgEmbalagem: r.$2);
    if (mounted) setState(() {});
    return true;
  }

  Future<void> _marcar(_Item x, bool v) async {
    if (v && x.id == null && !await _preco(x)) return;
    if (!mounted) return;
    setState(() {
      x.usar = v;
      _novo = v ? x : null;
    });
  }

  /// Insumo do estoque que não está na lista (medicamento, aditivo...).
  Future<void> _outroInsumo() async {
    final naLista = {for (final x in itens) x.id};
    final resto = [for (final i in insumos()) if (!naLista.contains(i['id'])) i];
    if (resto.isEmpty) return avisar(context, 'Todos os insumos já estão na lista.');
    final id = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(title: const Text('Outro insumo'), children: [
        for (final i in resto)
          SimpleDialogOption(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            onPressed: () => Navigator.pop(ctx, i['id'] as int),
            child: Text(txt(i['nome'])),
          ),
      ]),
    );
    if (id == null || !mounted) return;
    setState(() => itens.add(_novo = _Item(id, null, TextEditingController()..addListener(_mudou), true)));
  }

  double _v(TextEditingController c) => lerNumero(c.text) ?? 0;

  Widget _ingrediente(_Item x) => LinhaIngrediente(
        nome: x.nome,
        usar: x.usar,
        aoMarcar: (v) => _marcar(x, v),
        precoKg: precoKgInsumo(Db.registro('insumos', x.id)),
        aoPreco: x.id != null && Db.registro('insumos', x.id) == null ? null : () => _preco(x),
        campo: x.kg,
        foco: identical(x, _novo),
      );

  @override
  Widget build(BuildContext context) {
    final d = _dados;
    // A conta e a receita já saem no tamanho escolhido.
    final soma = CalculoFormula(d).kgBatida;
    final c = CalculoFormula(_prontos);
    final automatico = 'Automático: ${tipoDeduzido(d)?.toLowerCase() ?? 'nenhum tipo parecido'}';
    final m = mercadoDaFormula(d), atalho = atalhoDaFormula(d);
    final pb = proteinaDaFormula(d), ndt = ndtDaFormula(d);
    final fora = m == null ? const <String>[] : foraDoTipo(d, m);
    final kgCab = c.gramasDia / 1000;
    final pronta = c.kgBatida > 0 && kgCab > 0;
    const gapCampo = SizedBox(height: 12);
    return AvisoSairSemSalvar(
      child: Scaffold(
        appBar: AppBar(
          title: Text(f == null ? 'Nova fórmula' : txt(f!['nome'])),
          actions: [
            IconButton(tooltip: 'Duplicar', icon: const Icon(Icons.copy_outlined), onPressed: _duplicar),
            if (f != null) IconButton(tooltip: 'Excluir', icon: const Icon(Icons.delete_outline), onPressed: _excluir),
          ],
        ),
        bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
          FaixaResposta(pronta
              ? 'Dar ${pesoRacao(kgCab)} por cabeça por dia · ${moeda(c.custoCabecaDia)}'
              : 'Falta: ${[if (c.kgBatida <= 0) 'ingredientes da batida', if (kgCab <= 0) 'quanto dar por dia'].join(', ')}'),
          BotaoSalvar(onPressed: _salvar, texto: 'Salvar em Fórmulas'),
        ]),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          TopoRacao(atalho, m == null ? 'Fórmula sua, montada por você.' : '${m.nome}. ${m.quando}.'),
          Secao(switch (atalho) { TipoRacao.creep => 'Os bezerros', TipoRacao.leite => 'As vacas', _ => 'O gado' }),
          doisCampos(
            campoTexto(peso, atalho == TipoRacao.leite ? 'Peso da vaca' : 'Peso médio', numero: true, sufixo: 'kg'),
            campoTexto(cabecas, switch (atalho) { TipoRacao.creep => 'Bezerros', TipoRacao.leite => 'Vacas', _ => 'Cabeças' }, numero: true),
          ),
          gapCampo,
          campoTexto(dias, atalho == TipoRacao.creep ? 'Dias até a desmama' : 'Dias de trato', numero: true),
          const Secao('A ração'),
          campoNomeRacao(nome),
          gapCampo,
          doisCampos(campoCalculado('Proteína', pb == null ? '' : numeroBr(pb, casas: 0), sufixo: '%'),
              campoTexto(consumo, 'Quanto dar por dia', numero: true, sufixo: 'g')),
          const SizedBox(height: 6),
          if (kgCab > 0) Text(quantoPorCabeca(kgCab, _v(peso))),
          if (m != null)
            Text('No mercado: ${m.pbRotulo} de proteína · ${quantoSeDa(m)}'
                '${m.ganho.isEmpty ? '' : ' · ganho de ${m.ganho}'}.'),
          if (fora.isNotEmpty)
            Text('Confira: ${fora.join(' e ')}.', style: const TextStyle(color: Cores.alerta, fontWeight: FontWeight.w700)),
          const Secao('Ingredientes'),
          const Text('Marque o que entra na mistura e ponha os quilos da batida.'),
          const SizedBox(height: 6),
          for (final x in itens) _ingrediente(x),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(icon: const Icon(Icons.add), label: const Text('Outro insumo'), onPressed: _outroInsumo),
          ),
          if (soma > 0 && (soma - batida).abs() >= 0.05)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'A soma está em ${kg(soma)}. O app ajusta para ${batida == 1000 ? '1.000' : batida} kg na mesma proporção, na conta e ao salvar.',
                style: const TextStyle(color: Cores.alerta, fontWeight: FontWeight.w700),
              ),
            ),
          const Secao('A batida'),
          CamposBatida(tamanho: batida, aoMudar: _mudarBatida, sacos: sacos, precoSaco: precoSaco, maoObra: maoObra),
          ...ondeAparece(
            tipo: escolha('Tipo', tipo, [...{...tiposEmUso(), tipo}, _outro], (v) {
              if (v == _outro) {
                _outroTipo();
              } else if (v != null) {
                setState(() => tipo = v);
              }
            }),
            atalho: escolha('Aparece no atalho de ração como', racao ?? automatico, [automatico, ...nomesDasRacoes, semTipoDeRacao],
                (v) => setState(() => racao = v == automatico ? null : v)),
          ),
          if (pronta) ...[
            ContaRacao(
              kgCab: kgCab,
              precoKg: c.precoKg!,
              pb: pb,
              ndt: ndt,
              cabecas: c.cabecas,
              dias: _v(dias).round(),
              batida: batida.toDouble(),
              receita: [for (final l in c.linhas) (l.nome, l.kg, l.custo)],
              sacaria: c.sacaria,
              maoObra: c.maoDeObra,
              precoPronta: precoPronta,
              kgPronta: kgPronta,
              aoBater: f == null ? null : _batida,
              cuidados: [
              if (c.semPreco.isNotEmpty) '• Sem preço: ${c.semPreco.join(', ')}. O custo real é maior que o mostrado.',
              if (parteDaFormula(d, ureia) > 0) cuidadoUreia,
              if (parteDaFormula(d, salBranco) >= 5) cuidadoSal,
              ?cuidadoComecar(kgCab, atalho == TipoRacao.leite ? 0 : _v(peso)),
              c.linhas.any((l) => identical(ingredienteDoInsumo(l.nome), nucleo)) ? cuidadoNucleo : cuidadoSemNucleo,
              if (atalho == TipoRacao.creep) cuidadoCreep,
              cuidadoComposicao,
              ],
            ),
          ],
        ]),
      ),
    );
  }
}
