import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/negocio.dart';
import '../util/util.dart';
import 'animais.dart';
import 'base.dart';
import 'grafico_lucro.dart';
import 'mover.dart';
import 'vendas.dart';

class _ResumoLotes {
  _ResumoLotes(this.ativos, this.inativos, this.semLote);
  final List<Reg> ativos, inativos;
  final int semLote;
}

Future<_ResumoLotes> _carregar() async {
  final todos = await Db.lotes();
  return _ResumoLotes(
    todos.where(Db.loteAtivo).toList(),
    todos.where((l) => !Db.loteAtivo(l)).toList(),
    await Db.contarSemLote(),
  );
}

class LotesPage extends StatelessWidget {
  const LotesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Lotes',
      fab: const AcoesFab(),
      corpo: AoMudar<_ResumoLotes>(
        carregar: _carregar,
        builder: (context, r) => ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            const Secao('Resumo'),
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(118),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  _Cartao('${r.ativos.length}', 'Lotes ativos', Icons.workspaces_outline),
                  _Cartao('${r.inativos.length}', 'Lotes inativos', Icons.workspaces_outline),
                  _Cartao('${r.semLote}', 'Animais sem lote', Icons.pets),
                ],
              ),
            ),
            const Secao('Lotes ativos'),
            if (r.ativos.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('Não existem lotes ativos')),
              ),
            if (r.ativos.isNotEmpty) _MachosFemeas(r.ativos),
            const Secao('Lotes inativos'),
            if (r.inativos.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('Não existem lotes inativos')),
              ),
            if (r.inativos.isNotEmpty) _MachosFemeas(r.inativos),
          ],
        ),
      ),
    );
  }
}

class _Cartao extends StatelessWidget {
  const _Cartao(this.valor, this.rotulo, this.icone);
  final String valor, rotulo;
  final IconData icone;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: 132,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(6)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, color: cs.primary),
          const Spacer(),
          Text(valor, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          Text(rotulo.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, letterSpacing: 0.3)),
        ],
      ),
    );
  }
}

String periodo(Reg l) {
  final ini = l['data_inicial'] == null ? '' : br(l['data_inicial']);
  final fim = l['data_final'] == null ? 'em aberto' : br(l['data_final']);
  return ini.isEmpty ? 'Até $fim' : '$ini à $fim';
}

/// Sexo do lote: 'M' (machos) ou 'F' (fêmeas), pela maioria dos animais ativos
/// nele; lote vazio vai pelo nome (TOUROS, GARROTES, BEZERROS → machos).
/// Também devolve quantos machos e fêmeas tem (lote misto).
(String, int, int) sexoDoLote(Reg l, Iterable<Reg> animais) {
  var m = 0, f = 0;
  for (final a in animais) {
    if (a['status'] != 'Ativo' || '${a['lote_id']}' != '${l['id']}') continue;
    if (a['sexo'] == 'M') {
      m++;
    } else if (a['sexo'] == 'F') {
      f++;
    }
  }
  if (m + f > 0) return (m > f ? 'M' : 'F', m, f);
  final nome = ' ${txt(l['nome']).toLowerCase()} ';
  final macho = RegExp(r'(touro|boi|garrote|bezerro|macho|rufi|reprodutor|tourinho)').hasMatch(nome);
  final femea = RegExp(r'(vaca|novilha|bezerra|f[eê]mea|matriz|prim[ií]para|solteira|parida|doadora|receptora)')
      .hasMatch(nome);
  return (macho && !femea ? 'M' : 'F', 0, 0);
}

