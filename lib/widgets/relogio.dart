import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Cores dos relógios (iguais às do diagnóstico do site).
const corVerde = Color(0xFF2E9D48);
const corAmarelo = Color(0xFFF2B705);
const corVermelho = Color(0xFFD93A2B);

/// Relógio de meia-volta com três faixas (vermelho, amarelo e verde) e o
/// ponteiro em [posicao] (0 a 1, ou null sem dado). [limites] são as
/// posições (0 a 1) onde muda de cor; [menorMelhor] põe o verde à esquerda.
class Relogio extends StatelessWidget {
  const Relogio({
    super.key,
    required this.posicao,
    required this.limites,
    this.menorMelhor = false,
    this.tamanho = 132,
  });
  final double? posicao;
  final (double, double) limites;
  final bool menorMelhor;
  final double tamanho;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: tamanho,
        height: tamanho * 0.62,
        child: CustomPaint(painter: _RelogioPintor(posicao, limites, menorMelhor)),
      );
}

class _RelogioPintor extends CustomPainter {
  _RelogioPintor(this.posicao, this.limites, this.menorMelhor);
  final double? posicao;
  final (double, double) limites;
  final bool menorMelhor;

  @override
  void paint(Canvas canvas, Size size) {
    final traco = size.width * 0.13;
    final raio = size.width / 2 - traco / 2;
    final centro = Offset(size.width / 2, size.width / 2);
    final ret = Rect.fromCircle(center: centro, radius: raio);
    final (a, b) = limites;
    final cores = menorMelhor ? [corVerde, corAmarelo, corVermelho] : [corVermelho, corAmarelo, corVerde];
    final cortes = [0.0, a, b, 1.0];
    for (var i = 0; i < 3; i++) {
      final ini = cortes[i], fim = cortes[i + 1];
      if (fim <= ini) continue;
      final p = Paint()
        ..color = posicao == null ? cores[i].withValues(alpha: 0.25) : cores[i]
        ..style = PaintingStyle.stroke
        ..strokeWidth = traco;
      canvas.drawArc(ret, math.pi + ini * math.pi, (fim - ini) * math.pi, false, p);
    }
    // Riscos brancos entre as faixas.
    final risco = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.5;
    for (final c in [a, b]) {
      final ang = math.pi + c * math.pi;
      final dir = Offset(math.cos(ang), math.sin(ang));
      canvas.drawLine(centro + dir * (raio - traco / 2), centro + dir * (raio + traco / 2), risco);
    }
    if (posicao == null) return;
    final ang = math.pi + posicao!.clamp(0.0, 1.0) * math.pi;
    final ponta = centro + Offset(math.cos(ang), math.sin(ang)) * (raio - traco * 0.2);
    final agulha = Paint()
      ..color = const Color(0xFF263238)
      ..strokeWidth = size.width * 0.035
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(centro, ponta, agulha);
    canvas.drawCircle(centro, size.width * 0.06, Paint()..color = const Color(0xFF263238));
    canvas.drawCircle(centro, size.width * 0.025, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_RelogioPintor o) => o.posicao != posicao || o.limites != limites || o.menorMelhor != menorMelhor;
}
