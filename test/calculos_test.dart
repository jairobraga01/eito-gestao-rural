import 'package:eito_gestao_rural/dados/confinamento.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/dados/importar_historico.dart';
import 'package:eito_gestao_rural/dados/imposto_renda.dart';
import 'package:eito_gestao_rural/telas/sanidade.dart' show doseECarencia;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cálculos corrigidos na auditoria interna nº 2 (PR 3).
void main() {
  late int pid;

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    pid = Db.pid;
  });

  tearDown(() async {
    Db.papel.value = 'dono';
    await Db.encerrar();
  });

  test('diagnóstico da planilha compara a palavra inteira (4.3)', () {
    for (final p in ['P', 'Prenhe', 'positivo', '+', 'Cheia', 'P+']) {
      expect(diagnosticoDaPlanilha(p), 'Prenhe', reason: p);
    }
    for (final v in ['V', 'Vazia', '-', 'Perda', 'Perdeu', 'Não']) {
      expect(diagnosticoDaPlanilha(v), 'Vazia', reason: v);
    }
    for (final x in ['Pendente', 'Pariu', 'Para diagnosticar', 'Provável', 'Ver depois']) {
      expect(diagnosticoDaPlanilha(x), 'Pendente', reason: x);
    }
  });

  test('dose do manejo convertida para a unidade do insumo (1.3)', () {
    expect(doseNaUnidade('5', 'dose'), 5);
    expect(doseNaUnidade('5 ml', 'ml'), 5);
    expect(doseNaUnidade('0,5 L', 'ml'), 500);
    expect(doseNaUnidade('100 g', 'kg'), closeTo(0.1, 1e-9));
    expect(doseNaUnidade('2 doses', 'dose'), 2);
    expect(doseNaUnidade('5 ml', 'dose'), isNull);
    expect(doseNaUnidade('10 ml', 'un'), isNull);
    expect(doseNaUnidade('', 'ml'), isNull);
  });

  test('vacina em doses com "5 ml" baixa 1 dose por animal (1.3)', () async {
    final vacina = await Db.inserir('insumos', {'propriedade_id': pid, 'nome': 'Clostridial', 'unidade': 'dose'});
    final ids = [
      for (var i = 0; i < 10; i++)
        await Db.inserir('animais', {'propriedade_id': pid, 'brinco': '$i', 'sexo': 'F', 'status': 'Ativo'}),
    ];
    await Db.lancarSanidade(ids, {'data': '2026-12-06', 'tipo': 'Vacinação', 'produto': 'Clostridial', 'dose': '5 ml'});
    await pumpEventQueue();
    final baixa = Db.registros('estoque').where((e) => e['insumo_id'] == vacina).single;
    expect(baixa['qtd'], -10);
  });

  test('carência por produto quando há vários no manejo (8.3)', () {
    final por = {'Antibiótico': ('20 ml', 28), 'Aftosa': ('5 ml', 0)};
    expect(doseECarencia('Antibiótico', 2, por, dose: '5 ml', carencia: 0), {'dose': '20 ml', 'carencia': 28});
    expect(doseECarencia('Aftosa', 2, por, dose: '5 ml', carencia: 0), {'dose': '5 ml', 'carencia': 0});
    expect(doseECarencia('Ivermectina', 1, por, dose: '10 ml', carencia: 35), {'dose': '10 ml', 'carencia': 35});
  });

  test('vender antes de encerrar o ciclo conta as cabeças vendidas (3.4)', () async {
    final lote = await Db.inserir('lotes', {'propriedade_id': pid, 'nome': 'Curral'});
    final bois = [
      for (var i = 0; i < 5; i++)
        await Db.inserir('animais', {'propriedade_id': pid, 'brinco': 'B$i', 'sexo': 'M', 'status': 'Ativo', 'lote_id': lote}),
    ];
    final id = await Db.inserir('confinamentos',
        {'propriedade_id': pid, 'nome': 'C1', 'lote_id': lote, 'data_entrada': '2026-08-01', 'cabecas': 5});
    await Db.registrarSaida({'propriedade_id': pid, 'tipo': 'Venda', 'data': '2026-11-30'}, bois.take(4).toList());
    await Db.registrarSaida({'propriedade_id': pid, 'tipo': 'Morte', 'data': '2026-09-10'}, [bois.last]);
    await pumpEventQueue();
    await encerrarCiclo(Ciclo(Db.registro('confinamentos', id)!), data: '2026-12-01', pesoSaida: 580, arroba: 310);
    await pumpEventQueue();
    expect(Db.registro('confinamentos', id)!['cabecas_saida'], 4);
  });

  test('rebanho importado sem data de entrada é estoque inicial no IR (2.3)', () async {
    for (var i = 0; i < 3; i++) {
      await Db.inserir('animais', {'propriedade_id': pid, 'brinco': 'I$i', 'sexo': 'F', 'status': 'Ativo', 'origem': 'Compra'});
    }
    await Db.inserir('animais',
        {'propriedade_id': pid, 'brinco': 'C1', 'sexo': 'F', 'status': 'Ativo', 'origem': 'Compra', 'data_entrada': '2026-05-01'});
    await pumpEventQueue();
    final r = movimentacaoRebanho(DateTime.now().year);
    expect(r.aquisicoes, DateTime.now().year == 2026 ? 1 : 0);
    expect(r.semDataDeEntrada, 3);
  });

  test('trazer do rebanho de outro ano e de todas as propriedades (9.1)', () async {
    final outra = await Db.inserir('propriedades', {'nome': 'Lavrinha'});
    await Db.inserir('saidas', {'propriedade_id': outra, 'tipo': 'Venda', 'data': '2025-12-20', 'valor_total': 180000.0});
    await pumpEventQueue();
    expect(await trazerDoRebanho(2025), 0); // só a propriedade aberta
    expect(await trazerDoRebanho(2025, todas: true), 1);
    await pumpEventQueue();
    final c = Db.registros('contas').single;
    expect((c['propriedade_id'], c['valor']), (outra, 180000.0));
  });

  test('zootecnista corrige o trato sem dobrar custo e estoque (1.4)', () async {
    final custo = await Db.inserir('custos', {'propriedade_id': pid, 'valor': 500.0, 'data': '2026-10-01'});
    await Db.inserir('estoque', {'propriedade_id': pid, 'insumo_id': 1, 'qtd': -500.0, 'grupo': '$custo'});
    final cocho = await Db.inserir('cocho', {'propriedade_id': pid, 'custo_id': custo, 'data': '2026-10-01'});
    await pumpEventQueue();
    await Db.iniciar('teste', papel: 'zootecnista'); // reabre sem os custos na memória
    expect(Db.registro('custos', custo), isNull);
    await Db.excluir('cocho', cocho);
    await pumpEventQueue();
    final doc = await Db.banco.collection('usuarios').doc('teste').collection('custos').doc('$custo').get();
    expect(doc.exists, isFalse);
    expect(Db.registros('estoque').where((e) => e['grupo'] == '$custo'), isEmpty);
  });
}