/// Idade do lote em dias, para pôr em ordem crescente: a média dos animais
/// com nascimento; sem nascimento, a idade típica pelo nome (bezerros mamando,
/// desmamados, garrotes/novilhas, primíparas, touros/vacas).
double idadeDoLote(Reg l, Iterable<Reg> animais, String hoje) {
  final h = DateTime.parse(hoje);
  final idades = [
    for (final a in animais)
      if (a['status'] == 'Ativo' && '${a['lote_id']}' == '${l['id']}' && txt(a['nascimento']).length >= 10)
        h.difference(DateTime.parse(txt(a['nascimento']).substring(0, 10))).inDays.toDouble(),
  ];
  if (idades.isNotEmpty) return idades.reduce((a, b) => a + b) / idades.length;
  final n = txt(l['nome']).toLowerCase();
  if (n.contains('mamando') || n.contains('bezerr') && !n.contains('desmam')) return 120;
  if (n.contains('desmam')) return 300;
  if (n.contains('garrote') || n.contains('novilh') || n.contains('tourinho') || n.contains('sobreano')) return 600;
  if (n.contains('prim')) return 1100;
  if (n.contains('boi') || n.contains('touro') || n.contains('vaca') || n.contains('matriz')) return 1800;
  return 1000;
}

/// Lotes divididos em Machos e Fêmeas: lado a lado na tela larga
/// (computador), um embaixo do outro no celular.
class _MachosFemeas extends StatelessWidget {
  const _MachosFemeas(this.lotes);
  final List<Reg> lotes;

  @override
  Widget build(BuildContext context) {
    final animais = Db.registros('animais');
    final machos = <Widget>[], femeas = <Widget>[];
    // Em ordem crescente de idade (do mais novo para o mais velho).
    final hoje = hojeIso();
    final idade = {for (final l in lotes) l['id']: idadeDoLote(l, animais, hoje)};
    final ordem = [...lotes]..sort((a, b) {
        final c = idade[a['id']]!.compareTo(idade[b['id']]!);
        return c != 0 ? c : txt(a['nome']).compareTo(txt(b['nome']));
      });
    for (final l in ordem) {
      final (sexo, m, f) = sexoDoLote(l, animais);
      final tile = _LoteTile(l, misto: m > 0 && f > 0 ? 'misto: $m machos, $f fêmeas' : null);
      (sexo == 'M' ? machos : femeas).add(tile);
    }
    Widget coluna(String titulo, IconData icone, Color cor, List<Widget> itens) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: cor.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(icone, color: cor),
              const SizedBox(width: 8),
              Text('$titulo (${itens.length})', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cor)),
            ]),
          ),
          if (itens.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Nenhum lote', style: TextStyle(color: Colors.black54)),
            ),
          ...itens,
        ]);
    final colM = coluna('Machos', Icons.male, const Color(0xFF1F4E79), machos);
    final colF = coluna('Fêmeas', Icons.female, const Color(0xFFA0346B), femeas);
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth >= 700
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: colM),
              Expanded(child: colF),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [colM, colF]),
    );
  }
}

class _LoteTile extends StatelessWidget {
  const _LoteTile(this.l, {this.misto});
  final Reg l;
  final String? misto;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(Icons.workspaces_outline, color: Theme.of(context).colorScheme.primary),
      title: Text(txt(l['nome']).toUpperCase()),
      subtitle: Text('${periodo(l)} · ${l['qtd']} animal(is)${misto == null ? '' : ' · $misto'}'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(
          context, MaterialPageRoute(builder: (_) => LoteDetalhePage(l['id'] as int))),
    );
  }
}

class LoteFormPage extends StatefulWidget {
  const LoteFormPage({super.key, this.lote});
  final Reg? lote;

  @override
  State<LoteFormPage> createState() => _LoteFormPageState();
}

class _LoteFormPageState extends State<LoteFormPage> {
  late final l = widget.lote;
  late final nome = TextEditingController(text: txt(l?['nome']));
  late final obs = TextEditingController(text: txt(l?['obs']));
  late String? inicio = (l?['data_inicial'] as String?) ?? hojeIso();
  late String? fim = l?['data_final'] as String?;
  List<Reg> animais = [];
  bool animaisAlterados = false;

