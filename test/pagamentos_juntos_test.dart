import 'package:eito_gestao_rural/dados/contas_extras.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/dados/gestao.dart';
import 'package:eito_gestao_rural/dados/maquinas.dart';
import 'package:eito_gestao_rural/telas/financeiro.dart';
import 'package:eito_gestao_rural/telas/menu_extras.dart';
import 'package:eito_gestao_rural/telas/pagamentos_conferir.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late int pid;

  setUp(() async {
    // O aviso de sem sinal da tela consulta a rede, que não existe no teste.
    final canais = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    canais.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => ['wifi']);
    canais.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity_status'), (_) async => null);
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    pid = Db.pid;
  });

  tearDown(Db.encerrar);

  Future<void> espera() => Future<void>.delayed(const Duration(milliseconds: 60));

  Future<Reg> funcionario() async {
    final id = await salvarFuncionario({'nome': 'José Modelo'});
    await espera();
    return Db.registro('funcionarios', id)!;
  }

  Future<int> custoAntigo(num valor, String data, {String cat = 'Mão de obra'}) =>
      Db.inserir('custos', {'propriedade_id': pid, 'categoria': cat, 'descricao': 'Antigo', 'valor': valor, 'data': data});

  test('pagamento de funcionário e de máquina sai do caixa uma vez só', () async {
    final f = await funcionario();
    await lancarPagamento(f, {'tipo': 'Salário', 'data': '2026-12-21', 'valor': 2480});
    await lancarPagamento(f, {'tipo': diariasTrabalhadas, 'data': '2026-12-20', 'valor': 999}); // só o que se deve
    final m = await Db.inserir('maquinas', {'propriedade_id': pid, 'nome': 'Trator'});
    await espera();
    await lancarManutencao(Db.registro('maquinas', m)!, {'tipo': 'Troca de óleo', 'data': '2026-12-20', 'valor': 638});
    await espera();
    final relAntes = relatorioFinanceiro(2026).despesas;
    expect(saldoEmCaixa(), 0);
    expect(await sincronizarGadoNasContas(), 2);
    await espera();
    expect(await sincronizarGadoNasContas(), 0);
    expect(saldoEmCaixa(), -3118);
    expect(relatorioFinanceiro(2026).despesas, relAntes); // o relatório já contava
    expect(livroCaixa(2026).length, 2);
    expect({for (final c in contas()) grupoDaConta(c)}, {'Funcionários', 'Máquinas'});
    expect(contas().firstWhere((c) => c['categoria'] == 'Mão de obra')['participante'], 'José Modelo');
    // Mesmo número do custo: dois aparelhos gravam a mesma conta.
    expect(contas().every((c) => c['origem'] == 'custo:${c['id']}'), isTrue);
  });

  test('os antigos esperam a conferência; desmarcado sai dos relatórios e o custo fica', () async {
    final a = await custoAntigo(300, '2026-03-01');
    await custoAntigo(500, '2026-04-10');
    await salvarConta({'tipo': 'Despesa', 'categoria': 'Mão de obra', 'valor': 500, 'vencimento': '2026-04-12', 'pago': true, 'pago_em': '2026-04-12'});
    final trato = await custoAntigo(90, '2026-02-01', cat: 'Ração e sal');
    await Db.inserir('estoque', {'propriedade_id': pid, 'grupo': '$trato', 'qtd': -10, 'data': '2026-02-01'});
    await espera();
    expect(await sincronizarGadoNasContas(), 0);
    expect(saldoEmCaixa(), -500);
    final l = pagamentosParaConferir();
    expect(l.map((x) => x['valor']), [500, 300]); // sem o consumo do estoque
    expect(contaParecida(l[0]), isNotNull);
    expect(contaParecida(l[1]), isNull);
    expect(await levarPagamentos([l[1]]), 1);
    await deixarForaDoCaixa([l[0]]);
    await espera();
    expect(await levarPagamentos([l[1]]), 0);
    expect(pagamentosParaConferir(), isEmpty);
    expect(saldoEmCaixa(), -800);
    expect(relatorioFinanceiro(2026).despesas, 800); // antes contava 1.300
    expect(Db.registros('custos').length, 3);
    expect(contas().any((c) => c['origem'] == 'custo:$a'), isTrue);
  });

  test('pagamento novo repetido ou em mês fechado também espera', () async {
    final f = await funcionario();
    await salvarConta({'tipo': 'Despesa', 'valor': 2480, 'vencimento': '2026-12-22', 'pago': true, 'pago_em': '2026-12-22'});
    await fecharMes('2026-10');
    await lancarPagamento(f, {'tipo': 'Salário', 'data': '2026-12-21', 'valor': 2480});
    await lancarPagamento(f, {'tipo': 'Salário', 'data': '2026-10-05', 'valor': 70});
    await espera();
    expect(await sincronizarGadoNasContas(), 0);
    final l = pagamentosParaConferir();
    expect(l.length, 2);
    expect(await levarPagamentos(l), 1); // o do mês fechado fica
    await espera();
    expect(pagamentosParaConferir().single['valor'], 70);
  });

  test('editar a conta que veio de um custo não cria outro custo', () async {
    final f = await funcionario();
    await lancarPagamento(f, {'tipo': 'Salário', 'data': '2026-12-21', 'valor': 100});
    await espera();
    await sincronizarGadoNasContas();
    await espera();
    final c = contas().single;
    await ligarCustos(c['id'] as int, c, const [], todoGado: true);
    await espera();
    expect(Db.registros('custos').length, 1);
    expect(categoriasCusto, contains(Db.registros('custos').single['categoria']));
  });

  test('cada fazenda confere só os seus e o automático cai na fazenda do lançamento', () async {
    final outra = await Db.inserir('propriedades', {'nome': 'Gado Guaraí'});
    await Db.inserir('custos', {'propriedade_id': outra, 'categoria': 'Pastagem e arrendamento', 'descricao': 'Aluguel', 'valor': 13680, 'data': '2026-08-15'});
    await custoAntigo(300, '2026-03-01');
    await Db.inserir('custos', {'propriedade_id': outra, 'categoria': 'Mão de obra', 'valor': 50, 'data': '2026-08-15', 'pagamento': true});
    await espera();
    expect(pagamentosParaConferir().map((x) => x['valor']), [300]);
    expect(await sincronizarGadoNasContas(), 1); // com a outra fazenda fechada
    await espera();
    expect(contas(), isEmpty);
    expect(contas(todasPropriedades: true).single['propriedade_id'], outra);
    expect(saldoEmCaixa(), 0);
    await levarPagamentos(pagamentosParaConferir());
    await espera();
    expect(contas().single['valor'], 300);
    final avisos = gerarLcdpr(2026).avisos.join(' ');
    expect(avisos, contains('na fazenda Gado Guaraí'));
  });

  testWidgets('a tela já mostra as pagas; tocar abre para alterar no lugar certo', (t) async {
    t.view.physicalSize = const Size(400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await salvarConta({'tipo': 'Despesa', 'categoria': 'Pastagem e adubo', 'descricao': 'Adubo', 'valor': 10, 'vencimento': '2026-12-22', 'pago': true, 'pago_em': '2026-12-22'});
      await lancarPagamento(await funcionario(), {'tipo': 'Salário', 'data': '2026-12-21', 'valor': 100});
      await espera();
      await sincronizarGadoNasContas();
      await espera();
    });
    await t.pumpWidget(const MaterialApp(home: ContasPage()));
    await t.pumpAndSettle();
    expect(find.text('Pagas (2)'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing); // nada tampa a lista
    await t.tap(find.text('Salário · José Modelo'));
    await t.pumpAndSettle();
    expect(find.text('Alterar em Funcionários'), findsOneWidget);
    expect(find.text('Abrir a conta'), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    await t.tap(find.text('Adubo'));
    await t.pumpAndSettle();
    expect(find.byType(ContaFormPage), findsOneWidget);
  });

  testWidgets('excluir tira da tela e da origem, e não volta sozinho', (t) async {
    t.view.physicalSize = const Size(400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await salvarConta({'tipo': 'Despesa', 'categoria': 'Pastagem e adubo', 'descricao': 'Adubo', 'valor': 10, 'vencimento': '2026-12-22', 'pago': true, 'pago_em': '2026-12-22'});
      await lancarPagamento(await funcionario(), {'tipo': 'Salário', 'data': '2026-12-21', 'valor': 100});
      await Db.inserir('saidas', {'propriedade_id': Db.pid, 'tipo': 'Venda', 'data': '2026-12-20', 'destino': 'Modelo', 'valor_total': 500});
      await espera();
      await sincronizarGadoNasContas();
      await espera();
    });
    expect(contas(), hasLength(3));
    Future<void> toca(String texto) async {
      await t.tap(find.text(texto).last);
      await t.runAsync(espera);
      await t.pumpAndSettle();
    }

    await t.pumpWidget(const MaterialApp(home: ContasPage()));
    await t.pumpAndSettle();
    // Lançada à mão: abre a conta e o Excluir está à vista.
    await toca('Adubo');
    await toca('Excluir');
    await toca('Apagar');
    expect(find.text('Pagas (1)'), findsOneWidget);
    // Funcionário: sai do caixa e do funcionário.
    await toca('Salário · José Modelo');
    await toca('Excluir lançamento');
    await toca('Excluir dos dois');
    expect(contas(receita: false), isEmpty);
    expect(Db.registros('pagamentos_func'), isEmpty);
    expect(Db.registros('custos'), isEmpty);
    // Venda de gado: sai a venda junto.
    await t.pumpWidget(MaterialApp(key: UniqueKey(), home: const ContasPage(tipo: 'Receita')));
    await t.pumpAndSettle();
    await toca('${contas(receita: true).single['descricao']}');
    await toca('Excluir lançamento');
    await toca('Apagar');
    expect(Db.registros('saidas'), isEmpty);
    await t.runAsync(() async {
      await sincronizarGadoNasContas();
      await espera();
    });
    expect(contas(), isEmpty);
  });

  test('ordem do menu guardada com o nome antigo continua valendo', () {
    expect(OrdemMenu.nomeAtual('Receitas'), 'Receitas e Recebimentos');
    expect(OrdemMenu.nomeAtual('Clima'), 'Clima');
  });

  testWidgets('botões de tipo filtram a lista e a conferência abre marcada', (t) async {
    t.view.physicalSize = const Size(400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await salvarConta({'tipo': 'Despesa', 'categoria': 'Pastagem e adubo', 'descricao': 'Adubo', 'valor': 10, 'vencimento': '2026-12-22'});
      await salvarConta({'tipo': 'Despesa', 'categoria': 'Mão de obra', 'descricao': 'Diária', 'valor': 20, 'vencimento': '2026-12-22'});
      await custoAntigo(300, '2026-03-01');
      await espera();
    });
    await t.pumpWidget(const MaterialApp(home: ContasPage()));
    await t.pumpAndSettle();
    expect(find.text('Despesas e Pagamentos'), findsWidgets);
    expect(find.text('1 pagamento(s) para conferir'), findsOneWidget);
    expect(find.text('Adubo'), findsOneWidget);
    await t.ensureVisible(find.text('Funcionários')); // a fileira rola para o lado
    await t.pumpAndSettle();
    await t.tap(find.text('Funcionários'));
    await t.pumpAndSettle();
    expect(find.text('Adubo'), findsNothing);
    expect(find.text('Diária'), findsOneWidget);

    await t.pumpWidget(const MaterialApp(home: ConferirPagamentosPage()));
    await t.pumpAndSettle();
    expect(find.textContaining('Levar 1'), findsOneWidget);
    await t.tap(find.text('Antigo'));
    await t.pumpAndSettle();
    expect(find.text('Já lançados: 1 desmarcado(s)'), findsOneWidget);
  });

  testWidgets('despesas por mês: o mais novo aberto, os outros abrem com um toque e a busca abre todos', (t) async {
    t.view.physicalSize = const Size(700, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      for (final (oQue, valor, dia) in [('Adubo', 10, '2026-12-22'), ('Sal', 30, '2026-12-05'), ('Arame', 20, '2026-10-03')]) {
        await salvarConta({'tipo': 'Despesa', 'categoria': 'Outra despesa', 'descricao': oQue, 'valor': valor, 'vencimento': dia, 'pago': true, 'pago_em': dia});
      }
      await salvarConta({'tipo': 'Despesa', 'categoria': 'Outra despesa', 'descricao': 'Trator', 'valor': 5, 'vencimento': '2026-01-10'});
      await espera();
    });
    expect([for (final m in contasPorMes(contas(pagas: true).reversed.toList())) (m.nome, m.total)],
        [('Dezembro de 2026', 40.0), ('Outubro de 2026', 20.0)]);
    await t.pumpWidget(const MaterialApp(home: ContasPage()));
    await t.pumpAndSettle();
    expect(find.text('Trator'), findsOneWidget); // atrasada: sempre à vista
    expect(find.text('Adubo'), findsOneWidget);
    expect(find.text('Arame'), findsNothing);
    await t.tap(find.text('Outubro de 2026'));
    await t.pumpAndSettle();
    expect(find.text('Arame'), findsOneWidget);
    await t.tap(find.text('Outubro de 2026'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Procurar e filtrar'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'arame');
    await t.pumpAndSettle();
    expect(find.text('Arame'), findsOneWidget);
    expect(find.text('Adubo'), findsNothing);
  });
}
