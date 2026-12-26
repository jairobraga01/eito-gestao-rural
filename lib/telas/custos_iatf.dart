import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/contatos.dart' show contatosPara;
import '../dados/custos_iatf.dart';
import '../dados/db.dart';
import '../dados/importar_animais.dart' show lerCsv;
import '../dados/iatf.dart' show resultadoProtocolo;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart'
    show escolherArquivoTexto, imprimirHtml;
import '../util/planilha.dart' show aceitarPlanilha;
import '../tema.dart';
import '../util/util.dart';
import 'planilhas_iatf.dart' show PlanilhasIatfPage;

String _q(double v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(2).replaceAll('.', ',');

/// Escolhe o protocolo (o mais recente primeiro) e abre [abrir] com ele.
Future<void> escolherProtocoloEAbrir(BuildContext context, Widget Function(int id) abrir) async {
  final lista = await Db.protocolos();
  if (!context.mounted) return;
  if (lista.isEmpty) {
    avisar(context, 'Cadastre primeiro o protocolo de IATF (o lote do D0).');
    return;
  }
  final id = lista.length == 1
      ? lista.first['id'] as int
      : await showModalBottomSheet<int>(
          context: context,
          showDragHandle: true,
          builder: (c) => SafeArea(
            child: ListView(shrinkWrap: true, children: [
              const ListTile(title: Text('Qual protocolo?', style: TextStyle(fontWeight: FontWeight.w700))),
              for (final p in lista.take(12))
                ListTile(
                  leading: const Icon(Icons.event_note),
                  title: Text('${p['nome']} · D0 ${br(p['inicio'])}'),
                  subtitle: Text('${((p['femeas'] as List?) ?? const []).length} vacas'),
                  onTap: () => Navigator.pop(c, p['id'] as int),
                ),
            ]),
          ),
        );
  if (id == null || !context.mounted) return;
  Navigator.push(context, MaterialPageRoute(builder: (_) => abrir(id)));
}

/// Formulário de um item (orçamento ou despesa). Devolve o item editado, ou null.
Future<ItemCustoIatf?> editarItem(BuildContext context, Reg p, ItemCustoIatf? item, {bool despesa = false}) {
  final i = item ?? ItemCustoIatf(fase: fasesIatf(p).first, data: despesa ? hojeIso() : null);
  final desc = TextEditingController(text: i.descricao);
  final fornecedores = [for (final c in contatosPara('Fornecedor')) '${c['nome'] ?? ''}'].where((n) => n.isNotEmpty).toList();
  var fornecedor = i.fornecedor;
  final qtd = TextEditingController(text: _q(i.qtd));
  final valor = TextEditingController(text: i.valor == 0 ? '' : i.valor.toStringAsFixed(2).replaceAll('.', ','));
  var fase = fasesIatf(p).contains(i.fase) ? i.fase : 'Geral';
  var tipo = tiposDespesaIatf.contains(i.tipo) ? i.tipo : 'Outros';
  var porAnimal = i.porAnimal;
  var data = i.data ?? hojeIso();
  return showDialog<ItemCustoIatf>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(item == null ? (despesa ? 'Nova despesa' : 'Novo item') : 'Editar'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(textCapitalization: TextCapitalization.sentences, controller: desc, decoration: const InputDecoration(labelText: 'Descrição'), autofocus: item == null),
            Autocomplete<String>(
              initialValue: TextEditingValue(text: fornecedor),
              optionsBuilder: (v) {
                final k = v.text.trim().toLowerCase();
                return k.isEmpty ? fornecedores : fornecedores.where((n) => n.toLowerCase().contains(k));
              },
              onSelected: (v) => fornecedor = v,
              fieldViewBuilder: (c, ctrl, foco, _) => TextField(textCapitalization: TextCapitalization.sentences, 
                controller: ctrl,
                focusNode: foco,
                onChanged: (v) => fornecedor = v,
                decoration: const InputDecoration(labelText: 'Prestador/fornecedor', hintText: 'Do Cadastro de Fornecedores ou outro'),
              ),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: tipo,
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: [for (final t in tiposDespesaIatf) DropdownMenuItem(value: t, child: Text(t))],
              onChanged: (v) => set(() => tipo = v ?? tipo),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: fase,
              decoration: const InputDecoration(labelText: 'Fase'),
              items: [for (final f in fasesIatf(p)) DropdownMenuItem(value: f, child: Text(f))],
              onChanged: (v) => set(() => fase = v ?? fase),
            ),
            if (!despesa)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Valor por animal'),
                subtitle: const Text('Ex.: R\$ 40 por vaca inseminada'),
                value: porAnimal,
                onChanged: (v) => set(() => porAnimal = v),
              ),
            if (!porAnimal || despesa)
              TextField(
                controller: qtd,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Quantidade'),
              ),
            TextField(
              controller: valor,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: porAnimal && !despesa ? 'Valor por animal (R\$)' : 'Valor unitário (R\$)'),
            ),
            if (despesa)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event),
                title: Text('Data: ${br(data)}'),
                onTap: () async {
                  final d = await showDatePicker(
                      context: c, initialDate: DateTime.parse(data), firstDate: DateTime(2000), lastDate: DateTime(2100));
                  if (d != null) set(() => data = d.toIso8601String().substring(0, 10));
                },
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (desc.text.trim().isEmpty) return;
              Navigator.pop(
                  c,
                  ItemCustoIatf(
                    fase: fase,
                    tipo: tipo,
                    descricao: desc.text.trim(),
                    qtd: lerNumero(qtd.text) ?? 1,
                    valor: lerNumero(valor.text) ?? 0,
                    porAnimal: !despesa && porAnimal,
                    data: despesa ? data : null,
                    fornecedor: fornecedorDoCadastro(fornecedor).$1,
                    contatoId: fornecedorDoCadastro(fornecedor).$2,
                  ));
            },
            child: const Text('OK'),
          ),
        ],
      ),
    ),
  );
}

