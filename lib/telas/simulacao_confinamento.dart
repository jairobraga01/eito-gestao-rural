import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/confinamento.dart';
import '../dados/db.dart';
import '../dados/gestao.dart' show ajustesArroba;
import '../dados/proteinado.dart' show formulas, insumos;
import '../dados/simulacao_confinamento.dart';
import '../tema.dart';
import '../util/util.dart';
import 'confinamento.dart';

String _q(double? v, [int casas = 1]) => v == null ? '-' : numeroBr(v, casas: casas);
Color _corLucro(double v) => v < 0 ? Cores.alerta : Cores.sucesso;

void _abrir(BuildContext context, Widget tela) => Navigator.push(context, MaterialPageRoute(builder: (_) => tela));

/// Entrada da simulação na tela do Modo Confinamento.
class CartaoSimular extends StatelessWidget {
  const CartaoSimular({super.key});

  @override
  Widget build(BuildContext context) {
    final n = simulacoesConfinamento().length;
    return Card(
      color: Cores.azul,
      child: InkWell(
        onTap: () => _abrir(context, n == 0 ? const SimularConfinamentoPage() : const SimulacoesConfinamentoPage()),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            const Icon(Icons.calculate_outlined, color: Cores.laranja, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Simular antes de comprar',
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                Text(n == 0 ? 'Veja se o lote dá lucro e até quanto pagar no boi magro' : '$n ${n == 1 ? 'lote salvo' : 'lotes salvos'} para comparar',
                    style: const TextStyle(color: Colors.white)),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Colors.white),
          ]),
        ),
      ),
    );
  }
}

/// Simulações salvas, da melhor para a pior.
class SimulacoesConfinamentoPage extends StatefulWidget {
  const SimulacoesConfinamentoPage({super.key});

  @override
  State<SimulacoesConfinamentoPage> createState() => _SimulacoesConfinamentoPageState();
}

class _SimulacoesConfinamentoPageState extends State<SimulacoesConfinamentoPage> {
  bool _porLucro = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Comparar lotes')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Nova simulação'),
        onPressed: () => _abrir(context, const SimularConfinamentoPage()),
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: Db.changes,
        builder: (context, _, __) {
          final lista = simulacoesConfinamento(porLucro: _porLucro);
          if (lista.isEmpty) {
            return const Vazio('Nenhuma simulação salva. Simule cada lote antes de comprar e compare aqui.', icone: Icons.calculate_outlined);
          }
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Ganho ao mês')),
                ButtonSegment(value: true, label: Text('Lucro por cabeça')),
              ],
              selected: {_porLucro},
              onSelectionChanged: (s) => setState(() => _porLucro = s.first),
            ),
            const SizedBox(height: 8),
            for (final (i, s) in lista.indexed) _cartao(s, melhor: i == 0 && lista.length > 1 && s.completa),
          ]);
        },
      ),
    );
  }

  Widget _cartao(SimulacaoConfinamento s, {required bool melhor}) => Card(
        shape: melhor
            ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Cores.sucesso, width: 2.5))
            : null,
        child: InkWell(
          onTap: () => _abrir(context, SimularConfinamentoPage(simulacao: s)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(s.nome, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
                if (melhor)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: Cores.sucesso, borderRadius: BorderRadius.circular(20)),
                    child: const Text('Melhor', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
              ]),
              Text('${s.categoria} · ${s.raca} · de ${_q(s.pesoEntrada, 0)} a ${_q(s.pesoSaida, 0)} kg · ${s.dias} dias'
                  '${s.cabecas == null ? '' : ' · ${s.cabecas} cab.'}'),
              const SizedBox(height: 6),
              if (!s.completa)
                const Text('Falta um dado (a dieta pode ter ficado sem preço). Toque para completar.', style: TextStyle(color: Cores.alerta))
              else ...[
                Text('${moeda(s.lucro)} por cabeça · ${_q(s.rentabilidadeMes, 2)}% ao mês',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: _corLucro(s.lucro))),
                Text('Empata com a arroba a ${moeda(s.arrobaDeEmpate)} · boi magro até ${moeda(s.magroMaximo)}'),
              ],
            ]),
          ),
        ),
      );
}

