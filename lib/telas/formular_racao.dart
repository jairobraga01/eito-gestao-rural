import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/formular_racao.dart';
import '../dados/leite.dart' show vacasLeiteiras;
import '../dados/proteinado.dart' show CalculoFormula, insumos, precoKgInsumo, tipoFormula;
import '../dados/racoes_mercado.dart';
import '../dados/tipo_da_formula.dart';
import '../tema.dart';
import '../util/util.dart';
import 'batidas.dart' show GerarBatidaPage;
import 'desenho_gado.dart';
import 'partes_racao.dart';
import 'proteinado.dart' show FormulaPage;


void abrirFormular(BuildContext context, TipoRacao t) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => TiposRacaoPage(tipo: t)));

/// Os quatro atalhos da ração. No Painel, dois por linha; em Fórmulas, um embaixo do outro.
class BotoesRacao extends StatelessWidget {
  const BotoesRacao({super.key, this.ladoALado = false});
  final bool ladoALado;

  @override
  Widget build(BuildContext context) {
    Widget botao(TipoRacao t) {
      final (fundo, texto) = coresDaRacao(t);
      final titulo = Text(t.titulo,
          style: TextStyle(color: texto, fontSize: ladoALado ? 17 : 20, fontWeight: FontWeight.w800, height: 1.15));
      return Material(
        color: fundo,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => abrirFormular(context, t),
          child: ladoALado
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  child: Row(children: [DesenhoGado(t, largura: 72), const SizedBox(width: 10), Expanded(child: titulo)]),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(children: [
                    DesenhoGado(t, largura: 88),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        titulo,
                        Text(t.resumo, style: TextStyle(color: texto, fontSize: 14.5)),
                        if (quantasNoAtalho(t) case final n when n > 0)
                          Text(n == 1 ? '1 fórmula sua' : '$n fórmulas suas',
                              style: TextStyle(color: texto, fontSize: 14.5, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                    Icon(Icons.chevron_right, color: texto, size: 30),
                  ]),
                ),
        ),
      );
    }

    if (!ladoALado) {
      return ValueListenableBuilder(
        valueListenable: Db.changes,
        builder: (_, _, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final t in TipoRacao.values) Padding(padding: const EdgeInsets.only(bottom: 10), child: botao(t)),
        ]),
      );
    }
    Widget linha(TipoRacao a, TipoRacao b) => IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: botao(a)),
            const SizedBox(width: 8),
            Expanded(child: botao(b)),
          ]),
        );
    return Column(children: [
      linha(TipoRacao.corte, TipoRacao.recria),
      const SizedBox(height: 8),
      linha(TipoRacao.leite, TipoRacao.creep),
    ]);
  }
}

/// Cartão verde com os botões, no topo de Fórmulas.
class CartaoFormular extends StatelessWidget {
  const CartaoFormular({super.key});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
        decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(20)),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Formule a ração do seu gado',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
          SizedBox(height: 2),
          Text('Quanto dar e quanto custa', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 15)),
          SizedBox(height: 14),
          BotoesRacao(),
        ]),
      );
}

String _faixa(double de, double ate) {
  String n(double v) => numeroBr(v, casas: v % 1 == 0 ? 0 : (v * 10 % 1 == 0 ? 1 : 2));
  return '${n(de)} a ${n(ate)}';
}

/// Quanto se costuma dar, por extenso.
String quantoSeDa(RacaoMercado m) => switch (m.medida) {
      MedidaRacao.peso => '${_faixa(m.de, m.ate)}% do peso',
      MedidaRacao.quilos => '${_faixa(m.de, m.ate)} kg por dia',
      MedidaRacao.litros => '1 kg para ${_faixa(m.de, m.ate)} litros',
    };

/// Ração e volumoso juntos no cocho.
String nomeDietaTotal(TipoRacao t) => t == TipoRacao.leite ? 'Dieta total no cocho' : 'Confinamento (dieta total)';

/// Rações que existem para o tipo de gado escolhido: por meta ou por tipo do mercado.
class TiposRacaoPage extends StatelessWidget {
  const TiposRacaoPage({super.key, required this.tipo});
  final TipoRacao tipo;

