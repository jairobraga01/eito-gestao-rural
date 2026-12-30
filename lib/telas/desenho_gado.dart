// Desenhos do gado para os botões da ração: Nelore (corte), garrote (recria),
// vaca malhada (leite) e bezerro. Feitos em linhas do app, sem imagem de fora.
import 'package:material_ui/material_ui.dart';

import '../dados/formular_racao.dart' show TipoRacao;

class DesenhoGado extends StatelessWidget {
  const DesenhoGado(this.tipo, {super.key, this.largura = 84});
  final TipoRacao tipo;
  final double largura;

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: CustomPaint(size: Size(largura, largura * 0.72), painter: _Gado(tipo)));
}

class _Gado extends CustomPainter {
  const _Gado(this.tipo);
  final TipoRacao tipo;

  @override
  bool shouldRepaint(_Gado velho) => velho.tipo != tipo;

  @override
  void paint(Canvas canvas, Size size) {
    // Desenhado numa folha de 100 x 72, de lado, olhando para a esquerda.
    canvas.scale(size.width / 100, size.height / 72);
    if (tipo == TipoRacao.creep) {
      // Bezerro: menor, de pernas compridas para o corpo.
      canvas.translate(13, 10);
      canvas.scale(0.82, 0.86);
    }
    if (tipo == TipoRacao.recria) {
      canvas.translate(7, 5);
      canvas.scale(0.9, 0.93);
    }
    // Garrote e boi são Nelore: cupim, barbela e orelha caída.
    final nelore = tipo.porGanho;
    final (pelo, sombra) = switch (tipo) {
      TipoRacao.corte => (const Color(0xFFF4F1EA), const Color(0xFFCFC8BA)),
      TipoRacao.recria => (const Color(0xFFD9D5CE), const Color(0xFFB3ADA3)),
      TipoRacao.leite => (Colors.white, const Color(0xFFD5D8DA)),
      TipoRacao.creep => (const Color(0xFFC98A52), const Color(0xFFA66C3A)),
    };
    const escuro = Color(0xFF2B2622);
    final claro = Paint()..color = pelo;
    final fundo = Paint()..color = sombra;
    final preto = Paint()..color = escuro;
    final borda = Paint()
      ..color = escuro
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    void perna(double x, double topo, Paint cor) {
      final p = Path()
        ..moveTo(x, topo)
        ..lineTo(x + 8, topo)
        ..lineTo(x + 6.6, 66)
        ..lineTo(x + 1.4, 66)
        ..close();
      canvas.drawPath(p, cor);
      canvas.drawPath(p, borda);
      canvas.drawRect(Rect.fromLTWH(x + 1, 65, 6, 4), preto);
    }

    // Rabo e pernas de trás do plano ficam por baixo do corpo.
    canvas.drawPath(
        Path()
          ..moveTo(91, 22)
          ..quadraticBezierTo(97, 30, 94, 47),
        borda);
    canvas.drawOval(const Rect.fromLTWH(91.5, 45, 5, 9), preto);
    perna(39, 42, fundo);
    perna(74, 42, fundo);
    if (tipo == TipoRacao.leite) {
      final ubere = Path()
        ..moveTo(62, 46)
        ..quadraticBezierTo(64, 58, 71, 57)
        ..quadraticBezierTo(79, 57, 79, 45)
        ..close();
      canvas.drawPath(ubere, Paint()..color = const Color(0xFFF2A7A7));
      canvas.drawPath(ubere, borda);
      canvas.drawLine(const Offset(68, 57), const Offset(68, 60), borda);
      canvas.drawLine(const Offset(73, 57), const Offset(73, 60), borda);
    }

    final corpo = Path()..moveTo(27, 21);
    if (tipo == TipoRacao.recria) {
      // Cupim ainda pequeno.
      corpo
        ..quadraticBezierTo(33, 18, 36, 16)
        ..quadraticBezierTo(41, 12, 45, 17)
        ..quadraticBezierTo(48, 19.5, 55, 20);
    } else if (tipo == TipoRacao.corte) {
      // Cupim do Nelore.
      corpo
        ..quadraticBezierTo(31, 17, 34, 14)
        ..quadraticBezierTo(41, 6, 47, 15)
        ..quadraticBezierTo(49, 19, 55, 20);
    } else {
      corpo.quadraticBezierTo(38, 18, 55, 20);
    }
    corpo
      ..lineTo(82, 18.5)
      ..quadraticBezierTo(92, 18.5, 92, 29)
      ..quadraticBezierTo(93, 41, 87, 48)
      ..quadraticBezierTo(76, 44, 66, 48)
      ..quadraticBezierTo(50, 52, 38, 48)
      ..quadraticBezierTo(29, 46, 26, 38);
    if (nelore) {
      // Barbela.
      corpo.quadraticBezierTo(21, 40, 18, 32);
    } else {
      corpo.quadraticBezierTo(23, 34, 20, 31);
    }
    corpo.close();
    canvas.drawPath(corpo, claro);
    if (tipo == TipoRacao.leite) {
      canvas.save();
      canvas.clipPath(corpo);
      for (final r in const [Rect.fromLTWH(33, 13, 20, 19), Rect.fromLTWH(60, 26, 17, 15), Rect.fromLTWH(80, 12, 18, 20), Rect.fromLTWH(41, 42, 13, 12)]) {
        canvas.drawOval(r, preto);
      }
      canvas.restore();
    }
    canvas.drawPath(corpo, borda);
    perna(31, 44, claro);
    perna(80, 43, claro);
    // Tira a linha entre a perna e o corpo.
    canvas.drawRect(const Rect.fromLTWH(32.4, 41, 5.2, 5), claro);
    canvas.drawRect(const Rect.fromLTWH(81.2, 40, 5, 5), claro);

    // Chifre, orelha e cabeça.
    if (tipo == TipoRacao.corte || tipo == TipoRacao.leite) {
      final chifre = Path()
        ..moveTo(18, 12)
        ..quadraticBezierTo(17, 5, 22, 2)
        ..quadraticBezierTo(21, 8, 23, 12)
        ..close();
      canvas.drawPath(chifre, Paint()..color = const Color(0xFFE9D8A6));
      canvas.drawPath(chifre, borda);
    }
    final cabeca = Path()
      ..moveTo(16, 11)
      ..quadraticBezierTo(24, 9, 28, 16)
      ..quadraticBezierTo(29, 26, 22, 31)
      ..quadraticBezierTo(15, 35, 10, 37)
      ..quadraticBezierTo(4, 38, 4, 32)
      ..quadraticBezierTo(6, 24, 16, 11)
      ..close();
    canvas.drawPath(cabeca, claro);
    canvas.save();
    canvas.clipPath(cabeca);
    if (tipo == TipoRacao.leite) canvas.drawOval(const Rect.fromLTWH(15, 6, 17, 17), preto);
    canvas.drawOval(const Rect.fromLTWH(0, 28, 11, 12), Paint()..color = tipo == TipoRacao.leite ? const Color(0xFFF2A7A7) : const Color(0xFF4A423C));
    canvas.restore();
    canvas.drawPath(cabeca, borda);
    canvas.drawCircle(const Offset(14.5, 20.5), 1.7, tipo == TipoRacao.leite ? borda : preto);
    // A orelha do Nelore é comprida e caída.
    final orelha = Path()
      ..moveTo(23, 14)
      ..quadraticBezierTo(nelore ? 36 : 35, nelore ? 17 : 10, nelore ? 34 : 35, nelore ? 27 : 14)
      ..quadraticBezierTo(27, 23, 23, 18)
      ..close();
    canvas.drawPath(orelha, tipo == TipoRacao.leite ? preto : fundo);
    canvas.drawPath(orelha, borda);
  }
}
