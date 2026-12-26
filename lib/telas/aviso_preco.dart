import 'package:material_ui/material_ui.dart';

import '../dados/preco_alto.dart';
import '../tema.dart';

/// "Subiu 12%. Agora R$ 6,50 por litro; na última compra…", ou nada sem comparação.
class AvisoPrecoTexto extends StatelessWidget {
  const AvisoPrecoTexto(this.aviso, {super.key});
  final AvisoPreco? aviso;

  @override
  Widget build(BuildContext context) {
    final a = aviso;
    if (a == null) return const SizedBox.shrink();
    final cor = a.subiu ? Cores.alerta : Cores.sucesso;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(a.subiu ? Icons.trending_up : (a.pct <= -1 ? Icons.trending_down : Icons.trending_flat), size: 18, color: cor),
        const SizedBox(width: 6),
        Expanded(child: Text(a.texto, style: TextStyle(color: cor, fontWeight: a.subiu ? FontWeight.w600 : null))),
      ]),
    );
  }
}
