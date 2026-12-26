import 'dart:io';

import 'package:eito_gestao_rural/dados/balanco_rebanho.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/itr.dart';
import 'package:eito_gestao_rural/telas/itr.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  final tabela = TabelaItr.ler(File('assets/dados/itr_municipios.txt').readAsStringSync());

  test('alíquota pela tabela da Lei 9.393', () {
    expect(aliquotaItr(40, 90), 0.03);
    expect(aliquotaItr(300, 70), 0.60);
    expect(aliquotaItr(300, 20), 3.30);
    expect(aliquotaItr(8000, 50), 12.00);
  });

  test('abaixo do limite da região o pasto conta inteiro e a benfeitoria sai da conta', () {
    final s = simularItr(
        areaTotal: 74.9, preservada: 33.3, benfeitoria: 2, pastagem: 39.6, cabecas: 0, vtnTotal: 74.9 * 8050);
    expect(s.areaTributavel, closeTo(41.6, 0.001));
    expect(s.areaAproveitavel, closeTo(39.6, 0.001));
    expect(s.gu, closeTo(100, 0.01));
    expect(s.aliquota, 0.07);
    expect(s.imposto, closeTo(41.6 * 8050 * 0.0007, 0.01));
  });

  test('bate com o programa da Receita: terra nua total × área tributável ÷ área total', () {
    // Declaração de 2026: 74,9 ha, 33,3 não tributáveis, 1,0 de benfeitorias, 40,6 usados.
    final s = simularItr(areaTotal: 74.9, preservada: 33.3, benfeitoria: 1, pastagem: 40.6, vtnTotal: 734205.65);
    expect(s.gu, closeTo(100, 0.01));
    expect(s.vtnTributavel, closeTo(407777.81, 0.01));
    expect(s.imposto, closeTo(285.44, 0.005));
  });

  test('com lotação mínima, o gado mede o pasto usado', () {
    // 60 cabeças a 0,5 por ha = 120 ha usados de 240: GU 50%.
    final s = simularItr(areaTotal: 300, preservada: 60, pastagem: 200, cabecas: 60, lotacaoMinima: 0.5, vtnTotal: 3000000);
    expect(s.gu, closeTo(50, 0.01));
    expect(s.aliquota, 2.30);
    expect(s.imposto, closeTo(55200, 0.01));
    expect(s.cabecasPara80, 97); // 96 dá 80% certo; precisa passar
    expect(s.impostoCom80, closeTo(2400, 0.01));
    final c = simularItr(areaTotal: 300, preservada: 60, pastagem: 200, cabecas: 97, lotacaoMinima: 0.5, vtnTotal: 3000000);
    expect(c.imposto, closeTo(2400, 0.01));
    // Sem pasto que chegue, mais gado não resolve.
    expect(simularItr(areaTotal: 300, preservada: 60, pastagem: 100, cabecas: 10, lotacaoMinima: 0.5, vtnTotal: 1).cabecasPara80, isNull);
  });

  test('sem área aproveitável vale a menor alíquota; imposto mínimo de R\$ 10', () {
    expect(simularItr(areaTotal: 100, preservada: 100, pastagem: 0, vtnTotal: 0).gu, 100);
    expect(simularItr(areaTotal: 10, preservada: 0, pastagem: 10, vtnTotal: 1000).imposto, 10);
  });

  test('quotas: até 4, nenhuma abaixo de R\$ 50', () {
    expect([10.0, 99.99, 100.0, 160.0, 199.0, 200.0, 5000.0].map(quotasItr), [1, 1, 2, 3, 3, 4, 4]);
  });

  test('depois do prazo, a simulação é a do ano que vem', () {
    expect(exercicioItr('2026-09-30'), 2026);
    expect(exercicioItr('2026-12-26'), 2027);
  });

  test('tabela: região, lotação mínima e VTN; sem valor no ano, vale o anterior', () {
    expect(tabela.ano, 2026);
    expect(tabela.municipios.length, greaterThan(5500));
    final g = tabela.achar('TO;Guaraí')!;
    expect((g.regiao, g.lotacao, g.valor(aptidaoPastagem)), (RegiaoItr.secas, 0.25, 8050.0));
    expect(g.doAnoAnterior(aptidaoPastagem), isFalse);
    final p = tabela.achar('TO;Pau d’Arco')!; // não mandou em 2026
    expect((p.valor(aptidaoPastagem), p.doAnoAnterior(aptidaoPastagem)), (6117.43, true));
    expect(tabela.achar('MG;Paracatu')!.valor(5), 7046.16); // erro de digitação no PDF
    expect(tabela.procurar('guarai', uf: 'TO').first.nome, 'Guaraí');
  });

  test('média de cabeças do ano: soma do fim de cada mês dividida por 12', () async {
    await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '1', 'sexo': 'F', 'status': 'Ativo', 'nascimento': '2020-01-01'});
    await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '2', 'sexo': 'F', 'status': 'Ativo', 'nascimento': '2026-07-10'});
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(mediaCabecasAno(2026, '2026-12-26'), closeTo(1.5, 0.001)); // 12 meses + 6 meses
  });

  testWidgets('escolher o município mostra o imposto e a escolha fica salva', (t) async {
    t.view.physicalSize = const Size(700, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await Db.salvarPropriedade({
        'nome': 'Boa Vista', 'uf': 'TO', 'area_pastagem': 39.6, 'area_benfeitoria': 2.0, 'area_app': 33.3, 'area_agricultura': 0.0,
      });
      await t.pumpWidget(const MaterialApp(home: SimuladorItrPage()));
      await tabelaItr();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await t.pumpAndSettle();
    expect(find.text('Escolha o município para ver o imposto.'), findsOneWidget);
    await t.tap(find.byKey(const Key('itr-municipio')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('itr-busca')), 'guarai');
    await t.pumpAndSettle();
    await t.tap(find.text('Guaraí (TO)'));
    await t.pumpAndSettle();
    String valor() => t.widget<Text>(find.byKey(const Key('itr-valor'))).data!;
    expect(valor(), 'R\$ 193,63'); // (41,6 × 8.050 + 33,3 × 4.900) × 41,6 ÷ 74,9 × 0,07%
    expect(find.textContaining('O gado não entra na sua conta'), findsOneWidget);
    // Cada área com o seu valor: 30 de pasto a 8.050, 9,6 de lavoura a 8.800, 2 de casas a 8.050 e 33,3 de APP a 4.900.
    await t.enterText(find.widgetWithText(TextField, 'Pastagem usada pelo gado'), '30');
    await t.enterText(find.widgetWithText(TextField, 'Lavoura'), '9,6');
    await t.pumpAndSettle();
    String soma() => t.widget<Text>(find.byKey(const Key('itr-soma'))).data!;
    expect(soma(), 'R\$ 505.250,00');
    expect(valor(), 'R\$ 196,43');
    // Sobrou área: entra na soma como terra sem uso, a 6.400.
    await t.enterText(find.widgetWithText(TextField, 'Lavoura'), '');
    await t.pumpAndSettle();
    expect(soma(), 'R\$ 482.210,00');
    // Pasto natural no lugar do plantado.
    await t.tap(find.byKey(const Key('itr-tipo-pastagem-TO;Guaraí-3')));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Pastagem natural').last);
    await t.pumpAndSettle();
    expect(soma(), 'R\$ 432.710,00');
    await t.runAsync(() async {
      await t.tap(find.text('SALVAR A SIMULAÇÃO'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await t.pumpAndSettle();
    expect(itrSalvo()['municipio'], 'TO;Guaraí');
    expect((itrSalvo()['terra'] as Map)['pastagem'], {'tipo': 4, 'valor': 6400.0});
    // Área pequena de quem só tem este imóvel: imune.
    await t.enterText(find.widgetWithText(TextField, 'Área total'), '45');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('itr-gleba')));
    await t.pumpAndSettle();
    expect(valor(), 'Não paga ITR');
    await t.pump(const Duration(seconds: 10));
  });
}
