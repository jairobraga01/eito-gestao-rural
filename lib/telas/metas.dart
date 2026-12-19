import 'package:material_ui/material_ui.dart';

import '../dados/metas.dart';
import '../util/util.dart';

String _fmt(IndicadorMeta i, double v) =>
    i.percentual ? '${numeroBr(v * 100)}%' : '${numeroBr(v, casas: i.casas)} ${i.unidade}';

Color _cor(Farol f) => switch (f) {
      Farol.verde => Colors.green.shade700,
      Farol.amarelo => Colors.amber.shade800,
      Farol.vermelho => Colors.red.shade700,
      _ => Colors.grey,
    };

/// Metas da fazenda × o que os lançamentos mostram.
class MetasPage extends StatelessWidget {
  const MetasPage({super.key});

  Future<void> _editar(BuildContext context) async {
    final salvas = metasSalvas();
    final ctl = {
      for (final i in indicadoresMeta)
        i.chave: TextEditingController(
            text: salvas[i.chave] is num
                ? numeroBr((salvas[i.chave] as num).toDouble() * (i.percentual ? 100 : 1), casas: i.casas)
                : ''),
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Metas da fazenda'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final i in indicadoresMeta)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: ctl[i.chave],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: i.nome, suffixText: i.unidade, helperText: i.menorMelhor ? 'quanto menor, melhor' : null),
                  ),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) {
      await salvarMetas({
        for (final i in indicadoresMeta)
          i.chave: switch (lerNumero(ctl[i.chave]!.text)) {
            final v? => i.percentual ? v / 100 : v,
            null => null,
          },
      });
    }
    for (final c in ctl.values) {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Metas × realizado'), actions: [
        IconButton(tooltip: 'Definir metas', icon: const Icon(Icons.edit), onPressed: () => _editar(context)),
      ]),
      body: AoMudar<Map<String, double?>>(
        carregar: () async => realizado(hojeIso()),
        builder: (context, real) {
          final semNenhuma = indicadoresMeta.every((i) => metaDe(i.chave) == null);
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            if (semNenhuma)
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  onPressed: () => _editar(context),
                  icon: const Icon(Icons.flag_outlined),
                  label: const Text('DEFINIR AS METAS DA FAZENDA'),
                ),
              ),
            for (final i in indicadoresMeta)
              Builder(builder: (context) {
                final meta = metaDe(i.chave), v = real[i.chave];
                final f = farol(i, meta, v);
                return ListTile(
                  leading: Icon(
                      f == Farol.verde
                          ? Icons.check_circle
                          : (f == Farol.semMeta || f == Farol.semDado ? Icons.radio_button_unchecked : Icons.error),
                      color: _cor(f),
                      size: 32),
                  title: Text(i.nome, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([
                    'Realizado: ${v == null ? 'sem dados' : _fmt(i, v)}',
                    'Meta: ${meta == null ? 'não definida' : _fmt(i, meta)}',
                  ].join(' · ')),
                );
              }),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Verde: bateu a meta. Amarelo: até 10% longe. Vermelho: mais longe que isso. '
                  'Os números saem dos lançamentos de pesagem, reprodução, nascimentos, desmama, mortes e custos.',
                  style: TextStyle(color: Colors.black54)),
            ),
          ]);
        },
      ),
    );
  }
}
