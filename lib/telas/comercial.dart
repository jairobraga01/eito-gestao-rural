// Venda e embarque do gado: atalhos coloridos para as ferramentas de venda
// (lista de embarque, escala do frigorífico, trava de preço, propostas,
// caminhão, frigoríficos, reposição, habilitações, GTAs e ponto de venda).
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/comercial.dart';
import '../dados/db.dart';
import '../dados/dia_a_dia.dart' show situacaoGta;
import '../dados/gestao.dart' show ajustesArroba;
import '../dados/negocio.dart' show funruralPadrao, lembrarAjustesNegocio;
import '../tema.dart';
import '../util/util.dart';
import 'anexos.dart';
import 'base.dart';
import 'grafico_lucro.dart';
import 'vendas.dart' show SaidaFormPage;
import 'vender_esperar.dart';

class ComercialPage extends StatelessWidget {
  const ComercialPage({super.key});

  @override
  Widget build(BuildContext context) {
    void abrir(Widget p) => Navigator.push(context, MaterialPageRoute(builder: (_) => p));
    final itens = <(String, String, IconData, Color, VoidCallback)>[
      ('Lista de embarque', 'Pode embarcar hoje?', Icons.qr_code_scanner, Cores.olivaClaro, () => abrir(const EmbarquePage())),
      ('Escala do frigorífico', 'Abate e checklist', Icons.event_available, Cores.azul, () => abrir(const EscalasPage())),
      ('Ponto de venda', 'Vender ou esperar', Icons.balance, const Color(0xFF6A1B9A), () => abrir(const VenderEsperarPage())),
      ('Simular propostas', 'Qual paga mais', Icons.calculate_outlined, const Color(0xFFEF6C00), () => abrir(const SimularVendaPage())),
      ('Trava de preço', 'A termo e B3', Icons.lock_clock, const Color(0xFF00838F), () => abrir(const TravasPage())),
      ('Lotação do caminhão', 'Viagens, frete e quebra', Icons.local_shipping_outlined, const Color(0xFF5D4037), () => abrir(const LotacaoPage())),
      ('Comparar frigoríficos', 'Preço, rendimento, prazo', Icons.factory_outlined, const Color(0xFFC62828), () => abrir(const FrigorificosPage())),
      ('Conta da reposição', 'Antes de comprar', Icons.shopping_cart_outlined, const Color(0xFF2E7D32), () => abrir(const ReposicaoPage())),
      ('Habilitações', 'Trace, China, Precoce', Icons.verified_outlined, const Color(0xFF283593), () => abrir(const HabilitacoesPage())),
      ('GTAs', 'Mostrar ao fiscal', Icons.description_outlined, const Color(0xFF455A64), () => abrir(const GtasPage())),
    ];
    return Pagina(
      titulo: 'Venda e embarque',
      corpo: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
        LayoutBuilder(builder: (context, c) {
          final colunas = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 560 ? 3 : 2);
          final w = (c.maxWidth - (colunas - 1) * 10) / colunas;
          return Wrap(spacing: 10, runSpacing: 10, children: [
            for (final (nome, detalhe, icone, cor, acao) in itens)
              SizedBox(
                width: w,
                height: MediaQuery.textScalerOf(context).scale(104),
                child: Material(
                  color: cor,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: acao,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(icone, color: Colors.white, size: 28),
                        const Spacer(),
                        Text(nome,
                            maxLines: 2,
                            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800, height: 1.1)),
                        Text(detalhe,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5)),
                      ]),
                    ),
                  ),
                ),
              ),
          ]);
        }),
      ]),
    );
  }
}

// ---------- campos ----------

String _txtNum(Object? v) => v is num ? numeroBr(v.toDouble(), casas: v % 1 == 0 ? 0 : 2) : '';

Widget _num(TextEditingController c, String rotulo, VoidCallback mudou, {String? sufixo, String? prefixo}) => TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => mudou(),
      decoration: InputDecoration(labelText: rotulo, suffixText: sufixo, prefixText: prefixo),
    );

Widget _linha(List<Widget> filhos) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, f) in filhos.indexed) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: f)],
      ]),
    );

// ---------- 27. Lista de embarque ----------

class EmbarquePage extends StatefulWidget {
  const EmbarquePage({super.key});

  @override
  State<EmbarquePage> createState() => _EmbarquePageState();
}

class _EmbarquePageState extends State<EmbarquePage> {
  final brinco = TextEditingController();
  final foco = FocusNode();
  bool abate = true;
  final exigir = <String>{};
  final lidos = <SituacaoEmbarque>[];
  String? naoAchou;

  /// Cabeças escritas na GTA, para conferir o caminhão.
  final gta = TextEditingController();

  /// Brinco lido de novo (passou duas vezes no bastão).
  String? repetido;

  @override
  void dispose() {
    gta.dispose();
    brinco.dispose();
    foco.dispose();
    super.dispose();
  }

