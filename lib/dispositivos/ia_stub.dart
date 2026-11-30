import 'dart:typed_data';

/// Fora do navegador não há contagem automática.
bool get iaDisponivel => false;

Future<List<List<double>>> contarNaFoto(Uint8List bytes, {double minimo = 0.3, void Function(String, double)? aviso}) async =>
    throw 'Contagem automática indisponível neste aparelho.';
