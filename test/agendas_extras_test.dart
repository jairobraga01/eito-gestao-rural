import 'package:eito_gestao_rural/dados/agenda_sanitaria.dart';
import 'package:eito_gestao_rural/dados/agendas_extras.dart';
import 'package:eito_gestao_rural/dados/calendario_fiscal.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _espera() => Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  test('ITR: alíquota pela tabela da Lei 9.393 e simulação com o GU', () {
    expect(aliquotaItr(40, 90), 0.03);
    expect(aliquotaItr(300, 70), 0.60);
    expect(aliquotaItr(300, 20), 3.30);
    expect(aliquotaItr(8000, 50), 12.00);
    // 300 ha, 60 preservados, 200 de pasto, 60 UA a 0,5 UA/ha = 120 ha usados: GU 50%.
    final s = simularItr(areaTotal: 300, preservada: 60, pastagem: 200, cabecasUa: 60, lotacaoMinima: 0.5, vtnHa: 10000);
    expect(s.areaTributavel, 240);
    expect(s.gu, closeTo(50, 0.01));
    expect(s.aliquota, 2.30);
    expect(s.vtnTributavel, 2400000);
    expect(s.imposto, closeTo(55200, 0.01));
    expect(s.uaPara80, closeTo(96, 0.01));
    expect(s.impostoCom80, closeTo(2400, 0.01));
    // Imposto mínimo de R$ 10.
    expect(simularItr(areaTotal: 10, preservada: 0, pastagem: 10, cabecasUa: 20, lotacaoMinima: 0.5, vtnHa: 100).imposto, 10);
  });

  test('Funrural: venda x folha', () {
    final c = compararFunrural(1000000, 50000, hoje: '2027-06-01');
    expect(c.naVenda, closeTo(17600, 0.01)); // 1,76%
    expect(c.naFolha, closeTo(50000 * 0.23 + 2000, 0.01));
    expect(c.folhaCompensa, isTrue);
    expect(compararFunrural(100000, 200000, hoje: '2027-06-01').folhaCompensa, isFalse);
  });

  test('checklist se marca sozinho com os lançamentos e guarda quem marcou', () async {
    await Db.inserir('saidas', {'tipo': 'Venda', 'data': '2027-03-10', 'gta': '123', 'nota_fiscal': '55', 'quantidade': 10});
    await Db.inserir('entradas', {'tipo': 'Compra', 'data': '2027-03-12', 'gta': '456', 'quantidade': 5});
    await Db.inserir('saidas', {'tipo': 'Morte', 'data': '2027-03-15', 'causa': 'Raio', 'quantidade': 1});
    await Db.inserir('sanidade', {'data': '2027-03-02', 'produto': 'Vacina raiva', 'animal_id': 1});
    await _espera();
    expect(checklistAutomatico(2027, 3), containsAll(['gta', 'notas_venda']));
    expect(checklistAutomatico(2027, 3), isNot(contains('extrato')));
    expect(checklistAutomatico(2027, 3, agenda: agendaSanitariaDef), containsAll(['vacinas', 'mortes', 'gta', 'carencia']));
    expect(checklistAutomatico(2027, 4), isEmpty);
    // Venda sem nota: não marca.
    await Db.inserir('saidas', {'tipo': 'Venda', 'data': '2027-03-20', 'quantidade': 2});
    await _espera();
    expect(checklistAutomatico(2027, 3), isNot(contains('notas_venda')));
    expect(checklistAutomatico(2027, 3), isNot(contains('gta')));

    await marcarChecklist(2027, 3, 'extrato', true);
    await _espera();
    expect(checklistPor(2027)['03|extrato'], contains('·'));
    expect(faltamNoMes(2027, 3), itensDoMes(checklistMensal, 3).length - 1); // só o extrato, à mão
  });

  test('post pronto, fila do dia e datas do estado', () {
    final p = calendarioSanitario(2027).firstWhere((x) => x.titulo.startsWith('Vermífugo estratégico 1/3'));
    final post = postDoPrazo(p, '2027-05-01', agenda: agendaSanitariaDef);
    expect(post, contains('Faltam 9 dias'));
    expect(post, contains('agenda-sanitaria.html'));
    expect(itemFilaDoPrazo(p.titulo), 'vermifugo');
    expect(itemFilaDoPrazo('Vacina anual contra a raiva'), 'raiva');
    expect(itemFilaDoPrazo('Fim do prazo do Imposto de Renda'), isNull);
    expect(datasDoEstado('2027-06-15', 'GO'), ['2027-11-30', '2028-05-31', '2028-11-30']);
    expect(datasDoEstado('2027-06-15', 'XX'), isEmpty);
  });

  test('estoque antes do manejo avisa quando não há vermífugo', () async {
    await Db.inserir('animais', {'brinco': '1', 'status': 'Ativo', 'sexo': 'F'});
    await _espera();
    final f = estoqueParaManejos('2027-05-01');
    expect(f.any((x) => x.produto == 'Vermífugo'), isTrue);
    expect(textoFalta(f.first), contains('nada no estoque'));
  });

  test('PDF de fechamento traz vendas e checklist', () async {
    await Db.inserir('saidas', {'tipo': 'Venda', 'data': '2027-03-10', 'bruto': 50000, 'funrural': 880, 'quantidade': 10});
    await _espera();
    final h = htmlFechamento(2027, 3);
    expect(h, contains('Fechamento de março de 2027'));
    expect(h, contains('Vendas de gado (1)'));
    expect(h, contains('falta'));
  });
}