  void _ler(String t) {
    final texto = t.trim();
    if (texto.isEmpty) return;
    final a = animalPeloBrinco(texto);
    setState(() {
      naoAchou = a == null ? texto : null;
      repetido = a != null && lidos.any((s) => s.animal['id'] == a['id']) ? texto : null;
      if (a != null) {
        lidos.removeWhere((s) => s.animal['id'] == a['id']);
        lidos.insert(0, situacaoEmbarque(a, hojeIso(), abate: abate, exigir: exigir));
      }
      brinco.clear();
    });
    foco.requestFocus();
  }

  void _reconferir() {
    for (final (i, s) in lidos.indexed) {
      lidos[i] = situacaoEmbarque(Db.registro('animais', s.animal['id']) ?? s.animal, hojeIso(), abate: abate, exigir: exigir);
    }
  }

  @override
  Widget build(BuildContext context) {
    final verdes = lidos.where((s) => s.pode).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Lista de embarque')),
      floatingActionButton: verdes.isEmpty || !Db.podeGravar('saidas')
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              icon: const Icon(Icons.sell_outlined),
              label: Text('Vender os ${verdes.length} liberados'),
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => SaidaFormPage(animais: [for (final s in verdes) s.animal], finalidadeInicial: abate ? 'Abate' : 'Recria'))),
            ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
        const Text('Passe o bastão ou digite o brinco. Verde pode embarcar hoje; vermelho mostra o motivo.'),
        const SizedBox(height: 8),
        TextField(
          key: const Key('embarque-brinco'),
          controller: brinco,
          focusNode: foco,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: _ler,
          decoration: InputDecoration(
            labelText: 'Brinco ou chip',
            suffixIcon: IconButton(icon: const Icon(Icons.check), onPressed: () => _ler(brinco.text)),
          ),
        ),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('Para abate')),
            ButtonSegment(value: false, label: Text('Para recria')),
          ],
          selected: {abate},
          onSelectionChanged: (x) => setState(() {
            abate = x.first;
            _reconferir();
          }),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final h in habilitacoes)
            FilterChip(
              label: Text('Exigir $h'),
              selected: exigir.contains(h),
              onSelected: (x) => setState(() {
                x ? exigir.add(h) : exigir.remove(h);
                _reconferir();
              }),
            ),
        ]),
        if (naoAchou != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Brinco $naoAchou não encontrado nesta fazenda.', style: const TextStyle(color: Cores.alerta)),
          ),
        if (repetido != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('O $repetido já tinha sido lido: não contou duas vezes.', style: const TextStyle(color: Color(0xFFE65100))),
          ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('embarque-gta'),
          controller: gta,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Cabeças na GTA (para conferir o caminhão)', prefixIcon: Icon(Icons.local_shipping_outlined)),
        ),
        if (situacaoGta(lidos.length, int.tryParse(gta.text.trim())) case final g?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Card(
              color: lidos.length == int.parse(gta.text.trim()) ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(g,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: lidos.length == int.parse(gta.text.trim()) ? Cores.sucesso : Cores.alerta)),
              ),
            ),
          ),
        if (lidos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text('${lidos.length} lido(s): ${verdes.length} liberado(s), ${lidos.length - verdes.length} barrado(s)',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        for (final s in lidos)
          Card(
            color: s.pode ? Colors.green.shade50 : Colors.red.shade50,
            child: ListTile(
              leading: Icon(s.pode ? Icons.check_circle : Icons.block, color: s.pode ? Cores.sucesso : Cores.alerta, size: 32),
              title: Text('Brinco ${txt(s.animal['brinco'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(s.pode ? 'Pode embarcar' : s.bloqueios.join('\n')),
              trailing: IconButton(
                tooltip: 'Tirar da lista',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => lidos.remove(s)),
              ),
            ),
          ),
      ]),
    );
  }
}

// ---------- 32 e 39. Escala do frigorífico ----------

class EscalasPage extends StatelessWidget {
  const EscalasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Escala do frigorífico')),
      floatingActionButton: Db.podeGravar('escalas')
          ? FloatingActionButton.extended(
              heroTag: null,
              icon: const Icon(Icons.add),
              label: const Text('Agendar abate'),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EscalaFormPage())),
            )
          : null,
      body: AoMudar<List<Reg>>(
        carregar: () async => escalas(),
        builder: (context, lista) {
          if (lista.isEmpty) {
            return const Vazio('Agende o abate com a data, o frigorífico e o lote. O Eito avisa 3 dias antes para separar o gado.',
                icone: Icons.event_available);
          }
          final hoje = hojeIso();
          final proximas = lista.where((e) => txt(e['data']).compareTo(hoje) >= 0).toList();
          final passadas = lista.where((e) => txt(e['data']).compareTo(hoje) < 0).toList().reversed.toList();
          Widget tile(Reg e) => ListTile(
                leading: Icon(e['saida_id'] != null ? Icons.check_circle : Icons.event,
                    color: e['saida_id'] != null ? Cores.sucesso : Cores.azul),
                title: Text('${br(e['data'])} · ${txt(e['frigorifico']).isEmpty ? 'Frigorífico' : txt(e['frigorifico'])}'),
                subtitle: Text([
                  if (e['cabecas'] is num) '${e['cabecas']} cab.',
                  if (Db.registro('lotes', e['lote_id']) case final l?) 'lote ${txt(l['nome'])}',
                  'checklist ${feitosChecklist(e)}/$totalItensChecklist',
                  if (e['saida_id'] != null) 'venda lançada',
                ].join(' · ')),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EscalaDetalhePage(e['id'] as int))),
              );
          return ListView(padding: const EdgeInsets.only(bottom: 88), children: [
            if (proximas.isNotEmpty) Secao('Próximos abates (${proximas.length})'),
            for (final e in proximas) tile(e),
            if (passadas.isNotEmpty) Secao('Já passaram (${passadas.length})'),
            for (final e in passadas) tile(e),
          ]);
        },
      ),
    );
  }
}