/// Simulação de um lote: o resultado muda enquanto digita.
class SimularConfinamentoPage extends StatefulWidget {
  const SimularConfinamentoPage({super.key, this.simulacao});
  final SimulacaoConfinamento? simulacao;

  @override
  State<SimularConfinamentoPage> createState() => _SimularConfinamentoPageState();
}

class _SimularConfinamentoPageState extends State<SimularConfinamentoPage> {
  SimulacaoConfinamento? get s => widget.simulacao;

  static String _n(double? v, [int casas = 2]) {
    if (v == null || v == 0) return '';
    // Sem zeros à toa no campo: 55,00 vira 55 e 1,60 vira 1,6.
    final t = v.toStringAsFixed(casas);
    return (t.contains('.') ? t.replaceFirst(RegExp(r'\.?0+$'), '') : t).replaceAll('.', ',');
  }

  late String raca = s?.raca ?? racasConfinamento.first;
  late String categoria = s?.categoria ?? categoriasConfinamento.first;
  late Referencia _ref = referencia(raca, categoria);
  late bool porArroba = s?.magroPorArroba ?? true;
  late bool porDias = s != null && s!.metaPeso == null;
  late String origem = s?.formulaId != null
      ? 'Fórmula'
      : s?.insumoId != null
          ? 'Insumo'
          : (s != null || formulas().isEmpty ? 'Preço' : 'Fórmula');
  late int? formula = s?.formulaId;
  late int? insumo = s?.insumoId;

  late final nome = TextEditingController(text: s?.nome ?? '');
  late final cabecas = TextEditingController(text: '${s?.cabecas ?? ''}');
  late final peso = TextEditingController(text: _n(s?.pesoEntrada));
  late final magro = TextEditingController(text: _n(s?.precoMagro));
  late final outros = TextEditingController(text: _n(s?.outrosCustos));
  late final sanidade = TextEditingController(text: _n(s?.sanidade));
  late final preco = TextEditingController(text: _n(s?.precoDigitado, 4));
  late final ms = TextEditingController(text: _n(s?.ms ?? 88));
  late final consumo = TextEditingController(text: _n(s?.consumoPv ?? _ref.consumoPv));
  // O custo operacional do último ciclo é o melhor palpite da fazenda.
  late final fixo = TextEditingController(text: _n(s?.custoFixoDia ?? ciclos().where((c) => c.custoFixoDia > 0).firstOrNull?.custoFixoDia));
  late final gmdCampo = TextEditingController(text: _n(s?.gmd ?? _ref.gmd));
  late final metaPeso = TextEditingController(text: _n(s?.metaPeso));
  late final metaDias = TextEditingController(text: '${s?.metaDias ?? ''}');
  late final rendEntrada = TextEditingController(text: _n(s?.rendEntrada ?? 50));
  late final rendSaida = TextEditingController(text: _n(s?.rendSaida ?? _ref.rendimento));
  late final arroba = TextEditingController(text: _n(s?.arroba ?? ajustesArroba().$2));
  late final mortes = TextEditingController(text: _n(s?.mortePct));

  late final _campos = [
    nome, cabecas, peso, magro, outros, sanidade, preco, ms, consumo, fixo, gmdCampo, metaPeso, metaDias, rendEntrada, rendSaida, arroba, mortes, //
  ];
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

  /// Troca raça ou categoria: atualiza só os valores que ninguém mexeu.
  void _trocar({String? r, String? c}) {
    final antes = _ref;
    raca = r ?? raca;
    categoria = c ?? categoria;
    final nova = _ref = referencia(raca, categoria);
    void troca(TextEditingController campo, double velho, double novo) {
      final v = lerNumero(campo.text);
      if (v == null || v == velho) campo.text = _n(novo);
    }

    troca(gmdCampo, antes.gmd, nova.gmd);
    troca(rendSaida, antes.rendimento, nova.rendimento);
    troca(consumo, antes.consumoPv, nova.consumoPv);
    setState(() {});
  }

