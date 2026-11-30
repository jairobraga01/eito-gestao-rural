import 'package:eito_gestao_rural/dados/contagem_gado.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fala vira passo do contador', () {
    expect(passoDaFala('mais cinco'), 5);
    expect(passoDaFala('3'), 3);
    expect(passoDaFala('menos dois'), -2);
    expect(passoDaFala('passou'), 1);
    expect(passoDaFala('mais um'), 1);
    expect(passoDaFala('vinte e três'), 23);
    expect(passoDaFala('bom dia'), isNull);
    expect(passoDaFala(''), isNull);
  });

  test('toque perto de uma marca tira a marca', () {
    const marcas = [Marca(0.1, 0.1), Marca(0.5, 0.5)];
    expect(marcaPerto(marcas, 0.51, 0.5, 0.03, 1), 1);
    expect(marcaPerto(marcas, 0.3, 0.3, 0.03, 1), -1);
  });

  test('comparação com o saldo do piquete', () {
    expect(comparacaoSaldo(10, 10), contains('Bateu'));
    expect(comparacaoSaldo(8, 10), contains('Faltam 2'));
    expect(comparacaoSaldo(12, 10), contains('Passou 2'));
    expect(comparacaoSaldo(5, null), 'Contou 5.');
  });

  test('saldo do vídeo depois da conferência', () {
    const ps = [Passagem(1, 1, null), Passagem(2, 1, null), Passagem(3, -1, null), Passagem(4, 1, null)];
    expect(saldoVideo(ps, {}, 0), 2);
    expect(saldoVideo(ps, {2}, 0), 3);
    expect(saldoVideo(ps, {0, 1, 3}, 0), 0);
    expect(saldoVideo(ps, {}, 2), 4);
    expect(minutoSegundo(65.4), '1:05');
  });
}
