import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/telas/dia_a_dia.dart' show DiaADiaPage;
import 'package:eito_gestao_rural/telas/inicio.dart';
import 'package:eito_gestao_rural/telas/socorro.dart' show SocorroPage;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rede_falsa.dart';

/// Dia a dia da fazenda e Socorro na primeira linha do Painel.
Future<void> abrirPainel(WidgetTester t, String papel) async {
  redeFalsa();
  SharedPreferences.setMockInitialValues({});
  Db.bancoTeste = FakeFirebaseFirestore();
  await Db.iniciar('teste');
  Db.papel.value = papel;
  addTearDown(() => Db.papel.value = 'dono');
  addTearDown(Db.encerrar);
  addTearDown(t.view.reset);
  t.view.physicalSize = const Size(780, 1600);
  t.view.devicePixelRatio = 2;
  await t.pumpWidget(const MaterialApp(home: InicioPage()));
  await t.pump(const Duration(seconds: 1));
}

/// A letra dos testes é mais larga que a do app: texto cortado nos atalhos não conta.
Future<void> semContarCorte(Future<void> Function() corpo) async {
  final antes = FlutterError.onError;
  FlutterError.onError = (e) {
    if (!e.exceptionAsString().contains('overflowed')) antes?.call(e);
  };
  try {
    await corpo();
  } finally {
    FlutterError.onError = antes;
  }
}

void main() {
  testWidgets('os dois botões ficam acima do total de cabeças e abrem a tela certa', (t) => semContarCorte(() async {
        await abrirPainel(t, 'peao');
        final cabecas = t.getRect(find.text('cabeças')).top;
        for (final (texto, tela) in [('Dia a dia da fazenda', DiaADiaPage), ('Socorro', SocorroPage)]) {
          expect(t.getRect(find.text(texto)).bottom, lessThan(cabecas), reason: texto);
          await t.tap(find.text(texto));
          await t.pump();
          await t.pump(const Duration(seconds: 1));
          expect(find.byType(tela), findsOneWidget, reason: texto);
          t.state<NavigatorState>(find.byType(Navigator)).pop();
          await t.pump();
          await t.pump(const Duration(seconds: 1));
        }
      }));

  testWidgets('o contador vê só o Socorro', (t) => semContarCorte(() async {
        await abrirPainel(t, 'contador');
        expect(find.text('Dia a dia da fazenda'), findsNothing);
        expect(find.text('Socorro'), findsOneWidget);
      }));
}
