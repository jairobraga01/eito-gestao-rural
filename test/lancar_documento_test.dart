import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/telas/lancar_documento.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Lançar por foto oferece escolher e colar, e volta a liberar depois', (t) async {
    await t.pumpWidget(const MaterialApp(home: LancarDocumentoPage()));
    expect(find.text('Escolher foto ou PDF'), findsOneWidget);
    await t.tap(find.text('Colar foto ou print'));
    await t.pumpAndSettle();
    final botao = t.widget<ButtonStyleButton>(
        find.ancestor(of: find.text('Colar foto ou print'), matching: find.bySubtype<ButtonStyleButton>()));
    expect(botao.enabled, isTrue);
  });

  testWidgets('despesa da foto: Geral ou Gado, em Despesas e Receitas', (t) async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    addTearDown(Db.encerrar);
    t.view.physicalSize = const Size(900, 4000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: LancarDocumentoPage(textoInicial: 'Recibo\nServico de cerca\nVALOR TOTAL 350,00')));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Fornecedor'), 'José Modelo');
    await t.tap(find.text('Gado'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lançar como despesa'));
    await t.pumpAndSettle();
    final c = Db.registros('contas').single;
    expect((c['valor'], c['participante'], c['tipo_doc']), (350, 'José Modelo', 1));
    expect(Db.registros('custos').single['conta_id'], c['id']);
  });

  testWidgets('foto do caderno com lista de despesas usa a mesma conferência', (t) async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    addTearDown(Db.encerrar);
    t.view.physicalSize = const Size(900, 5000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(
        home: LancarDocumentoPage(textoInicial: 'Despesas em 20/12/2025:\nMaria: frete - R\$ 500,00\nLoja: arame - R\$ 90,00')));
    await t.pumpAndSettle();
    await t.tap(find.text('Lançar 2 anotação(ões)'));
    await t.pumpAndSettle();
    expect(Db.registros('contas').length, 2);
    expect(Db.registros('custos'), isEmpty);
  });
}