  @override
  Widget build(BuildContext context) {
    final (fundo, texto) = coresDaRacao(tipo);
    void abrir(RacaoMercado? m, {bool dietaTotal = false}) => Navigator.push(
        context, MaterialPageRoute(builder: (_) => FormularRacaoPage(tipo: tipo, mercado: m, dietaTotal: dietaTotal)));
    Widget minhaFormula(Reg f, {RacaoMercado? m, String? motivo}) {
      final fora = m == null ? const <String>[] : foraDoTipo(f, m);
      final c = CalculoFormula(f);
      final pb = proteinaDaFormula(f);
      return InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FormulaPage(formula: f))),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          color: fundo.withValues(alpha: 0.18),
          padding: const EdgeInsets.fromLTRB(22, 8, 6, 8),
          child: Row(children: [
            const Icon(Icons.receipt_long_outlined, size: 22, color: Cores.olivaEscuro),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${txt(f['nome'])} (${tipoFormula(f).toLowerCase()})', style: const TextStyle(fontWeight: FontWeight.w800)),
                Text([
                  if (pb != null) '${numeroBr(pb, casas: 0)}% de proteína',
                  '${numeroBr(c.gramasDia, casas: 0)} g/dia',
                  if (c.precoKg != null) '${moeda(c.precoKg)}/kg',
                ].join(' · ')),
                if (c.semPreco.isNotEmpty)
                  Text('Sem preço: ${c.semPreco.join(', ')}', style: const TextStyle(color: Cores.alerta)),
                if (motivo != null) Text('Sem tipo: $motivo', style: const TextStyle(color: Cores.alerta)),
                if (fora.isNotEmpty)
                  Text('Confira: ${fora.join(' e ')}',
                      style: const TextStyle(color: Cores.alerta, fontWeight: FontWeight.w700)),
              ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      );
    }

    Widget cartao(String nome, String quando, List<Widget> etiquetas, VoidCallback aoTocar, [RacaoMercado? m]) => CartaoRacao(
          tipo: tipo,
          aoTocar: aoTocar,
          filhos: [
            Text(nome, style: CartaoRacao.titulo),
            Text(quando),
            const SizedBox(height: 6),
            Wrap(spacing: 14, runSpacing: 4, children: etiquetas),
          ],
          embaixo: [
            if (m != null && formulasDaRacao(m).isNotEmpty) ...[
              const Padding(padding: EdgeInsets.fromLTRB(22, 2, 12, 4), child: Text('Suas fórmulas deste tipo')),
              for (final f in formulasDaRacao(m)) minhaFormula(f, m: m),
            ],
          ],
        );
    return Scaffold(
      appBar: AppBar(title: Text(tipo == TipoRacao.creep ? tipo.titulo : 'Ração: ${tipo.titulo}')),
      floatingActionButton: !Db.podeGravar('formulas')
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              icon: const Icon(Icons.add),
              label: const Text('Nova fórmula'),
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => FormulaPage(
                          tipoInicial: switch (tipo) { TipoRacao.creep => 'Ração creep', TipoRacao.leite => 'Ração leite', _ => null }))),
            ),
      body: ValueListenableBuilder(valueListenable: Db.changes, builder: (context, _, __) {
        final semTipo = formulasSemTipo(tipo);
        return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            DesenhoGado(tipo, largura: 88),
            const SizedBox(width: 14),
            Expanded(
              child: Text('Qual ração você quer fazer?',
                  style: TextStyle(color: texto, fontSize: 19, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        if (tipo != TipoRacao.creep) ...[
          Card(
            color: Cores.azul,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => abrir(null),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  const Icon(Icons.calculate_outlined, color: Cores.laranja, size: 34),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('O app calcula pela meta',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                      Text(
                          switch (tipo) {
                            TipoRacao.leite => 'Diga os litros de leite e o que a vaca come',
                            _ => 'Diga o ganho por dia e o pasto que ele come',
                          },
                          style: const TextStyle(color: Colors.white)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white),
                ]),
              ),
            ),
          ),
          const Secao('Ou escolha um tipo do mercado'),
        ],
        for (final m in racoesMercado[tipo]!)
          cartao(
              m.nome,
              m.quando,
              [
                EtiquetaRacao(Icons.science_outlined, '${m.pbRotulo} de proteína'),
                EtiquetaRacao(Icons.scale_outlined, quantoSeDa(m)),
                if (m.ganho.isNotEmpty) EtiquetaRacao(Icons.trending_up, 'Ganho ${m.ganho}'),
              ],
              () => abrir(m),
              m),
        if (tipo == TipoRacao.corte || tipo == TipoRacao.leite)
          cartao(
              nomeDietaTotal(tipo),
              tipo == TipoRacao.corte ? 'Gado fechado: ração e silagem ou cana juntas' : 'Ração e silagem misturadas para a vaca',
              [const EtiquetaRacao(Icons.calculate_outlined, 'O app calcula a ração e a silagem')],
              () => abrir(null, dietaTotal: true)),
        if (semTipo.isNotEmpty) ...[
          const Secao('Suas outras fórmulas'),
          const Padding(
            padding: EdgeInsets.fromLTRB(6, 0, 6, 6),
            child: Text('Toque na fórmula e escolha o tipo em "Aparece no atalho de ração como".'),
          ),
          Card(
            margin: const EdgeInsets.symmetric(vertical: 5),
            clipBehavior: Clip.antiAlias,
            child: Column(children: [for (final (f, motivo) in semTipo) minhaFormula(f, motivo: motivo)]),
          ),
        ],
        const Padding(
          padding: EdgeInsets.fromLTRB(6, 12, 6, 0),
          child: Text('Faixas de publicações da Embrapa e do SENAR e de rótulos de fábricas de ração. '
              'O ganho depende do pasto e do gado.'),
        ),
        ]);
      }),
    );
  }
}

