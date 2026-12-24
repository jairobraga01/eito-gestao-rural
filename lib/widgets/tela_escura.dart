import 'package:material_ui/material_ui.dart';

import '../dados/preferencias_atalhos.dart';

/// Tela escura: troca as cores do app inteiro (claro vira escuro) e gira o
/// matiz de volta, para o verde continuar verde. Aplicar duas vezes devolve
/// as cores originais, por isso a mesma matriz "desfaz" nas fotos e no mapa.
const matrizTelaEscura = <double>[
  0.574, -1.430, -0.144, 0, 255, //
  -0.426, -0.430, -0.144, 0, 255, //
  -0.426, -1.430, 0.856, 0, 255, //
  0, 0, 0, 1, 0,
];

/// O app todo com a tela escura ligada.
Widget comTelaEscura(bool escura, Widget filho) =>
    escura ? ColorFiltered(colorFilter: const ColorFilter.matrix(matrizTelaEscura), child: filho) : filho;

/// Foto, mapa ou QR code: continua com as cores de verdade na tela escura.
class SemEscurecer extends StatelessWidget {
  const SemEscurecer({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: PreferenciasTela.escura,
        builder: (c, escura, _) => comTelaEscura(escura, child),
      );
}
