import 'package:eito_gestao_rural/dados/confinamento.dart';
import 'package:eito_gestao_rural/dados/confinamento_extras.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/estoque.dart';
import 'package:eito_gestao_rural/tema.dart';
import 'package:eito_gestao_rural/telas/confinamento.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'rede_falsa.dart';

void main() {
  late int lote, silagem, racao, id;
  late List<int> animais;
  Ciclo ciclo([int? i]) => Ciclo(Db.registro('confinamentos', i ?? id)!);

  // 10 bois de 400 kg desde 01/10: silagem (50% MS, R$ 0,50) por 14 dias, depois ração (80% MS, R$ 1).
  Future<void> montar() async {
    lote = await Db.inserir('lotes', {'propriedade_id': Db.pid, 'nome': 'Bois'});
    animais = [
      for (var i = 0; i < 10; i++)
        await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '$i', 'sexo': 'M', 'status': 'Ativo', 'lote_id': lote}),
    ];
    silagem = await Db.inserir('insumos', {'propriedade_id': Db.pid, 'nome': 'Silagem', 'kg_saco': 1, 'preco_saco': 0.5});
    racao = await Db.inserir('insumos', {'propriedade_id': Db.pid, 'nome': 'Ração', 'kg_saco': 1, 'preco_saco': 1.0});
    await entradaEstoque(silagem, 5000, data: '2026-10-01');
    await entradaEstoque(racao, 1000, data: '2026-10-01');
    id = await Db.inserir('confinamentos', {
      'propriedade_id': Db.pid, 'nome': 'Curral 1', 'lote_id': lote, 'data_entrada': '2026-10-01', 'cabecas': 10, 'peso_entrada': 400.0,
      'valor_compra': 3000.0, 'insumo_id': silagem, 'ms': 50, 'kg_cab_dia': 16.0, 'gmd_previsto': 1.5, 'meta_peso': 550.0,
      'rend_entrada': 50, 'rend_saida': 54, 'custo_fixo_dia': 2.0, 'tratos_dia': 4, 'cocho_m': 4.0, 'fase': 0,
      'fases': [
        {'nome': 'Adaptação', 'dias': 14, 'insumo_id': silagem, 'ms': 50},
        {'nome': 'Terminação', 'dias': null, 'insumo_id': racao, 'ms': 80},
      ], //
    });
    await Db.salvarConfig('abate', {'arroba': 300.0});
    await pumpEventQueue();
  }

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  test('trocar a dieta não muda o consumo nem o custo que já passou', () async {
    await montar();
    // Leitura antiga, sem a matéria seca anotada.
    await Db.inserir('cocho', {'propriedade_id': Db.pid, 'confinamento_id': id, 'data': '2026-10-01', 'cabecas': 10, 'kg_fornecido': 160.0});
    await registrarCocho(ciclo(), data: '2026-10-02', kgPrevisto: 160, kgFornecido: 160, baixar: false);
    await pumpEventQueue();
    expect(ciclo().consumoMS, closeTo(8, 1e-9));
    await trocarFase(ciclo());
    await pumpEventQueue();
    final c = ciclo();
    expect(c.faseAtual, 1);
    expect(c.dieta, 'Ração');
    expect(c.consumoMS, closeTo(8, 1e-9));
    expect(c.custoAlimentar, closeTo(160, 1e-9)); // 320 kg a R$ 0,50
    // Mesma matéria seca na dieta nova: 8 ÷ 0,8 = 10 kg por cabeça.
    expect(c.trato('2026-10-03', 2), closeTo(100, 1e-9));
  });

  test('reabrir volta para a cotação e o rendimento de agora', () async {
    await montar();
    await encerrarCiclo(ciclo(), data: '2026-11-01', pesoSaida: 450, rendReal: 50, arroba: 250);
    await pumpEventQueue();
    expect(ciclo().arroba, 250);
    await reabrirCiclo(ciclo());
    await pumpEventQueue();
    final c = ciclo();
    expect((c.aberto, c.arroba, c.rendSaida, c.cabecas), (true, 300, .54, 10));
  });

  test('avisos: leitura, fase, saída e pesagem', () async {
    await montar();
    List<TipoAvisoCocho> em(String d) => [for (final a in avisosConfinamento(d)) a.tipo];
    expect(em('2026-10-05'), [TipoAvisoCocho.leitura]);
    expect(em('2026-10-15'), [TipoAvisoCocho.leitura, TipoAvisoCocho.fase]);
    expect(em('2027-01-03'), TipoAvisoCocho.values);
    await registrarCocho(ciclo(), data: '2026-10-05', kgPrevisto: 160, kgFornecido: 160);
    await pumpEventQueue();
    expect(em('2026-10-05'), isEmpty);
  });

  test('ração até a saída, fase por fase, e o custo projetado', () async {
    await montar();
    // 100 dias: 14 de silagem (160 kg/dia) e 86 de ração (100 kg/dia).
    expect([for (final t in ciclo().trechosAteASaida('2026-10-01')) (t.dias, t.kgCab)], [(14, 16.0), (86, 10.0)]);
    final n = {for (final x in racaoAteASaida('2026-10-01')) x.nome: x};
    expect(n['Silagem']!.precisa, closeTo(2240, 1e-6));
    expect(n['Silagem']!.falta, 0);
    expect(n['Silagem']!.dias, 31);
    expect(n['Ração']!.falta, closeTo(7600, 1e-6));
    expect(n['Ração']!.dias, isNull); // ainda não é usada
    expect(ciclo().resultado('2026-10-01', naSaida: true).custoCab, closeTo(14 * 8 + 86 * 10 + 200, 1e-6));
    // Fase vencida e não trocada: daqui para a frente conta a próxima.
    expect([for (final t in ciclo().trechosAteASaida('2026-10-21')) t.dias], [80]);
  });

  test('ração pronta sai antes dos ingredientes', () async {
    await montar();
    final f = await Db.inserir('formulas', {
      'propriedade_id': Db.pid, 'nome': 'F', 'itens': [{'insumo_id': racao, 'kg': 50}, {'insumo_id': silagem, 'kg': 50}], //
    });
    await pumpEventQueue();
    await baterRacao(Db.registro('formulas', f)!, data: '2026-10-01', kgBatidos: 1000);
    await atualizarCiclo(ciclo(), {'formula_id': f, 'insumo_id': null, 'fases': null, 'meta_peso': null, 'meta_dias': 20, 'ms': 50});
    await pumpEventQueue();
    // 20 dias × 160 kg = 3.200; 1.000 já batidos; 1.100 de cada.
    for (final n in racaoAteASaida('2026-10-01')) {
      expect(n.precisa, closeTo(1100, 1e-6));
    }
  });

  test('trato dividido na mensagem e cocho por cabeça', () async {
    await montar();
    expect(ciclo().linhaTrato(160), contains('em 4 tratos de 40 kg'));
    expect(ciclo().cochoPorCabeca, closeTo(40, 1e-9));
  });

  test('mais um dia: usa o ganho das duas últimas pesagens', () async {
    await montar();
    // R$ 8 de trato + R$ 2 por dia; 1 kg rende 0,54 ÷ 15 × 300 = R$ 10,80.
    var d = ciclo().maisUmDia('2026-10-01')!;
    expect(d.custo, closeTo(10, 1e-9));
    expect(d.rende, closeTo(16.2, 1e-9));
    for (final (dia, kg) in [('2026-10-31', 460.0), ('2026-11-30', 484.0)]) {
      for (final a in animais) {
        await Db.inserir('pesagens', {'animal_id': a, 'data': dia, 'peso': kg});
      }
    }
    await pumpEventQueue();
    d = ciclo().maisUmDia('2026-11-30')!;
    expect(d.gmd, closeTo(0.8, 1e-9));
    expect(d.rende, lessThan(d.custo));
    expect(d.gmdEmpate, closeTo(10 / 10.8, 1e-9));
  });

  test('vacina do lote entra no custo, só a parte dele e do ciclo', () async {
    await montar();
    final fora = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': 'X', 'sexo': 'M', 'status': 'Ativo'});
    await Db.inserir('insumos', {'propriedade_id': Db.pid, 'nome': 'Vacina', 'unidade': 'dose', 'kg_saco': 10, 'preco_saco': 40.0});
    await pumpEventQueue();
    await Db.lancarSanidade([...animais, fora], {'data': '2026-10-02', 'tipo': 'Vacinação', 'produto': 'Vacina'});
    await Db.lancarSanidade(animais, {'data': '2026-09-01', 'tipo': 'Vacinação', 'produto': 'Vacina'});
    await Db.inserir('custos', {'propriedade_id': Db.pid, 'lote_id': lote, 'categoria': 'Sanidade', 'valor': 60.0, 'data': '2026-10-03'});
    await pumpEventQueue();
    expect(ciclo().custoSanidade, closeTo(100, 1e-6)); // 10 doses a R$ 4 + R$ 60
    expect(ciclo().resultado('2026-10-01').custoCab, closeTo(10, 1e-6));
  });

  test('simulado x real e comparação dos encerrados', () async {
    await montar();
    await Db.atualizar('confinamentos', id, {'simulado': {'dias': 100, 'gmd': 1.5, 'lucro': 100.0}});
    await encerrarCiclo(ciclo(), data: '2026-12-30', pesoSaida: 580, rendReal: 54, arroba: 300);
    final ruim = await Db.inserir('confinamentos', {
      'propriedade_id': Db.pid, 'nome': 'Curral 2', 'data_entrada': '2026-11-01', 'cabecas': 10, 'peso_entrada': 400.0, 'valor_compra': 5900.0,
      'insumo_id': racao, 'kg_cab_dia': 10.0, 'encerrado': true, 'data_saida': '2026-12-31', 'cabecas_saida': 10, 'peso_saida': 480.0,
      'rend_real': 54, 'arroba_venda': 300.0, //
    });
    await Db.inserir('confinamentos', {'propriedade_id': Db.pid, 'nome': 'Sem compra', 'data_entrada': '2026-11-01', 'encerrado': true, 'data_saida': '2026-12-31'});
    await pumpEventQueue();
    final l = {for (final x in simuladoXReal(ciclo(), '2027-02-01')) x.nome: x};
    expect(l['Ganho por dia (kg)']!.real, closeTo(2, 1e-9));
    expect(l['Ganho por dia (kg)']!.melhor, isTrue);
    expect(l['Dias de cocho']!.melhor, isTrue);
    expect([for (final g in compararCiclos(ComparaCiclos.ciclo)) g.nome], ['Curral 1', 'Curral 2']);
    expect(compararCiclos(ComparaCiclos.dieta).map((g) => g.nome), ['Silagem', 'Ração']);
    expect(compararCiclos(ComparaCiclos.mes).first.nome, 'Entrada em outubro');
    expect(ciclosComparaveis().any((c) => c.id == ruim), isTrue);
    expect(ciclosComparaveis().length, 2);
  });

  testWidgets('encerrar com animal em carência pede confirmação', (t) async {
    redeFalsa();
    t.view.physicalSize = const Size(420, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await montar();
      final hoje = DateTime.now().toIso8601String().substring(0, 10);
      await Db.lancarSanidade([animais.first], {'data': hoje, 'tipo': 'Antiparasitário', 'produto': 'Ivermectina', 'carencia': 35});
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await t.pumpWidget(MaterialApp(theme: temaEito(), home: CicloPage(id)));
    await t.pumpAndSettle();
    expect(find.textContaining('40 cm por cabeça'), findsOneWidget);
    await t.tap(find.text('Encerrar o ciclo (saída do curral)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Encerrar'));
    await t.pumpAndSettle();
    expect(find.text('1 animal em carência'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(ciclo().aberto, isTrue);
  });

  testWidgets('cadastro em fases exige duas dietas', (t) async {
    redeFalsa();
    t.view.physicalSize = const Size(420, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(montar);
    await t.pumpWidget(const MaterialApp(home: CicloFormPage()));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Curral ou baia *'), 'Novo');
    await t.enterText(find.widgetWithText(TextField, 'Peso médio de entrada *'), '380');
    await t.tap(find.text('Dieta em fases'));
    await t.pumpAndSettle();
    await t.tap(find.text('SALVAR'));
    await t.pump();
    expect(find.textContaining('pelo menos duas fases'), findsOneWidget);
    for (final (i, nome) in [(0, 'Silagem'), (2, 'Ração')]) {
      await t.tap(find.byWidgetPredicate((w) => w is DropdownButtonFormField<String>).at(i));
      await t.pumpAndSettle();
      await t.tap(find.text(nome).last);
      await t.pumpAndSettle();
    }
    await t.tap(find.text('SALVAR'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await t.pumpAndSettle();
    final novo = Db.registros('confinamentos').firstWhere((c) => c['nome'] == 'Novo');
    expect(novo['insumo_id'], silagem);
    expect(Ciclo(novo).fases.map((f) => f.nome), ['Adaptação', 'Terminação']);
  });
}