/// Linha da lista de ingredientes: do cadastro da fazenda ou da tabela.
class _Linha {
  _Linha(this.ing, this.nome, this.precoKg, this.insumoId, this.usar);
  final Ingrediente ing;
  final String nome;
  final int? insumoId;
  double? precoKg;
  bool usar;
}

/// Diz o gado e os ingredientes; o app monta a mistura mais barata que atende.
class FormularRacaoPage extends StatefulWidget {
  const FormularRacaoPage({super.key, required this.tipo, this.mercado, this.dietaTotal = false});
  final TipoRacao tipo;

  /// Tipo do mercado; nulo quando a ração sai da meta de ganho ou de leite.
  final RacaoMercado? mercado;

  /// Pela meta, já começando com silagem no cocho (confinamento).
  final bool dietaTotal;

  @override
  State<FormularRacaoPage> createState() => _FormularRacaoPageState();
}

class _FormularRacaoPageState extends State<FormularRacaoPage> {
  TipoRacao get tipo => widget.tipo;
  bool get corte => tipo.porGanho;
  bool get recria => tipo == TipoRacao.recria;
  bool get leite => tipo == TipoRacao.leite;
  bool get creep => tipo == TipoRacao.creep;

  /// Creep é sempre uma ração do mercado.
  late final RacaoMercado? m = widget.mercado ?? (creep ? racoesMercado[TipoRacao.creep]!.first : null);
  bool get porLitro => m?.medida == MedidaRacao.litros;

