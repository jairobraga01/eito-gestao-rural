import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/formular_racao.dart';
import '../dados/leite.dart' show vacasLeiteiras;
import '../dados/proteinado.dart' show CalculoFormula, insumos, precoKgInsumo, tipoFormula;
import '../dados/racoes_mercado.dart';
import '../dados/tipo_da_formula.dart';
import '../tema.dart';
import '../util/util.dart';
import 'desenho_gado.dart';
import 'proteinado.dart' show FormulaPage;

/// Cores dos botões: fundo e texto.
(Color, Color) coresDaRacao(TipoRacao t) => switch (t) {
      TipoRacao.corte => (const Color(0xFFF2C230), const Color(0xFF3A2A00)),
      TipoRacao.recria => (const Color(0xFF8CC8F0), const Color(0xFF06283F)),
      TipoRacao.leite => (const Color(0xFF8FD16A), const Color(0xFF12350A)),
      TipoRacao.creep => (const Color(0xFFFFA45C), const Color(0xFF431C00)),
    };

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
                      ]),
                    ),
                    Icon(Icons.chevron_right, color: texto, size: 30),
                  ]),
                ),
        ),
      );
    }

    if (!ladoALado) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final t in TipoRacao.values) Padding(padding: const EdgeInsets.only(bottom: 10), child: botao(t)),
      ]);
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
    Widget etiqueta(IconData icone, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: 17, color: Cores.olivaEscuro),
          const SizedBox(width: 4),
          Flexible(child: Text(t, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Cores.olivaEscuro))),
        ]);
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

    Widget cartao(String nome, String quando, List<Widget> etiquetas, VoidCallback aoTocar, [RacaoMercado? m]) => Card(
          margin: const EdgeInsets.symmetric(vertical: 5),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            InkWell(
                onTap: aoTocar,
                child: IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Container(width: 10, color: fundo),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(nome, style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800)),
                          Text(quando),
                          const SizedBox(height: 6),
                          Wrap(spacing: 14, runSpacing: 4, children: etiquetas),
                        ]),
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                    const SizedBox(width: 6),
                  ]),
                ),
              ),
            if (m != null && formulasDaRacao(m).isNotEmpty) ...[
              const Padding(padding: EdgeInsets.fromLTRB(22, 2, 12, 4), child: Text('Suas fórmulas deste tipo')),
              for (final f in formulasDaRacao(m)) minhaFormula(f, m: m),
            ],
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: Text(tipo == TipoRacao.creep ? tipo.titulo : 'Ração: ${tipo.titulo}')),
      body: ValueListenableBuilder(valueListenable: Db.changes, builder: (context, _, __) {
        final semTipo = formulasSemTipo(tipo);
        return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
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
                etiqueta(Icons.science_outlined, '${m.pbRotulo} de proteína'),
                etiqueta(Icons.scale_outlined, quantoSeDa(m)),
                if (m.ganho.isNotEmpty) etiqueta(Icons.trending_up, 'Ganho ${m.ganho}'),
              ],
              () => abrir(m),
              m),
        if (tipo == TipoRacao.corte || tipo == TipoRacao.leite)
          cartao(
              nomeDietaTotal(tipo),
              tipo == TipoRacao.corte ? 'Gado fechado: ração e silagem ou cana juntas' : 'Ração e silagem misturadas para a vaca',
              [etiqueta(Icons.calculate_outlined, 'O app calcula a ração e a silagem')],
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
  late final batida = TextEditingController(text: '500');
  late final _campos = [peso, ganho, litros, gordura, parida, cabecas, dias, precoVol, dose, batida, quanto, proteina, sal, precoPronta, kgPronta];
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
      if (fora(batida, 1, 50000)) 'tamanho da batida',
      if (!linhas.any((l) => l.usar && !identical(l.ing, nucleo) && !identical(l.ing, salBranco))) 'marcar os ingredientes que você tem',
    ];
  }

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
    String n(double v) => numeroBr(v, casas: v % 1 == 0 ? 0 : 2);
    final preco = TextEditingController(text: l.precoKg == null ? '' : n(l.precoKg! * emb).replaceAll('.', ''));
    final quilos = TextEditingController(text: n(emb).replaceAll('.', ''));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Preço · ${l.nome}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          campoTexto(preco, r'Preço do saco (R$)', numero: true, foco: true),
          gap,
          campoTexto(quilos, 'Peso do saco', numero: true, sufixo: 'kg'),
          gap,
          const Text('Comprou a granel? Ponha o preço da tonelada e 1000 kg.'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
        ],
      ),
    );
    final p = lerNumero(preco.text) ?? 0, q = lerNumero(quilos.text) ?? 0;
    // O diálogo ainda usa os campos enquanto fecha.
    WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(milliseconds: 400), () {
          preco.dispose();
          quilos.dispose();
        }));
    if (ok != true || !mounted) return;
    if (p <= 0 || q <= 0) return avisar(context, 'Informe o preço e o peso do saco.');
    setState(() {
      l.precoKg = p / q;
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

  Future<void> _salvar(RacaoSugerida r) async {
    final sugestao = m != null ? '${m!.nome} · ${numeroBr(_v(peso), casas: 0)} kg' : switch (tipo) {
      TipoRacao.corte || TipoRacao.recria => '${tipo.titulo} · $categoria ${numeroBr(_v(peso), casas: 0)} kg',
      TipoRacao.leite => 'Leite ${numeroBr(_v(litros), casas: 0)} litros',
      TipoRacao.creep => 'Creep ${numeroBr(_v(peso), casas: 0)} kg',
    };
    final c = TextEditingController(text: sugestao);
    final nome = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Salvar em Fórmulas'),
        content: campoTexto(c, 'Nome da ração', foco: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, nulo(c.text) ?? sugestao), child: const Text('Salvar')),
        ],
      ),
    );
    Future.delayed(const Duration(milliseconds: 400), c.dispose);
    if (nome == null || !mounted) return;
    setState(() => _salvando = true);
    final f = await salvarRacao(r, tipo: tipo, nome: nome, kgBatida: _v(batida), cabecas: _cab, meses: _meses, data: hojeIso(), racao: m?.nome);
    if (!mounted) return;
    avisar(context, 'Ração salva em Fórmulas.');
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => FormulaPage(formula: f)));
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
          Container(
            width: double.infinity,
            color: r != null && r.faltas.isNotEmpty ? Cores.alerta : Cores.azul,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
              r == null
                  ? 'Falta: ${faltam.join(', ')}'
                  : pronta
                      ? 'Dar ${_peso(r.kgDia)} por cabeça por dia · ${moeda(r.custoRacao)}'
                      : 'Não precisa de ração',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
            ),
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
          ],
          const Secao('Ingredientes que você tem'),
          const Text('Marque o que tem ou pode comprar. O app escolhe a mistura mais barata.'),
          const SizedBox(height: 6),
          for (final l in linhas) _ingrediente(l),
          if (linhas.any((l) => l.usar && identical(l.ing, nucleo))) ...[
            gap,
            campoTexto(dose, 'Dose do núcleo (veja no rótulo)', numero: true, sufixo: '% da ração'),
          ],
          if (_salMarcado) ...[
            gap,
            campoTexto(sal, 'Sal branco, para segurar o consumo', numero: true, sufixo: '% da ração'),
          ],
          if (r != null) ..._resultado(r),
        ]),
      ),
    );
  }

  String _peso(double kg) => kg < 1 ? '${numeroBr(kg * 1000, casas: 0)} g' : '${numeroBr(kg, casas: 2)} kg';

  Widget _topo() {
    final (fundo, texto) = coresDaRacao(tipo);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        DesenhoGado(tipo, largura: 88),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            m != null ? '${m!.quando}.' : switch (tipo) {
              TipoRacao.corte => 'Diga o peso e quanto quer que ganhe por dia.',
              TipoRacao.recria => 'Diga o peso e o ganho por dia que quer até a engorda.',
              TipoRacao.leite => 'Diga quantos litros a vaca dá por dia.',
              TipoRacao.creep => 'Ração no cocho privativo, só para os bezerros.',
            },
            style: TextStyle(color: texto, fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
      ]),
    );
  }

  Widget _dois(Widget a, Widget b) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);

  List<Widget> _doMercado(RacaoMercado m) => [
        if (porLitro) ...[
          _dois(campoTexto(litros, 'Leite por vaca', numero: true, sufixo: 'L/dia'),
              campoTexto(peso, 'Peso da vaca', numero: true, sufixo: 'kg')),
          gap,
          _dois(campoTexto(cabecas, 'Vacas', numero: true), campoTexto(dias, 'Dias de trato', numero: true)),
        ] else ...[
          _dois(campoTexto(peso, 'Peso médio', numero: true, sufixo: 'kg'),
              campoTexto(cabecas, creep ? 'Bezerros' : 'Cabeças', numero: true)),
          gap,
          campoTexto(dias, creep ? 'Dias até a desmama' : 'Dias de trato', numero: true),
        ],
        const Secao('A ração'),
        _dois(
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
        Text('No mercado: ${m.pbRotulo} de proteína · ${quantoSeDa(m)}'
            '${m.ganho.isEmpty ? '' : ' · ganho de ${m.ganho}'}.'),
      ];

  List<Widget> _animal() => switch (tipo) {
        TipoRacao.corte || TipoRacao.recria => [
            escolha('Categoria', categoria, categoriasCorte, (v) => setState(() => categoria = v ?? categoria)),
            gap,
            _dois(campoTexto(peso, 'Peso médio', numero: true, sufixo: 'kg'),
                campoTexto(ganho, 'Ganho por dia', numero: true, sufixo: 'kg')),
            gap,
            _dois(campoTexto(cabecas, 'Cabeças', numero: true), campoTexto(dias, 'Dias de trato', numero: true)),
          ],
        TipoRacao.leite => [
            _dois(campoTexto(litros, 'Leite por vaca', numero: true, sufixo: 'L/dia'),
                campoTexto(peso, 'Peso da vaca', numero: true, sufixo: 'kg')),
            gap,
            _dois(campoTexto(gordura, 'Gordura do leite', numero: true, sufixo: '%'),
                campoTexto(parida, 'Parida há', numero: true, sufixo: 'meses')),
            gap,
            _dois(campoTexto(cabecas, 'Vacas', numero: true), campoTexto(dias, 'Dias de trato', numero: true)),
          ],
        // Creep passa sempre por _doMercado.
        TipoRacao.creep => const [],
      };

  Widget _ingrediente(_Linha l) => Card(
        margin: const EdgeInsets.symmetric(vertical: 3),
        color: l.usar ? const Color(0xFFE3F3E6) : null,
        child: Row(children: [
          Checkbox(value: l.usar, onChanged: (v) => _marcar(l, v ?? false)),
          Expanded(
            child: InkWell(
              onTap: () => _marcar(l, !l.usar),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(l.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          ),
          TextButton(
            onPressed: () => _preco(l),
            child: Text((l.precoKg ?? 0) > 0 ? '${moeda(l.precoKg)}/kg' : 'Pôr preço'),
          ),
        ]),
      );

  /// Compara o quilo feito na fazenda com o da ração comprada pronta.
  Widget _comparar(RacaoSugerida r, double kgPeriodo) {
    final pronta = _v(precoPronta) / _v(kgPronta), dif = pronta - r.precoKg!;
    final fazer = dif > 0;
    return Card(
      color: fazer ? const Color(0xFFE3F3E6) : const Color(0xFFFFF3D6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              dif.abs() < 0.005
                  ? 'Dá no mesmo'
                  : '${fazer ? 'Fazer' : 'Comprar pronta'} sai ${moeda(dif.abs())} mais barato por quilo',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)),
          Text('Pronta: ${moeda(pronta)}/kg · Feita aqui: ${moeda(r.precoKg)}/kg'),
          Text('Diferença no período: ${moeda(dif.abs() * kgPeriodo)}'),
          const Text('Não conta mão de obra nem o moinho. Compare rações com a mesma proteína.'),
        ]),
      ),
    );
  }

  List<Widget> _resultado(RacaoSugerida r) {
    final cs = Theme.of(context).colorScheme;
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
    final diasN = _v(dias) <= 0 ? 120 : _v(dias).round();
    final lote = r.kgDia * _cab;
    final negrito = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800);
    final total = _v(batida);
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
      const Secao('Quanto dar e quanto custa'),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: Kpi('Por cabeça por dia', _peso(r.kgDia), icone: Icons.scale_outlined, linhas: 3)),
          Expanded(child: Kpi('Custo por cabeça por dia', moeda(r.custoDia), icone: Icons.attach_money, linhas: 3)),
        ]),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Preço do quilo da ração: ${moeda(r.precoKg)}'),
            Text('${numeroBr(r.pb, casas: 0)}% de proteína bruta · ${numeroBr(r.ndt, casas: 0)}% de NDT'),
            if (corte && m == null) Text('Custo por kg ganho: ${moeda(r.custoDia / _v(ganho))}'),
            if (leite && (m == null || porLitro)) Text('Custo por litro de leite: ${moeda(r.custoDia / _v(litros))}'),
            if (m == null && !volumoso.pasto)
              Text('${volumoso.nome}: ${kg(r.kgVolumoso)} por cabeça por dia${r.custoVolumoso > 0 ? ' (${moeda(r.custoVolumoso)})' : ''}'),
            const Divider(),
            Text('$_cab ${_cab == 1 ? 'cabeça' : 'cabeças'}, $diasN dias', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('Por dia: ${lote < 10 ? _peso(lote) : kg(lote)} · ${moeda(r.custoDia * _cab)}'),
            Text('No período: ${kg(lote * diasN)} · ${moeda(r.custoDia * _cab * diasN)}'),
          ]),
        ),
      ),
      const Secao('Fazer ou comprar pronta?'),
      _dois(campoTexto(precoPronta, r'Preço do saco (R$)', numero: true),
          campoTexto(kgPronta, 'Peso do saco', numero: true, sufixo: 'kg')),
      if (_v(precoPronta) > 0 && _v(kgPronta) > 0) ...[const SizedBox(height: 8), _comparar(r, lote * diasN)],
      const Secao('A receita'),
      campoTexto(batida, 'Tamanho da batida', numero: true, sufixo: 'kg'),
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(children: [
            for (final (o, q) in r.batida(total))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(o.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('${numeroBr(q / total * 100, casas: 1)}% · ${moeda(q * o.precoKg)}',
                          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14)),
                    ]),
                  ),
                  Text('${numeroBr(q, casas: total < 200 ? 2 : 1)} kg', style: negrito),
                ]),
              ),
          ]),
        ),
      ),
      const Secao('Cuidados'),
      Text([
        if (r.minerais.isNotEmpty)
          '• Falta ${r.minerais.join(' e ')} na mistura: marque ${[
            if (r.minerais.contains('cálcio')) 'o calcário',
            if (r.minerais.contains('fósforo')) 'o fosfato bicálcico',
          ].join(' e ')}, ou garanta com o sal mineral no cocho.',
        if (r.temUreia)
          '• Tem ureia: comece com um terço da dose e suba em 2 semanas, misture bem e não deixe molhar no cocho. Ureia em excesso mata. '
              'Nunca dê para bezerro mamando nem para cavalo.',
        if ((m?.sal ?? 0) > 0)
          _salMarcado
              ? '• O sal segura o consumo. Se comerem demais, aumente o sal; se comerem pouco, diminua. Deixe água à vontade.'
              : '• Sem sal na mistura, o gado come além da conta: marque o sal branco ou dê a quantidade certa todo dia.',
        if (m == null && volumoso.pasto)
          '• Dê a quantidade certa todo dia. A mistura não tem sal para segurar o consumo: não deixe à vontade.',
        if (!porLitro && r.kgDia > _v(peso) * 0.006)
          '• Aumente aos poucos: até 0,5% do peso na primeira semana, 1% na segunda e 1,5% na terceira. Divida em dois tratos.'
        else if (r.kgDia > 2)
          '• Aumente a ração aos poucos, em 2 semanas, e divida em dois tratos.',
        if (m?.preParto ?? false)
          '• Pré-parto: use núcleo próprio para essa fase e pouco sal. Calcário e fosfato ficam de fora para evitar febre do leite.',
        if (leite && (m?.jovem ?? false))
          '• Sem ureia nem algodão: é ração de animal novo.',
        if (!r.itens.any((i) => identical(i.oferta.ing, nucleo)))
          '• Sem núcleo na mistura: deixe sal mineral no cocho.'
        else
          '• Siga a dose do rótulo do núcleo. Se tiver monensina, não deixe cavalo comer.',
        if (creep) '• Cocho cercado, onde só o bezerro passa, perto de onde as vacas descansam.',
        if (corte && m == null) '• Contas para Nelore e zebuínos (BR-CORTE 2023). Gado cruzado pode comer mais.',
        '• Usa a composição média dos alimentos. A análise do seu pasto ou silagem muda a conta: confira com o zootecnista ou veterinário.',
      ].join('\n\n')),
    ];
  }
}