class EscalaFormPage extends StatefulWidget {
  const EscalaFormPage({super.key, this.escala});
  final Reg? escala;

  @override
  State<EscalaFormPage> createState() => _EscalaFormPageState();
}

class _EscalaFormPageState extends State<EscalaFormPage> {
  late final e = widget.escala;
  late String data = txt(e?['data']).isEmpty ? hojeIso() : txt(e!['data']);
  late final frigorifico = TextEditingController(text: txt(e?['frigorifico']));
  late final cabecas = TextEditingController(text: _txtNum(e?['cabecas']));
  late final obs = TextEditingController(text: txt(e?['obs']));
  late int? lote = e?['lote_id'] as int?;

  @override
  void dispose() {
    for (final c in [frigorifico, cabecas, obs]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lotes = [
      for (final l in Db.registros('lotes'))
        if (l['propriedade_id'] == Db.pid) l,
    ]..sort((a, b) => txt(a['nome']).compareTo(txt(b['nome'])));
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text(e == null ? 'Agendar abate' : 'Corrigir escala')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        DateField(label: 'Data do abate', value: data, onChanged: (v) => setState(() => data = v ?? data)),
        gap,
        campoTexto(frigorifico, 'Frigorífico'),
        gap,
        campoTexto(cabecas, 'Cabeças', numero: true),
        gap,
        DropdownButtonFormField<int?>(
          isExpanded: true,
          initialValue: lotes.any((l) => l['id'] == lote) ? lote : null,
          decoration: const InputDecoration(labelText: 'Lote'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Sem lote')),
            for (final l in lotes) DropdownMenuItem(value: l['id'] as int, child: Text(txt(l['nome']))),
          ],
          onChanged: (x) => setState(() => lote = x),
        ),
        gap,
        campoTexto(obs, 'Observações', linhas: 2),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () async {
            await salvarEscala({
              'data': data,
              'frigorifico': nulo(frigorifico.text),
              'cabecas': lerNumero(cabecas.text)?.round(),
              'lote_id': lote,
              'obs': nulo(obs.text),
            }, id: e?['id'] as int?);
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Salvar'),
        ),
      ]),
    ));
  }
}

class EscalaDetalhePage extends StatelessWidget {
  const EscalaDetalhePage(this.id, {super.key});
  final int id;

  @override
  Widget build(BuildContext context) {
    return AoMudar<Reg?>(
      carregar: () async => Db.registro('escalas', id),
      builder: (context, e) {
        if (e == null) return Scaffold(appBar: AppBar(), body: const Vazio('Escala não encontrada.'));
        final feitos = checklistDe(e);
        final lote = Db.registro('lotes', e['lote_id']);
        final ativosDoLote = [
          for (final a in Db.registros('animais'))
            if (lote != null && a['lote_id'] == lote['id'] && a['status'] == 'Ativo') a,
        ];
        return Scaffold(
          appBar: AppBar(title: Text('Abate de ${br(e['data'])}'), actions: [
            IconButton(
              tooltip: 'Corrigir',
              icon: const Icon(Icons.edit),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EscalaFormPage(escala: e))),
            ),
            IconButton(
              tooltip: 'Excluir',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmar(context, 'Excluir a escala?', 'A venda, se lançada, continua.', ok: 'Excluir')) return;
                await Db.excluir('escalas', id);
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ]),
          body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Card(
              margin: const EdgeInsets.all(12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Info('Frigorífico', txt(e['frigorifico'])),
                  Info('Cabeças', _txtNum(e['cabecas'])),
                  Info('Lote', lote == null ? '' : '${txt(lote['nome'])} (${ativosDoLote.length} no pasto)'),
                  Info('Observações', txt(e['obs'])),
                  Info('Checklist', '${feitosChecklist(e)} de $totalItensChecklist'),
                ]),
              ),
            ),
            if (e['saida_id'] == null && Db.podeGravar('saidas'))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: FilledButton.icon(
                  icon: const Icon(Icons.sell_outlined),
                  label: const Text('Lançar a venda deste abate'),
                  onPressed: () async {
                    final saida = await Navigator.push<Object?>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => SaidaFormPage(
                                animais: ativosDoLote,
                                dataInicial: txt(e['data']),
                                destinoInicial: nulo(txt(e['frigorifico'])),
                                finalidadeInicial: 'Abate')));
                    if (saida is int) await Db.atualizar('escalas', id, {'saida_id': saida});
                  },
                ),
              ),
            for (final (etapa, itens) in checklistEmbarque) ...[
              Secao(etapa),
              for (final (chave, texto) in itens)
                CheckboxListTile(
                  dense: true,
                  value: feitos[chave] ?? false,
                  title: Text(texto),
                  onChanged: Db.podeGravar('escalas') ? (x) => marcarChecklist(e, chave, x ?? false) : null,
                ),
            ],
          ]),
        );
      },
    );
  }
}

