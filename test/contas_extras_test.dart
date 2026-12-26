import 'package:eito_gestao_rural/dados/contas_extras.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/dados/negocio.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// O banco de teste devolve a foto anterior se a leitura vier logo depois da gravação.
Future<void> espera() => Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  Reg base(double v, {String venc = '2026-01-31', String cat = 'Mão de obra'}) => {
        'tipo': 'Despesa',
        'categoria': cat,
        'descricao': 'Salário',
        'valor': v,
        'vencimento': venc,
        'pago': false,
      };

  test('somar meses mantém o fim do mês', () {
    expect(somarMeses('2026-01-31', 1), '2026-02-28');
    expect(somarMeses('2026-01-31', 2), '2026-03-31');
    expect(somarMeses('2026-11-15', 3), '2027-02-15');
  });

  test('parcelar divide e fecha no centavo; repetir mantém o valor', () {
    final p = montarSerie(base(100), vezes: 3, parcelar: true);
    expect(p.map((x) => x['valor']), [33.33, 33.33, 33.34]);
    expect(p.last['descricao'], 'Salário (3/3)');
    expect(p[1]['vencimento'], '2026-02-28');
    final r = montarSerie({...base(1500), 'pago': true, 'pago_em': '2026-01-31'}, vezes: 12, parcelar: false);
    expect(r.length, 12);
    expect(r.every((x) => x['valor'] == 1500 && x['recorrente'] == true), isTrue);
    expect(r.first['pago'], isTrue);
    expect(r[1]['pago'], isFalse);
  });

  test('pagamento parcial deixa o resto em aberto; a mais vira juros', () async {
    final id = await salvarConta(base(1000));
    await pagarComAjuste(Db.registro('contas', id)!, pago: 600, data: '2026-02-01', restoAberto: true);
    await espera();
    final pagas = contas(pagas: true), abertas = contas(pagas: false);
    expect(pagas.single['valor'], 600);
    expect(abertas.single['valor'], 400);
    expect(abertas.single['descricao'], 'Salário (restante)');
    await pagarComAjuste(abertas.single, pago: 420, data: '2026-02-10');
    await espera();
    final c = Db.registro('contas', abertas.single['id'])!;
    expect(c['acrescimo'], 20);
    expect(c['valor_previsto'], 400);
    expect((c['historico'] as List).last['o'], contains('juros'));
  });

  test('despesa no lote entra no custo do gado uma vez só', () async {
    await Db.registrarEntrada({'tipo': 'Compra', 'data': '2026-01-01', 'valor_total': 4000.0}, ['1', '2', '3', '4'], {'sexo': 'M'});
    final ids = [for (final a in Db.registros('animais')) a['id'] as int]..sort();
    final l1 = await Db.salvarLote({'nome': 'A'}, animais: ids.take(3).toList());
    final l2 = await Db.salvarLote({'nome': 'B'}, animais: [ids[3]]);
    expect(divisaoPorLote(400, [l1, l2]), {l1: 300, l2: 100});
    final c = {...base(400, cat: 'Ração, sal e suplemento'), 'pago': true, 'pago_em': '2026-02-01'};
    final id = await salvarConta(c);
    await ligarCustos(id, {...c, 'id': id}, [l1, l2]);
    final custos = Db.registros('custos').where((x) => x['conta_id'] == id).toList();
    expect(custos.length, 2);
    expect(custos.first['categoria'], 'Ração e sal');
    expect(custoPorAnimal(hoje: '2026-03-01')[ids[3]], closeTo(1100, 0.01));
    // O "trazer do rebanho" não cria outra conta para esses custos.
    expect(await trazerDoRebanho(2026), 1); // só a compra de gado
  });

  test('categoria sugerida pelo histórico e por palavras; fornecedor lembrado', () async {
    await salvarConta({...base(800, cat: 'Ração, sal e suplemento'), 'participante': 'Agropecuária São José', 'participante_doc': '123', 'descricao': 'Núcleo'});
    expect(categoriaSugerida('qualquer', receita: false, participante: 'agropecuaria sao jose'), 'Ração, sal e suplemento');
    expect(categoriaSugerida('Óleo diesel do trator', receita: false), 'Combustível e manutenção');
    expect(categoriaSugerida('Vacina aftosa', receita: false), 'Medicamentos e vacinas');
    expect(ultimoDo('Agropecuária São José')?['participante_doc'], '123');
  });

  test('boleto: linha digitável com fator novo de vencimento', () {
    // Banco 001, fator 1000 = 22/02/2025, valor R$ 1.234,56.
    final b = lerBoleto('00190.00009 01234.567890 12345.678901 2 10000000123456', hoje: DateTime(2025, 3, 1))!;
    expect(b.valor, 1234.56);
    expect(b.vencimento, '2025-02-22');
    expect(lerBoleto('123'), isNull);
  });

  test('comprovante do Pix acha a conta pelo valor e pelo nome', () async {
    await salvarConta({...base(350), 'participante': 'João Diarista'});
    await salvarConta({...base(350), 'participante': 'Posto Boa Vista', 'categoria': 'Combustível e manutenção'});
    final c = lerComprovante('Comprovante de Pix\nValor R\$ 350,00\n12/03/2026 10:22\nPara\nPOSTO BOA VISTA LTDA\nCNPJ 00.000.000/0001-00');
    expect(c.valor, 350);
    expect(c.data, '2026-03-12');
    expect(c.nome, 'POSTO BOA VISTA LTDA');
    expect(contaDoComprovante(c)?['participante'], 'Posto Boa Vista');
  });

  test('cartão: compra depois do fechamento vai para a fatura seguinte', () {
    final k = {'nome': 'Sicoob', 'fecha': 25, 'vence': 5};
    expect(vencimentoNoCartao(k, '2026-03-10'), '2026-04-05');
    expect(vencimentoNoCartao(k, '2026-03-26'), '2026-05-05');
    final k2 = {'nome': 'BB', 'fecha': 3, 'vence': 10};
    expect(vencimentoNoCartao(k2, '2026-03-02'), '2026-03-10');
    expect(vencimentoNoCartao(k2, '2026-03-04'), '2026-04-10');
  });

  test('casa fica fora do relatório; transferência não é despesa; saldos', () async {
    await salvarConta({...base(500), 'pago': true, 'pago_em': '2026-02-01'});
    await salvarConta({...base(200), 'pago': true, 'pago_em': '2026-02-02', 'pessoal': true});
    await salvarConta({'tipo': 'Receita', 'categoria': 'Venda de leite', 'valor': 1000.0, 'vencimento': '2026-02-03', 'pago': true, 'pago_em': '2026-02-03', 'conta_banco': 0});
    final r = relatorioFinanceiro(2026);
    expect(r.despesas, 500);
    await salvarAjustesContas({'saldo_inicial': {'0': 100.0}});
    expect(saldos()[0], closeTo(100 - 500 - 200 + 1000, 0.01));
    expect(resultadoPorAtividade(2026)['Geral']?.despesas, 500);
  });

  test('fechar o mês trava as contas até ele', () async {
    await fecharMes('2026-02');
    expect(noMesFechado('2026-02-28'), isTrue);
    expect(noMesFechado('2026-03-01'), isFalse);
    expect(contaTravada({'pago': true, 'pago_em': '2026-01-10'}), isTrue);
    await fecharMes(null);
    expect(mesFechadoAte(), isNull);
  });

  test('orçamento, vencimentos, filtros, calendário e cobrança', () async {
    await salvarOrcamento({'Mão de obra': 1000});
    await salvarConta(base(1200, venc: '2026-03-10'));
    await salvarConta({...base(50, venc: '2026-03-09', cat: 'Outra despesa'), 'descricao': 'Cadeado'});
    expect(orcamentoDoMes('2026-03').single.passou, isTrue);
    final v = vencimentos('2026-03-09');
    expect(v.hoje.length, 1);
    expect(v.amanha.length, 1);
    expect(filtrarContas(contas(), texto: 'cadeado').length, 1);
    expect(filtrarContas(contas(), categoria: 'Mão de obra').length, 1);
    expect(calendarioDoMes('2026-03')[10]?.sai, 1200);
    final t = textoCobranca({'participante': 'Pedro Silva', 'valor': 900.0, 'vencimento': '2026-03-01', 'descricao': 'Bezerros'},
        hoje: '2026-03-09');
    expect(t, contains('Olá, Pedro'));
    expect(t, contains('venceu em 01/03/2026'));
  });

  test('vales abertos do funcionário e categorias próprias', () async {
    await salvarConta({...base(200, cat: 'Vale / adiantamento'), 'participante': 'Zé'});
    final vales = valesAbertos('zé');
    expect(vales.length, 1);
    await descontarVales(vales, 99);
    await espera();
    expect(valesAbertos('Zé'), isEmpty);
    await criarCategoria(false, 'Energia elétrica');
    expect(categoriasDe(false), contains('Energia elétrica'));
    expect(categoriasDe(false).last, 'Outra despesa');
  });

  test('resumo soma o que devo, o que tenho a receber, atrasos e dívidas', () async {
    await salvarConta({...base(1000, venc: '2026-05-01'), 'participante': 'Agropecuária X'});
    await salvarConta({...base(300, venc: '2026-06-20'), 'participante': 'Agropecuária X'});
    await salvarConta({...base(5000, venc: '2026-06-10'), 'tipo': 'Receita', 'participante': 'Frigorífico'});
    await salvarConta({...base(99, venc: '2026-06-10'), 'pessoal': true});
    await salvarConta({...base(50, venc: '2026-04-01'), 'pago': true, 'pago_em': '2026-04-01'});
    await Db.inserir('dividas', {
      'propriedade_id': Db.pid,
      'descricao': 'Banco',
      'parcelas': [
        {'vencimento': '2026-09-01', 'valor': 2000, 'pago': false},
        {'vencimento': '2026-03-01', 'valor': 500, 'pago': true},
      ],
    });
    await espera();
    final r = resumoContas('2026-06-01');
    expect(r.aPagar, 1300);
    expect(r.aReceber, 5000);
    expect(r.nAtrasadoPagar, 1);
    expect(r.atrasadoPagar, 1000);
    expect(r.pagar30, 300);
    expect(r.receber30, 5000);
    expect(r.dividas, 2000);
    expect(r.proximaDivida, '2026-09-01');
    expect(r.saldo, 1700);
    expect(r.devo.single, ('Agropecuária X', 1300.0));
    expect(r.proximas.first['valor'], 1000);
  });

  test('Saldo em Caixa por mês: do mais novo ao mais antigo, com entrou, saiu e saldo', () async {
    await salvarSaldoInicial(0, 100);
    Future<void> paga(String tipo, double v, String dia) =>
        salvarConta({...base(v, venc: dia), 'tipo': tipo, 'pago': true, 'pago_em': dia});
    await paga('Receita', 500, '2026-12-22');
    await paga('Despesa', 80, '2026-12-23');
    await paga('Despesa', 30, '2026-10-05');
    await salvarConta({...base(999, venc: '2026-12-10'), 'pago': true, 'pago_em': '2026-12-10', 'aprovar': true});
    await salvarConta(base(777, venc: '2026-12-10')); // em aberto não mexe no caixa
    await espera();
    final r = caixaPorMes();
    expect([for (final m in r) m.nome], ['Dezembro de 2026', 'Outubro de 2026']);
    expect((r[0].entrou, r[0].saiu, r[0].saldoFim), (500.0, 80.0, 490.0));
    expect([for (final (c, s) in r[0].lancamentos) (c['pago_em'], s)], [('2026-12-23', 490.0), ('2026-12-22', 570.0)]);
    expect((r[1].saiu, r[1].saldoFim), (30.0, 70.0));
    expect(r.first.saldoFim, saldoEmCaixa());
  });
}
