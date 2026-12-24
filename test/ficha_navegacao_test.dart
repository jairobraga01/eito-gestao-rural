import 'package:eito_gestao_rural/dados/cadastro_animal.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/telas/animais.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  Future<int> animal(String brinco, {String status = 'Ativo'}) =>
      Db.inserir('animais', {'propriedade_id': Db.pid, 'status': status, 'sexo': 'F', 'brinco': brinco, 'categoria': 'Vaca'});

  test('anterior e próxima seguem o número do brinco, só entre os ativos', () async {
    final v10 = await animal('10');
    final v01 = await animal('01');
    final v02 = await animal('02');
    final vendida = await animal('03', status: 'Vendido');
    await pumpEventQueue();

    final p = await vizinhosDoAnimal(Db.registro('animais', v01)!);
    expect(p.anterior, isNull);
    expect(p.proxima!['id'], v02);
    expect((p.posicao, p.total), (1, 3));

    final m = await vizinhosDoAnimal(Db.registro('animais', v02)!);
    expect(m.anterior!['id'], v01);
    expect(m.proxima!['id'], v10);

    final u = await vizinhosDoAnimal(Db.registro('animais', v10)!);
    expect(u.proxima, isNull);

    // Fora do rebanho: navega entre todos (ativos primeiro).
    final f = await vizinhosDoAnimal(Db.registro('animais', vendida)!);
    expect(f.anterior!['id'], v10);
    expect(f.total, 4);
  });

  testWidgets('ficha: tocar em "02 >" abre a vaca 02', (tester) async {
    late int v01;
    await tester.runAsync(() async {
      v01 = await animal('01');
      await animal('02');
      await pumpEventQueue();
    });
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    await tester.pumpWidget(MaterialApp(home: FichaAnimalPage(v01)));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('01')), findsOneWidget);
    expect(find.text('1 de 2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ficha-proxima')));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('02')), findsOneWidget);
    expect(find.text('2 de 2'), findsOneWidget);
  });

  testWidgets('ficha: tocar no dado altera ali mesmo', (tester) async {
    late int v01;
    await tester.runAsync(() async {
      v01 = await animal('01');
      await pumpEventQueue();
    });
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    Future<void> esperar() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
    }

    await tester.pumpWidget(MaterialApp(home: FichaAnimalPage(v01)));
    await esperar();
    // Marca a fogo fica em "Mais dados do animal", fechado no começo.
    await tester.tap(find.text('Mais dados do animal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marca a fogo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'J2');
    await tester.tap(find.text('Salvar'));
    await tester.pump();
    await esperar();
    expect(Db.registro('animais', v01)!['marca'], 'J2');
    await tester.pump(const Duration(seconds: 1)); // quadro termina de fechar
    expect(find.text('J2'), findsOneWidget);
  });

  Future<void> esperar(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
  }

  Finder titulo(String t) => find.descendant(of: find.byType(AppBar), matching: find.text(t));

  test('próxima segue a lista filtrada de onde a ficha foi aberta', () async {
    final a = await animal('05');
    await animal('06');
    final c = await animal('20');
    await pumpEventQueue();
    final v = await vizinhosDoAnimal(Db.registro('animais', a)!, ordem: [a, c]);
    expect(v.proxima!['id'], c);
    expect(v.total, 2);
  });

  testWidgets('pular para um brinco, deslizar e DG e seguir', (tester) async {
    late int v01, v35;
    await tester.runAsync(() async {
      v01 = await animal('01');
      await animal('02');
      v35 = await animal('35');
      await Db.inserir('reproducoes', {'femea_id': v01, 'data': '2026-10-01', 'tipo': 'IATF'});
      await pumpEventQueue();
    });
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    await tester.pumpWidget(MaterialApp(home: FichaAnimalPage(v01)));
    await esperar(tester);

    // Pular para a 35 pelo título.
    await tester.tap(find.byKey(const Key('ficha-titulo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ir para outro brinco'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '35');
    await tester.tap(find.text('Abrir'));
    await esperar(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(titulo('35'), findsOneWidget);
    expect(v35, isNonZero);

    // Deslizar para a direita volta para a 02.
    await tester.fling(find.byType(ListView), const Offset(400, 0), 1500);
    await esperar(tester);
    expect(titulo('02'), findsOneWidget);
    await tester.fling(find.byType(ListView), const Offset(400, 0), 1500);
    await esperar(tester);
    expect(titulo('01'), findsOneWidget);

    // DG e seguir: grava prenhe e abre a 02.
    await tester.tap(find.byKey(const Key('seguir-dg')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prenhe'));
    await esperar(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(Db.registros('reproducoes').single['diagnostico'], 'Prenhe');
    expect(titulo('02'), findsOneWidget);
  });

  testWidgets('seções abrem e fecham', (tester) async {
    late int v;
    await tester.runAsync(() async {
      v = await animal('01');
      await pumpEventQueue();
    });
    await tester.binding.setSurfaceSize(const Size(800, 3000));
    await tester.pumpWidget(MaterialApp(home: FichaAnimalPage(v)));
    await esperar(tester);
    expect(find.text('Sem pesagens.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('secao-Pesagens')));
    await tester.pump();
    expect(find.text('Sem pesagens.'), findsNothing);
    await tester.tap(find.byKey(const Key('secao-Pesagens')));
    await tester.pump();
    expect(find.text('Sem pesagens.'), findsOneWidget);
  });

  test('brinco e chip novos guardam o antigo ligado ao novo, com o motivo', () async {
    final v = await Db.inserir('animais', {'propriedade_id': Db.pid, 'status': 'Ativo', 'sexo': 'F', 'brinco': '07', 'rfid': '076000000000111'});
    await pumpEventQueue();
    var a = Db.registro('animais', v)!;
    final l1 = trocaDeBrinco(a, '120', '2026-12-07', motivo: 'Perdido')!;
    final l2 = trocaDeChip({...a, 'brincos_antigos': l1}, '076000000000222', '2026-12-07', motivo: 'Quebrado')!;
    await Db.atualizar('animais', v, {'brinco': '120', 'rfid': '076000000000222', 'brincos_antigos': l2});
    await pumpEventQueue();
    a = Db.registro('animais', v)!;
    expect(brincosAntigos(a).map(textoBrincoAntigo).toList(), [
      '07 → 120 (perdido em 07/12/2026)',
      'Chip 076000000000111 → 076000000000222 (quebrado em 07/12/2026)',
    ]);
    // O brinco antigo e o chip antigo continuam achando o animal.
    expect((await Db.buscarPorCodigo('7'))!['id'], v);
    expect((await Db.buscarPorCodigo('076000000000111'))!['id'], v);
  });

  testWidgets('botão Brinco novo troca e guarda o antigo', (tester) async {
    late int v;
    await tester.runAsync(() async {
      v = await animal('07');
      await pumpEventQueue();
    });
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    await tester.pumpWidget(MaterialApp(home: FichaAnimalPage(v)));
    await esperar(tester);
    await tester.tap(find.byKey(const Key('ficha-titulo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Brinco novo (perdeu o anterior)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('brinco-novo-numero')), '120');
    await tester.tap(find.text('Salvar'));
    await esperar(tester);
    await tester.pump(const Duration(seconds: 1));
    final a = Db.registro('animais', v)!;
    expect(a['brinco'], '120');
    expect(textoBrincoAntigo(brincosAntigos(a).single), startsWith('07 → 120 (perdido em'));
    expect(titulo('120'), findsOneWidget);
  });
}