// ---------- 29 e 30. Trava de preço ----------

class TravasPage extends StatelessWidget {
  const TravasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trava de preço')),
      floatingActionButton: Db.podeGravar('travas')
          ? FloatingActionButton.extended(
              heroTag: null,
              icon: const Icon(Icons.add),
              label: const Text('Nova trava'),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TravaFormPage())),
            )
          : null,
      body: AoMudar<List<Reg>>(
        carregar: () async => travas(),
        builder: (context, lista) {
          final arroba = ajustesArroba().$2;
          return ListView(padding: const EdgeInsets.fromLTRB(0, 8, 0, 88), children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(arroba == null
                  ? 'Lance a arroba em Cotação da arroba para comparar com o preço travado.'
                  : 'Comparando com a arroba de hoje: ${moeda(arroba)}. Verde: a trava está pagando mais que o mercado.'),
            ),
            if (lista.isEmpty)
              const Vazio('Lance a venda a termo (preço e data combinados com o frigorífico) ou os contratos de boi gordo na B3.',
                  icone: Icons.lock_clock),
            for (final t in lista)
              () {
                final r = resultadoTrava(t);
                final dias = r.diasParaEntrega(hojeIso());
                return Card(
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: ListTile(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TravaFormPage(trava: t))),
                    title: Text(r.b3
                        ? 'B3 · ${_txtNum(t['contratos'])} contrato(s) a ${moeda(r.preco)}/@'
                        : 'A termo · ${txt(t['comprador']).isEmpty ? 'comprador' : txt(t['comprador'])} a ${moeda(r.preco)}/@'),
                    subtitle: Text([
                      '${numeroBr(r.arrobas, casas: 0)} @ · ${moeda(r.valorTravado)}',
                      if (txt(t['entrega']).isNotEmpty) '${r.b3 ? 'vence' : 'entrega'} ${br(t['entrega'])}${dias == null || dias < 0 ? '' : ' (faltam $dias dias)'}',
                      if (t['encerrada'] == true) 'encerrada',
                    ].join(' · ')),
                    trailing: r.ganho == null
                        ? null
                        : Text(moeda(r.ganho),
                            style: TextStyle(
                                fontWeight: FontWeight.w800, color: r.ganho! >= 0 ? GraficoLucro.verde : GraficoLucro.vermelho)),
                  ),
                );
              }(),
          ]);
        },
      ),
    );
  }
}

class TravaFormPage extends StatefulWidget {
  const TravaFormPage({super.key, this.trava});
  final Reg? trava;

  @override
  State<TravaFormPage> createState() => _TravaFormPageState();
}

class _TravaFormPageState extends State<TravaFormPage> {
  late final t = widget.trava;
  late String tipo = txt(t?['tipo']).isEmpty ? 'termo' : txt(t!['tipo']);
  late String data = txt(t?['data']).isEmpty ? hojeIso() : txt(t!['data']);
  late String? entrega = txt(t?['entrega']).isEmpty ? null : txt(t!['entrega']);
  late final comprador = TextEditingController(text: txt(t?['comprador']));
  late final cabecas = TextEditingController(text: _txtNum(t?['cabecas']));
  late final pesoMedio = TextEditingController(text: _txtNum(t?['peso_medio']));
  late final contratos = TextEditingController(text: _txtNum(t?['contratos']));
  late final preco = TextEditingController(text: _txtNum(t?['preco']));
  late final obs = TextEditingController(text: txt(t?['obs']));
  late bool encerrada = t?['encerrada'] == true;

  @override
  void dispose() {
    for (final c in [comprador, cabecas, pesoMedio, contratos, preco, obs]) {
      c.dispose();
    }
    super.dispose();
  }

  Reg _valores() => {
        'tipo': tipo,
        'data': data,
        'entrega': entrega,
        'comprador': nulo(comprador.text),
        'cabecas': tipo == 'termo' ? lerNumero(cabecas.text)?.round() : null,
        'peso_medio': tipo == 'termo' ? lerNumero(pesoMedio.text) : null,
        'contratos': tipo == 'b3' ? lerNumero(contratos.text)?.round() : null,
        'preco': lerNumero(preco.text),
        'obs': nulo(obs.text),
        'encerrada': encerrada,
      };

