// Contagem de cabeças sem digitar: contador da porteira (toque, voz e vibração)
// e contagem tocando em cada animal numa foto ou print do vídeo.
// As duas telas devolvem o número contado para a Contagem de campo gravar.
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../dados/contagem_gado.dart';
import '../dispositivos/ia_stub.dart' if (dart.library.js_interop) '../dispositivos/ia_web.dart';
import '../dispositivos/voz_stub.dart' if (dart.library.js_interop) '../dispositivos/voz_web.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart';
import '../widgets/tela_escura.dart';

/// Resultado de uma contagem feita numa destas telas.
typedef ResultadoContagem = ({int total, String metodo});

void _batida() {
  HapticFeedback.mediumImpact();
  SystemSound.play(SystemSoundType.click);
}

// ======================= Contador da porteira =======================

class ContadorPorteiraPage extends StatefulWidget {
  const ContadorPorteiraPage({super.key, this.esperado});

  /// Saldo do piquete no Eito (para mostrar quanto falta).
  final int? esperado;

  @override
  State<ContadorPorteiraPage> createState() => _ContadorPorteiraPageState();
}

class _ContadorPorteiraPageState extends State<ContadorPorteiraPage> {
  int total = 0;
  final passos = <int>[]; // para desfazer
  bool ouvindo = false;

  void somar(int n) {
    if (total + n < 0) return;
    _batida();
    setState(() {
      total += n;
      passos.add(n);
    });
  }

  void desfazer() {
    if (passos.isEmpty) return;
    _batida();
    setState(() => total -= passos.removeLast());
  }

  Future<void> zerar() async {
    if (total == 0) return;
    if (!await confirmar(context, 'Zerar o contador?', 'A contagem de $total volta para zero.', ok: 'Zerar')) return;
    setState(() {
      total = 0;
      passos.clear();
    });
  }

  Future<void> falar() async {
    setState(() => ouvindo = true);
    final (frase, erro) = await ouvirFrase();
    if (!mounted) return;
    setState(() => ouvindo = false);
    if (erro != null) return avisar(context, erro);
    final n = passoDaFala(frase ?? '');
    if (n == null) return avisar(context, 'Não entendi "$frase". Fale por exemplo "mais cinco" ou "menos um".');
    somar(n);
    avisar(context, '${n > 0 ? '+' : ''}$n ("$frase")');
  }

  @override
  Widget build(BuildContext context) {
    final esp = widget.esperado;
    return Scaffold(
      appBar: AppBar(title: const Text('Contador da porteira'), actions: [
        IconButton(tooltip: 'Desfazer o último', icon: const Icon(Icons.undo), onPressed: passos.isEmpty ? null : desfazer),
        IconButton(tooltip: 'Zerar', icon: const Icon(Icons.restart_alt), onPressed: total == 0 ? null : zerar),
      ]),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(comparacaoSaldo(total, esp),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 18,
                    color: esp != null && total == esp ? Cores.sucesso : Cores.tinta,
                    fontWeight: FontWeight.w600)),
          ),
          // Toque em qualquer lugar do quadro verde para contar um.
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Material(
                color: Cores.oliva,
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                  key: const ValueKey('contar-um'),
                  borderRadius: BorderRadius.circular(24),
                  onTap: () => somar(1),
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      FittedBox(
                        child: Text('$total',
                            style: const TextStyle(fontSize: 140, fontWeight: FontWeight.bold, color: Colors.white)),
                      ),
                      const Text('Toque para contar +1',
                          style: TextStyle(fontSize: 20, color: Colors.white70, fontWeight: FontWeight.w500)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 64)),
                  onPressed: total == 0 ? null : () => somar(-1),
                  child: const Text('−1', style: TextStyle(fontSize: 26)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 64)),
                  onPressed: () => somar(5),
                  child: const Text('+5', style: TextStyle(fontSize: 26)),
                ),
              ),
              if (vozDisponivel) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 64)),
                    onPressed: ouvindo ? null : falar,
                    icon: Icon(ouvindo ? Icons.hearing : Icons.mic, size: 28),
                    label: Text(ouvindo ? 'Ouvindo' : 'Falar'),
                  ),
                ),
              ],
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), backgroundColor: Cores.azul),
              onPressed: total == 0 ? null : () => Navigator.pop<ResultadoContagem>(context, (total: total, metodo: metodoPorteira)),
              icon: const Icon(Icons.check),
              label: Text('Usar $total ${total == 1 ? 'cabeça' : 'cabeças'}'),
            ),
          ),
        ]),
      ),
    );
  }
}

