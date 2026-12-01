import 'package:eito_gestao_rural/dispositivos/leitura_serial.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('brinco eletrônico com espaço, traço ou prefixo', () {
    final l = LeituraSerial();
    expect(l.receber('982 000412345678'), '982000412345678');
    expect(l.receber('LA 982-000412345679\r'), '982000412345679');
    expect(l.receber(''), isNull);
  });

  test('peso só entra quando estabiliza e não repete', () {
    final l = LeituraSerial();
    expect(l.receber('US,GS,+00448.0kg'), isNull);
    expect(l.receber('ST,GS,+00450.0kg'), isNull);
    expect(l.receber('ST,GS,+00450.0kg'), '450');
    expect(l.receber('ST,GS,+00450.0kg'), isNull);
    // Balança vazia e outro animal com o mesmo peso: entrega de novo.
    expect(l.receber('ST,GS,+00000.0kg'), isNull);
    expect(l.receber('  450 kg'), isNull);
    expect(l.receber('  450 kg'), isNull);
    expect(l.receber('  450 kg'), '450');
    expect(l.receber('w0451.5'), isNull);
    expect(l.receber('w0451.5'), isNull);
    expect(l.receber('w0451.5'), '451.5');
  });
}
