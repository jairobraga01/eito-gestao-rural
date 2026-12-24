import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/documentos_fazenda.dart' show guardarDocumentoVenda;
import '../dados/romaneio.dart';
import '../dados/romaneio_leitura.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart';
import 'vendas.dart' show SaidaFormPage;

String _pct(double v) => '${numeroBr(v * 100)}%';

/// Escolhe a foto ou o PDF do romaneio e lê. [brincos]: animais para achar
/// em cada linha. null se cancelou ou não deu para ler (já avisa).
Future<RomaneioLido?> lerRomaneioDoArquivo(BuildContext context, Iterable<String> brincos,
    {void Function(String)? status}) async {
  try {
    ({String nome, String tipo, Uint8List bytes})? arquivo;
    final t = await lerNotaDeArquivo(aviso: status, arquivo: (n, ti, b) => arquivo = (nome: n, tipo: ti, bytes: b));
    if (t == null) return null;
    final r = lerRomaneioTexto(t, brincosConhecidos: brincos)..arquivo = arquivo;
    if (r.vazio) {
      if (context.mounted) avisar(context, 'Não achei os dados do romaneio nesse arquivo. Tente uma foto mais nítida ou o PDF.');
      return null;
    }
    return r;
  } catch (e) {
    if (context.mounted) avisar(context, 'Não foi possível ler: $e');
    return null;
  } finally {
    status?.call('');
  }
}

/// Guarda a foto ou o PDF do romaneio lido nos documentos da venda.
/// Sem sinal o anexo fica no aparelho e sobe depois; erro aqui não atrapalha a venda.
Future<void> guardarArquivoDoRomaneio(int saidaId, RomaneioLido l) async {
  final f = l.arquivo;
  if (f == null || !Db.podeGravar('documentos')) return;
  try {
    await guardarDocumentoVenda(saidaId, 'romaneio', nome: f.nome, tipo: f.tipo, bytes: f.bytes);
  } catch (_) {}
}

/// Venda que mais combina com o romaneio lido (brincos em comum, depois a data).
Reg? vendaDoRomaneio(RomaneioLido l, List<Reg> vendas) {
  final k = {for (final b in l.brincos) Db.codigoBrinco(b)};
  Reg? melhor;
  var maior = 0;
  for (final v in vendas) {
    final n = Db.registros('animais')
        .where((a) => a['saida_id'] == v['id'] && k.contains(Db.codigoBrinco(txt(a['brinco']))))
        .length;
    if (n > maior) {
      maior = n;
      melhor = v;
    }
  }
  if (melhor != null) return melhor;
  if (l.data == null) return null;
  return vendas.where((v) => txt(v['data']).startsWith(l.data!)).firstOrNull;
}

/// Romaneio de balança (peso vivo do lote no caminhão): cadastra a venda com o
/// peso, a data e a empresa já preenchidos; os animais são escolhidos na venda.
Future<void> vendaPelaBalanca(BuildContext context, RomaneioLido l, List<Reg> daProp) async {
  final k = {for (final b in l.brincos) Db.codigoBrinco(b)};
  final ativos = [
    for (final a in daProp)
      if (a['status'] == 'Ativo' && k.contains(Db.codigoBrinco(txt(a['brinco'])))) a,
  ];
  final resumo = [
    if (l.data != null) br(l.data),
    if (l.cabecas != null) '${l.cabecas} cab.',
    'peso vivo ${kg(l.pesoVivoTotal!)}',
    if (l.pesoMedio != null) 'média ${kg(l.pesoMedio!)} por cabeça',
  ].join(' · ');
  final finalidade = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Romaneio de balança'),
      content: Text('${l.frigorifico ?? 'Empresa não lida'}${l.numero == null ? '' : ' · nº ${l.numero}'}\n$resumo\n\n'
          'Cadastrar a venda com esse peso? Na tela da venda, escolha os ${l.cabecas ?? ''} animais e o preço.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
        if (Db.podeGravar('saidas')) ...[
          OutlinedButton(key: const Key('balanca-recria'), onPressed: () => Navigator.pop(d, 'Recria'), child: const Text('Venda para recria')),
          FilledButton(key: const Key('balanca-venda'), onPressed: () => Navigator.pop(d, 'Abate'), child: const Text('Venda para abate')),
        ],
      ],
    ),
  );
  if (finalidade == null || !context.mounted) return;
  final id = await Navigator.push<Object?>(
    context,
    MaterialPageRoute(
      builder: (_) => SaidaFormPage(
        animais: ativos,
        dataInicial: l.data,
        destinoInicial: l.frigorifico,
        pesoInicial: l.pesoVivoTotal,
        finalidadeInicial: finalidade,
        obsInicial: ['Romaneio de balança', if (l.numero != null) 'nº ${l.numero}', if (l.cabecas != null) '${l.cabecas} cab.']
            .join(' '),
      ),
    ),
  );
  if (id is! int) return;
  guardarArquivoDoRomaneio(id, l).ignore();
  if (context.mounted) avisar(context, 'Venda cadastrada com o peso do romaneio. O arquivo ficou nos documentos da venda.');
}