  @override
  Widget build(BuildContext context) {
    final r = resultadoTrava(_valores());
    void mudou() => setState(() {});
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text(t == null ? 'Nova trava de preço' : 'Trava de preço'), actions: [
        if (t != null)
          IconButton(
            tooltip: 'Excluir',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (!await confirmar(context, 'Excluir a trava?', '', ok: 'Excluir')) return;
              await Db.excluir('travas', t!['id'] as int);
              if (context.mounted) Navigator.pop(context);
            },
          ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'termo', label: Text('Venda a termo')),
            ButtonSegment(value: 'b3', label: Text('Contrato na B3')),
          ],
          selected: {tipo},
          onSelectionChanged: (x) => setState(() => tipo = x.first),
        ),
        const SizedBox(height: 6),
        Text(tipo == 'b3'
            ? 'Posição vendida em boi gordo (BGI), $arrobasPorContratoB3 @ por contrato. Ganha quando a arroba cai abaixo do preço.'
            : 'Preço e data combinados com o frigorífico ou comprador antes da entrega.'),
        gap,
        DateField(label: 'Data do contrato', value: data, onChanged: (v) => setState(() => data = v ?? data)),
        gap,
        DateField(label: tipo == 'b3' ? 'Vencimento' : 'Data da entrega', value: entrega, onChanged: (v) => setState(() => entrega = v)),
        gap,
        campoTexto(comprador, tipo == 'b3' ? 'Corretora' : 'Comprador / frigorífico'),
        gap,
        if (tipo == 'termo')
          _linha([_num(cabecas, 'Cabeças', mudou), _num(pesoMedio, 'Peso médio', mudou, sufixo: 'kg')])
        else
          _linha([_num(contratos, 'Contratos', mudou)]),
        _linha([_num(preco, 'Preço travado', mudou, prefixo: r'R$ ', sufixo: '/@')]),
        campoTexto(obs, 'Observações', linhas: 2),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Encerrada (entregue ou zerada)'),
          value: encerrada,
          onChanged: (x) => setState(() => encerrada = x),
        ),
        if (r.arrobas > 0) ...[
          Info('Arrobas', numeroBr(r.arrobas, casas: 0)),
          Info('Valor travado', moeda(r.valorTravado)),
          if (r.ganho != null)
            GraficoLucro(titulo: 'Trava × arroba de hoje (${moeda(r.arrobaHoje)})', [(rotulo: 'Diferença', valor: r.ganho!)]),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: lerNumero(preco.text) == null
              ? null
              : () async {
                  await salvarTrava(_valores(), id: t?['id'] as int?);
                  if (context.mounted) Navigator.pop(context);
                },
          child: const Text('Salvar'),
        ),
      ]),
    ));
  }
}

// ---------- 35. Simular propostas ----------

class SimularVendaPage extends StatefulWidget {
  const SimularVendaPage({super.key});

  @override
  State<SimularVendaPage> createState() => _SimularVendaPageState();
}

class _PropostaCampos {
  _PropostaCampos(String nome, this.modo) : nome = TextEditingController(text: nome);
  final TextEditingController nome;
  String modo;
  final preco = TextEditingController(), rendimento = TextEditingController(text: '52'),
      frete = TextEditingController(), prazo = TextEditingController();
  List<TextEditingController> get todos => [nome, preco, rendimento, frete, prazo];
  Proposta? get proposta {
    final p = lerNumero(preco.text);
    if (p == null) return null;
    return Proposta(
      nome: nome.text.trim().isEmpty ? 'Proposta' : nome.text.trim(),
      modo: modo,
      preco: p,
      rendimentoPct: lerNumero(rendimento.text) ?? 52,
      frete: lerNumero(frete.text) ?? 0,
      prazoDias: lerNumero(prazo.text)?.round() ?? 0,
    );
  }
}

class _SimularVendaPageState extends State<SimularVendaPage> {
  final cabecas = TextEditingController(), pesoMedio = TextEditingController();
  late final funrural = TextEditingController(text: numeroBr(funruralPadrao(), casas: 2));
  final propostas = [
    _PropostaCampos('Frigorífico A', 'arroba'),
    _PropostaCampos('Frigorífico B', 'arroba'),
    _PropostaCampos('Na fazenda', 'kg'),
  ];