  String categoria = categoriasCorte.first;
  // Novembro a abril, pasto verde; no resto do ano, seco. Dá para trocar na tela.
  late Volumoso volumoso = widget.dietaTotal
      ? volumosos.firstWhere((v) => v.nome == 'Silagem de milho')
      : volumosos[const {11, 12, 1, 2, 3, 4}.contains(DateTime.now().month) ? 0 : 1];
  late final peso = TextEditingController(text: m != null ? _n(m!.animal) : switch (tipo) {
    TipoRacao.corte => '400',
    TipoRacao.recria => '220',
    TipoRacao.leite => '450',
    TipoRacao.creep => '120',
  });
  late final ganho = TextEditingController(text: recria ? '0,5' : (widget.dietaTotal ? '1,4' : '0,8'));
  late final litros = TextEditingController(text: '12');
  late final gordura = TextEditingController(text: '3,5');
  late final parida = TextEditingController(text: '4');
  late final cabecas = TextEditingController(text: leite && vacasLeiteiras().isNotEmpty ? '${vacasLeiteiras().length}' : '1');
  late final dias = TextEditingController(text: (m?.preParto ?? false) ? '25' : (corte && widget.dietaTotal ? '100' : '120'));
  late final quanto = TextEditingController(text: _n(m?.quanto ?? 0));
  late final proteina = TextEditingController(text: _n(m?.pb ?? 0));
  late final sal = TextEditingController(text: _n(m?.sal ?? 0));
  late final precoPronta = TextEditingController();
  late final kgPronta = TextEditingController(text: '30');
  late final precoVol = TextEditingController();
  late final dose = TextEditingController(text: _n(m?.nucleo ?? (leite ? 3 : 4)));
  late final nome = TextEditingController();
  int batida = 500;
  late final sacos = TextEditingController();
  late final precoSaco = TextEditingController();
  late final maoObra = TextEditingController();
  late final _campos = [peso, ganho, litros, gordura, parida, cabecas, dias, precoVol, dose, quanto, proteina, sal, precoPronta, kgPronta, sacos, precoSaco, maoObra, nome];
  late final List<_Linha> linhas = _montarLinhas();
  bool _salvando = false;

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

  static String _n(double v) => numeroBr(v, casas: v % 1 == 0 ? 0 : (v * 10 % 1 == 0 ? 1 : 2));

  /// Bezerro novo não come ureia nem algodão; o pré-parto não leva cálcio a mais.
  bool _serve(Ingrediente i) {
    if (identical(i, salBranco)) return (m?.sal ?? 0) > 0;
    final x = m;
    if (x == null) return true;
    if (x.jovem && !i.bezerro) return false;
    if (identical(i, ureia)) return x.ureiaMax > 0;
    return !(x.preParto && i.ca > 20);
  }

  List<_Linha> _montarLinhas() {
    final r = <_Linha>[];
    final daFazenda = <Ingrediente>{};
    var temNucleo = false;
    final cadastro = [for (final i in insumos()) (i, ingredienteDoInsumo(txt(i['nome'])))];
    // Um núcleo só na mistura: o da categoria (creep, leite) vem primeiro.
    bool combina(Reg i) {
      final n = semAcento(txt(i['nome']));
      return creep ? n.contains('creep') : (leite ? n.contains('leite') : !n.contains('creep') && !n.contains('leite'));
    }

    cadastro.sort((a, b) => (combina(a.$1) ? 0 : 1).compareTo(combina(b.$1) ? 0 : 1));
    for (final (i, ing) in cadastro) {
      if (ing == null || !_serve(ing)) continue;
      final preco = precoKgInsumo(i);
      final ehNucleo = identical(ing, nucleo);
      if (ehNucleo && !combina(i)) continue;
      r.add(_Linha(ing, txt(i['nome']), preco, i['id'] as int, (preco ?? 0) > 0 && !(ehNucleo && temNucleo)));
      if (ehNucleo && (preco ?? 0) > 0) temNucleo = true;
      daFazenda.add(ing);
    }
    for (final ing in ingredientes) {
      if (daFazenda.contains(ing) || !_serve(ing)) continue;
      r.add(_Linha(ing, ing.nome, null, null, false));
    }
    int ordem(_Linha l) => (l.usar ? 0 : 100) + ingredientes.indexOf(l.ing);
    return r..sort((a, b) => ordem(a).compareTo(ordem(b)));
  }

  double _v(TextEditingController c) => lerNumero(c.text) ?? 0;
  int get _cab => _v(cabecas).round() < 1 ? 1 : _v(cabecas).round();
  double get _meses => _v(dias) <= 0 ? 4 : _v(dias) / 30;

