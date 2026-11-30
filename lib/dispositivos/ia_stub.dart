import 'dart:typed_data';

import '../dados/contagem_gado.dart';

/// Fora do navegador não há contagem automática.
bool get iaDisponivel => false;

Future<List<List<double>>> contarNaFoto(Uint8List bytes, {double minimo = 0.3, void Function(String, double)? aviso}) async =>
    throw 'Contagem automática indisponível neste aparelho.';

Future<({double duracao, List<int> quadro, double largura, double altura})> abrirVideo(String url) async =>
    throw 'Contagem por vídeo indisponível neste aparelho.';

Future<({int ida, int volta, List<Passagem> passagens})> contarNoVideo(String url, List<double> linha,
        {int fps = 4, double minimo = 0.3, void Function(String, double)? aviso}) async =>
    throw 'Contagem por vídeo indisponível neste aparelho.';

void pararVideo() {}