  @override
  void initState() {
    super.initState();
    if (l != null) {
      Db.animais(loteId: l!['id'] as int, soAtivos: true).then((v) {
        if (mounted) setState(() => animais = v);
      });
    }
  }

  @override
  void dispose() {
    nome.dispose();
    obs.dispose();
    super.dispose();
  }

  Future<void> _escolher() async {
    final r = await pickAnimais(context,
        titulo: 'Animais do lote', iniciais: [for (final a in animais) a['id'] as int]);
    if (r != null) {
      setState(() {
        animais = r;
        animaisAlterados = true;
      });
    }
  }

  Future<void> salvar() async {
    if (nome.text.trim().isEmpty) {
      avisar(context, 'Informe o nome do lote.');
      return;
    }
    if (inicio == null) {
      avisar(context, 'Informe a data inicial.');
      return;
    }
    if (fim != null && fim!.compareTo(inicio!) < 0) {
      avisar(context, 'A data final é anterior à inicial.');
      return;
    }
    await Db.salvarLote(
      {'nome': nome.text.trim(), 'data_inicial': inicio, 'data_final': fim, 'obs': nulo(obs.text)},
      id: l?['id'] as int?,
      animais: (l == null || animaisAlterados) ? [for (final a in animais) a['id'] as int] : null,
    );
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text(l == null ? 'ADICIONAR LOTE' : 'EDITAR LOTE')),
      bottomNavigationBar: BotaoSalvar(onPressed: salvar),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: nome,
            autofocus: l == null,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Nome do lote *', prefixIcon: Icon(Icons.workspaces_outline)),
          ),
          gap,
          DateField(label: 'Período (data inicial)', value: inicio, obrigatorio: true,
              onChanged: (v) => setState(() => inicio = v)),
          gap,
          DateField(label: 'Período (data final)', value: fim, onChanged: (v) => setState(() => fim = v)),
          const Padding(
            padding: EdgeInsets.only(top: 4, left: 12),
            child: Text('Deixe a data final em branco para um lote sem prazo. Lotes vencidos ficam inativos.'),
          ),
          gap,
          OutlinedButton.icon(
            icon: const Icon(Icons.format_list_numbered),
            label: Text(animais.isEmpty ? 'Escolher animais do lote' : '${animais.length} animal(is) – alterar'),
            onPressed: _escolher,
          ),
          if (animais.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final a in animais) Chip(label: Text(txt(a['brinco']))),
              ]),
            ),
          gap,
          campoTexto(obs, 'Anotações', linhas: 3),
        ],
      ),
    ));
  }
}

class LoteDetalhePage extends StatelessWidget {
  const LoteDetalhePage(this.id, {super.key});
  final int id;