  /// O que falta ou está fora do que a conta aceita.
  List<String> get _faltam {
    bool fora(TextEditingController c, num de, num ate) => _v(c) < de || _v(c) > ate;
    return [
      if (m == null && corte && fora(peso, 150, 630)) 'peso de 150 a 630 kg',
      if (m == null && leite && fora(peso, 300, 750)) 'peso de 300 a 750 kg',
      if (m != null && fora(peso, 35, 900)) 'peso de 35 a 900 kg',
      if (m == null && corte && fora(ganho, 0.1, 1.8)) 'ganho de 0,1 a 1,8 kg por dia',
      if (leite && (m == null || porLitro) && fora(litros, 1, 45)) 'leite de 1 a 45 litros',
      if (m == null && leite && fora(gordura, 2.5, 6)) 'gordura de 2,5 a 6%',
      if (m == null && leite && fora(parida, 0.2, 20)) 'meses de parida',
      // Fora do usual ainda calcula; o dobro da faixa já é engano de digitação.
      if (m != null && fora(quanto, m!.de / 2, m!.ate * 2)) 'quanto dar (o usual é ${quantoSeDa(m!)})',
      if (m != null && fora(proteina, 8, 50)) 'proteína de 8 a 50%',
      if (_salMarcado && fora(sal, 1, 40)) 'sal de 1 a 40%',
      if (linhas.any((l) => l.usar && identical(l.ing, nucleo)) && fora(dose, 0.5, 30)) 'dose do núcleo de 0,5 a 30%',
      if (!linhas.any((l) => l.usar && !identical(l.ing, nucleo) && !identical(l.ing, salBranco))) 'marcar os ingredientes que você tem',
    ];
  }

  double get _sacaria => _v(sacos) * _v(precoSaco);
  double _precoKg(RacaoSugerida r) => r.precoKg! + (_sacaria + _v(maoObra)) / batida;
  double _custoCab(RacaoSugerida r) => r.kgDia * _precoKg(r) + r.custoVolumoso;

  void _mudarBatida(int kg) => setState(() {
        for (final c in [sacos, maoObra]) {
          if (_v(c) > 0) c.text = _n(_v(c) * kg / batida).replaceAll('.', '');
        }
        batida = kg;
      });

  bool get _salMarcado => linhas.any((l) => l.usar && identical(l.ing, salBranco));

  RacaoSugerida? _formular() {
    if (_faltam.isNotEmpty) return null;
    return formularRacao(PedidoRacao(
      tipo: tipo,
      categoria: categoria,
      peso: _v(peso),
      ganho: _v(ganho),
      litros: _v(litros),
      gordura: _v(gordura),
      mesesParida: _v(parida),
      mercado: m,
      kgFixo: m?.kgDia(peso: _v(peso), quanto: _v(quanto), litros: _v(litros)) ?? 0,
      pbAlvo: _v(proteina),
      salPct: _salMarcado ? _v(sal) : 0,
      volumoso: m != null ? null : volumoso,
      precoVolumosoTon: _v(precoVol),
      nucleoPct: _v(dose),
      ofertas: [
        for (final l in linhas)
          if (l.usar) Oferta(l.ing, l.nome, l.precoKg!, insumoId: l.insumoId),
      ],
    ));
  }

  Future<void> _preco(_Linha l) async {
    final insumo = l.insumoId == null ? null : Db.registro('insumos', l.insumoId);
    final kgSaco = (insumo?['kg_saco'] as num?)?.toDouble() ?? 0;
    final emb = kgSaco > 0 ? kgSaco : l.ing.kgSaco;
    final r = await perguntarPreco(context, l.nome, precoKg: l.precoKg, kgSaco: emb);
    if (r == null || !mounted) return;
    setState(() {
      l.precoKg = r.$1 / r.$2;
      _usar(l);
    });
  }

  /// Marca o ingrediente; núcleo é um só por mistura.
  void _usar(_Linha l) {
    if (identical(l.ing, nucleo)) {
      for (final x in linhas) {
        if (identical(x.ing, nucleo)) x.usar = false;
      }
    }
    l.usar = true;
  }

  void _marcar(_Linha l, bool v) {
    if (!v) return setState(() => l.usar = false);
    if ((l.precoKg ?? 0) <= 0) {
      _preco(l);
    } else {
      setState(() => _usar(l));
    }
  }

