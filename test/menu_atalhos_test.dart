import 'package:eito_gestao_rural/telas/base.dart';
import 'package:eito_gestao_rural/telas/menu_extras.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Rebanho do menu é a soma das suas partes, na mesma ordem', () {
    final rebanho = gruposMenu.firstWhere((g) => g.$1 == 'Rebanho').$3;
    expect(rebanho, [for (final s in subgruposRebanho) ...s.$2]);
  });

  test('Entrada e Saídas ficam dentro de Rebanho e o menu tem 16 grupos', () {
    expect(gruposMenu.length, 16);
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

  test('organizar o menu: ordem escolhida, novos no lugar padrão e escondidos fora', () {
    final g = gruposOrdenados(ordem: [OrdemMenu.nomeAtual('Despesas'), 'Clima'], escondidos: {'Nutrição'});
    expect(g.take(2).map((x) => x.$1), ['Despesas e Pagamentos', 'Clima']);
    expect(g.map((x) => x.$1), isNot(contains('Nutrição')));
    expect(g.length, gruposMenu.length - 1);
    expect(gruposOrdenados(ordem: const [], escondidos: const {}).map((x) => x.$1), [for (final x in gruposMenu) x.$1]);
  });
}