/// Planilha modelo de custos, servida junto com o app (web/modelos).

/// Lê a planilha de custos e pergunta se entra como despesas ou como orçamento.
Future<void> importarPlanilhaCustos(BuildContext context, int protocoloId) async {
  final String? texto;
  try {
    texto = await escolherArquivoTexto(aceitar: aceitarPlanilha);
  } on FormatException catch (e) {
    if (context.mounted) avisar(context, e.message);
    return;
  }
  if (texto == null || !context.mounted) return;
  final p = Db.registro('protocolos', protocoloId)!;
  final (itens, avisos) = lerPlanilhaCustos(p, lerCsv(texto), hoje: hojeIso());
  if (itens.isEmpty) {
    avisar(context, avisos.isEmpty ? 'Nenhum item na planilha.' : avisos.first);
    return;
  }
  final animais = ((p['femeas'] as List?) ?? const []).length;
  final total = itens.fold<double>(0, (s, i) => s + i.total(animais));
  final escolha = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('${itens.length} itens · ${moeda(total)}'),
      content: SingleChildScrollView(
        child: Text([
          for (final i in itens.take(40)) '• ${i.fase} · ${i.descricao}: ${i.valor > 0 ? moeda(i.total(animais)) : 'a cotar'}',
          if (itens.length > 40) '… e mais ${itens.length - 40}',
          ...avisos.take(10),
        ].join('\n')),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
        OutlinedButton(onPressed: () => Navigator.pop(c, 'orcamento'), child: const Text('Usar como orçamento')),
        FilledButton(onPressed: () => Navigator.pop(c, 'despesas'), child: const Text('Lançar despesas')),
      ],
    ),
  );
  if (escolha == null || !context.mounted) return;
  if (escolha == 'orcamento') {
    final (n, _) = orcamentoDo(p);
    await salvarOrcamento(protocoloId, n > 0 ? n : animais, itens);
    if (context.mounted) avisar(context, 'Orçamento trocado pelos ${itens.length} itens da planilha.');
  } else {
    final novas = comoDespesas(p, itens);
    await salvarDespesas(protocoloId, [...despesasDo(p), ...novas]);
    if (context.mounted) avisar(context, '${novas.length} despesa(s) lançada(s).');
  }
}

/// Botões com legenda no topo do orçamento e das despesas: importar e baixar planilhas (Excel/Calc).
Widget barraPlanilhasCustos(BuildContext context, int protocoloId, Future<void> Function() importar) => Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(onPressed: importar, icon: const Icon(Icons.upload_file), label: const Text('Importar planilha')),
        OutlinedButton.icon(
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => PlanilhasIatfPage(protocoloId: protocoloId))),
          icon: const Icon(Icons.download),
          label: const Text('Planilhas (Excel/Calc)'),
        ),
      ],
    );

/// Orçamento do protocolo: materiais, hormônios, serviço do veterinário por fase e deslocamento.
class OrcamentoIatfPage extends StatefulWidget {
  const OrcamentoIatfPage(this.id, {super.key});
  final int id;

  @override
  State<OrcamentoIatfPage> createState() => _OrcamentoIatfPageState();
}

class _OrcamentoIatfPageState extends State<OrcamentoIatfPage> {
  late Reg p = Db.registro('protocolos', widget.id)!;
  late int animais;
  late List<ItemCustoIatf> itens;
  late final TextEditingController nAnimais;

  @override
  void initState() {
    super.initState();
    final (n, salvos) = orcamentoDo(p);
    animais = n > 0 ? n : ((p['femeas'] as List?) ?? const []).length;
    itens = [...salvos];
    nAnimais = TextEditingController(text: '$animais');
  }