  String get _sugestao => m != null ? '${m!.nome} · ${numeroBr(_v(peso), casas: 0)} kg' : switch (tipo) {
        TipoRacao.corte || TipoRacao.recria => '${tipo.titulo} · $categoria ${numeroBr(_v(peso), casas: 0)} kg',
        TipoRacao.leite => 'Leite ${numeroBr(_v(litros), casas: 0)} litros',
        TipoRacao.creep => 'Creep ${numeroBr(_v(peso), casas: 0)} kg',
      };

  /// Guarda em Fórmulas; com [bater], segue direto para o registro da batida.
  Future<void> _salvar(RacaoSugerida r, {bool bater = false}) async {
    setState(() => _salvando = true);
    final f = await salvarRacao(r, tipo: tipo, nome: nulo(nome.text) ?? _sugestao, peso: _v(peso), kgBatida: batida.toDouble(), cabecas: _cab, meses: _meses, data: hojeIso(), racao: m?.nome,
        sacos: _v(sacos), precoSaco: _v(precoSaco), maoObra: _v(maoObra));
    if (!mounted) return;
    avisar(context, 'Ração salva em Fórmulas.');
    final nav = Navigator.of(context);
    nav.pushReplacement(MaterialPageRoute(builder: (_) => FormulaPage(formula: f)));
    if (bater) nav.push(MaterialPageRoute(builder: (_) => GerarBatidaPage(formulaFixa: f)));
  }

