// Gráfico de barras de lucro e prejuízo: barra verde para a direita quando
// deu lucro, vermelha para a esquerda quando deu prejuízo, com o zero no meio.

import 'package:material_ui/material_ui.dart';

import '../util/util.dart';

typedef BarraLucro = ({String rotulo, double valor});

class GraficoLucro extends StatelessWidget {
  const GraficoLucro(this.barras, {super.key, this.titulo});
  final List<BarraLucro> barras;
  final String? titulo;

  static const verde = Color(0xFF2E7D32), vermelho = Color(0xFFC62828);

  @override
  Widget build(BuildContext context) {
    if (barras.isEmpty) return const SizedBox.shrink();
    final maior = barras.fold<double>(0, (m, b) => b.valor.abs() > m ? b.valor.abs() : m);
    final temNegativo = barras.any((b) => b.valor < 0), temPositivo = barras.any((b) => b.valor > 0);
    // Zero no meio só quando há os dois lados; senão a barra usa a largura toda.
    final zero = temNegativo && temPositivo ? 0.5 : (temNegativo ? 1.0 : 0.0);
    final cinza = Theme.of(context).colorScheme.onSurfaceVariant;
    return Semantics(
      label: [for (final b in barras) '${b.rotulo}: ${b.valor < 0 ? 'prejuízo' : 'lucro'} ${moeda(b.valor)}'].join('; '),
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (titulo != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(titulo!, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          for (final b in barras)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                SizedBox(
                  width: 92,
                  child: Text(b.rotulo, style: TextStyle(fontSize: 13, color: cinza), overflow: TextOverflow.ellipsis),
                ),
                Expanded(
                  child: LayoutBuilder(builder: (context, box) {
                    final w = box.maxWidth;
                    final lado = zero == 0.5 ? w / 2 : w;
                    final tam = maior == 0 ? 0.0 : lado * b.valor.abs() / maior;
                    final cor = b.valor < 0 ? vermelho : verde;
                    return SizedBox(
                      height: 22,
                      child: Stack(children: [
                        if (zero == 0.5) Positioned(left: w / 2, top: 0, bottom: 0, child: Container(width: 1, color: cinza)),
                        Positioned(
                          left: b.valor < 0 ? w * zero - tam : w * zero,
                          top: 3,
                          bottom: 3,
                          child: Container(
                            width: tam < 2 && b.valor != 0 ? 2 : tam,
                            decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(3)),
                          ),
                        ),
                      ]),
                    );
                  }),
                ),
                SizedBox(
                  width: 96,
                  child: Text(moeda(b.valor),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700, color: b.valor < 0 ? vermelho : verde)),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}