  @override
  void dispose() {
    for (final c in [cabecas, pesoMedio, funrural, for (final p in propostas) ...p.todos]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void mudou() => setState(() {});
    final cab = lerNumero(cabecas.text)?.round() ?? 0;
    final peso = (lerNumero(pesoMedio.text) ?? 0) * cab;
    final fr = lerNumero(funrural.text) ?? 0;
    final resultados = [
      for (final p in propostas)
        if (p.proposta case final pr? when cab > 0 && peso > 0)
          (pr, pr.conta(cabecas: cab, pesoTotal: peso, funruralPct: fr).liquido,
              pr.liquidoHoje(cabecas: cab, pesoTotal: peso, funruralPct: fr)),
    ];
    final melhor = resultados.isEmpty ? null : resultados.reduce((a, b) => a.$3 >= b.$3 ? a : b);
    return Scaffold(
      appBar: AppBar(title: const Text('Simular propostas')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _linha([_num(cabecas, 'Cabeças', mudou), _num(pesoMedio, 'Peso médio vivo', mudou, sufixo: 'kg'), _num(funrural, 'Funrural', mudou, sufixo: '%')]),
        for (final p in propostas)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                TextField(textCapitalization: TextCapitalization.sentences, controller: p.nome, onChanged: (_) => mudou(), decoration: const InputDecoration(labelText: 'Nome da proposta')),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'arroba', label: Text('R\$/@')),
                    ButtonSegment(value: 'kg', label: Text('R\$/kg vivo')),
                    ButtonSegment(value: 'cabeca', label: Text('R\$/cab.')),
                  ],
                  selected: {p.modo},
                  onSelectionChanged: (x) => setState(() => p.modo = x.first),
                ),
                const SizedBox(height: 8),
                _linha([
                  _num(p.preco, 'Preço', mudou, prefixo: r'R$ '),
                  if (p.modo == 'arroba') _num(p.rendimento, 'Rendimento', mudou, sufixo: '%'),
                ]),
                _linha([_num(p.frete, 'Frete total', mudou, prefixo: r'R$ '), _num(p.prazo, 'Prazo para receber', mudou, sufixo: 'dias')]),
              ]),
            ),
          ),
        if (resultados.isNotEmpty) ...[
          const Text('Resultado', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          for (final (p, liq, hoje) in resultados)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(identical(p, melhor?.$1) ? Icons.emoji_events : Icons.circle_outlined,
                  color: identical(p, melhor?.$1) ? const Color(0xFFF9A825) : null),
              title: Text('${p.nome}: ${moeda(liq)} líquido'),
              subtitle: Text('${moeda(liq / cab)}/cab.${p.prazoDias > 0 ? ' · trazido para hoje ${moeda(hoje)} (${numeroBr(taxaDinheiroParado(), casas: 2)}%/mês)' : ''}'),
            ),
          if (melhor != null && resultados.length > 1)
            GraficoLucro(titulo: 'Diferença para a melhor proposta', [
              for (final (p, _, hoje) in resultados)
                if (!identical(p, melhor.$1)) (rotulo: p.nome, valor: hoje - melhor.$3),
            ]),
        ] else
          const Text('Preencha cabeças, peso médio e o preço de pelo menos uma proposta.'),
      ]),
    );
  }
}

// ---------- 41 e 42. Lotação do caminhão ----------

class LotacaoPage extends StatefulWidget {
  const LotacaoPage({super.key});

  @override
  State<LotacaoPage> createState() => _LotacaoPageState();
}

class _LotacaoPageState extends State<LotacaoPage> {
  final cabecas = TextEditingController(), pesoMedio = TextEditingController(text: '500'),
      frete = TextEditingController(), distancia = TextEditingController();

  @override
  void dispose() {
    for (final c in [cabecas, pesoMedio, frete, distancia]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void mudou() => setState(() {});
    final cab = lerNumero(cabecas.text)?.round() ?? 0;
    final peso = lerNumero(pesoMedio.text) ?? 0;
    final km = lerNumero(distancia.text);
    return Scaffold(
      appBar: AppBar(title: const Text('Lotação do caminhão')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _linha([_num(cabecas, 'Cabeças', mudou), _num(pesoMedio, 'Peso médio', mudou, sufixo: 'kg')]),
        _linha([_num(frete, 'Frete por viagem', mudou, prefixo: r'R$ '), _num(distancia, 'Distância', mudou, sufixo: 'km')]),
        if (km != null && km > 0)
          () {
            final (mi, ma) = quebraEsperada(km);
            return Card(
              color: Colors.amber.shade50,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text('Quebra esperada para ${numeroBr(km, casas: 0)} km: ${numeroBr(mi, casas: 0)} a ${numeroBr(ma, casas: 0)}% do peso'
                    '${peso > 0 && cab > 0 ? ' (${kg(peso * cab * mi / 100)} a ${kg(peso * cab * ma / 100)} no lote)' : ''}.'),
              ),
            );
          }(),
        const SizedBox(height: 8),
        if (cab > 0 && peso > 0)
          for (final v in veiculos)
            () {
              final l = lotacao(v, pesoMedio: peso, cabecas: cab, fretePorViagem: lerNumero(frete.text) ?? 0);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.local_shipping_outlined),
                title: Text('${v.nome}: ${l.porViagem} por viagem · ${l.viagens} viagem(ns)'),
                subtitle: l.frete <= 0
                    ? null
                    : Text('Frete ${moeda(l.frete)} · ${moeda(l.fretePorCabeca)}/cab.'
                        '${l.fretePorArroba == null ? '' : ' · ${moeda(l.fretePorArroba)}/@'}'),
              );
            }()
        else
          const Text('Preencha as cabeças e o peso médio.'),
        const SizedBox(height: 8),
        const Text('Referência: boi gordo de 500 kg. Confirme com o transportador; a lotação muda com o tamanho do compartimento e a lei de bem-estar animal.',
            style: TextStyle(fontSize: 13)),
      ]),
    );
  }
}