/// Botão da tela de romaneios: lê o romaneio e liga a uma venda (ou cria a venda).
Future<void> lerRomaneioECadastrar(BuildContext context) async {
  final daProp = [
    for (final a in Db.registros('animais'))
      if (a['propriedade_id'] == Db.pid) a,
  ];
  final l = await lerRomaneioDoArquivo(context, [for (final a in daProp) txt(a['brinco'])]);
  if (l == null || !context.mounted) return;
  if (l.deBalanca) {
    await vendaPelaBalanca(context, l, daProp);
    return;
  }
  final vendas = vendasParaRomaneio();
  var venda = vendaDoRomaneio(l, vendas);
  if (venda == null) {
    final k = {for (final b in l.brincos) Db.codigoBrinco(b)};
    final ativos = [
      for (final a in daProp)
        if (a['status'] == 'Ativo' && k.contains(Db.codigoBrinco(txt(a['brinco'])))) a,
    ];
    final escolha = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.8),
          child: ListView(shrinkWrap: true, children: [
            ListTile(
              title: Text('Romaneio lido${l.frigorifico == null ? '' : ' · ${l.frigorifico}'}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([
                if (l.data != null) br(l.data),
                if (l.cabecas != null) '${l.cabecas} cab.',
                if (l.carcacaTotal != null) 'carcaça ${kg(l.carcacaTotal!)}',
              ].join(' · ')),
            ),
            if (Db.podeGravar('saidas'))
              ListTile(
                leading: const Icon(Icons.add_circle_outline, color: Cores.sucesso),
                title: const Text('Cadastrar a venda'),
                subtitle: Text(ativos.isEmpty
                    ? 'Escolha os animais na tela da venda'
                    : '${ativos.length} ${ativos.length == 1 ? 'animal encontrado' : 'animais encontrados'} pelo brinco'),
                onTap: () => Navigator.pop(c, 'nova'),
              ),
            if (vendas.isNotEmpty) const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 4), child: Text('Ou ligar a uma venda já lançada:')),
            for (final v in vendas.take(30))
              ListTile(
                leading: const Icon(Icons.sell_outlined),
                title: Text('${br(v['data'])} · ${v['quantidade'] ?? '-'} cab.'),
                subtitle: txt(v['destino']).isEmpty ? null : Text(txt(v['destino'])),
                onTap: () => Navigator.pop(c, v),
              ),
          ]),
        ),
      ),
    );
    if (escolha == null || !context.mounted) return;
    if (escolha == 'nova') {
      final id = await Navigator.push<Object?>(
        context,
        MaterialPageRoute(
            builder: (_) => SaidaFormPage(animais: ativos, dataInicial: l.data, destinoInicial: l.frigorifico)),
      );
      if (id is! int || !context.mounted) return;
      venda = Db.registro('saidas', id);
    } else {
      venda = escolha as Reg;
    }
  }
  if (venda == null || !context.mounted) return;
  guardarArquivoDoRomaneio(venda['id'] as int, l).ignore();
  await Navigator.push(
    context,
    MaterialPageRoute(
        builder: (_) => RomaneioFormPage(venda: venda!, romaneio: romaneioDaVenda(venda['id'] as int), lido: l)),
  );
}

