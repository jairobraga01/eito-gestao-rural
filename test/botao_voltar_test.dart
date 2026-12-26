import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/telas/base.dart';
import 'package:eito_gestao_rural/telas/caixa.dart';
import 'package:eito_gestao_rural/telas/comercial.dart';
import 'package:eito_gestao_rural/telas/contas_extras.dart';
import 'package:eito_gestao_rural/util/util.dart';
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

  // Abertas pelo menu ou pelo Painel, não há tela por baixo: o Voltar vem do caminho do menu.
  for (final (nome, secao, tela) in [
    ('Saldo em Caixa', secSaldoCaixa, const SaldosPage()),
    ('Fluxo de Caixa', secFluxoCaixa, const FluxoCaixaMensalPage()),
  ]) {
    testWidgets('$nome aberto pelo menu mostra Voltar e volta ao Painel', (t) async {
      // Largura maior porque a letra dos testes é quadrada, bem mais larga que a do app.
      t.view.physicalSize = const Size(700, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Nav.trocar(secao);
      await t.pumpWidget(MaterialApp(home: tela));
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
      // Primeira vez na fazenda: fecha a pergunta do saldo inicial.
      if (find.byType(AlertDialog).evaluate().isNotEmpty) {
        Navigator.of(t.element(find.byType(AlertDialog))).pop();
        await t.pump(const Duration(seconds: 1));
      }
      await t.tap(find.byKey(const Key('botao-voltar')));
      await t.pump();
      expect(Nav.secao.value, secPainel);
    });
  }

  testWidgets('Saldo em Caixa mostra o nome de quem recebeu ou pagou, com a descrição embaixo', (t) async {
    t.view.physicalSize = const Size(700, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final hoje = hojeIso();
    for (final (nome, oQue) in [('Tales Eduardo', 'Pix'), (null, 'Sal mineral')]) {
      await Db.inserir('contas', {
        'propriedade_id': Db.pid, 'tipo': 'Despesa', 'valor': 60, 'participante': nome, 'descricao': oQue, //
        'vencimento': hoje, 'pago': true, 'pago_em': hoje,
      });
    }
    await t.pumpWidget(const MaterialApp(home: SaldosPage()));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    Finder titulo(String s) =>
        find.byWidgetPredicate((w) => w is ListTile && w.title is Text && (w.title! as Text).data == s);
    expect(titulo('Tales Eduardo'), findsOneWidget);
    expect(titulo('Pix'), findsNothing);
    expect(find.text('Pix'), findsOneWidget);
    expect(titulo('Sal mineral'), findsOneWidget);
  });
}
