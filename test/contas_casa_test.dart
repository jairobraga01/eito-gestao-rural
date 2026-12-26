import 'package:eito_gestao_rural/dados/contas_extras.dart';
import 'package:eito_gestao_rural/dados/contatos.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/telas/financeiro.dart' show ContaFormPage, ContasPage;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Contas Casa: energia, internet e diarista da casa da fazenda. Dados fictícios.
void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  Future<void> abrir(WidgetTester t) async {
    t.view.physicalSize = const Size(1200, 7000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: ContaFormPage()));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('conta-valor')), '150');
  }

  Future<void> tocar(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> quem(WidgetTester t, String nome) async {
    await t.enterText(find.widgetWithText(TextField, 'Para quem (fornecedor, funcionário, prestador)'), nome);
    await t.pumpAndSettle();
  }

  test('a descrição diz se é conta da casa ou da lida', () {
    String? s(String t) => categoriaSugerida(t, receita: false);
    for (final t in [...itensDaCasa, 'Conta de luz', 'Faxina', 'Internet da fazenda']) {
      expect(s(t), 'Contas Casa', reason: t);
    }
    expect(s('Diarista'), 'Mão de obra');
    expect(s('Diarista de limpeza de pasto'), 'Mão de obra');
    expect(s('Limpeza de pasto'), isNot('Contas Casa'));
    expect(s('Energia da cerca'), isNot('Contas Casa'));
    expect(s('Bomba de água'), isNot('Contas Casa'));
    expect(categoriaSugerida('Energia', receita: true), isNull);
  });

  test('é despesa da fazenda: entra no resultado e no livro caixa', () async {
    await salvarConta({'tipo': 'Despesa', 'categoria': categoriaCasa, 'descricao': 'Energia', 'valor': 200, 'vencimento': '2026-12-10', 'pago': true, 'pago_em': '2026-12-10'});
    expect(relatorioFinanceiro(2026).despesasPorCategoria, {'Contas Casa': 200.0});
    expect(livroCaixa(2026).single.saida, 200);
    expect(grupoDaConta(contas().single), 'Casa');
  });

  testWidgets('energia: a companhia entra como fornecedor, não como funcionário', (t) async {
    await abrir(t);
    await quem(t, 'Luz Modelo');
    await tocar(t, find.byKey(const Key('cat-Contas Casa')));
    await tocar(t, find.widgetWithText(ChoiceChip, 'Energia'));
    await tocar(t, find.text('SALVAR'));
    final c = Db.registros('contas').single;
    expect((c['categoria'], c['descricao'], c['pessoal']), ('Contas Casa', 'Energia', null));
    expect((contatos().single['nome'], pessoasDaFazenda().length), ('Luz Modelo', 0));
  });

  testWidgets('diarista de limpeza fica fora da folha e aparece para escolher na próxima', (t) async {
    await abrir(t);
    await tocar(t, find.byKey(const Key('cat-Contas Casa')));
    await tocar(t, find.widgetWithText(ChoiceChip, 'Diarista de limpeza'));
    await quem(t, 'Maria Exemplo');
    await tocar(t, find.text('SALVAR'));
    expect(Db.registros('contas').single['categoria'], 'Contas Casa');
    expect((prestadores().single['funcao'], funcionarios().length), ('Diarista de limpeza', 0));
    await t.pumpWidget(const SizedBox());
    await abrir(t);
    await tocar(t, find.byKey(const Key('cat-Contas Casa')));
    expect(find.widgetWithText(ActionChip, 'Maria Exemplo'), findsOneWidget);
  });

  testWidgets('o resumo do mês mostra cada categoria, e a casa mesmo zerada', (t) async {
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final (canal, resposta) in [('connectivity', ['wifi']), ('connectivity_status', null)]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel('dev.fluttercommunity.plus/$canal'), (_) async => resposta);
    }
    await t.runAsync(() async {
      for (final (cat, v) in [('Pastagem e adubo', 500), ('Investimento (máquinas, cercas, benfeitorias)', 400), ('Mão de obra', 300), ('Frete', 200), ('Impostos e taxas', 100)]) {
        await salvarConta({'tipo': 'Despesa', 'categoria': cat, 'descricao': 'Teste', 'valor': v, 'vencimento': '2026-12-10', 'pago': true, 'pago_em': '2026-12-10'});
      }
      await Future<void>.delayed(const Duration(milliseconds: 60));
    });
    await t.pumpWidget(const MaterialApp(home: ContasPage()));
    await t.pumpAndSettle();
    for (final nome in ['Pastagem e adubo', 'Investimento', 'Mão de obra', 'Frete', 'Impostos e taxas', 'Contas Casa']) {
      expect(find.text(nome), findsOneWidget, reason: nome);
    }
    expect(find.text('Outras categorias'), findsNothing);
  });

  testWidgets('Atividade: Contas Casa e Funcionários podem ser escolhidas', (t) async {
    await abrir(t);
    await tocar(t, find.byKey(const Key('atividade')));
    expect(find.text('Funcionários'), findsOneWidget);
    await t.tap(find.text('Contas Casa').last);
    await t.pumpAndSettle();
    await tocar(t, find.text('SALVAR'));
    expect(Db.registros('contas').single['atividade'], 'Contas Casa');
  });

  testWidgets('Atividade Gado: escolhe o lote ali, e sair do Gado tira o custo', (t) async {
    final lote = await Db.inserir('lotes', {'nome': 'Novilhas Teste', 'propriedade_id': Db.pid, 'ativo': true});
    await abrir(t);
    expect(find.text('Novilhas Teste'), findsNothing);
    await tocar(t, find.byKey(const Key('atividade')));
    await t.tap(find.text('Gado').last);
    await t.pumpAndSettle();
    expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Todo o gado')).selected, isTrue);
    await tocar(t, find.widgetWithText(FilterChip, 'Novilhas Teste'));
    await tocar(t, find.text('SALVAR'));
    final c = Db.registros('contas').single;
    expect((c['atividade'], Db.registros('custos').single['lote_id']), ('Gado', lote));

    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: ContaFormPage(conta: c)));
    await t.pumpAndSettle();
    expect(t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Novilhas Teste')).selected, isTrue);
    await tocar(t, find.byKey(const Key('atividade')));
    await t.tap(find.text('Máquinas').last);
    await t.pumpAndSettle();
    await tocar(t, find.text('SALVAR'));
    expect((Db.registros('contas').single['atividade'], Db.registros('custos').length), ('Máquinas', 0));
  });

  test('o que foi lançado em Cria, Recria, Engorda ou Leite passa a contar em Gado', () async {
    for (final a in ['Cria', 'Recria', 'Engorda', 'Leite']) {
      await salvarConta({'tipo': 'Despesa', 'categoria': 'Frete', 'atividade': a, 'valor': 10, 'vencimento': '2026-12-10', 'pago': true, 'pago_em': '2026-12-10'});
    }
    expect(resultadoPorAtividade(2026).map((k, v) => MapEntry(k, v.despesas)), {'Gado': 40.0});
    expect(contas().first['atividade'], 'Cria'); // nada foi regravado
  });
}
