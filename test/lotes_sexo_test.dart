import 'package:eito_gestao_rural/telas/lotes.dart' show idadeDoLote, sexoDoLote;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lote de machos ou fêmeas: pelos animais, e o vazio pelo nome', () {
    final animais = [
      {'id': 1, 'lote_id': 1, 'sexo': 'F', 'status': 'Ativo'},
      {'id': 2, 'lote_id': 1, 'sexo': 'F', 'status': 'Ativo'},
      {'id': 3, 'lote_id': 1, 'sexo': 'M', 'status': 'Ativo'},
      {'id': 4, 'lote_id': 2, 'sexo': 'M', 'status': 'Ativo'},
      {'id': 5, 'lote_id': 2, 'sexo': 'F', 'status': 'Vendido'},
    ];
    expect(sexoDoLote({'id': 1, 'nome': 'TOUROS'}, animais), ('F', 1, 2));
    expect(sexoDoLote({'id': 2, 'nome': 'VACAS'}, animais), ('M', 1, 0));
    expect(sexoDoLote({'id': 9, 'nome': 'GARROTES'}, animais).$1, 'M');
    expect(sexoDoLote({'id': 9, 'nome': 'BEZERROS DESMAMADOS'}, animais).$1, 'M');
    expect(sexoDoLote({'id': 9, 'nome': 'BEZERRAS MAMANDO'}, animais).$1, 'F');
    expect(sexoDoLote({'id': 9, 'nome': 'VACAS SOLTEIRAS'}, animais).$1, 'F');
    expect(sexoDoLote({'id': 9, 'nome': 'Pasto 3'}, animais).$1, 'F');
  });

  test('lotes em ordem crescente de idade: pelos nascimentos ou pelo nome', () {
    const hoje = '2026-12-08';
    final animais = [
      {'id': 1, 'lote_id': 1, 'status': 'Ativo', 'nascimento': '2026-06-08'},
      {'id': 2, 'lote_id': 1, 'status': 'Ativo', 'nascimento': '2026-08-08'},
    ];
    expect(idadeDoLote({'id': 1, 'nome': 'VACAS'}, animais, hoje), closeTo(152, 1));
    final nomes = ['VACAS PARIDAS', 'VACAS PARIDAS (PRIMÍPARAS)', 'NOVILHAS', 'BEZERRAS DESMAMADAS', 'BEZERRAS MAMANDO'];
    final ordem = [...nomes]..sort((a, b) => idadeDoLote({'id': 9, 'nome': a}, animais, hoje)
        .compareTo(idadeDoLote({'id': 9, 'nome': b}, animais, hoje)));
    expect(ordem, nomes.reversed.toList());
    final machos = ['TOUROS', 'GARROTES', 'BEZERROS DESMAMADOS', 'BEZERROS MAMANDO'];
    expect([...machos]..sort((a, b) => idadeDoLote({'id': 9, 'nome': a}, animais, hoje)
        .compareTo(idadeDoLote({'id': 9, 'nome': b}, animais, hoje))), machos.reversed.toList());
  });
}