/// Romaneios de abate: rendimento de carcaça real de cada venda.
class RomaneioPage extends StatelessWidget {
  const RomaneioPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Romaneio do frigorífico',
      corpo: AoMudar<List<Reg>>(
        carregar: () async => vendasParaRomaneio(),
        builder: (context, vendas) {
          final media = rendimentoMedio();
          final atual = (Db.registro('config', 'abate')?['rendimento'] as num?)?.toDouble() ?? 52;
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Lance o que o frigorífico devolveu de cada venda: peso de carcaça (por animal ou o total), acabamento, '
                'preço da arroba, bônus e descontos. O app calcula o rendimento real de carcaça da sua fazenda. '
                'O romaneio de balança (peso do caminhão) também serve: ele cadastra a venda com o peso vivo.',
                style: TextStyle(fontSize: 15, height: 1.35),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: FilledButton.icon(
                key: const Key('ler-romaneio'),
                onPressed: () => lerRomaneioECadastrar(context),
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text('Ler romaneio (foto ou PDF)'),
              ),
            ),
            if (media != null)
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Rendimento real: ${_pct(media.$1)}',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Cores.olivaEscuro)),
                    Text('Média de ${media.$2} ${media.$2 == 1 ? 'romaneio' : 'romaneios'} · a projeção de abate usa ${numeroBr(atual)}%'),
                    if ((media.$1 * 100 - atual).abs() >= 0.1) ...[
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: () async {
                          try {
                            await usarRendimentoNaProjecao(media.$1);
                          } on ArgumentError catch (e) {
                            if (context.mounted) avisar(context, '${e.message}');
                            return;
                          }
                          if (context.mounted) avisar(context, 'A projeção de abate passou a usar ${_pct(media.$1)}.');
                        },
                        icon: const Icon(Icons.sync_alt),
                        label: const Text('Usar na projeção de abate'),
                      ),
                    ],
                  ]),
                ),
              ),
            const Secao('Vendas'),
            if (vendas.isEmpty) const Vazio('Nenhuma venda lançada ainda.', icone: Icons.sell_outlined),
            for (final v in vendas)
              Builder(builder: (context) {
                final r = romaneioDaVenda(v['id'] as int);
                final res = r == null ? null : ResultadoAbate(r);
                return ListTile(
                  leading: Icon(r == null ? Icons.receipt_long_outlined : Icons.check_circle,
                      color: r == null ? null : Cores.sucesso),
                  title: Text('${br(v['data'])} · ${v['quantidade'] ?? '-'} cab.'
                      '${txt(v['destino']).isEmpty ? '' : ' · ${v['destino']}'}'),
                  subtitle: Text(res == null
                      ? 'Sem romaneio'
                      : [
                          txt(r!['frigorifico']),
                          if (res.carcaca > 0) '${numeroBr(res.arrobas)} @',
                          if (res.rendimento != null) 'rendimento ${_pct(res.rendimento!)}',
                          if (res.valor != null) moeda(res.valor),
                        ].where((x) => x.isNotEmpty).join(' · ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => RomaneioFormPage(venda: v, romaneio: r))),
                );
              }),
          ]);
        },
      ),
    );
  }
}

class RomaneioFormPage extends StatefulWidget {
  const RomaneioFormPage({super.key, required this.venda, this.romaneio, this.lido});
  final Reg venda;
  final Reg? romaneio;

  /// Romaneio lido da foto ou do PDF: preenche a tela para conferir.
  final RomaneioLido? lido;

  @override
  State<RomaneioFormPage> createState() => _RomaneioFormPageState();
}

