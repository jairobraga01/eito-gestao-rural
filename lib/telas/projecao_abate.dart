import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/vendas_extras.dart' show prontosAte;
import '../dados/manejo.dart';
import '../tema.dart';
import '../util/util.dart';

/// Quando cada lote chega ao peso de venda, pelo GMD, e quanto vale na arroba informada.
class ProjecaoAbatePage extends StatefulWidget {
  const ProjecaoAbatePage({super.key});

  @override
  State<ProjecaoAbatePage> createState() => _ProjecaoAbatePageState();
}

class _ProjecaoAbatePageState extends State<ProjecaoAbatePage> {
  static Reg get _salvo => Db.registro('config', 'abate') ?? const {};
  late final alvo = TextEditingController(text: _num(_salvo['alvo'], '540'));
  late final rendimento = TextEditingController(text: _num(_salvo['rendimento'], '52'));
  late final arroba = TextEditingController(text: _num(_salvo['arroba'], ''));

  static String _num(Object? v, String padrao) => v is num ? numeroBr(v.toDouble(), casas: v % 1 == 0 ? 0 : 2) : padrao;

  @override
  void dispose() {
    if (_espera != null) {
      _espera!.cancel();
      _gravar();
    }
    for (final c in [alvo, rendimento, arroba]) {
      c.dispose();
    }
    super.dispose();
  }

  Timer? _espera;

