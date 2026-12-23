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

  test('lista de brincos: faixa, vírgulas, zeros e limite', () {
    expect(brincosDaLista('101-104'), ['101', '102', '103', '104']);
    expect(brincosDaLista('101 a 103, 110'), ['101', '102', '103', '110']);
    expect(brincosDaLista('001-003'), ['001', '002', '003']);
    expect(brincosDaLista('A1-A3'), isNotEmpty); // "A1-A3" fica como está (prefixo só antes do primeiro número)
    expect(brincosDaLista('A-7\n8'), ['A-7', '8']);
    expect(brincosDaLista('120-101'), isNull);
    expect(brincosDaLista('1-501'), isNull);
  });

  Future<void> esperar(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
  }

  testWidgets('cadastrar vários de uma vez com os mesmos dados', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 3000));
    await tester.pumpWidget(const MaterialApp(home: AnimalFormPage()));
    await esperar(tester);
    await tester.tap(find.byKey(const Key('cadastro-varios')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('cadastro-brincos')), '201-203');
    await tester.pump();
    expect(find.text('Salvar 3 animais'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cadastro-salvar')));
    await esperar(tester);
    final novos = Db.registros('animais').toList();
    expect(novos.map((a) => a['brinco']).toSet(), {'201', '202', '203'});
    expect(novos.every((a) => a['sexo'] == 'F' && a['status'] == 'Ativo'), isTrue);
  });

  testWidgets('salvar e cadastrar outro igual mantém os dados e limpa o brinco', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 3000));
    await tester.pumpWidget(const MaterialApp(home: AnimalFormPage()));
    await esperar(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Brinco / identificação *'), '50');
    await tester.enterText(find.widgetWithText(TextField, 'Raça'), 'Nelore');
    await tester.tap(find.byKey(const Key('cadastro-salvar-outro')));
    await esperar(tester);
    expect(find.text('Cadastrar animal'), findsOneWidget); // continua na tela
    await tester.enterText(find.widgetWithText(TextField, 'Brinco / identificação *'), '51');
    await tester.tap(find.byKey(const Key('cadastro-salvar-outro')));
    await esperar(tester);
    final l = Db.registros('animais').toList();
    expect(l.map((a) => a['brinco']).toSet(), {'50', '51'});
    expect(l.every((a) => a['raca'] == 'Nelore'), isTrue);
  });

  testWidgets('cadastrar outro igual copia o modelo sem o brinco', (tester) async {
    late Reg modelo;
    await tester.runAsync(() async {
      final id = await Db.inserir('animais', {'propriedade_id': Db.pid, 'status': 'Ativo', 'sexo': 'M', 'brinco': '9', 'raca': 'Angus', 'categoria': 'Garrote'});
      await pumpEventQueue();
      modelo = Db.registro('animais', id)!;
    });
    await tester.binding.setSurfaceSize(const Size(800, 3000));
    await tester.pumpWidget(MaterialApp(home: AnimalFormPage(modelo: modelo)));
    await esperar(tester);
    expect(find.text('Angus'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Brinco / identificação *'), '10');
    await tester.tap(find.byKey(const Key('cadastro-salvar')));
    await esperar(tester);
    final novo = Db.registros('animais').firstWhere((a) => a['brinco'] == '10');
    expect((novo['sexo'], novo['raca'], novo['categoria']), ('M', 'Angus', 'Garrote'));
  });
}
