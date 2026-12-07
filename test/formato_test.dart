import 'package:eito_gestao_rural/util/formato.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lê pesos nos formatos das balanças', () {
    expect(lerNumero('452,5'), 452.5);
    expect(lerNumero('452.5 kg'), 452.5);
    expect(lerNumero('ST,GS,+0452.5kg'), 452.5);
    expect(lerNumero('sem número'), isNull);
  });

  test('ponto de milhar no padrão brasileiro', () {
    expect(lerNumero('1.500'), 1500);
    expect(lerNumero('150.000'), 150000);
    expect(lerNumero('1.250.000'), 1250000);
    expect(lerNumero('1.250,5'), 1250.5);
    expect(lerNumero('452.5'), 452.5);
    expect(lerNumero('0.75'), 0.75);
    // Com letras ou sinal (auditoria 1.10).
    expect(lerNumero('1.250,5 kg'), 1250.5);
    expect(lerNumero('R\$ 1.500,00'), 1500);
    expect(lerNumero('1.050 kg'), 1050);
    expect(lerNumero('-1.500'), -1500);
  });

  test('separa peso de brinco eletrônico', () {
    expect(parecePeso('452,5'), isTrue);
    expect(parecePeso('982000123456789'), isFalse); // RFID de 15 dígitos
  });

  test('formata em padrão brasileiro', () {
    expect(pesoKg(380), '380 kg');
    expect(pesoKg(380.5), '380,5 kg');
    expect(dataBr(DateTime(2026, 3, 7)), '07/03/2026');
  });
}
