import 'package:eito_gestao_rural/dados/agendas_extras.dart';
import 'package:eito_gestao_rural/dados/assistente.dart';
import 'package:eito_gestao_rural/dados/balanco_rebanho.dart';
import 'package:eito_gestao_rural/dados/cadastro_animal.dart';
import 'package:eito_gestao_rural/dados/carbono.dart';
import 'package:eito_gestao_rural/dados/contratos.dart';
import 'package:eito_gestao_rural/dados/cria.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/dia_a_dia.dart';
import 'package:eito_gestao_rural/dados/dividas.dart';
import 'package:eito_gestao_rural/dados/iatf.dart';
import 'package:eito_gestao_rural/dados/indicadores.dart';
import 'package:eito_gestao_rural/dados/manejo.dart';
import 'package:eito_gestao_rural/dados/modo_ia.dart';
import 'package:eito_gestao_rural/dados/painel_gado.dart';
import 'package:eito_gestao_rural/dados/painel_indicadores.dart';
import 'package:eito_gestao_rural/dados/resultado.dart' show areaDePasto;
import 'package:eito_gestao_rural/dados/resumo_periodo.dart';
import 'package:eito_gestao_rural/dados/simulador.dart';
import 'package:eito_gestao_rural/dados/voz.dart';
import 'package:eito_gestao_rural/telas/balanco_rebanho.dart';
import 'package:eito_gestao_rural/telas/relatorios.dart' show animaisEmCarencia, diagnosticosAtrasados;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  const hoje = '2026-12-27';

  Reg reg(String t, int id) => Db.registro(t, id)!;
  Future<int> animal(String b, [Reg x = const {}]) => Db.inserir('animais',
      {'propriedade_id': Db.pid, 'brinco': b, 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca', ...x});
  Future<int> naFazenda(String t, Reg x) => Db.inserir(t, {'propriedade_id': Db.pid, ...x});
  String dia(int somar) => DateTime.now().add(Duration(days: somar)).toIso8601String().substring(0, 10);

  test('57. voz: "não" muda o sentido e não vira o contrário', () {
    expect(interpretarVoz('vaca 12 não está prenhe')?.produto, 'Vazia');
    expect(interpretarVoz('vaca 12 prenhe')?.produto, 'Prenhe');
    for (final f in ['vaca 12 não está vazia', 'vaca 12 não pariu', 'vaca 12 não foi inseminada', 'boi 12 não morreu']) {
      expect(interpretarVoz(f), isNull, reason: f);
    }
    expect(interpretarVoz('boi 12 morreu não sei de quê')?.tipo, TipoVoz.morte);
  });

  test('58. voz: a despesa usa o dinheiro, não a quantidade', () {
    double? v(String f) => interpretarVoz(f)?.valor;
    expect(v('gastei com 2 sacos de sal 180 reais'), 180);
    expect(v('gastei com 2 sacos de sal 180'), 180);
    expect(v(r'gastei R$ 90 com 3 litros de óleo'), 90);
    expect(v('paguei 350 de ração'), 350);
    expect(v('paguei 3 diárias 450'), 450);
  });

  test('59. ultrassom trocado de prenha para vazia: a gestação sai da ficha', () async {
    final v = await animal('10');
    final p = await naFazenda('protocolos', {'nome': 'Lote 1', 'inicio': '2026-12-01', 'femeas': [v]});
    await espera();
    expect(await lancarUsD0(p, v, 'Prenha 5/6', '2026-12-01'), isNull);
    await espera();
    expect(situacaoReprodutiva(reg('animais', v), hoje), startsWith('Prenhe'));
    expect(await lancarUsD0(p, v, 'Vazia', '2026-12-01'), isNull);
    await espera();
    expect(Db.registros('reproducoes'), isEmpty);
    expect(situacaoReprodutiva(reg('animais', v), hoje) ?? '', isNot(startsWith('Prenhe')));
  });

  test('60. lote de IATF: vaca vendida não fica faltando', () async {
    final a = await animal('1'), b = await animal('2');
    final p = await naFazenda('protocolos', {'nome': 'Lote 1', 'inicio': '2026-12-01', 'femeas': [a, b]});
    await Db.atualizar('animais', b, {'status': 'Vendido'});
    await espera();
    final r = pendenciasLote(reg('protocolos', p), '2026-12-11', diagnostico: false);
    expect([for (final x in r.faltam) x['brinco']], ['1']);
    expect(r.total, 1);
  });

  test('61. PDF do contador: sem casa, sem o que espera aprovação e só compra em "Compras"', () async {
    Future<void> conta(double v, [Reg x = const {}]) => naFazenda('contas',
        {'tipo': 'Despesa', 'categoria': 'Ração e sal', 'valor': v, 'pago': true, 'pago_em': '2026-11-10', 'vencimento': '2026-11-10', ...x});
    await conta(1000);
    await conta(700, {'pessoal': true});
    await conta(800, {'aprovar': true});
    await conta(1500, {'entre_fazendas': 'x'});
    await naFazenda('entradas', {'tipo': 'Rebanho existente', 'data': '2026-11-05', 'quantidade': 9});
    await espera();
    final h = htmlFechamento(2026, 11);
    expect(h, contains('1.000,00'));
    expect(h, isNot(contains('4.000,00')));
    expect(h, contains('Compras de gado (0)'));
  });

  test('62. arroba da venda sem peso de carcaça: peso vivo ÷ 30', () async {
    await naFazenda('saidas', {'tipo': 'Venda', 'data': '2026-12-01', 'quantidade': 1, 'peso_total': 600.0, 'valor_total': 6000.0});
    await espera();
    expect(PainelGado(hoje: hoje).vendas.single.arrobas, 20);
    expect(painelIndicadores(hoje).indicadores.firstWhere((i) => i.chave == 'venda').valor, 300);
  });

  test('63. valor do rebanho: comprado só conta depois da compra; o que já existia, desde o nascimento', () async {
    final e = await naFazenda('entradas', {'tipo': 'Compra', 'data': '2026-10-01', 'quantidade': 1});
    final x = await naFazenda('entradas', {'tipo': 'Rebanho existente', 'data': '2026-10-01', 'quantidade': 1});
    await animal('1', {'nascimento': '2024-01-01', 'entrada_id': e});
    await animal('2', {'nascimento': '2024-01-01', 'entrada_id': x});
    await espera();
    expect(valorDoRebanho(300, data: '2026-08-31').cabecas, 1);
    expect(valorDoRebanho(300, data: '2026-10-31').cabecas, 2);
  });

  test('63 e 64. transferido: conta na fazenda certa, e o pasto fica no histórico', () async {
    final origem = Db.pid;
    final outra = await Db.inserir('propriedades', {'nome': 'Outra'});
    final pasto = await naFazenda('piquetes', {'nome': 'Pasto 1'});
    final a = await animal('1', {'nascimento': '2024-01-01', 'criado_em': '2026-01-01', 'piquete_id': pasto});
    await espera();
    final s = await Db.transferirAnimais([a], outra, {'data': '2026-11-10'});
    await espera();
    expect(cabecasNoPiqueteEm(pasto, '2026-11-01'), 1);
    expect(cabecasNoPiqueteEm(pasto, '2026-11-20'), 0);
    expect(valorDoRebanho(300, data: '2026-10-31').cabecas, 1);
    expect(valorDoRebanho(300, data: '2026-11-30').cabecas, 0);
    // Corrigir a data leva o histórico junto; desfazer volta ao que era.
    await Db.corrigirTransferencia(s, {'data': '2026-11-15'});
    await espera();
    expect(cabecasNoPiqueteEm(pasto, '2026-11-12'), 1);
    await Db.desfazerTransferencia(s);
    await espera();
    expect(reg('animais', a)['propriedade_id'], origem);
    expect(reg('animais', a)['piquete_id'], pasto);
    expect(cabecasNoPiqueteEm(pasto, '2026-11-20'), 1);
  });

  test('64. retirar do pasto e voltar ao rebanho entram no histórico', () async {
    final pasto = await naFazenda('piquetes', {'nome': 'Pasto 1'});
    final a = await animal('1', {'criado_em': '2026-01-01', 'piquete_id': pasto});
    final b = await animal('2', {'criado_em': '2026-01-01', 'piquete_id': pasto});
    await espera();
    await Db.retirarDoPiquete([reg('animais', a)], pasto, '2026-06-01');
    final s = await Db.registrarSaida({'tipo': 'Empréstimo', 'data': '2026-07-01', 'propriedade_id': Db.pid}, [b]);
    await espera();
    expect(cabecasNoPiqueteEm(pasto, '2026-05-01'), 1); // a "2" está fora do rebanho e ainda não tem histórico
    expect(cabecasNoPiqueteEm(pasto, '2026-06-02'), 0);
    await Db.voltarAoRebanho(s, '2026-08-01');
    await espera();
    expect(reg('animais', b)['piquete_id'], pasto);
    expect(cabecasNoPiqueteEm(pasto, '2026-05-01'), 2);
    expect(cabecasNoPiqueteEm(pasto, '2026-07-10'), 0);
    expect(cabecasNoPiqueteEm(pasto, '2026-08-10'), 1);
  });

  test('65. Mover para outra fazenda registra a saída e a entrada', () async {
    final outra = await Db.inserir('propriedades', {'nome': 'Outra'});
    final pasto = await Db.inserir('piquetes', {'propriedade_id': outra, 'nome': 'Pasto B'});
    final a = await animal('1');
    await espera();
    await Db.moverAnimais([reg('animais', a)], {'propriedade_id': outra, 'piquete_id': pasto}, '2026-11-10');
    await espera();
    final s = Db.registros('saidas').single, e = Db.registros('entradas').single;
    expect([s['tipo'], s['propriedade_id'], s['data']], ['Transferência', Db.pid, '2026-11-10']);
    expect([e['tipo'], e['propriedade_id']], ['Transferência', outra]);
    expect([reg('animais', a)['propriedade_id'], reg('animais', a)['piquete_id']], [outra, pasto]);
    expect(Db.registros('pastagens').where((p) => p['piquete_id'] == pasto).single['tipo'], 'Entrada de animais');
  });

  test('66. sal: duas reposições no mesmo dia somam', () async {
    final pasto = await naFazenda('piquetes', {'nome': 'Pasto 1'});
    await animal('1', {'criado_em': '2026-01-01', 'piquete_id': pasto});
    await espera();
    for (final (d, kg) in [('2026-12-01', 25.0), ('2026-12-01', 30.0), ('2026-12-11', 25.0)]) {
      await salvarNoDiario('sal', {'data': d, 'piquete_id': pasto, 'produto': 'Sal', 'kg': kg});
    }
    await espera();
    expect(consumosCocho().single.kg, 55);
  });

  test('67. ponto: quem entrou à noite sai de madrugada na mesma marcação', () async {
    expect(await baterPonto('Zé', agora: DateTime(2026, 12, 10, 19)), 'entrada');
    await espera();
    expect(pontoAbertoAgora('Zé', agora: DateTime(2026, 12, 11, 5)), isNotNull);
    expect(await baterPonto('Zé', agora: DateTime(2026, 12, 11, 5)), 'saida');
    await espera();
    expect(minutosDoPonto(doDiario('ponto').single), 600);
    // Esqueceu de sair ontem cedo: hoje é uma chegada nova.
    await baterPonto('Ana', agora: DateTime(2026, 12, 10, 7));
    await espera();
    expect(await baterPonto('Ana', agora: DateTime(2026, 12, 11, 7)), 'entrada');
    await espera();
    expect(await baterPonto('Ana', agora: DateTime(2026, 12, 11, 17)), 'saida');
  });

  test('68. duas parcelas no mesmo dia: as duas saem do caixa', () async {
    final antes = [
      for (final v in [100.0, 250.0]) {'vencimento': '2026-12-10', 'valor': v, 'pago': false},
    ];
    final pagas = [for (final p in antes) {...p, 'pago': true, 'pago_em': '2026-12-10'}];
    final d = await naFazenda('dividas', {'tipo': 'Custeio', 'credor': 'Banco', 'parcelas': pagas});
    await espera();
    expect(parcelasForaDoCaixa().length, 2);
    await acertarParcelasNoCaixa(d, antes);
    await espera();
    expect({for (final c in Db.registros('contas')) c['valor']}, {100.0, 250.0});
    expect(parcelasForaDoCaixa(), isEmpty);
  });

  test('69. estoque para os manejos: só o da fazenda aberta', () async {
    final outra = await Db.inserir('propriedades', {'nome': 'Outra'});
    await animal('1');
    final i = await Db.inserir('insumos', {'propriedade_id': outra, 'nome': 'Vacina de raiva', 'categoria': 'Vacina', 'unidade': 'dose'});
    await espera();
    for (var m = 1; m <= 12; m++) {
      for (final f in estoqueParaManejos('2026-${'$m'.padLeft(2, '0')}-01', dias: 31)) {
        expect(f.insumos, isNot(contains(i)));
      }
    }
  });

  test('70. folha para o Funrural: diária trabalhada e o pagamento dela não somam duas vezes', () async {
    final f = await naFazenda('funcionarios', {'nome': 'Zé'});
    await naFazenda('pagamentos_func', {'funcionario_id': f, 'tipo': 'Diárias trabalhadas', 'data': '2026-12-01', 'valor': 500.0});
    await naFazenda('pagamentos_func', {'funcionario_id': f, 'tipo': 'Salário', 'data': '2026-12-05', 'valor': 500.0});
    await espera();
    expect(receitaEFolha12Meses(hoje).$2, 500);
  });

  test('71. vaca comprada adulta não é tratada como novilha', () async {
    final e = await naFazenda('entradas', {'tipo': 'Compra', 'data': '2025-01-01', 'quantidade': 1});
    final v = await animal('1', {'entrada_id': e}), n = await animal('2', {'categoria': 'Novilha', 'nascimento': '2024-06-01'});
    for (final x in [v, n]) {
      await Db.inserir('reproducoes', {'femea_id': x, 'tipo': 'IATF', 'data': '2026-04-01', 'diagnostico': 'Prenhe', 'parto_previsto': '2027-01-10'});
    }
    for (final m in [v, n]) {
      await animal('c$m', {'categoria': 'Bezerro', 'sexo': 'M', 'mae_id': m, 'pai': 'Touro X', 'nascimento': '2026-02-01', 'parto_dificuldade': 1, 'origem': 'Nascimento'});
    }
    await espera();
    final p = facilidadePorTouro().single;
    expect([p.partos, p.novilhas], [2, 1]);
    // Sem as crias, para ver a lista do parto.
    for (final c in Db.registros('animais').where((a) => a['mae_id'] != null).toList()) {
      await Db.excluir('animais', c['id'] as int, lixeira: false);
    }
    await espera();
    expect({for (final x in vacasParaParir(hoje)) x.vaca['brinco']: x.novilha}, {'1': false, '2': true});
  });

  test('72. contrato no meio do mês: valor pelos dias e vencimento depois do início', () async {
    final c = await salvarContrato({
      'propriedade_id': Db.pid, 'tipo': 'Arrendamento', 'parte': 'João', 'papel': 'pago',
      'inicio': '2026-11-21', 'fim': '2027-02-14', 'valor_mensal': 3000.0, 'dia_vencimento': 5,
    });
    await espera();
    final r = reg('contratos', c);
    final cheio = valorDoMes(r, '2026-12');
    expect(cheio, greaterThan(0));
    expect(valorDoMes(r, '2026-11'), closeTo(cheio / 3, 0.01));
    expect(valorDoMes(r, '2027-02'), closeTo(cheio / 2, 0.01));
    await lancarCobranca(r, '2026-11');
    await lancarCobranca(r, '2026-12');
    await espera();
    expect({for (final x in Db.registros('contas')) x['vencimento']}, {'2026-12-05'});
  });

  test('73. Pergunte ao Eito: custos com as contas pagas, e primípara é vaca', () async {
    await naFazenda('contas', {'tipo': 'Despesa', 'categoria': 'Ração e sal', 'valor': 400.0, 'pago': true, 'pago_em': '2026-12-10', 'vencimento': '2026-12-10'});
    await animal('1');
    await animal('2', {'categoria': 'Primípara'});
    await espera();
    expect(responder('Quanto gastei este mês?', hoje).texto, contains('400,00'));
    expect(responder('Quantas vacas eu tenho?', hoje).texto, contains('2'));
  });

  test('74. fazenda de exemplo: as vacinas usam o nome das telas', () async {
    await criarFazendaExemplo(agora: DateTime(2026, 12, 27));
    await espera();
    final tipos = {for (final s in Db.registros('sanidade')) s['tipo']};
    expect(tipos, contains('Vacinação'));
    expect(tipos, isNot(contains('Vacina')));
  });

  test('75 e 76. carência da origem aparece no relatório e vale até o fim do dia', () async {
    final a = await animal('1', {'carencia_ate': dia(0)});
    await animal('2', {'carencia_ate': dia(-1)});
    await espera();
    expect(emCarencia([a], dia(0)).single.libera, dia(1));
    expect([for (final x in await animaisEmCarencia()) x['brinco']], ['1']);
  });

  testWidgets('77 e 78. balanço: transferência na origem e no destino, e compra só o que foi comprado', (t) async {
    t.view.physicalSize = const Size(1600, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      final origem = Db.pid;
      final outra = await Db.inserir('propriedades', {'nome': 'Outra'});
      final a = await animal('1', {'nascimento': '2020-01-01'});
      await animal('2', {'nascimento': '2020-01-01'});
      final c = await naFazenda('entradas', {'tipo': 'Compra', 'data': '2026-03-01', 'quantidade': 1});
      final x = await naFazenda('entradas', {'tipo': 'Rebanho existente', 'data': '2026-03-01', 'quantidade': 1});
      await animal('3', {'nascimento': '2020-01-01', 'entrada_id': c});
      await animal('4', {'nascimento': '2020-01-01', 'entrada_id': x});
      await espera();
      await Db.transferirAnimais([a], outra, {'data': '2026-06-01'});
      await espera();
      List<int> n() {
        final b = balancoRebanho('2026-01-01', '2026-12-31');
        return [b.soma((l) => l.inicial), b.soma((l) => l.compras), b.soma((l) => l.outrasEntradas), b.soma((l) => l.outras), b.soma((l) => l.finalCalc), b.soma((l) => l.mudancaFaixa)];
      }

      expect(n(), [2, 1, 1, 1, 3, 0]);
      await Db.selecionarPropriedade(outra);
      await espera();
      expect(n(), [0, 0, 1, 0, 1, 0]);
      await Db.selecionarPropriedade(origem);
    });
    await t.pumpWidget(const MaterialApp(home: BalancoRebanhoPage()));
    await t.pumpAndSettle();
    expect(find.text('Outras +'), findsOneWidget);
    expect(find.text('Outras −'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('79. projeção de abate conta de hoje, não da última pesagem', () {
    final a = {'id': 1};
    final ps = [
      {'data': '2026-08-28', 'peso': 400.0},
      {'data': '2026-10-27', 'peso': 460.0},
    ];
    expect(projetarAnimal(a, ps, 540)!.dias, 80);
    expect(projetarAnimal(a, ps, 540, hoje: '2026-11-26')!.dias, 50);
    expect(projetarAnimal(a, ps, 540, hoje: '2027-03-01')!.dias, 0);
  });

  test('80. dossiê de crédito: o caixa previsto soma todas as fazendas', () async {
    final outra = await Db.inserir('propriedades', {'nome': 'Outra'});
    await Db.inserir('contas', {'propriedade_id': outra, 'tipo': 'Despesa', 'categoria': 'Ração e sal', 'valor': 900.0, 'pago': true, 'pago_em': '2026-11-10', 'vencimento': '2026-11-10'});
    await Db.inserir('dividas', {'propriedade_id': outra, 'tipo': 'Custeio', 'parcelas': [{'vencimento': '2027-01-10', 'valor': 5000.0, 'pago': false}]});
    await espera();
    double parcelasDe(FluxoCaixa f) => f.meses.fold(0, (s, m) => s + m.parcelas);
    final so = fluxoCaixa(hoje), todas = fluxoCaixa(hoje, todasPropriedades: true);
    expect([so.custoMensal, parcelasDe(so)], [0, 0]);
    expect([todas.custoMensal, parcelasDe(todas)], [300, 5000]);
  });

  test('81 e 82. simulador e painel usam o mesmo gasto e a mesma área', () async {
    await naFazenda('piquetes', {'nome': 'Pasto 1', 'area_ha': 12.0, 'area': 12.0});
    await naFazenda('piquetes', {'nome': 'Pasto 2', 'area_ha': 8.0, 'area': 8.0});
    await animal('1');
    await naFazenda('contas', {'tipo': 'Despesa', 'categoria': 'Ração e sal', 'valor': 1200.0, 'pago': true, 'pago_em': '2026-11-10', 'vencimento': '2026-11-10'});
    await espera();
    final p = painelIndicadores(hoje), c = cenarioAtual(hoje);
    expect(p.area, 20);
    expect([c.areaHa, areaDePasto(), pegadaCarbono(hoje).areaHa], [20, 20, 20]);
    expect(c.custoCabMes, closeTo(p.indicadores.firstWhere((i) => i.chave == 'desembolso').valor!, 0.5));
  });

  test('83. diagnóstico atrasado: vale o dia do protocolo', () async {
    final a = await animal('1'), b = await animal('2');
    final p = await naFazenda('protocolos', {'nome': 'Palpação', 'inicio': dia(-50), 'femeas': [a], 'dg_dias': 50});
    await Db.inserir('reproducoes', {'femea_id': a, 'tipo': 'IATF', 'data': dia(-40), 'protocolo_id': p, 'diagnostico': 'Pendente'});
    await Db.inserir('reproducoes', {'femea_id': b, 'tipo': 'IA', 'data': dia(-40), 'diagnostico': 'Pendente'});
    await espera();
    expect([for (final r in await diagnosticosAtrasados()) r['femea_id']], [b]);
  });

  test('84 e 85. resumo: parto previsto só de vaca ativa, e a mesma conta de nascidos em todo lugar', () async {
    final v = await animal('1'), vendida = await animal('2', {'status': 'Vendido'});
    for (final x in [v, vendida]) {
      await Db.inserir('reproducoes', {'femea_id': x, 'tipo': 'IATF', 'data': '2026-03-01', 'diagnostico': 'Prenhe', 'parto_previsto': '2026-12-15'});
    }
    final e = await naFazenda('entradas', {'tipo': 'Compra', 'data': '2026-12-20', 'quantidade': 1});
    await animal('b1', {'mae_id': v, 'nascimento': '2026-12-05', 'categoria': 'Bezerra'});
    await animal('b2', {'origem': 'Nascimento', 'nascimento': '2026-12-06', 'categoria': 'Bezerra'});
    await animal('b3', {'mae_id': v, 'entrada_id': e, 'nascimento': '2026-12-07', 'categoria': 'Bezerra'});
    await espera();
    final r = ResumoPeriodo.mes(2026, 12);
    expect([r.partosPrevistos, r.nascimentos], [1, 2]);
    expect(compararAnos(2026, hoje: hoje).firstWhere((l) => l.rotulo.toLowerCase().contains('nasc')).atual, 2);
    expect(responder('Quantos nascimentos este mês?', hoje).texto, contains('2'));
  });
}
