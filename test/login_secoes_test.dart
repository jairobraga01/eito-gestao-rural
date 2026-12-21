import 'package:eito_gestao_rural/dados/indicacoes.dart';
import 'package:eito_gestao_rural/dados/planos.dart';
import 'package:eito_gestao_rural/telas/login_secoes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('calculadora indica o plano pelo número de cabeças', () {
    expect(planoSugerido(1), PlanoEito.simplesPro);
    expect(planoSugerido(100), PlanoEito.simplesPro);
    expect(planoSugerido(101), PlanoEito.media);
    expect(planoSugerido(300), PlanoEito.media);
    expect(planoSugerido(301), PlanoEito.plus);
  });

  test('link de indicação traz o código', () {
    expect(linkIndicacao('pequeno'), 'https://eitogestao.com.br/?indicacao=pequeno');
    expect(Uri.parse(linkIndicacao('pequeno')).queryParameters['indicacao'], 'pequeno');
  });
}