  @override
  Widget build(BuildContext context) {
    return AoMudar<(Reg?, List<Reg>)>(
      carregar: () async => (
        await Db.lote(id),
        await Db.animais(loteId: id),
      ),
      builder: (context, d) {
        final l = d.$1;
        if (l == null) return Scaffold(appBar: AppBar(), body: const Vazio('Lote não encontrado.'));
        final animais = d.$2;
        final ativos = animais.where((a) => a['status'] == 'Ativo').toList();
        return Scaffold(
          appBar: AppBar(
            title: Text(txt(l['nome']).toUpperCase()),
            actions: [
              IconButton(
                tooltip: 'Editar',
                icon: const Icon(Icons.edit),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LoteFormPage(lote: l))),
              ),
              IconButton(
                tooltip: 'Excluir',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (!await confirmar(context, 'Excluir lote?',
                      'Os animais continuam cadastrados, apenas ficam sem lote.', ok: 'Excluir', lixeira: true)) {
                    return;
                  }
                  await Db.excluir('lotes', id);
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: null,
            icon: const Icon(Icons.playlist_add),
            label: const Text('Animais'),
            onPressed: () async {
              final r = await pickAnimais(context,
                  titulo: 'Animais do lote', iniciais: [for (final a in ativos) a['id'] as int]);
              if (r == null) return;
              await Db.salvarLote({}, id: id, animais: [for (final a in r) a['id'] as int]);
            },
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              Card(
                margin: const EdgeInsets.all(12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    Info('Situação', Db.loteAtivo(l) ? 'Ativo' : 'Inativo'),
                    Info('Período', periodo(l)),
                    Info('Animais ativos', '${ativos.length}'),
                    Info('Anotações', txt(l['obs'])),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.upgrade),
                    label: const Text('Migrar categoria'),
                    onPressed: ativos.isEmpty
                        ? null
                        : () => Navigator.push(
                            context, MaterialPageRoute(builder: (_) => MigrarLotePage(lote: l))),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.sell_outlined),
                    label: const Text('Vender parte do lote'),
                    onPressed: ativos.isEmpty
                        ? null
                        : () async {
                            final r = await pickAnimais(context,
                                titulo: 'Quais animais vão nesta venda?',
                                iniciais: [for (final a in ativos) a['id'] as int]);
                            if (r == null || r.isEmpty || !context.mounted) return;
                            await Navigator.push(
                                context, MaterialPageRoute(builder: (_) => SaidaFormPage(animais: r)));
                          },
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('Mover animais'),
                    onPressed: ativos.isEmpty
                        ? null
                        : () => Navigator.push(
                            context, MaterialPageRoute(builder: (_) => MoverAnimaisPage(animais: ativos))),
                  ),
                ]),
              ),
              _VendasDoLote(id),
              Secao('Animais (${animais.length})'),
              if (animais.isEmpty)
                const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nenhum animal neste lote.'))),
              for (final a in animais) AnimalTile(a, lista: animais),
            ],
          ),
        );
      },
    );
  }
}

/// Vendas parciais do lote: custo de cada venda até o dia dela e o custo que
/// o restante carrega até a venda final.
class _VendasDoLote extends StatelessWidget {
  const _VendasDoLote(this.loteId);
  final int loteId;

  @override
  Widget build(BuildContext context) {
    final c = contaVendaParcial(loteId);
    if (c.vendas.isEmpty) return const SizedBox.shrink();
    final cinza = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.parcial ? 'Venda parcial do lote' : 'Vendas do lote',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          Text('Cada venda leva o custo dos seus animais até o dia dela.', style: cinza),
          const SizedBox(height: 8),
          for (final v in c.vendas) ...[
            Info('${br(v.saida['data'])} · ${v.cabecas} cab.',
                v.liquido == null ? 'custo ${moeda(v.custo)}' : 'recebeu ${moeda(v.liquido)}'),
            Info('   Custo até a venda', '${moeda(v.custo)} (${moeda(v.custo / v.cabecas)}/cab.)'),
            if (v.lucro != null) Info('   Lucro', moeda(v.lucro)),
          ],
          if (c.vendas.any((v) => v.lucro != null))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: GraficoLucro(titulo: c.lucroVendas >= 0 ? 'Lucro das vendas' : 'Prejuízo das vendas', [
                for (final v in c.vendas)
                  if (v.lucro != null) (rotulo: '${_diaMes(v.saida['data'])} · ${v.cabecas} cab.', valor: v.lucro!),
                if (c.vendas.length > 1) (rotulo: 'Total', valor: c.lucroVendas),
              ]),
            ),
          if (c.ficaram > 0) ...[
            const Divider(),
            Info('Ficaram no pasto', '${c.ficaram} cab.'),
            Info('Custo acumulado até hoje', '${moeda(c.custoFicaram)} (${moeda(c.custoPorCabecaFicou)}/cab.)'),
            Text('Esse custo continua somando até a venda do resto do lote.', style: cinza),
          ] else ...[
            const Divider(),
            Info('Lote vendido todo · lucro', moeda(c.lucroVendas)),
          ],
        ]),
      ),
    );
  }
}

String _diaMes(Object? iso) {
  final t = br(iso);
  return t.length >= 5 ? t.substring(0, 5) : t;
}
