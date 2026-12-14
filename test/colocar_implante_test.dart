import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/iatf.dart';
import 'package:eito_gestao_rural/telas/colocar_implante.dart';
import 'package:eito_gestao_rural/telas/modo_inseminacao.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const etapas = [
  {'dia': 0, 'nome': 'Implante + benzoato de estradiol'},
  {'dia': 8, 'nome': 'Retirada do implante + PGF + eCG + cipionato'},
  {'dia': 10, 'nome': 'IATF'},
];

void main() {
  late int p;
  late List<int> vacas;

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    vacas = [
      for (final b in ['3', '10', '22', '40'])
        await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': b, 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca'}),
    ];
    p = await Db.salvarProtocolo(nome: 'D0-D8-D10', inicio: '2026-12-01', etapas: etapas, femeas: vacas.take(3).toList());
    await pumpEventQueue();
  });

  tearDown(Db.encerrar);

  Reg lote() => Db.registro('protocolos', p)!;

  test('D0 por vaca: implantada, não implantada, vaca nova no lote, ECC e desfazer', () async {
    expect(lotesDoD0('2026-12-01').single['id'], p);
    expect(lotesDoD0('2026-11-29').single['id'], p);
    expect(lotesDoD0('2026-12-05'), isEmpty);
    expect(vacasDoD0(lote()).$2, hasLength(3));

    expect(await lancarD0(p, vacas[0], 'Implantada', '2026-12-01', ecc: 3.0), isNull);
    await pumpEventQueue();
    expect(await lancarD0(p, vacas[1], 'Não implantada', '2026-12-01'), isNull);
    await pumpEventQueue();
    expect(await lancarD0(p, vacas[3], 'Implantada', '2026-12-01'), isNull); // não estava no lote
    await pumpEventQueue();
    final r = resultadoProtocolo(lote());
    expect([for (final v in r.implantadas) v.animal['brinco']], ['3', '22', '40']);
    expect(r.naoImplantadas.single.animal['brinco'], '10');
    expect(implantesDo(lote()).length, 3);
    expect(implantesDo(lote())[vacas[0]]!['ecc'], 3.0);
    expect(Db.registros('escores').single['ecc'], 3.0);
    expect([for (final a in vacasDoD0(lote()).$2) a['brinco']], ['22']);

    // Trocar a situação não repete o lançamento.
    expect(await lancarD0(p, vacas[1], 'Implantada', '2026-12-01'), isNull);
    await pumpEventQueue();
    expect(implantesDo(lote()).length, 3);
    expect(implantesDo(lote())[vacas[1]]!['status'], 'Implantada');

    await desfazerD0(p, vacas[0]);
    await pumpEventQueue();
    expect(implantesDo(lote()).containsKey(vacas[0]), isFalse);
    expect(vacasDoD0(lote()).$1, hasLength(4));
  });

  testWidgets('tela do D0: tocar no brinco, ECC e lançar', (t) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: ColocarImplantePage(loteId: p, data: '2026-12-01')));
    await t.pumpAndSettle();
    expect(find.text('Faltam 3 de 3'), findsOneWidget);
    await t.tap(find.widgetWithText(ActionChip, '10'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ChoiceChip, '2,5'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('d0-Implantada')));
    await t.tap(find.byKey(const Key('d0-Implantada')));
    await t.runAsync(pumpEventQueue);
    await t.pumpAndSettle();
    expect(implantesDo(lote())[vacas[1]]!['ecc'], 2.5);
    expect(find.text('Faltam 2 de 3'), findsOneWidget);
  });

  testWidgets('Modo Inseminação: atalhos de todas as fases e o D0 abre a tela do implante', (t) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: ModoInseminacao()));
    await t.pumpAndSettle();
    for (final f in ['D0', 'D8', 'IATF', 'DG', '2º DG', 'Vazias']) {
      expect(find.byKey(Key('fase-$f')), findsOneWidget);
    }
    await t.tap(find.byKey(const Key('fase-D0')));
    await t.pumpAndSettle();
    expect(find.byType(ColocarImplantePage), findsOneWidget);
  });
}