  /// Atualiza a tela a cada letra e grava só depois de parar de digitar
  /// (cada gravação refaz a projeção de todo o rebanho). Campo vazio não apaga o valor salvo.
  void _mudou() {
    setState(() {});
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 800), _gravar);
  }

  void _gravar() {
    _espera = null;
    Db.salvarConfig('abate', {
      ...?Db.registro('config', 'abate'),
      if (lerNumero(alvo.text) != null) 'alvo': lerNumero(alvo.text),
      if (lerNumero(rendimento.text) != null) 'rendimento': lerNumero(rendimento.text),
      if (lerNumero(arroba.text) != null) 'arroba': lerNumero(arroba.text),
    }..remove('id'));
  }

  Widget _campo(TextEditingController c, String rotulo, {String? sufixo, String? prefixo}) => Expanded(
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => _mudou(),
          decoration: InputDecoration(labelText: rotulo, suffixText: sufixo, prefixText: prefixo),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pesoAlvo = lerNumero(alvo.text) ?? 0;
    final rend = (lerNumero(rendimento.text) ?? 52) / 100;
    final preco = lerNumero(arroba.text);
    final hoje = hojeIso();
    return Scaffold(
      appBar: AppBar(title: const Text('Projeção de abate')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            _campo(alvo, 'Peso de venda', sufixo: 'kg'),
            const SizedBox(width: 12),
            _campo(rendimento, 'Rendimento', sufixo: '%'),
            const SizedBox(width: 12),
            _campo(arroba, 'Arroba', prefixo: r'R$ '),
          ]),
        ),
        if (pesoAlvo <= 0)
          const Vazio('Informe o peso de venda.')
        else
          AoMudar<List<ProjecaoLote>>(
            carregar: () async => projecaoAbate(pesoAlvo, hoje: hoje),
            builder: (context, lotes) {
              if (lotes.isEmpty) {
                return const Vazio('Nenhum animal ativo com pesagem.', icone: Icons.monitor_weight_outlined);
              }
              final pr = prontosAte([for (final l in lotes) for (final a in l.animais) a.dias]);
              return Column(children: [
                Card(
                  key: const Key('previsao-vendas'),
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Previsão de vendas', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text('Já no peso: ${pr.ja} · em 30 dias: ${pr.d30} · em 60: ${pr.d60} · em 90: ${pr.d90}'),
                      if (preco != null && preco > 0 && pr.d90 > 0)
                        Text('Valor dos que chegam em 90 dias: ${moeda(pr.d90 * valorArroba(pesoAlvo, rend, preco))}',
                            style: const TextStyle(color: Colors.black54)),
                      if (pr.semGmd > 0)
                        Text('${pr.semGmd} sem duas pesagens para calcular.', style: const TextStyle(color: Colors.black54)),
                    ]),
                  ),
                ),
                for (final l in lotes) _lote(l, pesoAlvo, rend, preco, hoje),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'GMD de cada animal da primeira à última pesagem, contado até hoje. Valor = peso × rendimento ÷ 15 kg × arroba.',
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
              ]);
            },
          ),
      ]),
    );
  }

  /// Data da venda do lote e quem não chega ao peso até lá.
  Widget _venda(ProjecaoLote l, double alvo, String hoje) {
    final lote = l.lote, data = l.vendaEm;
    if (lote == null) return const SizedBox.shrink();
    final pode = Db.podeGravar('lotes');
    final atrasados = l.atrasados(alvo);
    Future<void> marcar() async {
      final h = parseIso(hoje)!, atual = data == null ? null : parseIso(data);
      final d = await showDatePicker(
        context: context,
        helpText: 'Venda do lote ${l.nome}',
        initialDate: atual != null && atual.isAfter(h) ? atual : h.add(const Duration(days: 90)),
        firstDate: h,
        lastDate: h.add(const Duration(days: 1460)),
      );
      if (d != null) await Db.atualizar('lotes', lote['id'] as int, {'venda_em': isoDe(d)});
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (pode || data != null)
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                key: Key('venda-lote-${lote['id']}'),
                style: FilledButton.styleFrom(
                    backgroundColor: data == null ? const Color(0xFF1565C0) : const Color(0xFF2E7D32),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFF2E7D32),
                    disabledForegroundColor: Colors.white),
                icon: const Icon(Icons.event_outlined),
                label: Text(data == null ? 'Pôr a data da venda' : 'Venda em ${br(data)}'),
                onPressed: pode ? marcar : null,
              ),
            ),
            if (data != null && pode)
              IconButton(
                tooltip: 'Tirar a data',
                icon: const Icon(Icons.close),
                onPressed: () => Db.atualizar('lotes', lote['id'] as int, {'venda_em': null}),
              ),
          ]),
        if (data != null && data.compareTo(hoje) < 0)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Esta data já passou. Marque a nova.', style: TextStyle(color: Cores.alerta, fontWeight: FontWeight.w700)),
          )
        else if (data != null) ...[
          const SizedBox(height: 8),
          Text(
              atrasados.isEmpty
                  ? 'No ritmo de hoje, todos chegam a ${kg(alvo)} até a venda.'
                  : '${atrasados.length} de ${l.animais.length} atrasado(s): não chega(m) a ${kg(alvo)} até a venda',
              style: TextStyle(fontWeight: FontWeight.w700, color: atrasados.isEmpty ? Cores.sucesso : Cores.alerta)),
          for (final a in atrasados.take(_todosAtrasados.contains(l.nome) ? atrasados.length : 10))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text([
                rotulo(a.animal),
                if (a.pesoEm(data) case final p?) 'chega com ${kg(p)}' else 'sem duas pesagens (${kg(a.peso)})',
                if (a.gmdPreciso(alvo, data, hoje) case final g?) 'precisa de ${gmd(g)}',
              ].join(' · ')),
            ),
          if (atrasados.length > 10 && !_todosAtrasados.contains(l.nome))
            TextButton(
              onPressed: () => setState(() => _todosAtrasados.add(l.nome)),
              child: Text('Ver os outros ${atrasados.length - 10}'),
            ),
        ],
      ]),
    );
  }

  final _todosAtrasados = <String>{};

  Widget _lote(ProjecaoLote l, double alvo, double rend, double? preco, String hoje) {
    final n = l.animais.length;
    final g = l.gmdMedio;
    final dias = l.diasMediana;
    final valorHoje = preco == null ? null : l.animais.fold<double>(0, (s, a) => s + valorArroba(a.peso, rend, preco));
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Column(children: [
        ExpansionTile(
        title: Text('${l.nome} · $n cab.', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text([
          'Peso médio ${kg(l.pesoMedio)}${g == null ? '' : ' · GMD ${gmd(g)}'}',
          l.prontos == n
              ? 'Todos no peso'
              : dias == null
                  ? 'Sem GMD para projetar (faltam pesagens)'
                  : 'Metade no peso em ${br(somaDias(hoje, dias))} ($dias dias)${l.prontos > 0 ? ' · ${l.prontos} já no peso' : ''}',
          if (preco != null) 'Vale hoje ${moeda(valorHoje)} · no peso ${moeda(n * valorArroba(alvo, rend, preco))}',
        ].join('\n')),
        children: [
          for (final a in l.animais)
            ListTile(
              dense: true,
              title: Text(rotulo(a.animal)),
              subtitle: Text('${kg(a.peso)}${a.gmd == null ? '' : ' · ${gmd(a.gmd!)}'}'),
              trailing: Text(a.dias == 0
                  ? 'no peso'
                  : a.dias == null
                      ? '-'
                      : br(somaDias(hoje, a.dias!))),
            ),
        ],
        ),
        _venda(l, alvo, hoje),
      ]),
    );
  }
}
