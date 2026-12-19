import 'package:eito_gestao_rural/telas/base.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Rebanho do menu é a soma das suas partes, na mesma ordem', () {
    final rebanho = gruposMenu.firstWhere((g) => g.$1 == 'Rebanho').$3;
    expect(rebanho, [for (final s in subgruposRebanho) ...s.$2]);
  });

  test('Entrada e Saídas ficam dentro de Rebanho e o menu tem 10 grupos', () {
    expect(gruposMenu.length, 10);
    final rebanho = gruposMenu.firstWhere((g) => g.$1 == 'Rebanho').$3;
    expect(rebanho, containsAll([secEntradas, secNascimentos, secVendas, secRomaneio, secMortes, secOutrasSaidas]));
  });

  test('nenhuma seção aparece em dois grupos', () {
    final todas = [for (final g in gruposMenu) ...g.$3];
    expect(todas.toSet().length, todas.length);
  });

  test('busca do menu acha pela palavra do dia a dia, sem acento', () {
    expect(buscarNoMenu('vacina'), contains(secSanidade));
    expect(buscarNoMenu('GTA'), contains(secVendas));
    expect(buscarNoMenu('entradas'), containsAll([secEntradas, secNascimentos]));
    expect(buscarNoMenu('previsão'), contains(secClima));
    expect(buscarNoMenu('pluviometro'), [secChuva]);
    expect(buscarNoMenu('xyzw'), isEmpty);
    // Começo de palavra: "pes" acha Pesagem, mas não "despesa" (Contas).
    expect(buscarNoMenu('pes'), containsAll([secPesagem, secPesagemAvulsa]));
    expect(buscarNoMenu('pes'), isNot(contains(secContas)));
  });
}
