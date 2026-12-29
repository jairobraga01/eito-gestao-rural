import 'package:material_ui/material_ui.dart';

import '../dados/ganho_pasto.dart';
import '../util/util.dart';
import '../widgets/formulario.dart';

const _cor = Color(0xFF2E7D32);

/// Compara o ganho de peso por dia em cada pasto.
class GanhoPastoPage extends StatefulWidget {
  const GanhoPastoPage({super.key});

  @override
  State<GanhoPastoPage> createState() => _GanhoPastoPageState();
}

class _GanhoPastoPageState extends State<GanhoPastoPage> {
  int meses = 12;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Qual pasto engorda mais')),
        body: AoMudar<int>(
          carregar: () async => 0,
          builder: (context, _) {
            final hoje = hojeIso(), l = ganhoPorPasto(somaDias(hoje, -(meses * 365 ~/ 12)), hoje);
            final maior = l.fold<double>(0.001, (s, g) => g.gmd > s ? g.gmd : s);
            final melhor = l.firstOrNull;
            return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
              SegmentedButton<int>(
                segments: const [ButtonSegment(value: 6, label: Text('6 meses')), ButtonSegment(value: 12, label: Text('1 ano')), ButtonSegment(value: 24, label: Text('2 anos'))],
                selected: {meses},
                onSelectionChanged: (x) => setState(() => meses = x.first),
              ),
              gap,
              if (l.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Text('Ainda não dá para comparar.\nPrecisa de duas pesagens do mesmo animal, com 14 dias ou mais entre elas, e o pasto em que ele ficou.', textAlign: TextAlign.center),
                ),
              if (melhor != null && !melhor.poucos && l.where((g) => !g.poucos).length > 1)
                Card(
                  color: _cor,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('${melhor.piquete['nome']} engordou mais: ${numeroBr(melhor.gmd * 1000, casas: 0)} gramas por dia.',
                        style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                  ),
                ),
              for (final g in l)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(txt(g.piquete['nome']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      FractionallySizedBox(
                          widthFactor: (g.gmd / maior).clamp(0.02, 1).toDouble(),
                          child: Container(height: 18, decoration: BoxDecoration(color: g.poucos ? Colors.grey : _cor, borderRadius: BorderRadius.circular(5)))),
                      const SizedBox(height: 6),
                      Text('${numeroBr(g.gmd * 1000, casas: 0)} gramas por dia', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      Text([
                        '${g.animais.length} ${g.animais.length == 1 ? 'animal' : 'animais'}',
                        if (g.kgHa != null) '${numeroBr(g.kgHa!, casas: 0)} kg por hectare',
                        if (g.poucos) 'poucos dados ainda',
                      ].join(' · ')),
                    ]),
                  ),
                ),
              nota('Divide o ganho entre duas pesagens pelos dias que o animal ficou em cada pasto. Pasto que recebeu bezerro ou gado na chuva sai na frente de pasto usado na seca: compare gado e época parecidos.'),
            ]);
          },
        ),
      );
}
