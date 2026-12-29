import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/confinamento.dart';
import '../dados/confinamento_extras.dart';
import '../dados/db.dart';
import '../dados/proteinado.dart' show formulas, insumos;
import '../tema.dart';
import '../util/util.dart';
import 'confinamento.dart';

String _q(double? v, [int casas = 1]) => v == null ? '-' : numeroBr(v, casas: casas);

const _corRacao = Color(0xFFBF5B00);
const _corComparar = Color(0xFF6A1B9A);

/// Botões de "Ração até a saída" e "Comparar ciclos" na tela do confinamento.
class BotoesConfinamento extends StatelessWidget {
  const BotoesConfinamento({super.key, required this.temAberto, required this.temEncerrado});
  final bool temAberto, temEncerrado;

  @override
  Widget build(BuildContext context) {
    Widget botao(String texto, IconData icone, Color cor, Widget tela) => Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: cor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              textStyle: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            icon: Icon(icone),
            label: Text(texto, textAlign: TextAlign.center),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => tela)),
          ),
        );
    if (!temAberto && !temEncerrado) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(children: [
        if (temAberto) botao('Ração até a saída', Icons.shopping_cart_outlined, _corRacao, const RacaoAteSaidaPage()),
        if (temAberto && temEncerrado) const SizedBox(width: 8),
        if (temEncerrado) botao('Comparar ciclos', Icons.emoji_events_outlined, _corComparar, const CompararCiclosPage()),
      ]),
    );
  }
}

/// Quanto de cada insumo falta para levar os ciclos abertos até a saída.
class RacaoAteSaidaPage extends StatelessWidget {
  const RacaoAteSaidaPage({super.key});

  Future<void> _whats(List<NecessidadeRacao> faltam) => launchUrl(
      Uri.parse('https://wa.me/?text=${Uri.encodeComponent([
        'Ração para o confinamento, preciso de:',
        for (final n in faltam) '• ${n.nome}: ${_q(n.falta, 0)} kg',
      ].join('\n'))}'),
      mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Db.changes,
      builder: (context, _, __) {
        final hoje = hojeIso();
        final abertos = ciclos(soAbertos: true);
        final lista = racaoAteASaida(hoje);
        final faltam = lista.where((n) => n.falta >= 1).toList();
        final custo = faltam.fold<double>(0, (s, n) => s + (n.custoDaFalta ?? 0));
        return Scaffold(
          appBar: AppBar(title: const Text('Ração até a saída'), actions: [
            if (faltam.isNotEmpty)
              IconButton(tooltip: 'Mandar a lista pelo WhatsApp', icon: const Icon(Icons.share), onPressed: () => _whats(faltam)),
          ]),
          body: abertos.isEmpty
              ? const Vazio('Nenhum ciclo aberto.')
              : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
                  if (lista.isNotEmpty)
                    Card(
                      color: faltam.isEmpty ? Cores.sucesso : _corRacao,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          faltam.isEmpty
                              ? 'O estoque dá para levar todos os ciclos até a saída.'
                              : 'Falta comprar ${faltam.length} ${faltam.length == 1 ? 'item' : 'itens'}'
                                  '${custo > 0 ? ', cerca de ${moeda(custo)} nos preços de hoje' : ''}.',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17),
                        ),
                      ),
                    ),
                  for (final n in lista)
                    Card(
                      child: ListTile(
                        title: Text(n.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('Precisa de ${_q(n.precisa, 0)} kg · tem ${_q(n.tem, 0)} kg'
                            '${n.dias == null ? '' : '\nO estoque dá para ${n.dias} dia${n.dias == 1 ? '' : 's'}'}'),
                        trailing: Text(n.falta < 1 ? 'Tem' : 'Falta\n${_q(n.falta, 0)} kg',
                            textAlign: TextAlign.right,
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: n.falta < 1 ? Cores.sucesso : Cores.alerta)),
                      ),
                    ),
                  const Secao('Por curral'),
                  for (final c in abertos)
                    Info(c.nome, switch (c.diasPrevistos(hoje) - c.diasDeCocho(hoje)) {
                      <= 0 => 'Sem meta de saída, ou já chegou nela',
                      final d => '${_q(kgAteASaida(c, hoje), 0)} kg em $d dia${d == 1 ? '' : 's'}, até ${br(c.saidaPrevista(hoje))}',
                    }),
                  const SizedBox(height: 8),
                  const Text('Conta pelo consumo dos últimos tratos até a saída prevista. A ração pronta no estoque é usada '
                      'antes dos ingredientes.'),
                ]),
        );
      },
    );
  }
}

