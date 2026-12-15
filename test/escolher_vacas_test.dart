import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/telas/escolher_vacas.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<int> vacas;

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    vacas = [
      for (final b in ['10', '2', '7'])
        await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': b, 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca'}),
    ];
    await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '99', 'sexo': 'M', 'status': 'Ativo', 'categoria': 'Touro'});
    await Db.inserir('reproducoes', {
      'femea_id': vacas[2], 'tipo': 'Monta natural', 'data': '2026-08-01', 'diagnostico': 'Prenhe', 'data_diagnostico': '2026-10-01',
    });
    await pumpEventQueue();
  });

  tearDown(Db.encerrar);

  testWidgets('relação total das vacas: todas (sem a prenhe), uma por uma e usar', (t) async {
    t.view.physicalSize = const Size(800, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    List<Reg>? escolhidas;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async =>
              escolhidas = await Navigator.push<List<Reg>>(c, MaterialPageRoute(builder: (_) => const EscolherVacasPage())),
          child: const Text('abrir'),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.runAsync(pumpEventQueue);
    await t.pumpAndSettle();
    // Só fêmeas, em ordem do brinco; o macho não aparece.
    expect(find.text('Brinco 99'), findsNothing);
    expect(t.getTopLeft(find.text('Brinco 2')).dy, lessThan(t.getTopLeft(find.text('Brinco 10')).dy));
    expect(find.text('SELECIONAR TODAS (2)'), findsOneWidget);
    await t.tap(find.byKey(const Key('vacas-todas')));
    await t.pumpAndSettle();
    expect(find.text('USAR 2 VACAS'), findsOneWidget);
    await t.tap(find.byKey(const Key('vaca-7'))); // a prenhe, marcada à mão
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('vaca-10'))); // desmarca
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('vacas-confirmar')));
    await t.pumpAndSettle();
    expect([for (final a in escolhidas!) a['brinco']], ['2', '7']);
  });
}