  @override
  void dispose() {
    nAnimais.dispose();
    super.dispose();
  }

  Future<void> _importar() async {
    await importarPlanilhaCustos(context, widget.id);
    if (!mounted) return;
    final (n, salvos) = orcamentoDo(Db.registro('protocolos', widget.id)!);
    setState(() {
      p = Db.registro('protocolos', widget.id)!;
      itens = [...salvos];
      if (n > 0) {
        animais = n;
        nAnimais.text = '$n';
      }
    });
  }

  Future<void> _salvar() async {
    await salvarOrcamento(widget.id, animais, itens);
    p = Db.registro('protocolos', widget.id) ?? p;
  }

  double get total => itens.fold(0, (s, i) => s + i.total(animais));

  Future<void> _modelo() async {
    if (itens.isNotEmpty &&
        !await confirmar(context, 'Usar o modelo?', 'Os itens atuais são trocados pelo modelo para $animais animais.', ok: 'Usar')) {
      return;
    }
    setState(() => itens = orcamentoModelo(animais));
    await _salvar();
  }

  Future<void> _editar([int? i]) async {
    final novo = await editarItem(context, p, i == null ? null : itens[i]);
    if (novo == null) return;
    setState(() => i == null ? itens.add(novo) : itens[i] = novo);
    await _salvar();
  }

  Future<void> _lancar() async {
    final ja = p['orcamento_lancado_em'] != null;
    if (!await confirmar(context, ja ? 'Trocar as despesas do orçamento?' : 'Lançar como despesas?',
        '${ja ? 'O orçamento já foi lançado em ${br(p['orcamento_lancado_em'])}: as despesas que vieram dele são trocadas por estas (as outras ficam). ' : ''}'
        'Os itens com preço viram despesas do protocolo. Itens por animal usam as ${resultadoProtocolo(p).inseminadas} vacas inseminadas.',
        ok: ja ? 'Trocar' : 'Lançar')) {
      return;
    }
    await _salvar();
    final n = await lancarOrcamento(Db.registro('protocolos', widget.id)!, data: hojeIso());
    if (mounted) avisar(context, '$n despesa(s) lançada(s).');
  }

  @override
  Widget build(BuildContext context) {
    final fases = fasesIatf(p);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Orçamento da IATF'),
        actions: [
          IconButton(
            tooltip: 'Orçamento em PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: itens.isEmpty
                ? null
                : () async {
                    await _salvar();
                    if (!imprimirHtml(htmlOrcamento(p, hoje: hojeIso())) && context.mounted) {
                      avisar(context, 'Não deu para abrir a impressão neste aparelho.');
                    }
                  },
          ),
          IconButton(
            tooltip: 'Enviar pelo WhatsApp',
            icon: const Icon(Icons.share),
            onPressed: itens.isEmpty
                ? null
                : () async {
                    await _salvar();
                    await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(textoOrcamento(p))}'),
                        mode: LaunchMode.externalApplication);
                  },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: _editar,
        icon: const Icon(Icons.add),
        label: const Text('Item'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
        Text('${p['nome']} · D0 ${br(p['inicio'])}', style: const TextStyle(color: Colors.black54)),
        gap,
        barraPlanilhasCustos(context, widget.id, _importar),
        gap,
        Row(children: [
          Expanded(
            child: TextField(
              controller: nAnimais,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Número de animais'),
              onChanged: (v) => setState(() => animais = int.tryParse(v) ?? animais),
              onEditingComplete: _salvar,
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(onPressed: _modelo, icon: const Icon(Icons.auto_fix_high), label: const Text('Usar modelo')),
        ]),
        gap,
        Card(
          color: const Color(0xFFE8F3EA),
          child: ListTile(
            title: Text('Total: ${moeda(total)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            subtitle: Text(animais > 0 ? '${moeda(total / animais)} por animal' : ''),
            trailing: FilledButton(onPressed: itens.isEmpty ? null : _lancar, child: const Text('Lançar despesas')),
          ),
        ),
        if (itens.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Toque em "Usar modelo" para começar com os materiais, hormônios e serviços de um protocolo '
                'D0-D8-D10 (ajuste as quantidades e os preços), ou adicione item por item.'),
          ),
        for (final fase in fases)
          if (itens.any((i) => i.fase == fase)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(fase, style: const TextStyle(fontWeight: FontWeight.w800, color: Cores.oliva)),
            ),
            for (var k = 0; k < itens.length; k++)
              if (itens[k].fase == fase)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(itens[k].descricao),
                  subtitle: Text('${itens[k].fornecedor.isEmpty ? '' : '${itens[k].fornecedor} · '}${itens[k].tipo} · ${itens[k].porAnimal ? '$animais animais' : _q(itens[k].qtd)} × '
                      '${itens[k].valor > 0 ? moeda(itens[k].valor) : 'a cotar'}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(itens[k].valor > 0 ? moeda(itens[k].total(animais)) : '-',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    IconButton(
                      tooltip: 'Tirar',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () async {
                        setState(() => itens.removeAt(k));
                        await _salvar();
                      },
                    ),
                  ]),
                  onTap: () => _editar(k),
                ),
          ],
      ]),
    );
  }
}