  SimulacaoConfinamento _montar() {
    double v(TextEditingController c) => lerNumero(c.text) ?? 0;
    return SimulacaoConfinamento(
      id: s?.id,
      nome: nome.text.trim().isEmpty ? '$categoria ${_q(v(peso), 0)} kg' : nome.text.trim(),
      raca: raca,
      categoria: categoria,
      cabecas: v(cabecas).round() > 0 ? v(cabecas).round() : null,
      pesoEntrada: v(peso),
      precoMagro: v(magro),
      magroPorArroba: porArroba,
      outrosCustos: v(outros),
      sanidade: v(sanidade),
      formulaId: origem == 'Fórmula' ? formula : null,
      insumoId: origem == 'Insumo' ? insumo : null,
      precoDigitado: origem == 'Preço' ? lerNumero(preco.text) : null,
      ms: v(ms),
      consumoPv: v(consumo),
      custoFixoDia: v(fixo),
      gmd: v(gmdCampo),
      metaPeso: porDias ? null : v(metaPeso),
      metaDias: porDias ? v(metaDias).round() : null,
      rendEntrada: v(rendEntrada),
      rendSaida: v(rendSaida),
      arroba: v(arroba),
      mortePct: v(mortes),
    );
  }

  /// O que ainda falta para a conta sair.
  List<String> _faltam(SimulacaoConfinamento x) => [
        if (x.pesoEntrada <= 0) 'peso de entrada',
        if (x.precoMagro <= 0) 'preço do boi magro',
        if ((x.precoKg ?? 0) <= 0) origem == 'Preço' ? 'preço do quilo da dieta' : 'dieta com preço',
        if (x.dias <= 0) porDias ? 'dias de cocho' : 'peso de saída maior que o de entrada',
        if (x.arroba <= 0) 'arroba de venda',
        if (x.gmd <= 0) 'ganho por dia',
        if (x.consumoPv <= 0) 'consumo',
        if (x.ms <= 0 || x.ms > 100) 'matéria seca de 1 a 100%',
        if (x.rendEntrada <= 0 || x.rendSaida <= 0) 'rendimento de carcaça',
        if (x.mortePct < 0 || x.mortePct >= 100) 'mortes abaixo de 100%',
      ];

