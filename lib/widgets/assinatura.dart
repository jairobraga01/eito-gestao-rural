import 'dart:convert';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Tela para assinar com o dedo, uma pessoa por vez ([quem]: "Vendedor",
/// "Comprador"...). Devolve cada assinatura em PNG (base64), ou null se cancelar.
class AssinaturaPage extends StatefulWidget {
  const AssinaturaPage({super.key, required this.quem, this.titulo = 'Assinar'});
  final List<String> quem;
  final String titulo;

  @override
  State<AssinaturaPage> createState() => _AssinaturaPageState();
}

class _AssinaturaPageState extends State<AssinaturaPage> {
  final _tracos = <List<Offset>>[];
  final _feitas = <String, String>{};
  Size _tamanho = const Size(600, 260);
  int _vez = 0;

  String get _agora => widget.quem[_vez];

  Future<String> _png() async {
    final gravador = ui.PictureRecorder();
    final c = Canvas(gravador);
    c.drawRect(Offset.zero & _tamanho, Paint()..color = Colors.white);
    _Pincel(_tracos).paint(c, _tamanho);
    final img = await gravador.endRecording().toImage(_tamanho.width.ceil(), _tamanho.height.ceil());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    return base64Encode(bytes!.buffer.asUint8List());
  }

  Future<void> _proximo() async {
    if (_tracos.every((t) => t.length < 2)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Assine com o dedo no quadro branco.')));
      return;
    }
    _feitas[_agora] = await _png();
    if (!mounted) return;
    if (_vez + 1 < widget.quem.length) {
      setState(() {
        _vez++;
        _tracos.clear();
      });
    } else {
      Navigator.pop(context, _feitas);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ultimo = _vez + 1 == widget.quem.length;
    return Scaffold(
      appBar: AppBar(title: Text(widget.titulo)),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Assinatura do $_agora'.replaceFirst('do Comprador', 'do comprador').replaceFirst('do Vendedor', 'do vendedor'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('Assine com o dedo dentro do quadro. Deite o celular para ter mais espaço.'),
          const SizedBox(height: 12),
          Expanded(
            child: LayoutBuilder(builder: (c, box) {
              _tamanho = Size(box.maxWidth, box.maxHeight);
              return Container(
                key: const Key('quadro-assinatura'),
                decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.black54, width: 2), borderRadius: BorderRadius.circular(8)),
                child: GestureDetector(
                  onPanStart: (d) => setState(() => _tracos.add([d.localPosition])),
                  onPanUpdate: (d) => setState(() => _tracos.last.add(d.localPosition)),
                  child: CustomPaint(painter: _Pincel(_tracos), size: Size.infinite),
                ),
              );
            }),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('Limpar'),
                onPressed: () => setState(_tracos.clear),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                key: const Key('assinatura-pronto'),
                icon: Icon(ultimo ? Icons.check : Icons.arrow_forward),
                label: Text(ultimo ? 'Pronto' : 'Próximo'),
                onPressed: _proximo,
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _Pincel extends CustomPainter {
  _Pincel(this.tracos);
  final List<List<Offset>> tracos;

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = const Color(0xFF10205A)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final t in tracos) {
      if (t.length == 1) {
        c.drawCircle(t.first, 1.5, p..style = PaintingStyle.fill);
        p.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(t.first.dx, t.first.dy);
      for (final o in t.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      c.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_Pincel old) => true;
}
