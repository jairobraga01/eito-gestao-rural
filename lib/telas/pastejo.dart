import 'package:material_ui/material_ui.dart';

import '../dados/mapa.dart' show Rodizio;
import '../dados/pastejo.dart';
import '../tema.dart';
import '../util/util.dart';

const _mesesCurtos = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

/// Mapa de pastejo: ocupação de cada piquete mês a mês e sugestão de troca.
class PastejoPage extends StatelessWidget {
  const PastejoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    final meses = mesesAte(hoje);
    return Scaffold(
      appBar: AppBar(title: const Text('Mapa de pastejo')),
      body: AoMudar<(List<LinhaPastejo>, List<(Rodizio, List<Rodizio>)>)>(
        carregar: () async => (mapaPastejo(hoje), sugestoesTroca(hoje)),
        builder: (context, d) {
          final (linhas, sugestoes) = d;
          if (linhas.isEmpty) return const Vazio('Cadastre os piquetes e lance as entradas e saídas de animais em Pastagem.', icone: Icons.fence);
          Color cor(double f) => f <= 0
              ? Colors.grey.shade200
              : Color.lerp(Colors.green.shade100, Colors.green.shade800, f.clamp(0, 1).toDouble())!;
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            if (sugestoes.isNotEmpty) ...[
              const Secao('Para onde levar o gado'),
              for (final (sair, opcoes) in sugestoes)
                ListTile(
                  leading: const Icon(Icons.swap_horiz, color: Cores.alerta),
                  title: Text('Sair de ${txt(sair.piquete['nome'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(opcoes.isEmpty
                      ? 'Nenhum piquete pronto com capacidade para o lote.'
                      : 'Prontos: ${opcoes.map((o) => '${txt(o.piquete['nome'])} (${o.dias ?? '-'} dias de descanso)').join(', ')}'),
                ),
            ],
            const Secao('Dias ocupados em cada mês'),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const SizedBox(width: 110),
                  for (final m in meses)
                    SizedBox(
                      width: 40,
                      child: Text(_mesesCurtos[int.parse(m.substring(5, 7)) - 1],
                          textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.black54)),
                    ),
                  const SizedBox(width: 56, child: Text('uso', textAlign: TextAlign.center, style: TextStyle(fontSize: 13))),
                ]),
                for (final l in linhas)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(children: [
                      SizedBox(width: 110, child: Text(txt(l.piquete['nome']), overflow: TextOverflow.ellipsis)),
                      for (final m in meses)
                        Container(
                          width: 36,
                          height: 30,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: cor(l.dias[m]! / diasNoMes(m)), borderRadius: BorderRadius.circular(4)),
                          child: Text(l.dias[m] == 0 ? '' : '${l.dias[m]}',
                              style: TextStyle(fontSize: 13, color: l.dias[m]! / diasNoMes(m) > 0.5 ? Colors.white : Colors.black87)),
                        ),
                      SizedBox(
                        width: 56,
                        child: Text('${(l.ocupacaoPct * 100).round()}%',
                            textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ),
              ]),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Cada quadrado é um mês: o número é quantos dias o piquete ficou com gado (pelas entradas e saídas '
                  'lançadas em Pastagem). "Uso" é a parte do ano ocupada. Piquete sempre cheio não descansa; sempre vazio, '
                  'está sobrando.',
                  style: TextStyle(color: Colors.black54)),
            ),
          ]);
        },
      ),
    );
  }
}
