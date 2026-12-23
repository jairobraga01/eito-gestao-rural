import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/proteinado.dart' show registrarCotacao;
import 'package:eito_gestao_rural/dados/vendas_extras.dart';
import 'package:eito_gestao_rural/telas/entradas.dart';
import 'package:eito_gestao_rural/telas/vendas.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  test('quebra de peso: fazenda contra balança', () {
    final q = quebraDePeso([
      {'ultimo_peso': 500},
      {'ultimo_peso': 500},
    ], 950)!;
    expect(q.fazenda, 1000);
    expect(q.pct, closeTo(5, 0.001));
    expect(quebraDePeso([{'ultimo_peso': 500}, {}], 950), isNull);
    expect(quebraDePeso([{'ultimo_peso': 500}], null), isNull);
  });

  test('arroba vendida comparada com a cotação lançada', () async {
    await registrarCotacao(data: '2026-12-01', valor: 300);
    await registrarCotacao(data: '2026-12-20', valor: 320);
    expect(cotacaoDaData('2026-12-22')!['valor'], 320);
    expect(cotacaoDaData('2026-12-10')!['valor'], 300);
    expect(cotacaoDaData('2026-11-30'), isNull);
    expect(cotacaoDaData('2027-02-01'), isNull, reason: 'cotação velha demais');
    expect(difCotacaoPct(336, cotacaoDaData('2026-12-22')), closeTo(5, 0.001));
  });

  test('resumo das vendas do ano por finalidade', () {
    final r = resumoPorFinalidade([
      {'tipo': 'Venda', 'data': '2026-03-01', 'finalidade': 'Abate', 'quantidade': 10, 'valor_total': 30000, 'peso_total': 5000, 'por_arroba': true, 'arrobas': 180, 'preco': 300},
      {'tipo': 'Venda', 'data': '2026-05-01', 'finalidade': 'Abate', 'quantidade': 10, 'valor_total': 33000, 'peso_total': 5400, 'por_arroba': true, 'arrobas': 200, 'preco': 320},
      {'tipo': 'Venda', 'data': '2026-06-01', 'finalidade': 'Recria', 'quantidade': 5, 'valor_total': 12000},
      {'tipo': 'Venda', 'data': '2026-07-01', 'quantidade': 2, 'valor_total': 5000},
      {'tipo': 'Venda', 'data': '2025-07-01', 'finalidade': 'Abate', 'quantidade': 9, 'valor_total': 1},
      {'tipo': 'Morte', 'data': '2026-07-01', 'quantidade': 1},
    ], 2026);
    expect([for (final g in r) g.nome], ['Para abate', 'Para recria', 'Sem finalidade']);
    expect(r[0].cabecas, 20);
    expect(r[0].valor, 63000);
    expect(r[0].pesoMedio, 520);
    expect(r[0].precoArroba, closeTo((180 * 300 + 200 * 320) / 380, 0.001));
    expect(r[1].pesoMedio, isNull);
    expect(r[2].vendas, 1);
  });

  test('pesagem de saída em cada animal, e sai junto ao excluir a venda', () async {
    final a = await Db.inserir('animais', {'propriedade_id': Db.pid, 'status': 'Ativo', 'sexo': 'M', 'brinco': '1'});
    final b = await Db.inserir('animais', {'propriedade_id': Db.pid, 'status': 'Ativo', 'sexo': 'M', 'brinco': '2'});
    final id = await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-12-22', 'peso_total': 900}, [a, b], pesagemDeSaida: true);
    await pumpEventQueue();
    final p = Db.registros('pesagens');
    expect([for (final x in p) x['peso']], [450, 450]);
    expect(p.every((x) => x['evento'] == 'Saída' && x['data'] == '2026-12-22'), isTrue);
    await Db.excluirSaida(id);
    await pumpEventQueue();
    expect(Db.registros('pesagens'), isEmpty);
    await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-12-22', 'peso_total': 900}, [a, b]);
    await pumpEventQueue();
    expect(Db.registros('pesagens'), isEmpty);
  });

  testWidgets('venda mostra a quebra de peso e oferece a pesagem de saída', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 2400));
    await tester.pumpWidget(const MaterialApp(
      home: SaidaFormPage(animais: [
        {'id': 1, 'brinco': '1', 'ultimo_peso': 500},
        {'id': 2, 'brinco': '2', 'ultimo_peso': 500},
      ], pesoInicial: 960),
    ));
    await tester.pump();
    expect(find.textContaining('quebra de 4'), findsOneWidget);
    expect(find.byKey(const Key('venda-pesagem-saida')), findsOneWidget);
    expect(find.textContaining('480'), findsWidgets);
  });

  testWidgets('compra tem o botão de ler o romaneio da balança', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 2400));
    await tester.pumpWidget(const MaterialApp(home: EntradaFormPage()));
    await tester.pump();
    expect(find.byKey(const Key('compra-ler-romaneio')), findsOneWidget);
    expect(find.text('Ler romaneio da balança (foto ou PDF)'), findsOneWidget);
  });
}