// ---------- 33, 34, 43 e 47. Comparar frigoríficos ----------

class FrigorificosPage extends StatelessWidget {
  const FrigorificosPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Comparar frigoríficos')),
      body: AoMudar<List<ContaFrigorifico>>(
        carregar: () async => compararFrigorificos(),
        builder: (context, lista) {
          if (lista.isEmpty) {
            return const Vazio('Lance os romaneios de abate (em Romaneio do frigorífico) para comparar os frigoríficos.',
                icone: Icons.factory_outlined);
          }
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            for (final (i, c) in lista.indexed)
              Card(
                margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      if (i == 0 && lista.length > 1) const Icon(Icons.emoji_events, color: Color(0xFFF9A825)),
                      Expanded(child: Text(c.nome, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                      Text(c.precoMedio == null ? '' : '${moeda(c.precoMedio)}/@', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                    Text('${c.abates} abate(s) · ${c.cabecas} cab.'),
                    const SizedBox(height: 6),
                    Info('Rendimento de carcaça', c.rendimento == null ? '' : '${numeroBr(c.rendimento! * 100)}%'),
                    Info('Bônus menos descontos', '${moeda(c.bonus - c.descontos)} (${moeda(c.bonusPorCabeca)}/cab.)'),
                    Info('Prazo médio para pagar', c.prazoMedio == null ? '' : (c.prazoMedio! <= 0 ? 'à vista' : '${numeroBr(c.prazoMedio!, casas: 0)} dias')),
                    Info('Quebra média', c.quebraMedia == null ? '' : '${numeroBr(c.quebraMedia!)}%'),
                    Info('Hematomas', c.hematomas == 0 ? '' : '${c.hematomas} animais (${numeroBr(c.hematomasPct)}%)'),
                    Info('Carcaça condenada', c.condenadoKg <= 0 ? '' : '${kg(c.condenadoKg)} · prejuízo ${moeda(c.condenadoValor)}'),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

// ---------- 44 e 45. Conta da reposição ----------

class ReposicaoPage extends StatefulWidget {
  const ReposicaoPage({super.key});

  @override
  State<ReposicaoPage> createState() => _ReposicaoPageState();
}

class _ReposicaoPageState extends State<ReposicaoPage> {
  final peso = TextEditingController(text: '200'), precoKg = TextEditingController(), frete = TextEditingController(),
      comissao = TextEditingController(text: '2'), mortalidade = TextEditingController(text: '1'),
      adaptacao = TextEditingController(text: '15'), gmd = TextEditingController(text: '0,5'),
      dias = TextEditingController(text: '365'), custoDia = TextEditingController(), rendimento = TextEditingController(text: '52'),
      variacao = TextEditingController(text: '10');
  late final arroba = TextEditingController(text: _txtNum(ajustesArroba().$2));
  late final taxa = TextEditingController(text: numeroBr(taxaDinheiroParado(), casas: 2));

  List<TextEditingController> get _todos =>
      [peso, precoKg, frete, comissao, mortalidade, adaptacao, gmd, dias, custoDia, rendimento, variacao, arroba, taxa];

  @override
  void dispose() {
    final t = lerNumero(taxa.text);
    if (t != null && t != taxaDinheiroParado()) lembrarAjustesNegocio({'taxa_mes_pct': t});
    for (final c in _todos) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void mudou() => setState(() {});
    double n(TextEditingController c) => lerNumero(c.text) ?? 0;
    final ok = n(peso) > 0 && n(precoKg) > 0 && n(arroba) > 0 && n(dias) > 0;
    final c = ContaReposicao(
      pesoCompra: n(peso),
      precoKg: n(precoKg),
      freteCab: n(frete),
      comissaoPct: n(comissao),
      mortalidadePct: n(mortalidade),
      diasAdaptacao: n(adaptacao).round(),
      gmd: n(gmd),
      dias: n(dias).round(),
      custoDia: n(custoDia),
      rendimentoPct: n(rendimento) > 0 ? n(rendimento) : 52,
      arrobaMedia: n(arroba),
      variacaoPct: n(variacao),
      taxaMesPct: n(taxa),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Conta da reposição')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Antes de comprar o bezerro ou o garrote: quanto ele custa de verdade e quanto pode sobrar na venda.'),
        gap,
        _linha([_num(peso, 'Peso na compra', mudou, sufixo: 'kg'), _num(precoKg, 'Preço do kg', mudou, prefixo: r'R$ ')]),
        _linha([_num(frete, 'Frete por cabeça', mudou, prefixo: r'R$ '), _num(comissao, 'Comissão', mudou, sufixo: '%')]),
        _linha([_num(mortalidade, 'Mortalidade esperada', mudou, sufixo: '%'), _num(adaptacao, 'Adaptação sem ganho', mudou, sufixo: 'dias')]),
        _linha([_num(gmd, 'GMD', mudou, sufixo: 'kg/dia'), _num(dias, 'Dias até a venda', mudou)]),
        _linha([_num(custoDia, 'Custo por dia', mudou, prefixo: r'R$ ', sufixo: '/cab.'), _num(rendimento, 'Rendimento na venda', mudou, sufixo: '%')]),
        _linha([_num(arroba, 'Arroba na venda (B3 futuro)', mudou, prefixo: r'R$ '), _num(variacao, 'Variação ruim/bom', mudou, sufixo: '±%')]),
        _linha([_num(taxa, 'Dinheiro aplicado renderia', mudou, sufixo: '%/mês')]),
        if (!ok)
          const Text('Preencha o peso, o preço do kg, os dias e a arroba.')
        else ...[
          Info('Custo do animal na compra', '${moeda(c.compra)} (${moeda(c.custoKg)}/kg com frete e comissão)'),
          Info('Peso na venda', kg(c.pesoVenda)),
          Info('Custo total até a venda', moeda(c.custoTotal)),
          Info('Arroba que empata', moeda(c.arrobaEmpate)),
          Info('Se o dinheiro ficasse aplicado', moeda(c.aplicacao)),
          const SizedBox(height: 10),
          GraficoLucro(titulo: 'Margem por cabeça (já tirando a aplicação)', [
            for (final s in c.cenarios) (rotulo: '${s.nome} ${moeda(s.arroba)}', valor: s.margemAposAplicacao),
          ]),
          const SizedBox(height: 6),
          for (final s in c.cenarios)
            Info('${s.nome} (@ ${moeda(s.arroba)})', 'recebe ${moeda(s.receita)} · margem ${moeda(s.margem)}'),
        ],
      ]),
    );
  }
}

// ---------- 40. Habilitações ----------

class HabilitacoesPage extends StatelessWidget {
  const HabilitacoesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Habilitações do gado')),
      body: AoMudar<List<Reg>>(
        carregar: () async => [
          for (final a in Db.registros('animais'))
            if (a['propriedade_id'] == Db.pid && a['status'] == 'Ativo') a,
        ],
        builder: (context, ativos) => ListView(padding: const EdgeInsets.all(12), children: [
          const Text('Marque os animais habilitados para cada programa. A lista de embarque confere antes de montar a carga.'),
          const SizedBox(height: 8),
          for (final h in habilitacoes)
            () {
              final com = [for (final a in ativos) if (habilitacoesDo(a).contains(h)) a['id'] as int];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.verified_outlined),
                  title: Text(h),
                  subtitle: Text('${com.length} de ${ativos.length} no rebanho'),
                  trailing: Db.podeGravar('animais') ? const Icon(Icons.edit) : null,
                  onTap: !Db.podeGravar('animais')
                      ? null
                      : () async {
                          final r = await pickAnimais(context, titulo: 'Habilitados: $h', iniciais: com);
                          if (r == null) return;
                          final novos = {for (final a in r) a['id'] as int};
                          await marcarHabilitacao(h, novos, tirar: com.where((id) => !novos.contains(id)));
                        },
                ),
              );
            }(),
        ]),
      ),
    );
  }
}

