import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/dose_peso.dart';
import '../dados/vermifugo.dart' show avisoRepetido;
import '../tema.dart';
import '../util/util.dart';
import '../widgets/formulario.dart';

const _cor = Color(0xFF00796B);

/// Da bula ("1 ml para cada 50 kg") para os ml de cada animal e os frascos.
class DosePesoPage extends StatefulWidget {
  const DosePesoPage({super.key});

  @override
  State<DosePesoPage> createState() => _DosePesoPageState();
}

class _DosePesoPageState extends State<DosePesoPage> {
  final produto = TextEditingController(), ml = TextEditingController(), kg = TextEditingController();
  final frasco = TextEditingController(), carencia = TextEditingController();
  String tipo = 'Antiparasitário', data = hojeIso();
  bool porPasto = false, salvando = false;
  int? onde;
  List<Reg> lotes = [], pastos = [], animais = [];

  List<String> get _produtos => {
        for (final i in Db.registros('insumos')) if ((i['propriedade_id'] as num?)?.toInt() == Db.pid) txt(i['nome']).trim(),
        for (final s in Db.registros('sanidade')) txt(s['produto']).trim(),
      }.where((x) => x.isNotEmpty).toList()
        ..sort();

  String _guardado = '';

  @override
  void initState() {
    super.initState();
    Db.lotes(soAtivos: true).then((l) => mounted ? setState(() => lotes = l) : null);
    Db.piquetes().then((l) => mounted ? setState(() => pastos = l) : null);
    produto.addListener(_lembrar);
  }

  /// Produto já usado: a bula volta sozinha.
  void _lembrar() {
    if (produto.text == _guardado) return;
    _guardado = produto.text;
    final b = bulaGuardada(produto.text);
    setState(() {
      if (b == null) return;
      ml.text = numeroCampo(b.$1);
      kg.text = numeroCampo(b.$2);
      if (b.$3 != null) frasco.text = numeroCampo(b.$3!);
    });
  }

