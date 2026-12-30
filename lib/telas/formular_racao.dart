import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/formular_racao.dart';
import '../dados/leite.dart' show vacasLeiteiras;
import '../dados/proteinado.dart' show insumos, precoKgInsumo;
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
    Navigator.push(context, MaterialPageRoute(builder: (_) => FormularRacaoPage(tipo: t)));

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
  const FormularRacaoPage({super.key, required this.tipo});
  final TipoRacao tipo;

  @override
  State<FormularRacaoPage> createState() => _FormularRacaoPageState();
}

class _FormularRacaoPageState extends State<FormularRacaoPage> {
  TipoRacao get tipo => widget.tipo;
  bool get corte => tipo.porGanho;
  bool get recria => tipo == TipoRacao.recria;
  bool get leite => tipo == TipoRacao.leite;
  bool get creep => tipo == TipoRacao.creep;

  String categoria = categoriasCorte.first;
  double ofertaPv = 0.5;
  // Novembro a abril, pasto verde; no resto do ano, seco. Dá para trocar na tela.
  Volumoso volumoso = volumosos[const {11, 12, 1, 2, 3, 4}.contains(DateTime.now().month) ? 0 : 1];
  late final peso = TextEditingController(text: switch (tipo) {
    TipoRacao.corte => '400',
    TipoRacao.recria => '220',
    TipoRacao.leite => '450',
    TipoRacao.creep => '120',
  });
  late final ganho = TextEditingController(text: recria ? '0,5' : '0,8');
  late final litros = TextEditingController(text: '12');
  late final gordura = TextEditingController(text: '3,5');
  late final parida = TextEditingController(text: '4');
  late final cabecas = TextEditingController(text: leite && vacasLeiteiras().isNotEmpty ? '${vacasLeiteiras().length}' : '1');
  late final dias = TextEditingController(text: '120');
  late final precoVol = TextEditingController();
  // Dose que a fórmula de creep da planilha usa (40 kg em 400) e a usual nos outros.
  late final dose = TextEditingController(text: creep ? '10' : (leite ? '3' : '4'));
  late final batida = TextEditingController(text: '500');
  late final _campos = [peso, ganho, litros, gordura, parida, cabecas, dias, precoVol, dose, batida];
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
      if (ing == null || (creep && !ing.bezerro)) continue;
      final preco = precoKgInsumo(i);
      final ehNucleo = identical(ing, nucleo);
      if (ehNucleo && !combina(i)) continue;
      r.add(_Linha(ing, txt(i['nome']), preco, i['id'] as int, (preco ?? 0) > 0 && !(ehNucleo && temNucleo)));
      if (ehNucleo && (preco ?? 0) > 0) temNucleo = true;
      daFazenda.add(ing);
    }
    for (final ing in ingredientes) {
      if (daFazenda.contains(ing) || (creep && !ing.bezerro)) continue;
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
      if (corte && fora(peso, 150, 630)) 'peso de 150 a 630 kg',
      if (leite && fora(peso, 300, 750)) 'peso de 300 a 750 kg',
      if (creep && fora(peso, 50, 280)) 'peso de 50 a 280 kg',
      if (corte && fora(ganho, 0.1, 1.8)) 'ganho de 0,1 a 1,8 kg por dia',
      if (leite && fora(litros, 1, 45)) 'leite de 1 a 45 litros',
      if (leite && fora(gordura, 2.5, 6)) 'gordura de 2,5 a 6%',
      if (leite && fora(parida, 0.2, 20)) 'meses de parida',
      if (linhas.any((l) => l.usar && identical(l.ing, nucleo)) && fora(dose, 0.5, 30)) 'dose do núcleo de 0,5 a 30%',
      if (fora(batida, 1, 50000)) 'tamanho da batida',
      if (!linhas.any((l) => l.usar && !identical(l.ing, nucleo))) 'marcar os ingredientes que você tem',
    ];
  }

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
      ofertaPv: ofertaPv,
      volumoso: creep ? null : volumoso,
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
    final sugestao = switch (tipo) {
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
    final f = await salvarRacao(r, tipo: tipo, nome: nome, kgBatida: _v(batida), cabecas: _cab, meses: _meses, data: hojeIso());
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
        appBar: AppBar(title: Text(creep ? tipo.titulo : 'Ração: ${tipo.titulo}')),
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
          Secao(creep ? 'Os bezerros' : (leite ? 'As vacas' : 'O gado')),
          ..._animal(),
          if (!creep) ...[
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
            switch (tipo) {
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
        TipoRacao.creep => [
            _dois(campoTexto(peso, 'Peso médio', numero: true, sufixo: 'kg'), campoTexto(cabecas, 'Bezerros', numero: true)),
            gap,
            campoTexto(dias, 'Dias até a desmama', numero: true),
            gap,
            const Text('Quanto oferecer (% do peso do bezerro)'),
            const SizedBox(height: 6),
            SegmentedButton<double>(
              segments: const [
                ButtonSegment(value: 0.5, label: Text('0,5%')),
                ButtonSegment(value: 0.75, label: Text('0,75%')),
                ButtonSegment(value: 1.0, label: Text('1%')),
              ],
              selected: {ofertaPv},
              onSelectionChanged: (s) => setState(() => ofertaPv = s.first),
            ),
          ],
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

  List<Widget> _resultado(RacaoSugerida r) {
    final cs = Theme.of(context).colorScheme;
    if (r.dispensa || r.itens.isEmpty) {
      return [
        const Secao('Resultado'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(r.faltas.isEmpty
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
            if (corte) Text('Custo por kg ganho: ${moeda(r.custoDia / _v(ganho))}'),
            if (leite) Text('Custo por litro de leite: ${moeda(r.custoDia / _v(litros))}'),
            if (!creep && !volumoso.pasto)
              Text('${volumoso.nome}: ${kg(r.kgVolumoso)} por cabeça por dia${r.custoVolumoso > 0 ? ' (${moeda(r.custoVolumoso)})' : ''}'),
            const Divider(),
            Text('$_cab ${_cab == 1 ? 'cabeça' : 'cabeças'}, $diasN dias', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('Por dia: ${kg(lote)} · ${moeda(r.custoDia * _cab)}'),
            Text('No período: ${kg(lote * diasN)} · ${moeda(r.custoDia * _cab * diasN)}'),
          ]),
        ),
      ),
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
        if (!creep && volumoso.pasto)
          '• Dê a quantidade certa todo dia. A mistura não tem sal para segurar o consumo: não deixe à vontade.',
        if (r.kgDia > 2 && !creep) '• Aumente a ração aos poucos, em 2 semanas, e divida em dois tratos.',
        if (!r.itens.any((i) => identical(i.oferta.ing, nucleo)))
          '• Sem núcleo na mistura: deixe sal mineral no cocho.'
        else
          '• Siga a dose do rótulo do núcleo. Se tiver monensina, não deixe cavalo comer.',
        if (creep) '• Cocho cercado, onde só o bezerro passa, perto de onde as vacas descansam.',
        if (corte) '• Contas para Nelore e zebuínos (BR-CORTE 2023). Gado cruzado pode comer mais.',
        '• Usa a composição média dos alimentos. A análise do seu pasto ou silagem muda a conta: confira com o zootecnista ou veterinário.',
      ].join('\n\n')),
    ];
  }
}
