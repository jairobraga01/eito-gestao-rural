import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/telas/base.dart';
import 'package:eito_gestao_rural/telas/financeiro.dart' show ContaFormPage;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('botão + abre Receita e Despesa, e tudo cabe na tela do celular', (t) async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    addTearDown(Db.encerrar);
    t.view.physicalSize = const Size(1000, 1332); // altura do celular com a barra do navegador; mais larga porque a letra dos testes é larga
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold(floatingActionButton: AcoesFab())));
    for (final (nome, receita) in [('RECEITA', true), ('DESPESA', false)]) {
      await t.tap(find.byTooltip('Adicionar'));
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.text('MODO CURRAL')).dy, greaterThanOrEqualTo(0));
      expect(t.getBottomLeft(find.byIcon(Icons.close)).dy, lessThanOrEqualTo(666));
      await t.tap(find.text(nome));
      await t.pumpAndSettle();
      expect(t.widget<ContaFormPage>(find.byType(ContaFormPage)).receita, receita);
      Navigator.pop(t.element(find.byType(ContaFormPage)));
      await t.pumpAndSettle();
    }
  });
}
