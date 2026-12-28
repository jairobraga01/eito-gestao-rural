import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/telas/base.dart';
import 'package:eito_gestao_rural/telas/financeiro.dart' show ContaFormPage;
import 'package:eito_gestao_rural/telas/menu_extras.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('no menu, o "+" fica depois da seta e cada um tem o seu toque', (t) async {
    SharedPreferences.setMockInitialValues({});
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    addTearDown(Db.encerrar);
    addTearDown(t.view.reset);
    t.view.physicalSize = const Size(780, 8000);
    t.view.devicePixelRatio = 2;
    await t.pumpWidget(const MaterialApp(home: Scaffold(drawer: MenuLateral())));
    t.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await t.pumpAndSettle();

    Finder no(String grupo, Finder f) => find.descendant(of: find.byKey(ValueKey('menu_$grupo')), matching: f);
    for (final e in dicaLancar.entries) {
      final seta = t.getRect(no(e.key, find.byIcon(Icons.chevron_right)));
      expect(t.getRect(no(e.key, find.byTooltip(e.value))).left, greaterThan(seta.right), reason: e.key);
    }

    // A seta só abre o grupo.
    await t.tap(no('Rebanho', find.byIcon(Icons.chevron_right)).first);
    await t.pumpAndSettle();
    expect(no('Rebanho', find.text(subgruposRebanho.first.$1.toUpperCase())), findsOneWidget);
    expect(find.byType(MenuLateral), findsOneWidget);

    // O "+" só lança, até na beirada da área dele.
    final mais = t.getRect(no(grupoDespesas, find.byTooltip('Lançar pagamento')));
    await t.tapAt(mais.centerLeft + const Offset(4, 0));
    await t.pumpAndSettle();
    expect(find.byType(ContaFormPage), findsOneWidget);
  });
}
