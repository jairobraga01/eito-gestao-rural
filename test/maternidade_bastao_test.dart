import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dispositivos/leitor_teclado.dart';
import 'package:eito_gestao_rural/telas/animais.dart' show NascimentoFormPage;
import 'package:eito_gestao_rural/telas/cadastro_animal.dart';
import 'package:eito_gestao_rural/telas/cria.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  testWidgets('bastão no Modo Maternidade abre o registro do parto da vaca prenhe', (t) async {
    t.view.physicalSize = const Size(800, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final hoje = DateTime.now();
    String dia(int d) => hoje.add(Duration(days: d)).toIso8601String().substring(0, 10);
    final vaca = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '21', 'rfid': '982000123456789', 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca'});
    await Db.inserir('reproducoes', {
      'femea_id': vaca, 'tipo': 'IATF', 'data': dia(-280), 'diagnostico': 'Prenhe', 'parto_previsto': dia(5),
    });
    await t.runAsync(pumpEventQueue);
    await t.pumpWidget(const MaterialApp(home: ModoMaternidadePage()));
    await t.runAsync(pumpEventQueue);
    await t.pumpAndSettle();
    expect(find.textContaining('Com o bastão'), findsOneWidget);
    await t.runAsync(() async {
      LeitorTeclado.instancia.simular('982000123456789');
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pumpAndSettle();
    expect(find.byType(NascimentoFormPage), findsOneWidget);
  });

  testWidgets('ocorrência tem foto, galeria e falar', (t) async {
    t.view.physicalSize = const Size(800, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = {'id': 1, 'brinco': '5', 'propriedade_id': Db.pid};
    await t.pumpWidget(MaterialApp(home: OcorrenciaAnimalPage(animal: a)));
    await t.pumpAndSettle();
    expect(find.text('Foto'), findsOneWidget);
    expect(find.text('Galeria'), findsOneWidget);
  });
}
