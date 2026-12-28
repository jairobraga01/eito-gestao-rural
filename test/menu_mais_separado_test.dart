import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/telas/base.dart';
import 'package:eito_gestao_rural/telas/estoque.dart' show InsumoFormPage;
import 'package:eito_gestao_rural/telas/financeiro.dart' show ContaFormPage;
import 'package:eito_gestao_rural/telas/menu_extras.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Abre o menu numa tela alta, para todos os cartões ficarem montados.
Future<void> abrirMenu(WidgetTester t) async {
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
}

Finder no(String grupo, Finder f) => find.descendant(of: find.byKey(ValueKey('menu_$grupo')), matching: f);

void main() {
  testWidgets('no menu, o "+" fica depois da seta e cada um tem o seu toque', (t) async {
    await abrirMenu(t);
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

  testWidgets('"+" de Clima lança a chuva e o de Medicamentos cadastra', (t) async {
    await abrirMenu(t);
    await t.tap(no('Clima', find.byTooltip('Lançar chuva')));
    await t.pumpAndSettle();
    expect(find.byType(MenuLateral), findsNothing);
    await t.enterText(find.widgetWithText(TextField, 'Chuva'), '32');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(Db.registros('chuvas').single['mm'], 32);

    t.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await t.pumpAndSettle();
    await t.tap(no('Medicamentos', find.byTooltip('Cadastrar medicamento')));
    await t.pumpAndSettle();
    expect(find.byType(InsumoFormPage), findsOneWidget);
  });

  testWidgets('a busca do menu acha modos, Dia a dia, ajustes e conta', (t) async {
    await abrirMenu(t);
    addTearDown(MenuLateral.busca.clear);
    for (final (palavra, nome) in [
      ('ponto', 'Ponto dos funcionários'),
      ('caderno', 'Caderno da fazenda'),
      ('lixeira', 'Lixeira (o que foi apagado)'),
      ('bastão', 'Bastão e balança'),
      ('equipe', 'Equipe e permissões'),
      ('plano', 'Meu plano'),
      ('senha', 'Dados e senha da conta'),
      ('avisos', 'Avisos no celular e e-mail'),
      ('curral', 'Modo Curral'),
    ]) {
      MenuLateral.busca.text = palavra;
      await t.pumpAndSettle();
      expect(find.text(nome), findsOneWidget, reason: palavra);
      expect(find.text('NADA ENCONTRADO'), findsNothing, reason: palavra);
    }
    MenuLateral.busca.text = 'xyzw';
    await t.pumpAndSettle();
    expect(find.text('NADA ENCONTRADO'), findsOneWidget);
    // Tocar no resultado abre a tela.
    MenuLateral.busca.text = 'organizar';
    await t.pumpAndSettle();
    await t.tap(find.text('Organizar o menu'));
    await t.pumpAndSettle();
    expect(find.byType(OrganizarMenuPage), findsOneWidget);
    expect(find.text(grupoDiaADia, skipOffstage: false), findsWidgets);
  });

  testWidgets('Dia a dia obedece à ordem e pode ser escondido; a dica some com favorito', (t) async {
    addTearDown(() {
      OrdemMenu.ordem.value = const [];
      OrdemMenu.escondidos.value = const {};
      FavoritosMenu.lista.value = const [];
    });
    await abrirMenu(t);
    final dica = find.textContaining('Segure o dedo num item do menu');
    expect(dica, findsOneWidget);
    OrdemMenu.ordem.value = const [grupoDiaADia];
    await t.pumpAndSettle();
    double topo(String g) => t.getTopLeft(find.byKey(ValueKey('menu_$g'))).dy;
    expect(topo(grupoDiaADia), lessThan(topo('Rebanho')));
    OrdemMenu.escondidos.value = const {grupoDiaADia};
    FavoritosMenu.lista.value = const [secRebanho];
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('menu_$grupoDiaADia')), findsNothing);
    expect(dica, findsNothing);
  });
}