// ---------- 38. GTAs ----------

class GtasPage extends StatelessWidget {
  const GtasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('GTAs')),
      body: AoMudar<List<GtaFeita>>(
        carregar: () async => gtasDaFazenda(),
        builder: (context, lista) => ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Em Goiás, a GTA do SIDAGO vale em PDF, foto ou QR Code no celular. Guarde o arquivo em Documentos da venda ou da compra e abra aqui para mostrar ao fiscal.'),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: const Text('Emitir no SIDAGO'),
                onPressed: () => launchUrl(Uri.parse(linkSidago), mode: LaunchMode.externalApplication),
              ),
            ]),
          ),
          if (lista.isEmpty) const Vazio('Nenhuma GTA lançada. Escreva o nº da GTA na venda ou na compra.', icone: Icons.description_outlined),
          for (final g in lista)
            ListTile(
              leading: Icon(g.saidaId != null ? Icons.arrow_circle_up_outlined : Icons.arrow_circle_down_outlined,
                  color: g.saidaId != null ? Colors.red : Cores.sucesso),
              title: Text('GTA ${g.numero}'),
              subtitle: Text('${br(g.data)} · ${g.tipo} · ${g.cabecas} cab.'),
              trailing: const Icon(Icons.folder_open_outlined),
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => g.saidaId != null
                          ? DocumentosVendaPage(saidaId: g.saidaId!, titulo: 'Documentos da venda')
                          : DocumentosCompraPage(entradaId: g.entradaId!))),
            ),
        ]),
      ),
    );
  }
}