  Future<void> _salvar() async {
    final x = _montar();
    if (!x.completa) return avisar(context, 'Falta: ${_faltam(x).join(', ')}.');
    setState(() => _salvando = true);
    await salvarSimulacao(x);
    if (!mounted) return;
    // A primeira simulação abre direto a comparação; as outras já vieram dela.
    if (s == null && simulacoesConfinamento().length <= 1) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const SimulacoesConfinamentoPage()));
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _apagar() async {
    if (!await confirmar(context, 'Apagar a simulação?', 'Some só a simulação; nenhum ciclo ou custo muda.', ok: 'Apagar')) return;
    await apagarSimulacao(s!.id!);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _whats(SimulacaoConfinamento x) => launchUrl(
      Uri.parse('https://wa.me/?text=${Uri.encodeComponent(textoSimulacaoWhats(x))}'),
      mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final x = _montar();
    final fs = [for (final f in formulas()) {...f, 'rotulo': '${f['nome']} (${f['tipo'] ?? ''})'}];
    return AvisoSairSemSalvar(
      child: Scaffold(
        appBar: AppBar(title: const Text('Simular confinamento'), actions: [
          if (x.completa) IconButton(tooltip: 'Mandar pelo WhatsApp', icon: const Icon(Icons.share), onPressed: () => _whats(x)),
          if (s != null) IconButton(tooltip: 'Apagar', icon: const Icon(Icons.delete_outline), onPressed: _apagar),
        ]),
        bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: double.infinity,
            color: !x.completa ? Cores.azul : _corLucro(x.lucro),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
              x.completa
                  ? '${x.lucro < 0 ? 'Prejuízo' : 'Lucro'}: ${moeda(x.lucro.abs())} por cabeça · ${_q(x.rentabilidadeMes, 2)}% ao mês'
                  : 'Falta: ${_faltam(x).join(', ')}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
          BotaoSalvar(onPressed: _salvando ? null : _salvar, texto: 'Salvar para comparar'),
        ]),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
          campoTexto(nome, 'Nome do lote (ex.: leilão de sábado)'),
          const Secao('O gado'),
          escolha('Raça', raca, racasConfinamento, (v) => _trocar(r: v)),
          gap,
          escolha('Categoria', categoria, categoriasConfinamento, (v) => _trocar(c: v)),
          gap,
          Row(children: [
            Expanded(child: campoTexto(peso, 'Peso de entrada *', numero: true, sufixo: 'kg')),
            const SizedBox(width: 12),
            Expanded(child: campoTexto(cabecas, 'Cabeças', numero: true)),
          ]),
          const Secao('Boi magro'),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Por arroba')),
              ButtonSegment(value: false, label: Text('Por cabeça')),
            ],
            selected: {porArroba},
            onSelectionChanged: (v) => setState(() => porArroba = v.first),
          ),
          gap,
          campoTexto(magro, 'Preço do boi magro *', numero: true, sufixo: porArroba ? 'R\$/@' : 'R\$/cab.'),
          gap,
          Row(children: [
            Expanded(child: campoTexto(outros, 'Frete e comissão', numero: true, sufixo: 'R\$/cab.')),
            const SizedBox(width: 12),
            Expanded(child: campoTexto(sanidade, 'Vacina e remédio', numero: true, sufixo: 'R\$/cab.')),
          ]),
          const Secao('Dieta do cocho'),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Fórmula', label: Text('Fórmula')),
              ButtonSegment(value: 'Insumo', label: Text('Insumo')),
              ButtonSegment(value: 'Preço', label: Text('Digitar')),
            ],
            selected: {origem},
            onSelectionChanged: (v) => setState(() => origem = v.first),
          ),
          gap,
          if (origem == 'Fórmula')
            escolhaId('Fórmula *', formula, fs, (v) => setState(() => formula = v), vazio: '—', campo: 'rotulo')
          else if (origem == 'Insumo')
            escolhaId('Insumo *', insumo, insumos(), (v) => setState(() => insumo = v), vazio: '—')
          else
            campoTexto(preco, 'Preço do quilo da dieta pronta *', numero: true, sufixo: 'R\$/kg'),
          gap,
          Row(children: [
            Expanded(child: campoTexto(consumo, 'Consumo (MS)', numero: true, sufixo: '% do peso')),
            const SizedBox(width: 12),
            Expanded(child: campoTexto(ms, 'Matéria seca', numero: true, sufixo: '%')),
          ]),
          gap,
          campoTexto(fixo, 'Custo operacional por dia', numero: true, sufixo: 'R\$/cab.'),
          const Secao('Meta e venda'),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Peso de saída')),
              ButtonSegment(value: true, label: Text('Dias de cocho')),
            ],
            selected: {porDias},
            onSelectionChanged: (v) => setState(() => porDias = v.first),
          ),
          gap,
          Row(children: [
            Expanded(
              child: porDias
                  ? campoTexto(metaDias, 'Dias de cocho *', numero: true)
                  : campoTexto(metaPeso, 'Peso de saída *', numero: true, sufixo: 'kg'),
            ),
            const SizedBox(width: 12),
            Expanded(child: campoTexto(gmdCampo, 'Ganho por dia', numero: true, sufixo: 'kg')),
          ]),
          gap,
          campoTexto(arroba, 'Arroba de venda *', numero: true, sufixo: 'R\$/@'),
          gap,
          Row(children: [
            Expanded(child: campoTexto(rendEntrada, 'Rend. entrada', numero: true, sufixo: '%')),
            const SizedBox(width: 12),
            Expanded(child: campoTexto(rendSaida, 'Rend. saída', numero: true, sufixo: '%')),
          ]),
          gap,
          campoTexto(mortes, 'Mortes esperadas', numero: true, sufixo: '%'),
          const SizedBox(height: 8),
          const Text('Ganho por dia, consumo e rendimento já vêm com um ponto de partida para a raça e a categoria. '
              'Para macho castrado e novilha cruzada é uma estimativa. Se você tem os números do seu gado, troque.'),
          if (x.completa) ..._resultado(x),
        ]),
      ),
    );
  }

  List<Widget> _resultado(SimulacaoConfinamento x) {
    final r = x.boi;
    return [
      const Secao('Resultado por cabeça'),
      Info('Dias de cocho', '${x.dias}'),
      Info('Peso de saída', '${_q(x.pesoSaida, 0)} kg · ${_q(r.arrobasSaida, 1)} @'),
      Info('Trato', '${_q(x.kgCochoDia, 1)} kg por dia (${_q(x.kgMsDia, 1)} kg de MS)'),
      Info('Custo por dia', moeda(x.diaria)),
      Info('Custo do cocho', moeda(r.custoCab)),
      Info('Boi magro', '${moeda(x.valorMagro)}${x.outrosCustos > 0 ? ' + ${moeda(x.outrosCustos)}' : ''}'),
      Info('@ engordada', r.custoArroba == null ? '' : '${moeda(r.custoArroba)} de custo'),
      Info('@ final', '${moeda(x.arrobaDeEmpate)} para empatar'),
      Info('Venda', moeda(x.receita)),
      Info(x.lucro < 0 ? 'Prejuízo' : 'Lucro', '${moeda(x.lucro.abs())}${x.lucroDoLote == null ? '' : ' · ${moeda(x.lucroDoLote!.abs())} no lote'}'),
      Info('Rentabilidade', '${_q(x.rentabilidadeMes, 2)}% ao mês'),
      gap,
      Card(
        color: Cores.laranja,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(
            x.magroMaximo <= 0
                ? 'Nesta conta, o cocho custa mais que a venda: não há preço de boi magro que empate.'
                : 'Pague no máximo ${moeda(x.magroMaximo)} por cabeça (${moeda(x.magroMaximoArroba)}/@) no boi magro. Acima disso, dá prejuízo.',
            style: const TextStyle(color: Cores.azul, fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
      ),
      const Secao('E se a arroba mudar?'),
      for (final p in const [-10.0, -5.0, 0.0, 5.0, 10.0])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text('${moeda(x.arroba * (1 + p / 100))}/@${p == 0 ? '' : ' (${p > 0 ? '+' : ''}${p.toInt()}%)'}')),
            Text(moeda(x.lucroComArroba(p)), style: TextStyle(fontWeight: FontWeight.w800, color: _corLucro(x.lucroComArroba(p)))),
          ]),
        ),
      gap,
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: Cores.azul, foregroundColor: Colors.white),
        icon: const Icon(Icons.fence),
        label: const Text('Comprei: criar o ciclo'),
        onPressed: () => _abrir(context, CicloFormPage(modelo: x.paraCiclo())),
      ),
    ];
  }
}

/// Resumo da simulação para mandar ao sócio ou ao comprador.
String textoSimulacaoWhats(SimulacaoConfinamento x) => [
      'Simulação de confinamento · ${x.nome}',
      '',
      '${x.categoria} · ${x.raca}${x.cabecas == null ? '' : ' · ${x.cabecas} cabeças'}',
      '${_q(x.pesoEntrada, 0)} kg a ${_q(x.pesoSaida, 0)} kg em ${x.dias} dias (${_q(x.gmd, 2)} kg/dia)',
      'Boi magro: ${moeda(x.valorMagro)} · custo por dia: ${moeda(x.diaria)}',
      'Arroba de venda: ${moeda(x.arroba)} · empata a ${moeda(x.arrobaDeEmpate)}',
      '${x.lucro < 0 ? 'Prejuízo' : 'Lucro'}: ${moeda(x.lucro.abs())} por cabeça (${_q(x.rentabilidadeMes, 2)}% ao mês)',
    ].join('\n');
