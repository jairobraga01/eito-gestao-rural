import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/negocio.dart';
import 'package:eito_gestao_rural/dados/resultado.dart';
import 'package:eito_gestao_rural/telas/animais.dart';
import 'package:eito_gestao_rural/telas/lucro_cabeca.dart';
import 'package:eito_gestao_rural/telas/resultado.dart';
import 'package:eito_gestao_rural/telas/vendas.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final ano = DateTime.now().year;
  late List<int> ids;

  // 4 comprados a 2.000: dois vendidos a 3.000, um a 1.500; o 9 entrou sem custo.
  Future<void> preparar() async {
    // O banco falso precisa de um respiro entre gravações coladas.
    Future<void> espera() => Future<void>.delayed(const Duration(milliseconds: 80));
    SharedPreferences.setMockInitialValues({});
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    await Db.registrarEntrada({'tipo': 'Compra', 'data': '$ano-01-01', 'valor_total': 8000.0, 'quantidade': 4},
        ['1', '2', '3', '4'], {'sexo': 'M', 'categoria': 'Garrote'});
    await espera();
    ids = [for (final a in Db.registros('animais')) a['id'] as int]..sort();
    final semCusto = await Db.inserir('animais',
        {'brinco': '9', 'sexo': 'M', 'categoria': 'Boi', 'status': 'Ativo', 'propriedade_id': Db.pid});
    await espera();
    Future<void> vender(double valor, List<int> quais) async {
      await Db.registrarSaida({
        'tipo': 'Venda', 'data': '$ano-01-01', 'valor_total': valor, 'quantidade': quais.length, 'finalidade': 'Abate',
      }, quais);
      await espera();
    }

    await vender(6000, ids.take(2).toList());
    await vender(1500, [ids[2]]);
    await vender(4000, [semCusto]);
  }

  tearDown(Db.encerrar);

  Future<void> abrir(WidgetTester t, Widget tela) async {
    t.view.physicalSize = const Size(420, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(preparar);
    await t.pumpWidget(MaterialApp(home: tela));
    await t.pumpAndSettle();
  }

  test('média por cabeça e cabeças fora da conta', () async {
    await preparar();
    final p = Periodo(ano);
    final v = animaisVendidos(p);
    final m = mediaPorCabeca(v)!;
    expect(m.cabecas, 3);
    expect(m.porCabeca, closeTo(500, 0.01)); // (1000 + 1000 − 500) ÷ 3
    expect(vendidosSemConta(p, v), 1);
    expect(vendaDoAnimal(Db.registro('animais', ids[2])!)!.lucro, closeTo(-500, 0.01));
    expect(vendaDoAnimal(Db.registro('animais', ids[3])!), isNull); // ainda no pasto
    expect(mediaPorCabeca(const []), isNull);
    expect(htmlResultado(AnaliseLucro(p)), contains('Por cabeça vendida'));
  });

  Future<void> venderComESemCusto() async {
    final semCusto = await Db.inserir('animais',
        {'brinco': '10', 'sexo': 'M', 'categoria': 'Boi', 'status': 'Ativo', 'propriedade_id': Db.pid});
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await Db.registrarSaida({'tipo': 'Venda', 'data': '$ano-01-02', 'valor_total': 5000.0, 'arrobas': 40.0, 'destino': 'Mista'},
        [ids[3], semCusto]);
    await Future<void>.delayed(const Duration(milliseconds: 80));
  }

  test('venda com custo em só parte do gado: lucro só das cabeças com custo', () async {
    await preparar();
    await venderComESemCusto();
    final l = lucroDaVenda(Db.registros('saidas').firstWhere((s) => s['destino'] == 'Mista'))!;
    expect(l.cabecas, 1);
    expect(l.recebido, closeTo(2500, 0.01));
    expect(l.lucro, closeTo(500, 0.01)); // antes: 5000 − 2000 = 3000
  });

  testWidgets('detalhe da venda avisa que a conta é de parte do gado', (t) async {
    await t.runAsync(() async {
      await preparar();
      await venderComESemCusto();
    });
    t.view.physicalSize = const Size(420, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: SaidasPage()));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Mista', findRichText: true));
    await t.pumpAndSettle();
    expect(find.textContaining('Conta de 1 das 2 cabeças'), findsOneWidget);
    expect(find.text('Lucro por arroba'), findsOneWidget);
  });

  testWidgets('do Lucro e prejuízo à lista, com filtro e busca', (t) async {
    await abrir(t, const ResultadoPage());
    expect(find.text('Lucro por cabeça vendida'), findsOneWidget);
    expect(find.textContaining('Fora da conta: 1 cab.'), findsOneWidget);
    await t.tap(find.byKey(const Key('ver-cabeca-por-cabeca')));
    await t.pumpAndSettle();
    expect(find.textContaining('Brinco '), findsNWidgets(3));
    await t.tap(find.text('Prejuízo (1)'));
    await t.pumpAndSettle();
    expect(find.textContaining('Brinco '), findsOneWidget);
    expect(find.text('Brinco 3 · Garrote'), findsOneWidget);
    await t.tap(find.text('Todos (3)'));
    await t.enterText(find.byKey(const Key('busca-lucro-cabeca')), '2');
    await t.pumpAndSettle();
    expect(find.text('Brinco 2 · Garrote'), findsOneWidget);
    expect(find.text('Brinco 1 · Garrote'), findsNothing);
  });

  testWidgets('Gado vendido mostra o lucro de cada venda; sem custo não mostra', (t) async {
    await abrir(t, const SaidasPage(tipo: TipoSaidas.vendas));
    expect(find.textContaining('por cabeça\n', findRichText: true), findsNWidgets(2));
    expect(find.byType(BotaoLucroCabeca), findsOneWidget);
  });

  testWidgets('ficha do animal vendido; gerente não vê', (t) async {
    await t.runAsync(preparar);
    await t.pumpWidget(MaterialApp(home: FichaAnimalPage(ids[2])));
    await t.pumpAndSettle();
    expect(find.text('Este animal deu prejuízo'), findsOneWidget);
    Db.papel.value = 'gerente';
    addTearDown(() => Db.papel.value = 'dono');
    await t.pumpWidget(MaterialApp(home: FichaAnimalPage(ids[2], key: UniqueKey())));
    await t.pumpAndSettle();
    expect(find.byType(LucroDoAnimalCard), findsNothing);
  });
}
