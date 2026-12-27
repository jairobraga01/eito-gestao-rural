import 'package:eito_gestao_rural/dados/caixa.dart' show contasDosFuncionarios;
import 'package:eito_gestao_rural/dados/comercial.dart';
import 'package:eito_gestao_rural/dados/contas_extras.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/ficha_conta.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/dados/gestao.dart' show contasPorLote;
import 'package:eito_gestao_rural/dados/mapa.dart';
import 'package:eito_gestao_rural/dados/resultado.dart' show caixaPrevisto;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String iso(int dias) {
  final h = DateTime.now();
  return DateTime(h.year, h.month, h.day + dias).toIso8601String().substring(0, 10);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);
  // As leituras do banco de teste chegam depois da gravação.
  Future<void> espera() => Future<void>.delayed(const Duration(milliseconds: 80));
  final hoje = iso(0);

  Reg reg(String t, int id) => Db.registro(t, id)!;
  Future<int> animal(String b, [Reg x = const {}]) => Db.inserir('animais',
      {'propriedade_id': Db.pid, 'brinco': b, 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca', ...x});
  Future<int> despesa(double valor, [Reg x = const {}]) => salvarConta({
        'tipo': 'Despesa', 'categoria': 'Ração, sal e suplemento', 'valor': valor, 'vencimento': hoje, 'pago': true, 'pago_em': hoje, ...x});
  Future<int> vale(double v, [int dias = -5]) => despesa(v,
      {'categoria': 'Vale / adiantamento', 'participante': 'Zé', 'vencimento': iso(dias), 'pago_em': iso(dias)});
  Reg salario() => {
        'propriedade_id': Db.pid, 'tipo': 'Despesa', 'categoria': 'Mão de obra', 'participante': 'Zé', 'valor': 2000.0,
        'vencimento': hoje, 'pago': false};
  List<Object?> custosDa(int conta) => [for (final c in Db.registros('custos')) if (c['conta_id'] == conta) c['valor']];
  Rodizio pasto(int q) => rodizio(hoje).firstWhere((r) => r.piquete['id'] == q);
  Future<int> piquete(String nome) => Db.inserir('piquetes', {'propriedade_id': Db.pid, 'nome': nome});

  test('25. vale sai só do primeiro mês da série; parcelado divide o que sobrou', () async {
    await vale(500);
    await espera();
    final ids = await FichaConta(dados: salario(), repetir: 'mes', vezes: 3, descontarVale: true).gravar();
    await espera();
    expect([for (final i in ids) reg('contas', i)['valor']], [1500, 2000, 2000]);
    expect(reg('contas', ids[1])['descricao'], isNull);
    expect(valesAbertos('Zé'), isEmpty);
    await vale(500);
    await espera();
    final p = await FichaConta(dados: salario(), repetir: 'parcelas', vezes: 3, descontarVale: true).gravar();
    await espera();
    expect([for (final i in p) reg('contas', i)['valor']], [500, 500, 500]);
  });

  test('26. rateio sem a fazenda dona não dobra, e o custo do gado acompanha', () async {
    final dono = Db.pid;
    final b = await Db.inserir('propriedades', {'nome': 'B', 'area_pastagem': 10});
    await espera();
    final c = await Db.inserir('propriedades', {'nome': 'C', 'area_pastagem': 30});
    await espera();
    final id = await despesa(1000);
    await espera();
    await ligarCustos(id, reg('contas', id), const [], todoGado: true);
    await espera();
    await ratearEntreFazendas(reg('contas', id), [b, c], porArea: true);
    await espera();
    expect({for (final x in Db.registros('contas')) x['propriedade_id']: x['valor']}, {b: 250, c: 750});
    expect({for (final x in Db.registros('custos')) x['propriedade_id']: x['valor']}, {b: 250, c: 750});

    await Db.atualizar('propriedades', dono, {'area_pastagem': 10});
    await espera();
    final id2 = await despesa(500);
    await espera();
    await ligarCustos(id2, reg('contas', id2), const [], todoGado: true);
    await espera();
    await ratearEntreFazendas(reg('contas', id2), [dono, b, c], porArea: true);
    await espera();
    expect(reg('contas', id2)['valor'], 100);
    expect(custosDa(id2), [100]);
    expect(Db.registros('custos').fold(0.0, (s, x) => s + (x['valor'] as num)), 1500);
  });

  test('26. venda rateada não volta ao valor cheio quando as contas se atualizam', () async {
    final b = await Db.inserir('propriedades', {'nome': 'B', 'area_pastagem': 10});
    await espera();
    await Db.atualizar('propriedades', Db.pid, {'area_pastagem': 10});
    await espera();
    await Db.registrarSaida({'tipo': 'Venda', 'data': hoje, 'valor_total': 1000.0}, [await animal('1')]);
    await espera();
    await sincronizarGadoNasContas();
    await espera();
    await ratearEntreFazendas(Db.registros('contas').single, [Db.pid, b], porArea: true);
    await espera();
    await sincronizarGadoNasContas();
    await espera();
    expect([for (final c in Db.registros('contas')) c['valor']], [500, 500]);
  });

  test('27 e 28. sobra do vale fica aberta e excluir o pagamento devolve', () async {
    final velho = await vale(1500, -9), novo = await vale(1200);
    await espera();
    final id = (await FichaConta(dados: salario(), descontarVale: true).gravar()).single;
    await espera();
    expect(reg('contas', id)['valor'], 0);
    expect(reg('contas', velho)['vale_descontado'], true);
    expect([for (final v in valesAbertos('Zé')) (v['id'], saldoVale(v))], [(novo, 700)]);
    final id2 = (await FichaConta(dados: salario(), descontarVale: true).gravar()).single;
    await espera();
    expect(reg('contas', id2)['valor'], 1300);
    expect(valesAbertos('Zé'), isEmpty);
    await Db.excluir('contas', id);
    await espera();
    expect(somaDosVales(valesAbertos('Zé')), 2000);
    expect(saldoVale(reg('contas', novo)), 500);
    await Db.excluir('contas', id2);
    await espera();
    expect(somaDosVales(valesAbertos('Zé')), 2700);
  });

  test('28. vale descontado antes desta versão também volta', () async {
    final v = await vale(300), id = await despesa(100);
    await espera();
    await Db.atualizar('contas', v, {'vale_descontado': true, 'descontado_em': id});
    await espera();
    expect(valesAbertos('Zé'), isEmpty);
    await Db.excluir('contas', id);
    await espera();
    expect(saldoVale(valesAbertos('Zé').single), 300);
  });

  test('29. conta do gado paga em duas vezes conta uma vez só', () async {
    final id = await despesa(1000, {'pago': false, 'pago_em': null});
    await espera();
    await ligarCustos(id, reg('contas', id), const [], todoGado: true);
    await espera();
    final resto = await pagarComAjuste(reg('contas', id), pago: 400, data: hoje, restoAberto: true);
    await espera();
    expect(custosDa(id), [400]);
    expect(custosDa(resto!), [600]);
    await pagarComAjuste(reg('contas', resto), pago: 630, data: hoje); // com juros
    await espera();
    expect(gastosDaProducao(iso(-5), hoje).fold(0.0, (s, g) => s + g.valor), 1030);
  });

  test('30. comissão do leiloeiro entra na receita bruta e nas despesas', () async {
    Future<void> venda(String b) async => Db.registrarSaida({'tipo': 'Venda', 'data': hoje, 'bruto': 10000.0, 'comissao_leilao': 800.0,
        'funrural': 150.0, 'valor_total': 9050.0}, [await animal(b)]);
    double soma(String tipo) => Db.registros('contas').where((c) => c['tipo'] == tipo).fold(0.0, (s, c) => s + (c['valor'] as num));
    await venda('1');
    await espera();
    await sincronizarGadoNasContas();
    await espera();
    expect((soma('Receita'), soma('Despesa')), (10000, 950));
    expect(await sincronizarGadoNasContas(), 0);
    // Mês fechado: venda que ainda não tinha a comissão fica como estava.
    await venda('2');
    await espera();
    await fecharMes(hoje.substring(0, 7));
    await espera();
    await sincronizarGadoNasContas();
    await espera();
    expect((soma('Receita'), soma('Despesa')), (10000 + 9200, 950 + 150));
  });

  test('31. desligado mantém os meses trabalhados', () async {
    final id = await salvarFuncionario({'nome': 'Zé', 'forma': 'Mensal', 'salario': 3000.0, 'admissao': '2025-01-01'});
    await espera();
    double devido(String mes) => contaDoMes(reg('funcionarios', id), mes).devido;
    expect(devido('2026-11'), 3000);
    await Db.atualizar('funcionarios', id, {'ativo': false, 'desligado_em': '2026-11-10'});
    await espera();
    expect((devido('2026-10'), devido('2026-11'), devido('2026-12')), (3000, 1000, 0));
    expect(contasDosFuncionarios('2026-11').single.devido, 1000);
    expect(contasDosFuncionarios('2026-12'), isEmpty);
    // Cadastro antigo, sem a data: vale até o último pagamento.
    await Db.atualizar('funcionarios', id, {'desligado_em': null});
    await espera();
    expect(devido('2026-10'), 0);
    await Db.inserir('pagamentos_func', {'propriedade_id': Db.pid, 'funcionario_id': id, 'tipo': 'Salário', 'valor': 1800.0, 'data': '2026-10-15'});
    await espera();
    expect((devido('2026-09'), devido('2026-10'), devido('2026-11')), (3000, 1800, 0));
  });

  test('32. caixa previsto espera a aprovação', () async {
    final id = await despesa(700, {'pago': false, 'aprovar': true});
    await espera();
    expect(caixaPrevisto(hoje).first.sai, 0);
    await aprovarConta(reg('contas', id));
    await espera();
    expect(caixaPrevisto(hoje).first.sai, 700);
  });

  test('33. embarque acha pelo chip', () async {
    await animal('1', {'rfid': '982000123456789'});
    await espera();
    expect(animalPeloBrinco('982000123456789')?['brinco'], '1');
  });

  test('34 e 36. venda, transferência e volta mexem no descanso do pasto', () async {
    final p = await piquete('P'), q = await piquete('Q');
    await espera();
    final a = await animal('1');
    await espera();
    for (final (x, d) in [(p, -90), (q, -60), (p, -20)]) {
      await Db.moverAnimais([reg('animais', a)], {'piquete_id': x}, iso(d));
      await espera();
    }
    final s = await Db.registrarSaida({'tipo': 'Empréstimo', 'data': iso(-3)}, [a]);
    await espera();
    expect((pasto(p).situacao, pasto(p).dias), (SituacaoPasto.descansando, 3));
    await Db.corrigirDataDosPastos(s, iso(-2));
    await espera();
    expect(pasto(p).dias, 2);
    await Db.voltarAoRebanho(s, hoje);
    await espera();
    expect(reg('animais', a)['piquete_id'], p);
    expect((pasto(p).situacao, pasto(p).dias), (SituacaoPasto.ocupado, 0));

    final outra = await Db.inserir('propriedades', {'nome': 'B'});
    await espera();
    final t = await Db.transferirAnimais([a], outra, {'data': hoje});
    await espera();
    expect((pasto(p).situacao, pasto(p).dias), (SituacaoPasto.descansando, 0));
    await Db.desfazerTransferencia(t);
    await espera();
    expect(reg('animais', a)['piquete_id'], p);
    expect(pasto(p).situacao, SituacaoPasto.ocupado);

    final v = await Db.registrarSaida({'tipo': 'Venda', 'data': hoje}, [a]);
    await espera();
    final antes = Db.registros('pastagens').length;
    await Db.excluirSaida(v);
    await espera();
    expect(Db.registros('pastagens').length, antes - 1);
    expect(reg('animais', a)['piquete_id'], p);
  });

  test('34. venda de antes da versão, sem a saída no histórico do pasto', () async {
    final p = await piquete('P');
    await espera();
    await Db.inserir('pastagens', {'piquete_id': p, 'data': iso(-60), 'tipo': 'Saída de animais'});
    await espera();
    final s = await Db.inserir('saidas', {'propriedade_id': Db.pid, 'tipo': 'Venda', 'data': iso(-4)});
    await espera();
    await animal('1', {'status': 'Vendido', 'saida_id': s, 'piquete_antes': p});
    await espera();
    expect((pasto(p).situacao, pasto(p).dias), (SituacaoPasto.descansando, 4));
  });

  test('35. animal que chega num pasto ocupado não zera a contagem', () async {
    final p = await piquete('P'), q = await piquete('Q');
    await espera();
    final a = await animal('1'), b = await animal('2');
    await espera();
    await Db.moverAnimais([reg('animais', a)], {'piquete_id': p}, iso(-15));
    await espera();
    await Db.moverAnimais([reg('animais', b)], {'piquete_id': p}, hoje);
    await espera();
    expect((pasto(p).situacao, pasto(p).dias), (SituacaoPasto.trocar, 15));
    // Esvaziou e voltou a receber: aí sim recomeça.
    await Db.moverAnimais([reg('animais', a), reg('animais', b)], {'piquete_id': q}, iso(0));
    await espera();
    await Db.moverAnimais([reg('animais', b)], {'piquete_id': p}, hoje);
    await espera();
    expect(pasto(p).dias, 0);
  });

  test('37. gêmeos de novilha: a mãe fica Primípara', () async {
    final m = await animal('9', {'categoria': 'Novilha'});
    await espera();
    await Db.registrarNascimento(maeId: m, data: iso(-400), brinco: 'g1', sexo: 'M');
    await espera();
    await Db.registrarNascimento(maeId: m, data: iso(-399), brinco: 'g2', sexo: 'F');
    await espera();
    expect(reg('animais', m)['categoria'], 'Primípara');
    await Db.registrarNascimento(maeId: m, data: hoje, brinco: 'g3', sexo: 'F');
    await espera();
    expect(reg('animais', m)['categoria'], 'Vaca');
  });

  test('38. "01" e "1" não entram na mesma compra', () async {
    await expectLater(Db.registrarEntrada({'tipo': 'Compra', 'data': hoje}, ['01', '1'], {'sexo': 'M'}), throwsA(isA<RegistroDuplicado>()));
    expect(Db.registros('animais'), isEmpty);
  });

  test('39 e 40. valor de compra da ficha no lote, e a origem no dossiê', () async {
    final l = await Db.inserir('lotes', {'propriedade_id': Db.pid, 'nome': 'L'});
    await espera();
    final a = await animal('1', {'lote_id': l, 'origem': 'Compra', 'valor_entrada': 2500.0, 'data_entrada': '2026-03-05'});
    await espera();
    expect(contasPorLote().first.aquisicao, 2500);
    final s = await Db.registrarSaida({'tipo': 'Venda', 'data': hoje}, [a]);
    await espera();
    expect(htmlDossieVenda(reg('saidas', s)), allOf(contains('comprado em 05/03/2026'), isNot(contains('nascido na fazenda'))));
    final s2 = await Db.registrarSaida({'tipo': 'Venda', 'data': hoje}, [await animal('2', {'origem': 'Nascimento'})]);
    await espera();
    expect(htmlDossieVenda(reg('saidas', s2)), contains('nascido na fazenda'));
  });

  test('41. excluir a vacina de um animal devolve só a dose dele', () async {
    final i = await Db.inserir('insumos', {'propriedade_id': Db.pid, 'nome': 'Aftosa', 'unidade': 'dose'});
    await espera();
    await Db.inserir('estoque', {'propriedade_id': Db.pid, 'insumo_id': i, 'qtd': 10.0, 'data': hoje});
    await espera();
    num saldo() => Db.registros('estoque').fold(0, (s, e) => s + (e['qtd'] as num));
    final a = await animal('1');
    await espera();
    await Db.lancarSanidade([a, await animal('2'), await animal('3')], {'data': hoje, 'tipo': 'Vacina', 'produto': 'Aftosa'});
    await espera();
    expect(saldo(), 7);
    await Db.excluir('animais', a); // a dose foi usada: não volta
    await espera();
    expect(saldo(), 7);
    await Db.excluir('sanidade', Db.registros('sanidade').first['id'] as int);
    await espera();
    expect(saldo(), closeTo(8, 0.001));
    await Db.excluir('sanidade', Db.registros('sanidade').first['id'] as int);
    await espera();
    expect(saldo(), closeTo(9, 0.001));
  });
}
