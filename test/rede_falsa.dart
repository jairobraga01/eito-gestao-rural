import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A faixa de sincronia consulta a rede do aparelho, que não existe no teste:
/// responde no lugar dele. Sem isto o teste falha ou passa conforme a demora.
void redeFalsa([String estado = 'wifi']) {
  for (final (canal, resposta) in [('connectivity', [estado]), ('connectivity_status', null)]) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(MethodChannel('dev.fluttercommunity.plus/$canal'), (_) async => resposta);
  }
}