/// Despesas da inseminação lançadas no protocolo.
class DespesasIatfPage extends StatefulWidget {
  const DespesasIatfPage(this.id, {super.key});
  final int id;

  @override
  State<DespesasIatfPage> createState() => _DespesasIatfPageState();
}

class _DespesasIatfPageState extends State<DespesasIatfPage> {
  Reg get p => Db.registro('protocolos', widget.id)!;

  Future<void> _editar(List<ItemCustoIatf> lista, [int? i]) async {
    final novo = await editarItem(context, p, i == null ? null : lista[i], despesa: true);
    if (novo == null) return;
    final l = [...lista];
    i == null ? l.add(novo) : l[i] = novo;
    await salvarDespesas(widget.id, l);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final lista = despesasDo(p);
    final c = custosDoProtocolo(p);
    final r = resultadoProtocolo(p);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Despesas da IATF'),
        actions: [
          IconButton(
            tooltip: 'Orçamento',
            icon: const Icon(Icons.request_quote_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrcamentoIatfPage(widget.id)))
                .then((_) => setState(() {})),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _editar(lista),
        icon: const Icon(Icons.add),
        label: const Text('Despesa'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
        Text('${p['nome']} · D0 ${br(p['inicio'])}', style: const TextStyle(color: Colors.black54)),
        gap,
        barraPlanilhasCustos(
            context, widget.id, () => importarPlanilhaCustos(context, widget.id).then((_) => setState(() {}))),
        gap,
        Card(
          color: const Color(0xFFE8F3EA),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Custo total: ${moeda(c.total)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              if (r.inseminadas > 0) Text('${moeda(c.total / r.inseminadas)} por vaca inseminada'),
              if (r.prenhes > 0) Text('${moeda(c.total / r.prenhes)} por prenhe'),
              if (c.orcado > 0) Text('Orçado: ${moeda(c.orcado)} · diferença ${moeda(c.total - c.orcado)}'),
              const SizedBox(height: 6),
              for (final e in c.porTipo.entries) Text('${e.key}: ${moeda(e.value)}', style: const TextStyle(color: Colors.black54)),
            ]),
          ),
        ),
        if (semenUsado(p).isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Sêmen das doses usadas', style: TextStyle(fontWeight: FontWeight.w800, color: Cores.oliva)),
          ),
          Text(
              lista.any((d) => d.tipo == 'Sêmen')
                  ? 'Você lançou despesa de sêmen à mão: ela vale no lugar das doses abaixo.'
                  : 'Entra sozinho nos custos, pelo preço da dose cadastrado em Sêmen e touros.',
              style: const TextStyle(color: Colors.black54)),
          for (final (touro, doses, valor) in semenUsado(p))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.science_outlined),
              title: Text(touro),
              subtitle: Text('$doses ${doses == 1 ? 'dose' : 'doses'}${valor == 0 ? ' · sem preço da dose' : ''}'),
              trailing: Text(valor == 0 ? '-' : moeda(valor), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ],
        if (lista.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Lance cada gasto da inseminação: hormônios, materiais, sêmen, serviço do veterinário e deslocamento. '
                'Se já fez o orçamento, abra ele e toque em "Lançar despesas". Também dá para importar a planilha '
                'modelo (ícone de download para baixar, ícone de envio para importar).'),
          ),
        for (var k = lista.length - 1; k >= 0; k--)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(lista[k].descricao),
            subtitle: Text('${br(lista[k].data)} · ${lista[k].fase} · ${lista[k].tipo} · '
                '${lista[k].fornecedor.isEmpty ? '' : '${lista[k].fornecedor} · '}${_q(lista[k].qtd)} × ${moeda(lista[k].valor)}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(moeda(lista[k].total(0)), style: const TextStyle(fontWeight: FontWeight.w700)),
              IconButton(
                tooltip: 'Apagar',
                icon: const Icon(Icons.delete_outline, size: 20),
                onPressed: () async {
                  if (!await confirmar(context, 'Apagar a despesa?', lista[k].descricao, ok: 'Apagar')) return;
                  await salvarDespesas(widget.id, [...lista]..removeAt(k));
                  setState(() {});
                },
              ),
            ]),
            onTap: () => _editar(lista, k),
          ),
      ]),
    );
  }
}
