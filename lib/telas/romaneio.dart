import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/romaneio.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart';

String _pct(double v) => '${numeroBr(v * 100)}%';

/// Romaneios de abate: rendimento de carcaça real de cada venda.
class RomaneioPage extends StatelessWidget {
  const RomaneioPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Romaneio de abate',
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
                'preço da arroba, bônus e descontos. O app calcula o rendimento real de carcaça da sua fazenda.',
                style: TextStyle(fontSize: 15, height: 1.35),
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
  const RomaneioFormPage({super.key, required this.venda, this.romaneio});
  final Reg venda;
  final Reg? romaneio;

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
  late final carcacaTotal = _ctl(r?['carcaca_total']);
  late final vivoTotal = _ctl(r?['peso_vivo_total']);
  late final List<Reg> itens = _itensIniciais();
  late final Map<int, TextEditingController> carcaca = {
    for (final (i, it) in itens.indexed) i: _ctl(it['carcaca']),
  };
  late final Map<int, TextEditingController> vivo = {
    for (final (i, it) in itens.indexed) i: _ctl(it['peso_vivo']),
  };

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
    for (final c in [frigorifico, preco, bonus, descontos, carcacaTotal, vivoTotal, ...carcaca.values, ...vivo.values]) {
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
    return Scaffold(
      appBar: AppBar(title: Text('Romaneio · venda de ${br(widget.venda['data'])}'), actions: [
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
    );
  }
}