class _RomaneioFormPageState extends State<RomaneioFormPage> {
  late final r = widget.romaneio;
  late String data = txt(r?['data']).isEmpty ? txt(widget.venda['data']) : txt(r!['data']);
  late final frigorifico = TextEditingController(text: txt(r?['frigorifico'] ?? widget.venda['destino']));
  late final preco = _ctl(r?['preco_arroba']);
  late final bonus = _ctl(r?['bonus']);
  late final descontos = _ctl(r?['descontos']);
  late final hematomas = _ctl(r?['hematomas']);
  late final hematomasKg = _ctl(r?['hematomas_kg']);
  late final condenadoKg = _ctl(r?['condenado_kg']);
  late final condenadoMotivo = TextEditingController(text: txt(r?['condenado_motivo']));
  late final distancia = _ctl(r?['distancia_km']);
  late final caminhao = TextEditingController(text: txt(r?['caminhao']));
  late final carcacaTotal = _ctl(r?['carcaca_total']);
  late final vivoTotal = _ctl(r?['peso_vivo_total']);
  late final List<Reg> itens = _itensIniciais();
  late final Map<int, TextEditingController> carcaca = {
    for (final (i, it) in itens.indexed) i: _ctl(it['carcaca']),
  };
  late final Map<int, TextEditingController> vivo = {
    for (final (i, it) in itens.indexed) i: _ctl(it['peso_vivo']),
  };

  /// Resumo do que veio da leitura, mostrado no topo para conferir.
  String? lidoResumo;
  String status = '';

  @override
  void initState() {
    super.initState();
    if (widget.lido case final l?) _aplicar(l);
  }

  static String _n(double v) => numeroBr(v, casas: v % 1 == 0 ? 0 : 1);

  void _aplicar(RomaneioLido l) {
    if (l.frigorifico != null) frigorifico.text = l.frigorifico!;
    if (l.data != null) data = l.data!;
    if (l.precoArroba != null) preco.text = numeroBr(l.precoArroba!, casas: 2);
    if (l.bonus != null) bonus.text = numeroBr(l.bonus!, casas: 2);
    if (l.descontos != null) descontos.text = numeroBr(l.descontos!, casas: 2);
    var achados = 0;
    for (final (i, it) in itens.indexed) {
      final k = Db.codigoBrinco(txt(it['brinco']));
      final x = l.itens.where((x) => x.brinco != null && Db.codigoBrinco(x.brinco!) == k).firstOrNull;
      if (x == null) continue;
      achados++;
      if (x.carcaca != null) carcaca[i]!.text = _n(x.carcaca!);
      if (x.pesoVivo != null) vivo[i]!.text = _n(x.pesoVivo!);
      if (x.acabamento != null) it['acabamento'] = x.acabamento;
    }
    // Sem animal por animal: usa os totais do romaneio.
    if (achados == 0) {
      if (l.carcacaTotal != null) carcacaTotal.text = _n(l.carcacaTotal!);
      if (l.pesoVivoTotal != null) vivoTotal.text = _n(l.pesoVivoTotal!);
    }
    lidoResumo = [
      if (itens.isNotEmpty) '$achados de ${itens.length} animais da venda achados no romaneio',
      if (achados == 0 && l.carcacaTotal != null) 'carcaça total ${kg(l.carcacaTotal!)}',
      if (l.precoArroba != null) 'preço ${moeda(l.precoArroba)}/@',
    ].join(' · ');
  }

  Future<void> _lerArquivo() async {
    setState(() => status = 'Escolha a foto ou o PDF…');
    final l = await lerRomaneioDoArquivo(context, [for (final it in itens) txt(it['brinco'])],
        status: (s) => mounted ? setState(() => status = s) : null);
    if (l == null || !mounted) return;
    guardarArquivoDoRomaneio(widget.venda['id'] as int, l).ignore();
    setState(() => _aplicar(l));
  }

  static TextEditingController _ctl(Object? v) =>
      TextEditingController(text: v is num ? numeroBr(v.toDouble(), casas: v % 1 == 0 ? 0 : 1) : '');

