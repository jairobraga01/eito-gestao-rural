import 'package:eito_gestao_rural/dados/caixa.dart';
import 'package:eito_gestao_rural/dados/contas_extras.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int pid;

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    pid = Db.pid;
  });

  tearDown(Db.encerrar);

  Future<void> espera() => Future<void>.delayed(const Duration(milliseconds: 60));

  test('fluxo de caixa: realizado, previsto, fixas e simulação; aviso de caixa negativo', () async {
    await salvarSaldoInicial(0, 1000);
    await salvarConta({'tipo': 'Receita', 'valor': 500, 'vencimento': '2026-01-10', 'pago': true, 'pago_em': '2026-01-10'});
    await salvarConta({'tipo': 'Despesa', 'valor': 300, 'vencimento': '2026-02-05'}); // em aberto
    await salvarContaFixa({'descricao': 'Energia', 'tipo': 'Despesa', 'categoria': 'Outra despesa', 'valor': 100, 'dia': 15});
    await espera();
    final f = fluxoDeCaixa('2026-01', '2026-01-20', meses: 3, comVendaPrevista: false);
    expect(f[0].entrou, 500);
    expect(f[0].saldoInicio, 1000);
    expect(f[0].aSair, 100); // energia de janeiro ainda não lançada
    expect(f[1].aSair, 400); // conta em aberto + energia
    expect(f[2].saldoFim, 1000 + 500 - 100 - 400 - 100);
    final s = fluxoDeCaixa('2026-01', '2026-01-20',
        meses: 3, comVendaPrevista: false, simulados: [Simulado('50 bezerros', 5000, '2026-02-10')]);
    expect(s[2].saldoFim, lessThan(0));
    expect(quandoFicaNegativo('2026-01-20'), isNull); // 1500 - 300 continua positivo
    await salvarConta({'tipo': 'Despesa', 'valor': 2000, 'vencimento': '2026-02-20'});
    await espera();
    final a = quandoFicaNegativo('2026-01-20')!;
    expect(a.data, '2026-02-20');
    expect(a.dias, 31);
  });

  test('empréstimo entre fazendas e retirada mexem no saldo, mas ficam fora do resultado', () async {
    final outra = await Db.inserir('propriedades', {'nome': 'Lavrinha'});
    await emprestarEntreFazendas(de: pid, para: outra, valor: 800, data: '2026-03-01');
    await lancarRetirada(200, '2026-03-02');
    await espera();
    expect(saldoEmCaixa(), -1000);
    expect(saldoDaFazenda(outra), 800);
    expect(saldoEntreFazendas()[outra], 800);
    expect(saldoEntreFazendas(pid: outra)[pid], -800);
    expect(relatorioFinanceiro(2026).despesas, 0);
    expect(relatorioFinanceiro(2026, todasPropriedades: true).receitas, 0);
    expect(retiradasDoAno(2026), 200);
    final lado = fazendasLadoALado(2026);
    expect(lado.map((x) => x.saldo), containsAll([-1000.0, 800.0]));
  });

  test('categorias, comparativo, fixo × variável, por cabeça e arroba', () async {
    await salvarConta({'tipo': 'Despesa', 'categoria': 'Mão de obra', 'valor': 2000, 'vencimento': '2026-04-05', 'pago': true, 'pago_em': '2026-04-05'});
    await salvarConta({'tipo': 'Despesa', 'categoria': 'Ração, sal e suplemento', 'valor': 1000, 'vencimento': '2026-04-06', 'pago': true, 'pago_em': '2026-04-06'});
    await salvarConta({'tipo': 'Despesa', 'categoria': 'Ração, sal e suplemento', 'valor': 500, 'vencimento': '2026-03-06', 'pago': true, 'pago_em': '2026-03-06'});
    for (var i = 0; i < 10; i++) {
      await Db.inserir('animais', {'propriedade_id': pid, 'brinco': '$i', 'status': 'Ativo'});
    }
    await Db.inserir('cotacoes', {'propriedade_id': pid, 'data': '2026-04-01', 'valor': 300.0});
    await espera();
    expect(despesasPorCategoria('2026-04').keys.first, 'Mão de obra');
    final racao = comparativoDoMes('2026-04').firstWhere((c) => c.categoria.startsWith('Ração'));
    expect(racao.pct(racao.mesAnterior), 100);
    final fv = fixoVariavel('2026-04');
    expect(fv.fixo, 2000);
    expect(fv.variavel, 1000);
    expect(despesaPorCabeca('2026-04'), 300);
    expect(emArrobas(3000), 10);
  });

  test('quem me deve por atraso, lançamento repetido, etiquetas e conferência', () async {
    await salvarConta({'tipo': 'Receita', 'participante': 'João', 'valor': 100, 'vencimento': '2026-05-01'});
    await salvarConta({'tipo': 'Receita', 'participante': 'Zé', 'valor': 50, 'vencimento': '2026-01-01'});
    await salvarConta({
      'tipo': 'Despesa', 'participante': 'Posto', 'valor': 250, 'vencimento': '2026-05-10', 'pago': true, 'pago_em': '2026-05-10',
      'etiquetas': ['reforma do curral'], 'conta_banco': 0,
    });
    await espera();
    final f = quemMeDeve('2026-05-20');
    expect(f[0].total, 100);
    expect(f[3].total, 50);
    expect(possivelRepetida({'tipo': 'Despesa', 'participante': 'posto', 'valor': 250, 'vencimento': '2026-05-12'}), isNotNull);
    expect(possivelRepetida({'tipo': 'Despesa', 'participante': 'posto', 'valor': 251, 'vencimento': '2026-05-12'}), isNull);
    expect(somaPorEtiqueta()['reforma do curral']?.despesas, 250);
    expect(naoConferidos(0).length, 1);
    await marcarConferido(naoConferidos(0).single, true);
    await informarExtrato(0, -250, '2026-05-31');
    await espera();
    expect(naoConferidos(0), isEmpty);
    expect(saldoAte(0, '2026-05-31'), extratosInformados()[0]!.saldo);
  });

  test('contas fixas: lançada uma vez por mês, aviso da que não chegou', () async {
    await salvarContaFixa({'descricao': 'Internet', 'tipo': 'Despesa', 'categoria': 'Outra despesa', 'valor': 120, 'dia': 5});
    await espera();
    expect(fixasAtrasadas('2026-06-04').length, 1);
    await lancarFixa(fixasDoMes('2026-06').single);
    await espera();
    expect(fixasDoMes('2026-06').single.lancada, isTrue);
    expect(fixasAtrasadas('2026-06-10'), isEmpty);
    expect(fixasDoMes('2026-07').single.lancada, isFalse);
  });

  test('assistente do saldo inicial, fechamento e relatórios', () async {
    expect(precisaAssistenteSaldo(), isTrue);
    await concluirAssistenteSaldo({0: 3000});
    await espera();
    expect(precisaAssistenteSaldo(), isFalse);
    expect(saldoEmCaixa(), 3000);
    await salvarConta({'tipo': 'Despesa', 'categoria': 'Mão de obra', 'valor': 900, 'vencimento': '2026-07-05', 'pago': true, 'pago_em': '2026-07-05'});
    await espera();
    expect(textoFechamentoDoMes('2026-07'), contains('Saiu: R\$ 900,00'));
    expect(htmlFechamentoDoAno(2026, '2026-12-25'), contains('Fechamento do ano 2026'));
    expect(htmlDespesasReceitas(de: '2026-01-01', ate: '2026-12-31', hoje: '2026-12-25'), contains('Lançamentos (1)'));
    expect(htmlRelatorioBanco('2026-12-25'), contains('Fluxo de caixa'));
  });

  test('pessoa da equipe limitada a uma fazenda só vê ela', () async {
    final outra = await Db.inserir('propriedades', {'nome': 'Lavrinha'});
    await espera();
    expect(Db.registros('propriedades').length, 2);
    Db.fazendasLiberadas = {outra};
    expect(Db.registros('propriedades').single['id'], outra);
    Db.fazendasLiberadas = null;
    expect(fazendasPermitidas({'fazendas': [outra]}), {outra});
    expect(fazendasPermitidas({}), isNull);
  });
}