  @override
  void dispose() {
    for (final c in [produto, ml, kg, frasco, carencia]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _escolher(int? id) async {
    final l = id == null ? <Reg>[] : await (porPasto ? Db.animais(piqueteId: id, soAtivos: true) : Db.animais(loteId: id, soAtivos: true));
    if (mounted) setState(() => (onde = id, animais = l));
  }

  Future<void> _lancar(List<DoseAnimal> l) async {
    final nome = produto.text.trim();
    if (nome.isEmpty) return avisar(context, 'Escreva o nome do produto.');
    final aviso = tipo == 'Antiparasitário' ? avisoRepetido(nome, {for (final d in l) (d.animal['id'] as num).toInt()}, data) : null;
    if (aviso != null && !await confirmar(context, 'Mesmo grupo de vermífugo', aviso, ok: 'Usar mesmo assim')) return;
    if (!mounted) return;
    if (!await confirmar(context, 'Lançar na Sanidade?', '$nome para ${l.length} ${l.length == 1 ? 'animal' : 'animais'} em ${br(data)}, cada um com a sua dose.', ok: 'Lançar')) return;
    setState(() => salvando = true);
    await lancarDoses(l,
        produto: nome, tipo: tipo, data: data, ml: lerNumero(ml.text)!, porKg: lerNumero(kg.text)!, frasco: lerNumero(frasco.text), carencia: lerNumero(carencia.text)?.round());
    if (!mounted) return;
    avisar(context, 'Lançado para ${l.length} ${l.length == 1 ? 'animal' : 'animais'}.');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l = dosesPorPeso(animais, ml: lerNumero(ml.text) ?? 0, porKg: lerNumero(kg.text) ?? 0);
    final total = totalMl(l), f = lerNumero(frasco.text) ?? 0;
    final semPeso = l.where((d) => d.pesadoEm == null).length;
    final velhos = l.where((d) => d.pesadoEm != null && diasEntre(d.pesadoEm!, data) > 60).length;
    final grupos = <double, List<DoseAnimal>>{};
    for (final d in l) {
      grupos.putIfAbsent(d.ml, () => []).add(d);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Dose pelo peso')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        campoComLista(produto, 'Produto', _produtos, ajuda: 'Escreva ou toque na seta'),
        gap,
        Row(children: [
          Expanded(child: campoTexto(ml, 'Dose da bula', numero: true, sufixo: 'ml', onChanged: (_) => setState(() {}))),
          const SizedBox(width: 10),
          Expanded(child: campoTexto(kg, 'Para cada', numero: true, sufixo: 'kg', onChanged: (_) => setState(() {}))),
        ]),
        gap,
        campoTexto(frasco, 'Tamanho do frasco', numero: true, sufixo: 'ml', onChanged: (_) => setState(() {})),
        gap,
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: false, label: Text('Lote')), ButtonSegment(value: true, label: Text('Pasto'))],
          selected: {porPasto},
          onSelectionChanged: (x) => setState(() => (porPasto = x.first, onde = null, animais = [])),
        ),
        gap,
        porPasto ? escolhaId('Pasto', onde, pastos, _escolher, vazio: 'Escolha') : escolhaId('Lote', onde, lotes, _escolher, vazio: 'Escolha'),
        if (onde != null && animais.isEmpty) nota('Não há gado aqui.'),
        if (l.isNotEmpty) ...[
          gap,
          Card(
            color: _cor,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${numeroBr(total, casas: 1)} ml para ${l.length} ${l.length == 1 ? 'animal' : 'animais'}',
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                if (f > 0)
                  Text('Leve ${frascos(total, f)} frasco${frascos(total, f) == 1 ? '' : 's'} de ${numeroCampo(f)} ml (com 5% de sobra)',
                      style: const TextStyle(color: Colors.white, fontSize: 17)),
              ]),
            ),
          ),
          if (semPeso > 0 || velhos > 0)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                  [
                    if (semPeso > 0) '$semPeso sem pesagem: usei o peso comum da categoria.',
                    if (velhos > 0) '$velhos com pesagem de mais de 60 dias.',
                    'Pese antes: dose de menos não mata o verme.',
                  ].join(' '),
                  style: const TextStyle(color: Cores.alerta, fontWeight: FontWeight.w600)),
            ),
          const Secao('Quanto dar'),
          for (final MapEntry(key: q, value: g) in grupos.entries)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                    radius: 28,
                    backgroundColor: _cor.withValues(alpha: 0.14),
                    child: FittedBox(child: Padding(padding: const EdgeInsets.all(5), child: Text('${numeroBr(q, casas: 1)} ml', style: const TextStyle(color: _cor, fontWeight: FontWeight.w900, fontSize: 16))))),
                title: Text('${g.length} ${g.length == 1 ? 'animal' : 'animais'} · ${g.last.peso.round() == g.first.peso.round() ? g.first.peso.round() : '${g.last.peso.round()} a ${g.first.peso.round()}'} kg',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(([for (final d in g) d]..sort((a, b) => Db.compararBrinco(a.animal['brinco'], b.animal['brinco'])))
                    .map((d) => '${d.animal['brinco']}${d.pesadoEm == null ? '*' : ''}')
                    .join(', ')),
              ),
            ),
          if (semPeso > 0) nota('* peso estimado'),
          if (Db.podeGravar('sanidade')) ...[
            const Secao('Já aplicou?'),
            escolha('Tipo', tipo, const ['Antiparasitário', 'Vacinação', 'Tratamento'], (v) => setState(() => tipo = v ?? tipo)),
            gap,
            DateField(label: 'Data', value: data, obrigatorio: true, permitirFuturo: false, onChanged: (v) => setState(() => data = v ?? data)),
            gap,
            campoTexto(carencia, 'Carência para abate (está na bula)', numero: true, sufixo: 'dias'),
            gap,
            botaoCor(Icons.vaccines, 'Lançar na Sanidade', _cor, salvando ? null : () => _lancar(l)),
          ],
        ],
        nota('A dose, a carência e quem pode tomar estão na bula. Na dúvida, fale com o veterinário. As doses sobem de meio em meio ml.'),
      ]),
    );
  }
}