  List<Reg> _itensIniciais() {
    final salvos = [
      for (final i in (r?['itens'] as List?) ?? const [])
        if (i is Map) Map<String, Object?>.from(i),
    ];
    final novos = itensDaVenda(widget.venda);
    // Junta: o que já foi lançado prevalece; animais novos da venda entram.
    return [
      for (final n in novos) {...n, ...?salvos.where((s) => s['animal_id'] == n['animal_id']).firstOrNull},
    ];
  }

  @override
  void dispose() {
    for (final c in [frigorifico, preco, bonus, descontos, hematomas, hematomasKg, condenadoKg, condenadoMotivo, distancia, caminhao, carcacaTotal, vivoTotal, ...carcaca.values, ...vivo.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Reg _valores() => {
        'saida_id': widget.venda['id'],
        'data': data,
        'frigorifico': nulo(frigorifico.text),
        'preco_arroba': lerNumero(preco.text),
        'bonus': lerNumero(bonus.text),
        'descontos': lerNumero(descontos.text),
        'hematomas': lerNumero(hematomas.text)?.round(),
        'hematomas_kg': lerNumero(hematomasKg.text),
        'condenado_kg': lerNumero(condenadoKg.text),
        'condenado_motivo': nulo(condenadoMotivo.text),
        'distancia_km': lerNumero(distancia.text),
        'caminhao': nulo(caminhao.text),
        'carcaca_total': lerNumero(carcacaTotal.text),
        'peso_vivo_total': lerNumero(vivoTotal.text),
        'cabecas': widget.venda['quantidade'],
        'itens': [
          for (final (i, it) in itens.indexed)
            {
              'animal_id': it['animal_id'],
              'brinco': it['brinco'],
              'peso_vivo': lerNumero(vivo[i]!.text),
              'carcaca': lerNumero(carcaca[i]!.text),
              'acabamento': it['acabamento'],
            },
        ],
      };

  Future<void> _salvar() async {
    await salvarRomaneio(_valores(), id: r?['id'] as int?);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final res = ResultadoAbate(_valores());
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text('Romaneio · venda de ${br(widget.venda['data'])}'), actions: [
        IconButton(
          tooltip: 'Ler romaneio (foto ou PDF)',
          icon: const Icon(Icons.document_scanner_outlined),
          onPressed: _lerArquivo,
        ),
        if (r != null)
          IconButton(
            tooltip: 'Excluir romaneio',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirmar(context, 'Excluir o romaneio?', 'A venda continua lançada.', ok: 'Excluir')) {
                await Db.excluir('abates', r!['id'] as int);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (status.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(status)),
        if (lidoResumo != null)
          Container(
            key: const Key('romaneio-lido'),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Cores.azul.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(10)),
            child: Text('Lido do romaneio${lidoResumo!.isEmpty ? '' : ': $lidoResumo'}. Confira os números antes de salvar.'),
          ),
        DateField(label: 'Data do abate', value: data, onChanged: (v) => setState(() => data = v ?? data)),
        gap,
        campoTexto(frigorifico, 'Frigorífico'),
        gap,
        Row(children: [
          Expanded(child: campoTexto(preco, 'Preço da arroba', numero: true, sufixo: 'R\$/@', onChanged: (_) => setState(() {}))),
          const SizedBox(width: 8),
          Expanded(child: campoTexto(bonus, 'Bônus', numero: true, sufixo: 'R\$', onChanged: (_) => setState(() {}))),
          const SizedBox(width: 8),
          Expanded(child: campoTexto(descontos, 'Descontos', numero: true, sufixo: 'R\$', onChanged: (_) => setState(() {}))),
        ]),
        gap,
        const Text('Hematomas e condenações', style: TextStyle(fontWeight: FontWeight.w700)),
        Row(children: [
          Expanded(child: campoTexto(hematomas, 'Animais com hematoma', numero: true)),
          const SizedBox(width: 8),
          Expanded(child: campoTexto(hematomasKg, 'Carne retirada', numero: true, sufixo: 'kg')),
        ]),
        gap,
        Row(children: [
          Expanded(child: campoTexto(condenadoKg, 'Carcaça condenada', numero: true, sufixo: 'kg', onChanged: (_) => setState(() {}))),
          const SizedBox(width: 8),
          Expanded(child: campoTexto(condenadoMotivo, 'Motivo (cisticercose, abscesso...)')),
        ]),
        if ((lerNumero(condenadoKg.text) ?? 0) > 0 && lerNumero(preco.text) != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Prejuízo da condenação: ${moeda(lerNumero(condenadoKg.text)! / 15 * lerNumero(preco.text)!)}',
                style: TextStyle(color: Colors.red.shade700)),
          ),
        gap,
        Row(children: [
          Expanded(child: campoTexto(distancia, 'Distância até o frigorífico', numero: true, sufixo: 'km')),
          const SizedBox(width: 8),
          Expanded(child: campoTexto(caminhao, 'Caminhão / motorista')),
        ]),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(14)),
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.white, fontSize: 16),
            child: Wrap(spacing: 20, runSpacing: 6, children: [
              Text('Carcaça: ${kg(res.carcaca)}'),
              Text('${numeroBr(res.arrobas)} @'),
              Text('Rendimento: ${res.rendimento == null ? '-' : _pct(res.rendimento!)}',
                  style: const TextStyle(fontWeight: FontWeight.w800, color: Cores.laranja)),
              if (res.valor != null) Text('Valor: ${moeda(res.valor)}'),
            ]),
          ),
        ),
        if (itens.isEmpty) ...[
          const Secao('Totais da venda'),
          const Text('Esta venda não tem animais ligados. Lance os totais do romaneio.'),
          gap,
          Row(children: [
            Expanded(child: campoTexto(vivoTotal, 'Peso vivo total', numero: true, sufixo: 'kg', onChanged: (_) => setState(() {}))),
            const SizedBox(width: 8),
            Expanded(child: campoTexto(carcacaTotal, 'Carcaça total', numero: true, sufixo: 'kg', onChanged: (_) => setState(() {}))),
          ]),
        ] else ...[
          const Secao('Por animal'),
          const Text('Peso vivo: o peso médio da venda ou a pesagem dos últimos 45 dias (pode corrigir). Carcaça: a do romaneio. '
              'Se o frigorífico só mandou o total, preencha o total abaixo e deixe as carcaças em branco.'),
          for (final (i, it) in itens.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                SizedBox(width: 72, child: Text(txt(it['brinco']), style: const TextStyle(fontWeight: FontWeight.w800))),
                Expanded(
                  child: TextField(
                    controller: vivo[i],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                        labelText: 'Vivo',
                        suffixText: 'kg',
                        isDense: true,
                        helperText: switch (it['peso_de']) {
                          null => null,
                          'venda' => 'da venda',
                          final d => 'pesado ${br(d)}',
                        }),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: carcaca[i],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Carcaça', suffixText: 'kg', isDense: true),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 110,
                  child: DropdownButtonFormField<String>(
                    initialValue: acabamentos.contains(it['acabamento']) ? it['acabamento'] as String : null,
                    isExpanded: true,
                    isDense: true,
                    decoration: const InputDecoration(labelText: 'Acab.', isDense: true),
                    items: [for (final a in acabamentos) DropdownMenuItem(value: a, child: Text(a, overflow: TextOverflow.ellipsis))],
                    onChanged: (v) => setState(() => it['acabamento'] = v),
                  ),
                ),
              ]),
            ),
          const Secao('Ou só os totais'),
          Row(children: [
            Expanded(child: campoTexto(vivoTotal, 'Peso vivo total', numero: true, sufixo: 'kg', onChanged: (_) => setState(() {}))),
            const SizedBox(width: 8),
            Expanded(child: campoTexto(carcacaTotal, 'Carcaça total', numero: true, sufixo: 'kg', onChanged: (_) => setState(() {}))),
          ]),
        ],
        const SizedBox(height: 24),
        BotaoSalvar(onPressed: _salvar),
      ]),
    ));
  }
}
