import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/telas/base.dart';
import 'package:eito_gestao_rural/telas/comercial.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    Nav.historico.clear();
    Nav.secao.value = secPainel;
  });
  tearDown(Db.encerrar);

  test('Voltar no menu: volta à seção anterior e o Painel zera o caminho', () {
    Nav.trocar(secLotes);
    Nav.trocar(secVendas);
    expect(Nav.historico, [secPainel, secLotes]);
    Nav.voltar();
    expect(Nav.secao.value, secLotes);
    Nav.trocar(secPainel);
    expect(Nav.historico, isEmpty);
  });

  testWidgets('tela aberta de outra mostra Voltar no lugar do Menu', (t) async {
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const ComercialPage())),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('botao-voltar')), findsOneWidget);
    expect(find.text('Venda e embarque'), findsOneWidget);
    await t.tap(find.byKey(const Key('botao-voltar')));
    await t.pumpAndSettle();
    expect(find.text('abrir'), findsOneWidget);
  });
}
