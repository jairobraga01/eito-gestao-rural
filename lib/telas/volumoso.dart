import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/volumoso.dart';
import '../util/util.dart';
import 'base.dart';
import 'forragem.dart';

/// Produção e estoque de volumoso (silagem, feno, capineira, cana).
class VolumosoPage extends StatelessWidget {
  const VolumosoPage({super.key});

  Future<void> _editar(BuildContext context, [Volumoso? v]) async {
    final r = v?.reg;
    var tipo = tiposVolumoso.contains(r?['tipo']) ? r!['tipo'] as String : tiposVolumoso.first;
    String? plantio = r?['plantio'] as String?, colheita = r?['colheita'] as String?;
    TextEditingController ctl(Object? x) => TextEditingController(text: x is num ? numeroBr(x.toDouble(), casas: x % 1 == 0 ? 0 : 1) : txt(x));
    final nome = ctl(r?['nome']), area = ctl(r?['area_ha']), ton = ctl(r?['toneladas']), ms = ctl(r?['ms_pct']), custo = ctl(r?['custo']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(v == null ? 'Nova produção' : 'Editar produção'),
          content: SizedBox(
            width: 440,
            child: ListView(shrinkWrap: true, children: [
              escolha('Tipo', tipo, tiposVolumoso, (x) => set(() => tipo = x ?? tipo)),
              gap,
              campoTexto(nome, 'Nome (ex.: Silo trincheira 2026)'),
              gap,
              campoTexto(area, 'Área', numero: true, sufixo: 'ha'),
              gap,
              DateField(label: 'Plantio', value: plantio, onChanged: (x) => set(() => plantio = x)),
              gap,
              DateField(label: 'Colheita / ensilagem', value: colheita, onChanged: (x) => set(() => colheita = x)),
              gap,
              campoTexto(ton, 'Colhido (matéria verde)', numero: true, sufixo: 't'),
              gap,
              campoTexto(ms, 'Matéria seca (vazio = ${numeroBr(msPadrao[tipo] ?? 30, casas: 0)}%)', numero: true, sufixo: '%'),
              gap,
              campoTexto(custo, 'Custo total (sementes, adubo, máquinas, lona…)', numero: true, sufixo: 'R\$'),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await salvarVolumoso({
        'tipo': tipo,
        'nome': nulo(nome.text),
        'area_ha': lerNumero(area.text),
        'plantio': plantio,
        'colheita': colheita,
        'toneladas': lerNumero(ton.text),
        'ms_pct': lerNumero(ms.text),
        'custo': lerNumero(custo.text),
      }, id: r?['id'] as int?);
    }
    for (final x in [nome, area, ton, ms, custo]) {
      x.dispose();
    }
  }

  Future<void> _retirar(BuildContext context, Volumoso v) async {
    var data = hojeIso();
    final t = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('Retirada · ${v.nome}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DateField(label: 'Data', value: data, permitirFuturo: false, onChanged: (x) => set(() => data = x ?? data)),
            gap,
            campoTexto(t, 'Quanto saiu (matéria verde)', numero: true, sufixo: 't', foco: true),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Lançar')),
          ],
        ),
      ),
    );
    final n = lerNumero(t.text);
    t.dispose();
    if (ok != true) return;
    if (n == null || n <= 0) {
      if (context.mounted) avisar(context, 'Informe quantas toneladas saíram.');
      return;
    }
    if (n > v.saldo &&
        !(context.mounted &&
            await confirmar(context, 'Mais do que o saldo?',
                'O saldo é de ${numeroBr(v.saldo)} t e a retirada é de ${numeroBr(n)} t. Confira a vírgula.',
                ok: 'Lançar assim'))) {
      return;
    }
    await retirarVolumoso(v, data, n);
  }

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Volumoso (silagem, feno, cana)',
      acoes: [
        IconButton(
          tooltip: 'Orçamento forrageiro da seca',
          icon: const Icon(Icons.grass),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForragemPage())),
        ),
      ],
      fab: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Produção'),
        onPressed: () => _editar(context),
      ),
      corpo: AoMudar<List<Volumoso>>(
        carregar: () async => volumosos(),
        builder: (context, l) {
          if (l.isEmpty) return const Vazio('Lance a silagem, o feno, a capineira ou a cana para controlar o estoque da seca.', icone: Icons.grass);
          final ms = l.fold(0.0, (s, v) => s + (v.saldo > 0 ? v.saldoMs : 0));
          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Kpi('Estoque em matéria seca', '${numeroBr(ms)} t', icone: Icons.inventory_2_outlined),
            ),
            for (final v in l)
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ListTile(
                    title: Text(v.nome, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text([
                      txt(v.reg['tipo']),
                      if (v.reg['colheita'] != null) 'colhido em ${br(v.reg['colheita'])}',
                      if (v.produtividade != null) '${numeroBr(v.produtividade!)} t/ha',
                      if (v.custoPorTonelada != null) '${moeda(v.custoPorTonelada)}/t',
                    ].where((x) => x.isNotEmpty).join(' · ')),
                    trailing: IconButton(icon: const Icon(Icons.edit), onPressed: () => _editar(context, v)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: LinearProgressIndicator(
                        value: v.colhido <= 0 ? 0 : (v.saldo / v.colhido).clamp(0, 1).toDouble(), minHeight: 8),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 8, 8),
                    child: Row(children: [
                      Expanded(
                        child: Text('Saldo ${numeroBr(v.saldo)} t de ${numeroBr(v.colhido)} t '
                            '(${numeroBr(v.saldoMs)} t de matéria seca)'),
                      ),
                      TextButton.icon(
                        onPressed: v.saldo <= 0 ? null : () => _retirar(context, v),
                        icon: const Icon(Icons.remove_circle_outline),
                        label: const Text('Retirada'),
                      ),
                    ]),
                  ),
                  if (v.retiradas.isNotEmpty)
                    ExpansionTile(
                      title: Text('${v.retiradas.length} retirada(s)', style: const TextStyle(fontSize: 14)),
                      children: [
                        for (final (i, r) in v.retiradas.indexed)
                          ListTile(
                            dense: true,
                            title: Text('${br(r['data'])} · ${numeroBr((r['toneladas'] as num).toDouble())} t'),
                            trailing: IconButton(
                              icon: const Icon(Icons.undo),
                              onPressed: () async {
                                if (await confirmar(context, 'Desfazer a retirada?',
                                    '${br(r['data'])}: ${numeroBr((r['toneladas'] as num).toDouble())} t voltam para o saldo.',
                                    ok: 'Desfazer')) {
                                  await desfazerRetirada(v, i);
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                ]),
              ),
            if (Db.podeGravar('volumosos') == false)
              const Padding(padding: EdgeInsets.all(16), child: Text('Seu acesso não lança volumoso.')),
          ]);
        },
      ),
    );
  }
}