/// Ciclos encerrados lado a lado: por ciclo, curral, dieta ou mês de entrada.
class CompararCiclosPage extends StatefulWidget {
  const CompararCiclosPage({super.key});

  @override
  State<CompararCiclosPage> createState() => _CompararCiclosPageState();
}

class _CompararCiclosPageState extends State<CompararCiclosPage> {
  ComparaCiclos _por = ComparaCiclos.ciclo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Comparar ciclos')),
      body: ValueListenableBuilder<int>(
        valueListenable: Db.changes,
        builder: (context, _, __) {
          final grupos = compararCiclos(_por);
          final fora = ciclos().where((c) => !c.aberto).length - ciclosComparaveis().length;
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
            Wrap(spacing: 8, children: [
              for (final (v, t) in const [
                (ComparaCiclos.ciclo, 'Ciclo'),
                (ComparaCiclos.curral, 'Curral'),
                (ComparaCiclos.dieta, 'Dieta'),
                (ComparaCiclos.mes, 'Época'),
              ])
                ChoiceChip(label: Text(t), selected: _por == v, onSelected: (_) => setState(() => _por = v)),
            ]),
            const SizedBox(height: 8),
            if (grupos.isEmpty)
              const Vazio('Encerre um ciclo com o valor do boi magro e a arroba de venda para comparar aqui.', icone: Icons.emoji_events_outlined),
            for (final (i, g) in grupos.indexed)
              Card(
                child: ListTile(
                  onTap: g.itens.length > 1
                      ? null
                      : () => Navigator.push(context, MaterialPageRoute(builder: (_) => CicloPage(g.itens.single.id))),
                  leading: CircleAvatar(
                    backgroundColor: i == 0 && grupos.length > 1 ? Cores.sucesso : _corComparar,
                    foregroundColor: Colors.white,
                    child: Text('${i + 1}º'),
                  ),
                  title: Text(g.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([
                    if (g.itens.length > 1) '${g.itens.length} ciclos · ${g.cabecas} cab.' else '${br(g.itens.single.entrada)} · ${g.cabecas} cab. · ${g.itens.single.dieta}',
                    'Ganho ${_q(g.gmd, 2)} kg/dia · ${_q(g.dias, 0)} dias${g.custoArroba == null ? '' : ' · @ a ${moeda(g.custoArroba)}'}',
                    if (g.conversao != null) 'Conversão ${_q(g.conversao, 1)} kg de MS por kg',
                  ].join('\n')),
                  trailing: Text('${moeda(g.lucro)}\npor cabeça',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontWeight: FontWeight.w800, color: (g.lucro ?? 0) < 0 ? Cores.alerta : Cores.sucesso)),
                ),
              ),
            if (fora > 0) Text('$fora ciclo(s) de fora: falta o valor do boi magro ou a arroba de venda.'),
          ]);
        },
      ),
    );
  }
}

/// Tabela do previsto na simulação ao lado do real.
class QuadroSimulado extends StatelessWidget {
  const QuadroSimulado(this.c, this.hoje, {super.key});
  final Ciclo c;
  final String hoje;

