import 'package:eito_gestao_rural/dados/confinamento.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/simulacao_confinamento.dart';
import 'package:eito_gestao_rural/tema.dart';
import 'package:eito_gestao_rural/telas/confinamento.dart';
import 'package:eito_gestao_rural/telas/simulacao_confinamento.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'rede_falsa.dart';

SimulacaoConfinamento sim({String nome = 'Lote', double magro = 300, double morte = 0, double arroba = 300}) => SimulacaoConfinamento(
      nome: nome, raca: 'Nelore', categoria: 'Macho inteiro', cabecas: 10, pesoEntrada: 400, precoMagro: magro, outrosCustos: 100,
      precoDigitado: 1, ms: 80, consumoPv: 2, custoFixoDia: 2, gmd: 1.5, metaPeso: 550, rendSaida: 54, arroba: arroba, mortePct: morte, //
    );

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  test('conta por cabeça', () {
    final s = sim();
    expect(s.dias, 100);
    expect(s.pesoSaida, closeTo(550, 1e-9));
    expect(s.valorMagro, closeTo(4000, 1e-9)); // 13,33 @ × 300
    expect(s.kgMsDia, closeTo(9.5, 1e-9)); // 2% de 475 kg
    expect(s.diaria, closeTo(13.875, 1e-9)); // 11,875 kg × R$ 1 + R$ 2
    expect(s.investimento, closeTo(5487.5, 1e-9));
    expect(s.receita, closeTo(5940, 1e-9)); // 19,8 @ × 300
    expect(s.lucro, closeTo(452.5, 1e-9));
    expect(s.lucroDoLote, closeTo(4525, 1e-9));
    expect(s.arrobaDeEmpate, closeTo(5487.5 / 19.8, 1e-9));
    expect(s.boi.custoArroba, closeTo(1387.5 / (19.8 - 400 / 30), 1e-9));
  });

  test('pagar o máximo no boi magro zera o lucro; morte reduz só a venda', () {
    final s = sim(morte: 2);
    expect(s.receita, closeTo(5940 * .98, 1e-9));
    expect(s.investimento, closeTo(5487.5, 1e-9));
    expect(sim(morte: 2, magro: s.magroMaximoArroba).lucro, closeTo(0, 1e-6));
    expect(sim(morte: 2, arroba: s.arrobaDeEmpate).lucro, closeTo(0, 1e-6));
  });

  test('rentabilidade ao mês é composta', () {
    expect(rentabilidadeMensal(121, 100, 60), closeTo(10, 1e-9));
    expect(rentabilidadeMensal(100, 0, 60), isNull);
  });

  test('sem dado essencial não há conta', () {
    expect(sim(magro: 0).completa, isFalse);
    expect(sim(morte: 100).completa, isFalse);
    expect(sim().completa, isTrue);
  });

  test('salvar, comparar, trocar e apagar', () async {
    await salvarSimulacao(sim(nome: 'Caro', magro: 330));
    await pumpEventQueue();
    final id = await salvarSimulacao(sim(nome: 'Bom'));
    await pumpEventQueue();
    expect([for (final s in simulacoesConfinamento()) s.nome], ['Bom', 'Caro']);
    expect(simulacoesConfinamento().first.lucro, closeTo(452.5, 1e-9));
    await salvarSimulacao(SimulacaoConfinamento.deReg({...sim(nome: 'Bom 2').paraReg(), 'id': id}));
    await pumpEventQueue();
    expect(simulacoesConfinamento().length, 2);
    await apagarSimulacao(id);
    await pumpEventQueue();
    expect(simulacoesConfinamento().single.nome, 'Caro');
  });

  test('o ciclo criado pela simulação chega à mesma margem', () async {
    final racao = await Db.inserir('insumos', {'propriedade_id': Db.pid, 'nome': 'Ração', 'kg_saco': 1, 'preco_saco': 1.0});
    await pumpEventQueue();
    final s = SimulacaoConfinamento.deReg({...sim().paraReg(), 'insumo_id': racao});
    final id = await Db.inserir('confinamentos',
        {...s.paraCiclo(), 'propriedade_id': Db.pid, 'data_entrada': '2026-10-01', 'arroba_venda': 300.0});
    await pumpEventQueue();
    final r = Ciclo(Db.registro('confinamentos', id)!).resultado('2026-10-01', naSaida: true);
    expect(r.dias, 100);
    expect(r.margem, closeTo(s.lucro, 5)); // o trato vai com uma casa
  });

  test('boi morto pesa na margem do curral', () async {
    final id = await Db.inserir('confinamentos', {
      'propriedade_id': Db.pid, 'nome': 'C', 'data_entrada': '2026-10-01', 'cabecas': 10, 'mortes': 1, 'peso_entrada': 400.0,
      'valor_compra': 3000.0, 'meta_dias': 100, 'arroba_venda': 300.0, //
    });
    await pumpEventQueue();
    final c = Ciclo(Db.registro('confinamentos', id)!);
    final r = c.resultado('2026-10-01', naSaida: true);
    expect(c.margemDoCurral(r), closeTo(r.margem! * 9 - 3000, 1e-6));
  });

  testWidgets('da tela do confinamento até o ciclo', (t) async {
    redeFalsa();
    t.view.physicalSize = const Size(420, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: temaEito(), home: const SimularConfinamentoPage()));
    await t.pumpAndSettle();
    expect(find.textContaining('Falta: peso de entrada'), findsOneWidget);
    Future<void> digitar(String campo, String v) => t.enterText(find.widgetWithText(TextField, campo), v);

    // Trocar a categoria muda o ganho que ninguém mexeu, e respeita o digitado.
    await digitar('Rend. saída', '54');
    await t.tap(find.text('Macho inteiro'));
    await t.pumpAndSettle();
    await t.tap(find.text('Novilha').last);
    await t.pumpAndSettle();
    expect(find.text('1,35'), findsOneWidget);
    expect(find.text('54'), findsOneWidget);

    await digitar('Peso de entrada *', '400');
    await digitar('Preço do boi magro *', '300');
    await digitar('Preço do quilo da dieta pronta *', '1');
    await digitar('Peso de saída *', '535');
    await digitar('Arroba de venda *', '320');
    await t.pumpAndSettle();
    expect(find.textContaining('Pague no máximo'), findsOneWidget);
    expect(find.textContaining('Lucro: '), findsOneWidget);
    await t.tap(find.text('Comprei: criar o ciclo'));
    await t.pumpAndSettle();
    expect(find.byType(CicloFormPage), findsOneWidget);
    expect(find.text('535'), findsWidgets);
  });
}