// ======================= Contar na foto =======================

class ContagemFotoPage extends StatefulWidget {
  const ContagemFotoPage({super.key, this.esperado});
  final int? esperado;

  @override
  State<ContagemFotoPage> createState() => _ContagemFotoPageState();
}

class _ContagemFotoPageState extends State<ContagemFotoPage> {
  Uint8List? bytes;
  ui.Size? tamanho; // da imagem, em pixels
  final marcas = <Marca>[];
  final zoom = TransformationController();

  @override
  void dispose() {
    zoom.dispose();
    super.dispose();
  }

  Future<void> escolher(ImageSource origem) async {
    final f = await ImagePicker().pickImage(source: origem, maxWidth: 2400, maxHeight: 2400, imageQuality: 85);
    if (f == null) return;
    final b = await f.readAsBytes();
    final img = await decodeImageFromList(b);
    if (!mounted) return;
    setState(() {
      bytes = b;
      tamanho = ui.Size(img.width.toDouble(), img.height.toDouble());
      marcas.clear();
      zoom.value = Matrix4.identity();
    });
  }

  /// Contagem automática: os pontos azuis vêm do detector; a pessoa confere.
  Future<void> automatico(double minimo) async {
    final b = bytes;
    if (b == null) return;
    if (versaoSimples) return convidarParaSubir(context, 'A contagem automática');
    final progresso = ValueNotifier<(String, double)>(('Preparando', 0));
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: ValueListenableBuilder<(String, double)>(
          valueListenable: progresso,
          builder: (_, v, _) => Column(mainAxisSize: MainAxisSize.min, children: [
            const LinearProgressIndicator(),
            gap,
            Text(v.$1, textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
    try {
      final achados = await contarNaFoto(b, minimo: minimo, aviso: (t, p) => progresso.value = (t, p));
      if (!mounted) return;
      Navigator.pop(context);
      setState(() {
        marcas.removeWhere((m) => m.auto);
        marcas.addAll([for (final c in achados) Marca(c[0], c[1], auto: true)]);
      });
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('Achei ${achados.length} ${achados.length == 1 ? 'animal' : 'animais'}'),
          content: const Text('Confira na foto, com zoom:\n\n'
              '• ponto azul em lugar errado: toque nele para tirar;\n'
              '• animal sem ponto: toque nele para marcar (fica verde).\n\n'
              'Se faltaram muitos, tente "Achar mais" no botão Automático. Gado amontoado, sombra e foto de longe atrapalham.'),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Conferir'))],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      avisar(context, '$e');
    } finally {
      progresso.dispose();
    }
  }

  void tocar(Offset local, Size area) {
    final x = local.dx / area.width, y = local.dy / area.height;
    if (x < 0 || x > 1 || y < 0 || y > 1) return;
    // O raio do toque diminui com o zoom, para separar animais encostados.
    final escala = zoom.value.getMaxScaleOnAxis();
    final raio = 22 / area.width / escala;
    final i = marcaPerto(marcas, x, y, raio, area.height / area.width);
    _batida();
    setState(() => i >= 0 ? marcas.removeAt(i) : marcas.add(Marca(x, y)));
  }

  @override
  Widget build(BuildContext context) {
    final b = bytes, t = tamanho;
    return Scaffold(
      appBar: AppBar(title: const Text('Contar na foto'), actions: [
        if (marcas.isNotEmpty)
          IconButton(
              tooltip: 'Desfazer a última marca',
              icon: const Icon(Icons.undo),
              onPressed: () => setState(() => marcas.removeLast())),
        if (marcas.isNotEmpty)
          IconButton(
            tooltip: 'Limpar as marcas',
            icon: const Icon(Icons.layers_clear_outlined),
            onPressed: () async {
              if (await confirmar(context, 'Limpar as marcas?', 'As ${marcas.length} marcas saem da foto.', ok: 'Limpar')) {
                setState(marcas.clear);
              }
            },
          ),
      ]),
      body: SafeArea(
        child: b == null || t == null
            ? ListView(padding: const EdgeInsets.all(16), children: [
                const Text(
                  'Tire uma foto do lote (de cima, do drone, ou de um ponto alto) ou escolha uma da galeria. '
                  'Também serve o print de um vídeo.\n\n'
                  'Depois toque em cada animal: aparece um ponto numerado. Tocar de novo no ponto tira a marca. '
                  'Use dois dedos para aumentar a foto e separar os animais encostados.\n\n'
                  'Ou use o botão Automático: o app marca os animais que achar (pontos azuis) e você só confere.',
                  style: TextStyle(fontSize: 16),
                ),
                gap,
                FilledButton.icon(
                    onPressed: () => escolher(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera),
                    label: const Text('Tirar foto')),
                gap,
                OutlinedButton.icon(
                    onPressed: () => escolher(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Escolher da galeria')),
              ])
            : Column(children: [
                Container(
                  width: double.infinity,
                  color: Cores.olivaEscuro,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Text(
                    '${marcas.length} ${marcas.length == 1 ? 'cabeça' : 'cabeças'} · ${comparacaoSaldo(marcas.length, widget.esperado)}',
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(builder: (context, c) {
                    // A foto ocupa a área toda mantendo a proporção.
                    final prop = t.height / t.width;
                    var w = c.maxWidth, h = w * prop;
                    if (h > c.maxHeight) {
                      h = c.maxHeight;
                      w = h / prop;
                    }
                    final area = Size(w, h);
                    return InteractiveViewer(
                      transformationController: zoom,
                      maxScale: 8,
                      child: Center(
                        child: GestureDetector(
                          onTapUp: (d) => tocar(d.localPosition, area),
                          child: SizedBox(
                            width: w,
                            height: h,
                            child: Stack(fit: StackFit.expand, children: [
                              SemEscurecer(child: Image.memory(b, fit: BoxFit.fill, gaplessPlayback: true)),
                              CustomPaint(painter: PintorMarcas(marcas)),
                            ]),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    IconButton.outlined(
                      tooltip: 'Outra foto',
                      iconSize: 28,
                      onPressed: () => escolher(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                    ),
                    if (iaDisponivel) ...[
                      const SizedBox(width: 8),
                      PopupMenuButton<double>(
                        tooltip: 'Contar automático',
                        onSelected: automatico,
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 0.3, child: Text('Contar automático')),
                          PopupMenuItem(value: 0.15, child: Text('Achar mais (pode errar mais)')),
                          PopupMenuItem(value: 0.5, child: Text('Só os mais certos')),
                        ],
                        child: Container(
                          height: 52,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: Cores.oliva.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(26),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(versaoSimples ? Icons.lock_outline : Icons.auto_awesome, color: Cores.olivaEscuro),
                            const SizedBox(width: 6),
                            const Text('Automático', style: TextStyle(color: Cores.olivaEscuro, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 52), backgroundColor: Cores.azul),
                        onPressed: marcas.isEmpty
                            ? null
                            : () => Navigator.pop<ResultadoContagem>(
                                context,
                                (
                                  total: marcas.length,
                                  metodo: marcas.any((m) => m.auto) ? metodoFotoAuto : metodoFoto,
                                )),
                        icon: const Icon(Icons.check),
                        label: Text('Usar ${marcas.length}'),
                      ),
                    ),
                  ]),
                ),
              ]),
      ),
    );
  }
}

/// Desenha os pontos numerados sobre a foto (verde = tocado, azul = automático).
class PintorMarcas extends CustomPainter {
  PintorMarcas(this.marcas);
  final List<Marca> marcas;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (size.shortestSide / 55).clamp(5.0, 14.0);
    final borda = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = r / 4;
    for (var i = 0; i < marcas.length; i++) {
      final m = marcas[i];
      final c = Offset(m.x * size.width, m.y * size.height);
      canvas.drawCircle(c, r, Paint()..color = (m.auto ? Cores.azul : Cores.sucesso).withValues(alpha: 0.85));
      canvas.drawCircle(c, r, borda);
      final tp = TextPainter(
        text: TextSpan(
            text: '${i + 1}', style: TextStyle(color: Colors.white, fontSize: r * (i >= 99 ? 0.75 : 1.0), fontWeight: FontWeight.bold)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(PintorMarcas old) => true;
}

// ======================= Vídeo da porteira =======================

class ContagemVideoPage extends StatefulWidget {
  const ContagemVideoPage({super.key, this.esperado});
  final int? esperado;

  @override
  State<ContagemVideoPage> createState() => _ContagemVideoPageState();
}

class _ContagemVideoPageState extends State<ContagemVideoPage> {
  String? url;
  Uint8List? quadro;
  Size? tamanho;
  double duracao = 0;
  // Linha da porteira (frações do quadro): A e B. A seta aponta para o lado de "entrar".
  Offset a = const Offset(0.5, 0.1), b = const Offset(0.5, 0.9);
  bool proximoA = true;
  int fps = 4;
  // Resultado
  List<Passagem>? passagens;
  final tiradas = <int>{};
  int ajuste = 0;

  Future<void> escolher(ImageSource origem) async {
    final f = await ImagePicker().pickVideo(source: origem);
    if (f == null || !mounted) return;
    try {
      final v = await abrirVideo(f.path);
      if (!mounted) return;
      setState(() {
        url = f.path;
        quadro = Uint8List.fromList(v.quadro);
        tamanho = Size(v.largura, v.altura);
        duracao = v.duracao;
        passagens = null;
        tiradas.clear();
        ajuste = 0;
      });
    } catch (e) {
      if (mounted) avisar(context, '$e');
    }
  }

  void tocarLinha(Offset local, Size area) {
    final p = Offset((local.dx / area.width).clamp(0.0, 1.0), (local.dy / area.height).clamp(0.0, 1.0));
    setState(() {
      if (proximoA) {
        a = p;
      } else {
        b = p;
      }
      proximoA = !proximoA;
    });
  }

  Future<void> contar() async {
    final u = url;
    if (u == null) return;
    if ((b - a).distance < 0.05) return avisar(context, 'Desenhe a linha da porteira: toque nas duas pontas dela.');
    final progresso = ValueNotifier<(String, double)>(('Preparando', 0));
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Contando no vídeo'),
        content: ValueListenableBuilder<(String, double)>(
          valueListenable: progresso,
          builder: (_, v, _) => Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(value: v.$2 > 0 ? v.$2 : null),
            gap,
            Text(v.$1, textAlign: TextAlign.center),
            gap,
            const Text('Deixe a tela ligada. Leva alguns minutos para cada minuto de vídeo.',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
          ]),
        ),
        actions: const [TextButton(onPressed: pararVideo, child: Text('Parar'))],
      ),
    );
    try {
      final r = await contarNoVideo(u, [a.dx, a.dy, b.dx, b.dy], fps: fps, aviso: (t, p) => progresso.value = (t, p));
      if (!mounted) return;
      Navigator.pop(context);
      setState(() {
        passagens = r.passagens;
        tiradas.clear();
        ajuste = 0;
      });
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      if ('$e' != 'parado') avisar(context, '$e');
    } finally {
      progresso.dispose();
    }
  }

  Widget _desenhoLinha(Uint8List img, Size t) => LayoutBuilder(builder: (context, c) {
        final prop = t.height / t.width;
        var w = c.maxWidth, h = w * prop;
        if (h > c.maxHeight) {
          h = c.maxHeight;
          w = h / prop;
        }
        final area = Size(w, h);
        return Center(
          child: GestureDetector(
            onTapUp: (d) => tocarLinha(d.localPosition, area),
            child: SizedBox(
              width: w,
              height: h,
              child: Stack(fit: StackFit.expand, children: [
                SemEscurecer(child: Image.memory(img, fit: BoxFit.fill, gaplessPlayback: true)),
                CustomPaint(painter: PintorPorteira(a, b)),
              ]),
            ),
          ),
        );
      });

  @override
  Widget build(BuildContext context) {
    final img = quadro, t = tamanho, ps = passagens;
    return Scaffold(
      appBar: AppBar(title: const Text('Contar no vídeo')),
      body: SafeArea(
        child: img == null || t == null
            ? ListView(padding: const EdgeInsets.all(16), children: [
                const Text(
                  'Filme o lote passando pela porteira com o drone parado no alto (de 15 a 30 m, olhando para baixo) '
                  'ou com o celular firme num ponto alto. Gado em fila e sem poeira dá o melhor resultado.\n\n'
                  'Depois você desenha a linha da porteira e o app conta quem atravessou. '
                  'Tudo roda no próprio aparelho: o vídeo não sai do celular.',
                  style: TextStyle(fontSize: 16),
                ),
                gap,
                FilledButton.icon(
                    onPressed: () => escolher(ImageSource.gallery),
                    icon: const Icon(Icons.video_library_outlined),
                    label: const Text('Escolher o vídeo')),
                gap,
                OutlinedButton.icon(
                    onPressed: () => escolher(ImageSource.camera),
                    icon: const Icon(Icons.videocam_outlined),
                    label: const Text('Filmar agora')),
              ])
            : ps == null
                ? Column(children: [
                    Container(
                      width: double.infinity,
                      color: Cores.olivaEscuro,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Text(
                        'Toque nas duas pontas da porteira (${proximoA ? 'ponta A' : 'ponta B'}). '
                        'A seta amarela mostra o sentido de entrada. Vídeo de ${minutoSegundo(duracao)}.',
                        style: const TextStyle(color: Colors.white, fontSize: 15),
                      ),
                    ),
                    Expanded(child: _desenhoLinha(img, t)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: Row(children: [
                        Expanded(
                          child: SegmentedButton<int>(
                            segments: const [
                              ButtonSegment(value: 4, label: Text('Andando')),
                              ButtonSegment(value: 8, label: Text('Correndo')),
                            ],
                            selected: {fps},
                            onSelectionChanged: (v) => setState(() => fps = v.first),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          tooltip: 'Inverter o sentido',
                          onPressed: () => setState(() {
                            final x = a;
                            a = b;
                            b = x;
                          }),
                          icon: const Icon(Icons.swap_horiz),
                        ),
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        IconButton.outlined(
                          tooltip: 'Outro vídeo',
                          iconSize: 28,
                          onPressed: () => escolher(ImageSource.gallery),
                          icon: const Icon(Icons.video_library_outlined),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                            onPressed: contar,
                            icon: const Icon(Icons.auto_awesome),
                            label: const Text('Contar quem passou'),
                          ),
                        ),
                      ]),
                    ),
                  ])
                : _resultado(ps),
      ),
    );
  }

  Widget _resultado(List<Passagem> ps) {
    final total = saldoVideo(ps, tiradas, ajuste);
    final entradas = [for (var i = 0; i < ps.length; i++) if (!tiradas.contains(i) && ps[i].sentido > 0) i].length;
    final voltas = [for (var i = 0; i < ps.length; i++) if (!tiradas.contains(i) && ps[i].sentido < 0) i].length;
    return Column(children: [
      Container(
        width: double.infinity,
        color: Cores.olivaEscuro,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          '$total ${total == 1 ? 'cabeça' : 'cabeças'} · ${comparacaoSaldo(total, widget.esperado)}\n'
          'Entraram $entradas${voltas > 0 ? ', voltaram $voltas' : ''}${ajuste != 0 ? ', ajuste ${ajuste > 0 ? '+' : ''}$ajuste' : ''}.',
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Text('Confira cada passagem. Toque na foto que não é animal (ou repetida) para tirar.',
            style: TextStyle(color: Colors.black54)),
      ),
      Expanded(
        child: ps.isEmpty
            ? const Center(
                child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Nenhum animal atravessou a linha. Confira se a linha está sobre a porteira, '
                    'ou use o ajuste abaixo.', textAlign: TextAlign.center),
              ))
            : GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 120, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 0.8),
                itemCount: ps.length,
                itemBuilder: (_, i) {
                  final p = ps[i], fora = tiradas.contains(i);
                  return InkWell(
                    onTap: () => setState(() => fora ? tiradas.remove(i) : tiradas.add(i)),
                    child: Opacity(
                      opacity: fora ? 0.35 : 1,
                      child: Column(children: [
                        Expanded(
                          child: Stack(fit: StackFit.expand, children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: p.foto == null
                                  ? const ColoredBox(color: Colors.black12)
                                  : SemEscurecer(child: Image.memory(Uint8List.fromList(p.foto!), fit: BoxFit.cover)),
                            ),
                            if (fora) const Center(child: Icon(Icons.close, color: Cores.alerta, size: 48)),
                          ]),
                        ),
                        Text('${i + 1}. ${p.sentido > 0 ? 'entrou' : 'voltou'} ${minutoSegundo(p.segundo)}',
                            style: TextStyle(
                                fontSize: 13, color: p.sentido > 0 ? Cores.sucesso : Cores.alerta, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  );
                },
              ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          const Text('Ajuste à mão', style: TextStyle(fontSize: 16)),
          const Spacer(),
          IconButton.outlined(onPressed: () => setState(() => ajuste--), icon: const Icon(Icons.remove)),
          SizedBox(
              width: 48,
              child: Text('${ajuste > 0 ? '+' : ''}$ajuste',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          IconButton.outlined(onPressed: () => setState(() => ajuste++), icon: const Icon(Icons.add)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: () => setState(() => passagens = null),
            child: const Text('Mudar a linha'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 52), backgroundColor: Cores.azul),
              onPressed: () => Navigator.pop<ResultadoContagem>(context, (total: total, metodo: metodoVideo)),
              icon: const Icon(Icons.check),
              label: Text('Usar $total'),
            ),
          ),
        ]),
      ),
    ]);
  }
}

/// Linha da porteira sobre o quadro do vídeo, com a seta do sentido de entrada.
class PintorPorteira extends CustomPainter {
  PintorPorteira(this.a, this.b);
  final Offset a, b;

  @override
  void paint(Canvas canvas, Size size) {
    final pa = Offset(a.dx * size.width, a.dy * size.height), pb = Offset(b.dx * size.width, b.dy * size.height);
    canvas.drawLine(pa, pb, Paint()
      ..color = Colors.black54
      ..strokeWidth = 8);
    canvas.drawLine(pa, pb, Paint()
      ..color = Cores.laranja
      ..strokeWidth = 4);
    for (final (p, nome) in [(pa, 'A'), (pb, 'B')]) {
      canvas.drawCircle(p, 13, Paint()..color = Cores.azul);
      final tp = TextPainter(
          text: TextSpan(text: nome, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          textDirection: TextDirection.ltr)
        ..layout();
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
    // Seta no meio, para o lado de "entrar": direção (dy, -dx) da linha A→B.
    final d = pb - pa;
    if (d.distance < 1) return;
    final n = Offset(d.dy, -d.dx) / d.distance;
    final meio = (pa + pb) / 2, ponta = meio + n * 44;
    final seta = Paint()
      ..color = Cores.laranja
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(meio, ponta, seta);
    final lado = Offset(-n.dy, n.dx);
    canvas.drawLine(ponta, ponta - n * 14 + lado * 10, seta);
    canvas.drawLine(ponta, ponta - n * 14 - lado * 10, seta);
  }

  @override
  bool shouldRepaint(PintorPorteira old) => old.a != a || old.b != b;
}