  @override
  Widget build(BuildContext context) {
    final faltam = _faltam;
    final r = _formular();
    final pronta = r != null && !r.dispensa && r.itens.isNotEmpty;
    return AvisoSairSemSalvar(
      child: Scaffold(
        appBar: AppBar(title: Text(m?.nome ?? (widget.dietaTotal ? nomeDietaTotal(tipo) : 'Ração: ${tipo.titulo}'))),
        bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
          FaixaResposta(
            r == null
                ? 'Falta: ${faltam.join(', ')}'
                : pronta
                    ? 'Dar ${pesoRacao(r.kgDia)} por cabeça por dia · ${moeda(r.kgDia * _precoKg(r))}'
                    : 'Não precisa de ração',
            alerta: r != null && r.faltas.isNotEmpty,
          ),
          if (Db.podeGravar('formulas'))
            BotaoSalvar(onPressed: pronta && !_salvando ? () => _salvar(r) : null, texto: 'Salvar em Fórmulas'),
        ]),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          _topo(),
          Secao(creep ? 'Os bezerros' : (leite && !(m?.jovem ?? false) ? 'As vacas' : 'O gado')),
          ...(m != null ? _doMercado(m!) : _animal()),
          if (m == null) ...[
            const Secao('O que ele come além da ração'),
            escolha('Pasto ou volumoso', volumoso.nome, [for (final v in volumosos) v.nome],
                (n) => setState(() => volumoso = volumosos.firstWhere((v) => v.nome == n, orElse: () => volumoso))),
            if (!volumoso.pasto) ...[gap, campoTexto(precoVol, r'Custo da tonelada (R$)', numero: true)],
            const Secao('A ração'),
            campoNomeRacao(nome, sugestao: _sugestao),
          ],
          const Secao('Ingredientes'),
          const Text('Marque o que tem ou pode comprar. O app escolhe a mistura mais barata.'),
          const SizedBox(height: 6),
          for (final l in linhas) _ingrediente(l, r),
          if (linhas.any((l) => l.usar && identical(l.ing, nucleo))) ...[
            gap,
            campoTexto(dose, 'Dose do núcleo (veja no rótulo)', numero: true, sufixo: '% da ração'),
          ],
          if (_salMarcado) ...[
            gap,
            campoTexto(sal, 'Sal branco, para segurar o consumo', numero: true, sufixo: '% da ração'),
          ],
          const Secao('A batida'),
          CamposBatida(tamanho: batida, aoMudar: _mudarBatida, sacos: sacos, precoSaco: precoSaco, maoObra: maoObra),
          ...ondeAparece(
            tipo: campoCalculado('Tipo', r == null || r.kgDia <= 0 ? '' : tipoDaRacao(tipo, r.kgDia)),
            atalho: campoCalculado('Aparece no atalho de ração como', m?.nome ?? 'Automático, pela receita'),
          ),
          if (r != null) ..._resultado(r),
        ]),
      ),
    );
  }

  Widget _topo() => TopoRacao(
        tipo,
        m != null ? '${m!.quando}.' : switch (tipo) {
          TipoRacao.corte => 'Diga o peso e quanto quer que ganhe por dia.',
          TipoRacao.recria => 'Diga o peso e o ganho por dia que quer até a engorda.',
          TipoRacao.leite => 'Diga quantos litros a vaca dá por dia.',
          TipoRacao.creep => 'Ração no cocho privativo, só para os bezerros.',
        },
      );

  List<Widget> _doMercado(RacaoMercado m) => [
        if (porLitro) ...[
          doisCampos(campoTexto(litros, 'Leite por vaca', numero: true, sufixo: 'L/dia'),
              campoTexto(peso, 'Peso da vaca', numero: true, sufixo: 'kg')),
          gap,
          doisCampos(campoTexto(cabecas, 'Vacas', numero: true), campoTexto(dias, 'Dias de trato', numero: true)),
        ] else ...[
          doisCampos(campoTexto(peso, 'Peso médio', numero: true, sufixo: 'kg'),
              campoTexto(cabecas, creep ? 'Bezerros' : 'Cabeças', numero: true)),
          gap,
          campoTexto(dias, creep ? 'Dias até a desmama' : 'Dias de trato', numero: true),
        ],
        const Secao('A ração'),
        campoNomeRacao(nome, sugestao: _sugestao),
        gap,
        doisCampos(
          campoTexto(proteina, 'Proteína', numero: true, sufixo: '%'),
          campoTexto(
              quanto,
              switch (m.medida) {
                MedidaRacao.peso => 'Quanto dar por dia',
                MedidaRacao.quilos => 'Quanto dar por dia',
                MedidaRacao.litros => '1 kg de ração para',
              },
              numero: true,
              sufixo: switch (m.medida) { MedidaRacao.peso => '% do peso', MedidaRacao.quilos => 'kg', MedidaRacao.litros => 'litros' }),
        ),
        const SizedBox(height: 6),
        Text(quantoPorCabeca(m.kgDia(peso: _v(peso), quanto: _v(quanto), litros: _v(litros)), _v(peso))),
        Text('No mercado: ${m.pbRotulo} de proteína · ${quantoSeDa(m)}'
            '${m.ganho.isEmpty ? '' : ' · ganho de ${m.ganho}'}.'),
      ];

  List<Widget> _animal() => switch (tipo) {
        TipoRacao.corte || TipoRacao.recria => [
            escolha('Categoria', categoria, categoriasCorte, (v) => setState(() => categoria = v ?? categoria)),
            gap,
            doisCampos(campoTexto(peso, 'Peso médio', numero: true, sufixo: 'kg'),
                campoTexto(ganho, 'Ganho por dia', numero: true, sufixo: 'kg')),
            gap,
            doisCampos(campoTexto(cabecas, 'Cabeças', numero: true), campoTexto(dias, 'Dias de trato', numero: true)),
          ],
        TipoRacao.leite => [
            doisCampos(campoTexto(litros, 'Leite por vaca', numero: true, sufixo: 'L/dia'),
                campoTexto(peso, 'Peso da vaca', numero: true, sufixo: 'kg')),
            gap,
            doisCampos(campoTexto(gordura, 'Gordura do leite', numero: true, sufixo: '%'),
                campoTexto(parida, 'Parida há', numero: true, sufixo: 'meses')),
            gap,
            doisCampos(campoTexto(cabecas, 'Vacas', numero: true), campoTexto(dias, 'Dias de trato', numero: true)),
          ],
        // Creep passa sempre por _doMercado.
        TipoRacao.creep => const [],
      };

  Widget _ingrediente(_Linha l, RacaoSugerida? r) {
    // Marcado que não entrou na mistura mais barata fica sem quilos.
    final q = r?.kgDia == 0
        ? null
        : r?.batida(batida.toDouble()).where((e) => identical(e.$1.ing, l.ing) && e.$1.insumoId == l.insumoId).firstOrNull?.$2;
    return LinhaIngrediente(
      nome: l.nome,
      usar: l.usar,
      aoMarcar: (v) => _marcar(l, v),
      precoKg: l.precoKg,
      aoPreco: () => _preco(l),
      quilos: r == null || r.dispensa ? null : (q ?? 0),
    );
  }

  List<Widget> _resultado(RacaoSugerida r) {
    if (r.dispensa || r.itens.isEmpty) {
      return [
        const Secao('Resultado'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(r.faltas.isEmpty && m == null
                ? 'O ${volumoso.pasto ? 'pasto' : 'volumoso'} já dá conta deste resultado. Deixe sal mineral à vontade no cocho.'
                : 'Não dá para montar com estes ingredientes. Falta ${r.faltas.join(' e ')}.'),
          ),
        ),
      ];
    }
    return [
      if (r.faltas.isNotEmpty) ...[
        gap,
        Card(
          color: const Color(0xFFFDE7E5),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              'Com estes ingredientes não chega: falta ${r.faltas.join(' e ')}. '
              '${r.faltas.contains('proteína') ? 'Marque um farelo (soja, algodão ou DDG). ' : ''}'
              '${r.faltas.contains('energia (NDT)') ? 'Marque milho ou sorgo, ou baixe a meta.' : ''}',
              style: const TextStyle(color: Cores.alerta, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
      ContaRacao(
        kgCab: r.kgDia,
        precoKg: _precoKg(r),
        custoVolumoso: r.custoVolumoso,
        pb: r.pb,
        ndt: r.ndt,
        extras: [
          if (corte && m == null) 'Custo por kg ganho: ${moeda(_custoCab(r) / _v(ganho))}',
          if (leite && (m == null || porLitro)) 'Custo por litro de leite: ${moeda(_custoCab(r) / _v(litros))}',
          if (m == null && !volumoso.pasto)
            '${volumoso.nome}: ${kg(r.kgVolumoso)} por cabeça por dia${r.custoVolumoso > 0 ? ' (${moeda(r.custoVolumoso)})' : ''}',
        ],
        cabecas: _cab,
        dias: _v(dias) <= 0 ? 120 : _v(dias).round(),
        batida: batida.toDouble(),
        receita: [for (final (o, q) in r.batida(batida.toDouble())) (o.nome, q, q * o.precoKg)],
        sacaria: _sacaria,
        maoObra: _v(maoObra),
        precoPronta: precoPronta,
        kgPronta: kgPronta,
        aoBater: Db.podeGravar('formulas') && !_salvando ? () => _salvar(r, bater: true) : null,
        cuidados: [
        if (r.minerais.isNotEmpty)
          '• Falta ${r.minerais.join(' e ')} na mistura: marque ${[
            if (r.minerais.contains('cálcio')) 'o calcário',
            if (r.minerais.contains('fósforo')) 'o fosfato bicálcico',
          ].join(' e ')}, ou garanta com o sal mineral no cocho.',
        if (r.temUreia)
          cuidadoUreia,
        if ((m?.sal ?? 0) > 0)
          _salMarcado
              ? cuidadoSal
              : '• Sem sal na mistura, o gado come além da conta: marque o sal branco ou dê a quantidade certa todo dia.',
        if (m == null && volumoso.pasto)
          '• Dê a quantidade certa todo dia. A mistura não tem sal para segurar o consumo: não deixe à vontade.',
        ?cuidadoComecar(r.kgDia, porLitro ? 0 : _v(peso)),
        if (m?.preParto ?? false)
          '• Pré-parto: use núcleo próprio para essa fase e pouco sal. Calcário e fosfato ficam de fora para evitar febre do leite.',
        if (leite && (m?.jovem ?? false))
          '• Sem ureia nem algodão: é ração de animal novo.',
        if (!r.itens.any((i) => identical(i.oferta.ing, nucleo)))
          cuidadoSemNucleo
        else
          cuidadoNucleo,
        if (creep) cuidadoCreep,
        if (corte && m == null) '• Contas para Nelore e zebuínos (BR-CORTE 2023). Gado cruzado pode comer mais.',
        cuidadoComposicao,
        ],
      ),
    ];
  }
}
