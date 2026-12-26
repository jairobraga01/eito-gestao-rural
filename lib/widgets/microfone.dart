import 'package:material_ui/material_ui.dart';

import '../dispositivos/voz_stub.dart' if (dart.library.js_interop) '../dispositivos/voz_web.dart';
import '../util/util.dart';

/// Microfone ao lado de um campo de texto: escreve o que a pessoa falou.
class BotaoMicrofone extends StatelessWidget {
  const BotaoMicrofone(this.c, {super.key});
  final TextEditingController c;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Falar em vez de digitar',
        icon: const Icon(Icons.mic_none),
        onPressed: () async {
          if (!vozDisponivel) {
            avisar(context, 'Este navegador não ouve voz. No celular, use o microfone do teclado.');
            return;
          }
          avisar(context, 'Pode falar.');
          final (frase, erro) = await ouvirFrase();
          if (frase != null && frase.trim().isNotEmpty) {
            final f = frase.trim();
            c.text = c.text.trim().isEmpty ? '${f[0].toUpperCase()}${f.substring(1)}' : '${c.text.trim()} $f';
          } else if (erro != null && context.mounted) {
            avisar(context, erro);
          }
        },
      );
}