  @override
  Widget build(BuildContext context) {
    final linhas = simuladoXReal(c, hoje);
    if (linhas.isEmpty) return const SizedBox.shrink();
    String v(LinhaSimulado l, double? x) => x == null ? '-' : (l.dinheiro ? moeda(x) : _q(x, l.casas));
    Widget cel(String t, {bool direita = true, TextStyle? estilo}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5), child: Text(t, textAlign: direita ? TextAlign.right : TextAlign.left, style: estilo));
    const cab = TextStyle(fontWeight: FontWeight.w700);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Secao('Simulado x real'),
      Table(columnWidths: const {0: FlexColumnWidth(1.5), 1: FlexColumnWidth(), 2: FlexColumnWidth()}, children: [
        TableRow(children: [cel('', direita: false), cel('Previsto', estilo: cab), cel(c.aberto ? 'Agora' : 'Real', estilo: cab)]),
        for (final l in linhas)
          TableRow(children: [
            cel(l.nome, direita: false),
            cel(v(l, l.previsto)),
            cel(v(l, l.real),
                estilo: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: l.melhor == null ? null : (l.melhor! ? Cores.sucesso : Cores.alerta))),
          ]),
      ]),
    ]);
  }
}

/// Uma fase no cadastro do ciclo: nome, dias e dieta.
class FaseNoForm {
  FaseNoForm(String nome, {String dias = '', this.dieta, String ms = '88'})
      : nome = TextEditingController(text: nome),
        dias = TextEditingController(text: dias),
        ms = TextEditingController(text: ms);

  factory FaseNoForm.de(Map m) => FaseNoForm('${m['nome'] ?? ''}',
      dias: '${m['dias'] ?? ''}',
      dieta: m['formula_id'] != null ? 'f${m['formula_id']}' : (m['insumo_id'] != null ? 'i${m['insumo_id']}' : null),
      ms: m['ms'] is num ? numeroBr((m['ms'] as num).toDouble(), casas: 0) : '88');

  final TextEditingController nome, dias, ms;

  /// "f12" = fórmula 12; "i7" = insumo 7.
  String? dieta;

  Reg paraReg({required bool ultima}) => {
        'nome': nome.text.trim(),
        'dias': ultima ? null : lerNumero(dias.text)?.round(),
        'formula_id': dieta!.startsWith('f') ? int.parse(dieta!.substring(1)) : null,
        'insumo_id': dieta!.startsWith('i') ? int.parse(dieta!.substring(1)) : null,
        'ms': lerNumero(ms.text) ?? 88,
      };

  void dispose() {
    for (final c in [nome, dias, ms]) {
      c.dispose();
    }
  }
}

/// Campos de uma fase. A última vai até a saída e não pede dias.
class CamposFase extends StatelessWidget {
  const CamposFase(this.fase, {super.key, required this.ultima, required this.aoMudar});
  final FaseNoForm fase;
  final bool ultima;
  final VoidCallback aoMudar;

  @override
  Widget build(BuildContext context) {
    final itens = <String, String>{
      for (final f in formulas()) 'f${f['id']}': '${f['nome']} (${f['tipo'] ?? ''})',
      for (final i in insumos()) 'i${i['id']}': '${i['nome']}',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          campoTexto(fase.nome, 'Fase'),
          gap,
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: itens.containsKey(fase.dieta) ? fase.dieta : null,
            decoration: const InputDecoration(labelText: 'Dieta'),
            items: [for (final e in itens.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) {
              fase.dieta = v;
              aoMudar();
            },
          ),
          gap,
          Row(children: [
            Expanded(
              child: ultima
                  ? const Text('Até a saída', style: TextStyle(fontWeight: FontWeight.w600))
                  : campoTexto(fase.dias, 'Quantos dias', numero: true),
            ),
            const SizedBox(width: 12),
            Expanded(child: campoTexto(fase.ms, 'Matéria seca', numero: true, sufixo: '%')),
          ]),
        ]),
      ),
    );
  }
}
