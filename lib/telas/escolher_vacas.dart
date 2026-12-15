// Relação total das fêmeas ativas para montar o lote do protocolo de IATF:
// marcar uma por uma, todas, ou por categoria. Prenhes e vacas em outro
// protocolo em andamento aparecem marcadas e ficam fora do "Todas".
import 'package:flutter/material.dart';

import '../dados/cadastro_animal.dart' show situacaoReprodutiva;
import '../dados/db.dart';
import '../tema.dart';
import '../util/util.dart';

class EscolherVacasPage extends StatefulWidget {
  const EscolherVacasPage({super.key, this.iniciais = const [], this.emOutroProtocolo});
  final List<int> iniciais;

  /// Nome do outro protocolo em andamento em que a vaca está (ou null).
  final String? Function(int vacaId)? emOutroProtocolo;

  @override
  State<EscolherVacasPage> createState() => _EscolherVacasPageState();
}

class _Vaca {
  _Vaca(this.animal, this.situacao, this.outro);
  final Reg animal;
  final String? situacao;
  final String? outro;
  int get id => animal['id'] as int;
  bool get prenhe => (situacao ?? '').startsWith('Prenhe');
  bool get livre => !prenhe && outro == null;
}

class _EscolherVacasPageState extends State<EscolherVacasPage> {
  List<_Vaca>? _vacas;
  late final Set<int> _sel = {...widget.iniciais};
  String _busca = '';
  String? _categoria;

  @override
  void initState() {
    super.initState();
    final hoje = hojeIso();
    Db.animais(sexo: 'F', soAtivos: true).then((l) {
      if (!mounted) return;
      l.sort((x, y) => Db.compararBrinco(x['brinco'], y['brinco']));
      setState(() => _vacas = [
            for (final a in l)
              _Vaca(a, situacaoReprodutiva(a, hoje), widget.emOutroProtocolo?.call(a['id'] as int)),
          ]);
    });
  }

  List<_Vaca> get _visiveis {
    final b = _busca.trim().toLowerCase();
    return [
      for (final v in _vacas ?? const <_Vaca>[])
        if ((_categoria == null || txt(v.animal['categoria']) == _categoria) &&
            (b.isEmpty ||
                '${v.animal['brinco']} ${txt(v.animal['nome'])} ${txt(v.animal['lote_nome'])}'.toLowerCase().contains(b)))
          v,
    ];
  }

  void _confirmar() {
    final porId = {for (final v in _vacas ?? const <_Vaca>[]) v.id: v.animal};
    Navigator.pop(context, [
      for (final id in Db.ordenarPorBrinco(_sel))
        if (porId[id] case final a?) a,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final vacas = _vacas;
    final visiveis = _visiveis;
    final livres = [for (final v in visiveis) if (v.livre) v.id];
    final todasMarcadas = livres.isNotEmpty && livres.every(_sel.contains);
    final categorias = {for (final v in vacas ?? const <_Vaca>[]) txt(v.animal['categoria'])}..remove('');
    return Scaffold(
      appBar: AppBar(title: const Text('Vacas do protocolo')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            key: const Key('vacas-confirmar'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
            onPressed: _sel.isEmpty ? null : _confirmar,
            icon: const Icon(Icons.check, size: 28),
            label: Text('USAR ${_sel.length} ${_sel.length == 1 ? 'VACA' : 'VACAS'}',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          ),
        ),
      ),
      body: vacas == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 24), children: [
              TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Brinco, nome ou lote'),
                onChanged: (v) => setState(() => _busca = v),
              ),
              if (categorias.length > 1) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  ChoiceChip(
                      label: const Text('Todas as categorias'),
                      selected: _categoria == null,
                      onSelected: (_) => setState(() => _categoria = null)),
                  for (final c in categorias.toList()..sort())
                    ChoiceChip(label: Text(c), selected: _categoria == c, onSelected: (_) => setState(() => _categoria = c)),
                ]),
              ],
              const SizedBox(height: 8),
              Material(
                color: Cores.olivaEscuro,
                borderRadius: BorderRadius.circular(14),
                child: CheckboxListTile(
                  key: const Key('vacas-todas'),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  checkColor: Cores.azul,
                  activeColor: Cores.laranja,
                  side: const BorderSide(color: Colors.white, width: 2),
                  value: todasMarcadas,
                  onChanged: livres.isEmpty
                      ? null
                      : (v) => setState(() => v == true ? _sel.addAll(livres) : _sel.removeAll(livres)),
                  title: Text('SELECIONAR TODAS (${livres.length})',
                      style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                  subtitle: Text(
                      '${_sel.length} de ${vacas.length} marcadas'
                      '${livres.length < visiveis.length ? ' · prenhes e em outro protocolo ficam de fora' : ''}',
                      style: const TextStyle(color: Colors.white70)),
                ),
              ),
              const SizedBox(height: 6),
              for (final v in visiveis)
                CheckboxListTile(
                  key: Key('vaca-${v.animal['brinco']}'),
                  dense: true,
                  value: _sel.contains(v.id),
                  onChanged: (m) => setState(() => m == true ? _sel.add(v.id) : _sel.remove(v.id)),
                  title: Text('Brinco ${v.animal['brinco']}${txt(v.animal['nome']).isEmpty ? '' : ' – ${v.animal['nome']}'}',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  subtitle: Text(
                    [
                      txt(v.animal['categoria']),
                      txt(v.animal['lote_nome']),
                      if (v.outro != null) 'em outro protocolo: ${v.outro}' else if (v.situacao != null) v.situacao!,
                    ].where((x) => x.isNotEmpty).join(' · '),
                    style: TextStyle(color: v.livre ? Colors.black54 : Cores.alerta, fontWeight: v.livre ? null : FontWeight.w700),
                  ),
                ),
              if (visiveis.isEmpty)
                const Padding(padding: EdgeInsets.all(24), child: Text('Nenhuma fêmea ativa encontrada.')),
            ]),
    );
  }
}
