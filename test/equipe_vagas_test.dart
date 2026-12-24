import 'package:eito_gestao_rural/dados/planos.dart';
import 'package:eito_gestao_rural/telas/equipe.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('vagas livres por plano', () {
    expect(vagasLivres(PlanoEito.media, {'peao': 1}), '1 gerente, 1 veterinário, 1 peão');
    expect(vagasLivres(PlanoEito.plus, {'peao': 3}), contains('7 peões'));
    expect(vagasLivres(PlanoEito.simplesPro, {'gerente': 1, 'peao': 1}), '');
    expect(vagasLivres(PlanoEito.livre, {'peao': 5}), isNull);
  });

  test('mensagens do WhatsApp trazem o endereço e o acesso', () {
    final login = textoAcessoLogin('Zé', 'ze.4821', senha: 'boi123');
    expect(login, allOf(contains('eitogestao.com.br'), contains('ze.4821'), contains('boi123')));
    expect(textoAcessoLogin('Zé', 'ze.4821'), contains('a que eu te passei'));
    expect(textoConvite('Ana', 'ana@ex.com'), allOf(contains('ana@ex.com'), contains('eitogestao.com.br')));
  });
}
