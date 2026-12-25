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
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late int pid;

  setUp(() async {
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
}
