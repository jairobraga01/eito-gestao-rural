import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/dia_a_dia.dart' show doDiario;
import 'package:eito_gestao_rural/dados/enfermaria.dart';
import 'package:eito_gestao_rural/dados/ferias.dart';
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/dados/manejo.dart';
import 'package:eito_gestao_rural/dados/mortes_pasto.dart';
import 'package:eito_gestao_rural/dados/retrospectiva.dart';
import 'package:eito_gestao_rural/dados/ronda.dart';
import 'package:eito_gestao_rural/dados/tanque_diesel.dart';
import 'package:eito_gestao_rural/dados/tropa.dart';
import 'package:eito_gestao_rural/dados/vendedores_gado.dart';
import 'package:eito_gestao_rural/telas/animais.dart' show AnimaisPage;
import 'package:eito_gestao_rural/telas/enfermaria.dart';
import 'package:eito_gestao_rural/telas/fila_do_dia.dart';
import 'package:eito_gestao_rural/telas/retrospectiva.dart';
import 'package:eito_gestao_rural/telas/tropa.dart' show CavaloFormPage, TropaPage;
import 'package:eito_gestao_rural/telas/vendas.dart' show causaDaMorte;
import 'package:eito_gestao_rural/tema.dart';
import 'package:eito_gestao_rural/util/util.dart' show hojeIso;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Férias, enfermaria, vendedores, cavalos, tanque, ronda, mortes por pasto e retrospectiva.
void main() {
  late int pid;

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    pid = Db.pid;
  });
  tearDown(Db.encerrar);

  Reg reg(String tabela, int id) => Db.registro(tabela, id)!;

  group('Férias', () {
    Future<Reg> pessoa(String? admissao, [Map<String, Object?> mais = const {}]) async {
      final id = await salvarFuncionario({'nome': 'Fulano', 'vinculo': vinculoCarteira, 'admissao': admissao, ...mais});
      await pumpEventQueue();
      return reg('funcionarios', id);
    }

    test('sem admissão, primeiro ano e quem já trabalhava antes do Eito', () async {
      expect(situacaoFerias(await pessoa(null), '2026-12-29').situacao, SituacaoFerias.semAdmissao);
      final novo = situacaoFerias(await pessoa('2026-03-10'), '2026-12-29');
      expect((novo.situacao, novo.proximoDireito), (SituacaoFerias.aindaNao, '2027-03-10'));
      final antigo = await pessoa('2020-03-10');
      expect(situacaoFerias(antigo, '2026-12-29').situacao, SituacaoFerias.informar);
      await informarFeriasAntigas(antigo, 6);
      await pumpEventQueue();
      expect(situacaoFerias(reg('funcionarios', antigo['id'] as int), '2026-12-29').situacao, SituacaoFerias.emDia);
    });

    test('o prazo: a tirar, urgente e vencida', () async {
      final f = await pessoa('2025-03-10'); // ano até 09/03/2026, tirar até 09/03/2027
      final s = situacaoFerias(f, '2026-04-01');
      expect(s.situacao, SituacaoFerias.aTirar);
      expect((s.primeiro!.de, s.primeiro!.ate, s.primeiro!.limite), ('2025-03-10', '2026-03-09', '2027-03-09'));
      expect(s.primeiro!.comecarAte, '2027-02-08'); // 30 dias terminam em 09/03
      expect(s.primeiro!.avisarAte, '2027-01-09');
      expect(situacaoFerias(f, '2026-12-29').situacao, SituacaoFerias.urgente);
      expect(situacaoFerias(f, '2027-02-09').situacao, SituacaoFerias.vencida);
      expect(feriasUrgentes('2026-12-29'), hasLength(1));
    });

    test('lançar em pedaços, vender 10 dias e apagar', () async {
      final f = await pessoa('2025-03-10');
      await lancarFerias(f, inicio: '2026-05-04', dias: 15);
      await pumpEventQueue();
      var s = situacaoFerias(reg('funcionarios', f['id'] as int), '2026-06-01');
      expect(s.primeiro!.faltam, 15);
      await lancarFerias(f, inicio: '2026-08-03', dias: 5, vendidos: 10);
      await pumpEventQueue();
      final cheio = reg('funcionarios', f['id'] as int);
      expect(situacaoFerias(cheio, '2026-09-01').situacao, SituacaoFerias.emDia);
      expect(erroDasFerias(cheio, '2026-05-10', 10, 0), contains('Já há férias'));
      expect(erroDasFerias(cheio, '2025-10-10', 10, 0), contains('primeiro ano'));
      expect(erroDasFerias(cheio, '2027-04-05', 25, 10), contains('passam de 30'));
      await apagarFerias(cheio, feriasLancadas(cheio).first);
      await pumpEventQueue();
      s = situacaoFerias(reg('funcionarios', f['id'] as int), '2026-09-01');
      expect(s.primeiro!.faltam, 15);
    });

    test('diarista não entra; admissão em 29/02 não quebra', () async {
      await pessoa('2024-02-29', {'vinculo': 'Diarista'});
      expect(feriasDaEquipe('2026-12-29'), isEmpty);
      final s = situacaoFerias(await pessoa('2024-02-29', {'ferias_base': 0}), '2025-03-05');
      expect((s.primeiro!.ate, s.primeiro!.limite), ('2025-02-27', '2026-02-27'));
      expect(comecaPertoDoDomingo('2026-12-25'), isTrue); // sexta
      expect(comecaPertoDoDomingo('2026-12-28'), isFalse);
    });
  });

  group('Enfermaria', () {
    Future<int> doente({int total = 2, int intervalo = 1}) async {
      final a = await Db.inserir('animais', {'propriedade_id': pid, 'brinco': '77', 'sexo': 'F', 'status': 'Ativo'});
      final t = await salvarTratamento({
        'animal_id': a, 'data': '2026-12-28', 'doenca': 'Bicheira', 'produto': 'Remédio X', 'dose': '10 ml', 'carencia': 28, 'total': total, 'intervalo': intervalo, //
      });
      await pumpEventQueue();
      return t;
    }

    test('dose vai para a Sanidade com a carência, uma por dia, e se desfaz', () async {
      await doente();
      var t = tratamentos().single;
      expect(t.atrasada('2026-12-29'), isTrue);
      await darDose(t, '2026-12-29');
      await darDose(t, '2026-12-29'); // toque duplo
      await pumpEventQueue();
      final s = Db.registros('sanidade').single;
      expect((s['tipo'], s['produto'], s['carencia'], s['data']), ('Tratamento', 'Remédio X', 28, '2026-12-29'));
      t = tratamentos().single;
      expect((t.aplicadas.length, t.proxima, t.paraHoje('2026-12-29')), (1, '2026-12-30', false));
      expect(await desfazerDose(t, t.aplicadas.last), isTrue);
      await pumpEventQueue();
      expect(Db.registros('sanidade'), isEmpty);
      expect(tratamentos().single.aplicadas, isEmpty);
    });

    test('tomou tudo, pergunta se sarou, encerra e reabre', () async {
      final id = await doente(total: 1);
      await darDose(tratamentos().single, '2026-12-28');
      await pumpEventQueue();
      expect(dosesDeHoje('2026-12-29'), isEmpty);
      expect(esperandoResultado(), hasLength(1));
      expect(filaDoDia('2026-12-29').where((i) => i.tipo == TipoFila.enfermaria).single.titulo, 'Sarou? · brinco 77');
      await encerrarTratamento(id, '2026-12-29', 'Sarou');
      await pumpEventQueue();
      expect((tratamentos().length, tratamentos(encerrados: true).length), (0, 1));
      await reabrirTratamento(id);
      await pumpEventQueue();
      expect(tratamentos(), hasLength(1));
    });

    test('animal que morreu sai da enfermaria', () async {
      await doente();
      await Db.registrarSaida({'tipo': 'Morte', 'data': '2026-12-29'}, [tratamentos().single.animal['id'] as int]);
      await pumpEventQueue();
      expect(tratamentos(), isEmpty);
      expect(filaDoDia('2026-12-29').where((i) => i.tipo == TipoFila.enfermaria), isEmpty);
    });

    testWidgets('botão da tela dá a dose; na fila, a caixa abre a enfermaria', (t) async {
      await t.runAsync(() async {
        final a = await Db.inserir('animais', {'propriedade_id': pid, 'brinco': '77', 'sexo': 'F', 'status': 'Ativo'});
        await salvarTratamento({'animal_id': a, 'data': hojeIso(), 'doenca': 'Bicheira', 'produto': 'X', 'total': 3, 'intervalo': 1});
      });
      await t.pumpWidget(MaterialApp(theme: temaEito(), home: const FilaDoDiaPage()));
      await t.pumpAndSettle();
      await t.tap(find.byType(Checkbox).first);
      await t.pumpAndSettle();
      expect(find.byType(EnfermariaPage), findsOneWidget);
      await t.tap(find.text('Dei a dose 1 de 3'));
      await t.pumpAndSettle();
      expect(Db.registros('sanidade'), hasLength(1));
      expect(find.text('Nenhuma dose para dar hoje.'), findsOneWidget);
    });
  });

  test('Vendedores: junta o mesmo nome, compara o ganho e as mortes; poucos vão para o fim', () async {
    Future<void> compra(String de, int n, double pesoFinal, {int mortos = 0, required String serie}) async {
      final e = await Db.registrarEntrada({'tipo': 'Compra', 'data': '2026-01-10', 'origem': de, 'quantidade': n, 'peso_total': 200.0 * n, 'valor_total': 2000.0 * n, 'propriedade_id': pid},
          [for (var i = 0; i < n; i++) '$serie$i'], {'propriedade_id': pid, 'sexo': 'M', 'status': 'Ativo'});
      await pumpEventQueue();
      final l = Db.registros('animais').where((a) => a['entrada_id'] == e).toList();
      for (final a in l) {
        await Db.inserir('pesagens', {'animal_id': a['id'], 'data': '2026-04-20', 'peso': pesoFinal}); // 100 dias
      }
      if (mortos > 0) await Db.registrarSaida({'tipo': 'Morte', 'data': '2026-05-01'}, [for (final a in l.take(mortos)) a['id'] as int]);
    }

    await compra('Fazenda Boa', 5, 280, serie: 'a');
    await compra('fazenda  BOA', 1, 280, serie: 'b');
    await compra('Fazenda Ruim', 5, 240, mortos: 1, serie: 'c');
    await compra('Vizinho', 1, 300, serie: 'd');
    await pumpEventQueue();
    final l = compararVendedores();
    expect(l.map((v) => v.nome), ['Fazenda Boa', 'Fazenda Ruim', 'Vizinho']);
    expect((l[0].compras, l[0].cabecas, l[0].precoCabeca), (2, 6, 2000));
    expect(l[0].gmd, closeTo(0.8, 0.001));
    expect(l[1].mortesPct, 20);
    expect(l[2].poucos, isTrue);
    expect(compararVendedores(ordem: OrdemVendedor.mortes).first.nome, 'Fazenda Boa');
  });

  test('Cavalos: o cuidado mais novo vale, avisa 7 dias antes e quem saiu não avisa', () async {
    final a = await salvarCavalo({'nome': 'Trovão', 'especie': 'Cavalo', 'data': '2026-01-01'});
    final b = await salvarCavalo({'nome': 'Mimosa', 'especie': 'Mula', 'data': '2026-01-01'});
    await lancarCuidado([a, b], {'cuidado': 'Ferrageamento', 'data': '2026-11-01', 'proxima': '2026-12-16'});
    await lancarCuidado([a], {'cuidado': 'Ferrageamento', 'data': '2026-12-20', 'proxima': '2027-02-03'});
    await lancarCuidado([a], {'cuidado': exameAie, 'data': '2026-12-01', 'proxima': '2027-01-02'});
    await pumpEventQueue();
    expect([for (final (c, x) in avisosTropa('2026-12-29')) '${c['nome']} ${x['cuidado']}'], ['Mimosa Ferrageamento', 'Trovão $exameAie']);
    expect(filaDoDia('2026-12-29').where((i) => i.tipo == TipoFila.tropa).map((i) => i.atrasado), [true, false]);
    await salvarCavalo({'saiu_em': '2026-12-28', 'saiu_por': 'Vendido'}, id: b);
    await pumpEventQueue();
    expect(avisosTropa('2026-12-29'), hasLength(1));
    expect(tropa(fora: true).single['nome'], 'Mimosa');
  });

  testWidgets('Animais: mostra os cavalos e burros, cadastra e abre a lista', (t) async {
    await t.runAsync(() async {
      await salvarCavalo({'nome': 'Trovão', 'especie': 'Cavalo', 'data': '2026-01-01'});
      await pumpEventQueue();
    });
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: temaEito(), home: const AnimaisPage()));
    await t.pump(const Duration(seconds: 1));
    final linha = find.byKey(const Key('animais-tropa'));
    expect(find.descendant(of: linha, matching: find.text('1 na fazenda')), findsOneWidget);
    await t.tap(find.descendant(of: linha, matching: find.text('Cadastrar')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(CavaloFormPage), findsOneWidget);
    Navigator.pop(t.element(find.byType(CavaloFormPage)));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.descendant(of: linha, matching: find.text('Cavalos e burros')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(TropaPage), findsOneWidget);
    expect(find.text('Trovão'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  });

  test('Tanque: saldo, diferença na régua, custo só na compra e aviso de pouco', () async {
    expect(tanqueBaixo(saldoTanque()), isFalse); // quem não usa não é avisado
    final trator = await Db.inserir('maquinas', {'nome': 'Trator', 'propriedade_id': pid});
    await medirTanque(data: '2026-12-01', litros: 100);
    await comprarDiesel(data: '2026-12-02', litros: 1000, valor: 6000);
    await Db.inserir('manutencoes', {'maquina_id': trator, 'propriedade_id': pid, 'tipo': 'Abastecimento', 'data': '2026-12-03', 'litros': 300, 'do_tanque': true});
    await Db.inserir('manutencoes', {'maquina_id': trator, 'propriedade_id': pid, 'tipo': 'Abastecimento', 'data': '2026-12-04', 'litros': 50, 'valor': 350}); // no posto
    await medirTanque(data: '2026-12-05', litros: 780);
    await pumpEventQueue();
    final l = movimentosTanque();
    expect(l.map((m) => m.saldo), [100, 1100, 800, 780]);
    expect((l.first.diferenca, l.last.diferenca), (null, -20));
    expect(litrosPorMaquina(2026), [('Trator', 300)]);
    expect(precoDoLitro()!.$1, 6);
    expect(Db.registros('custos').single['valor'], 6000);
    await salvarAjustesTanque(capacidade: 5000);
    await pumpEventQueue();
    expect(tanqueBaixo(780), isFalse);
    expect(tanqueBaixo(750), isTrue); // 15%
    await salvarAjustesTanque(capacidade: 5000, minimo: 900);
    await pumpEventQueue();
    expect(tanqueBaixo(780), isTrue);
    await apagarDiesel(doDiario('diesel').firstWhere((r) => r['movimento'] == 'compra'));
    await pumpEventQueue();
    expect(Db.registros('custos'), isEmpty);
  });

  test('Tanque: compra do peão sem valor recebe o valor depois, uma vez só', () async {
    await comprarDiesel(data: '2026-12-02', litros: 500);
    await pumpEventQueue();
    expect(Db.registros('custos'), isEmpty);
    await porValorNaCompra(doDiario('diesel').single, 3000);
    await pumpEventQueue();
    await porValorNaCompra(doDiario('diesel').single, 3000);
    await pumpEventQueue();
    expect(Db.registros('custos').single['valor'], 3000);
  });

  test('Ronda: só avisa depois da primeira, e o problema vira conserto', () async {
    final agua = await Db.inserir('pontos', {'propriedade_id': pid, 'nome': 'Bebedouro 1', 'tipo': 'Aguada'});
    await Db.inserir('pontos', {'propriedade_id': pid, 'nome': 'Saleiro 1', 'tipo': 'Saleiro'});
    await Db.inserir('pontos', {'propriedade_id': pid, 'nome': 'Porteira', 'tipo': 'Porteira'});
    await pumpEventQueue();
    expect(pontosDaRonda('2026-12-29'), hasLength(2));
    expect(rondaAtrasada('2026-12-29'), isEmpty);
    await marcarRonda(reg('pontos', agua), estadoProblema, data: '2026-12-26', hora: '08:00', obs: 'boia quebrada');
    await pumpEventQueue();
    expect(rondaAtrasada('2026-12-28').map((p) => p.ponto['nome']), ['Saleiro 1']);
    expect(rondaAtrasada('2026-12-29').map((p) => p.ponto['nome']), ['Bebedouro 1', 'Saleiro 1']);
    expect(doDiario('manutencao').single['descricao'], 'Bebedouro 1: boia quebrada');
    await mudarDiasDaRonda(reg('pontos', agua), 0);
    await pumpEventQueue();
    expect(pontosDaRonda('2026-12-29'), hasLength(1));
  });

  test('Mortes por pasto: separa, conta as sem animal e aponta o pasto que concentra', () async {
    final p1 = await Db.inserir('piquetes', {'propriedade_id': pid, 'nome': 'Brejo'});
    final p2 = await Db.inserir('piquetes', {'propriedade_id': pid, 'nome': 'Sede'});
    for (var i = 0; i < 4; i++) {
      final a = await Db.inserir('animais', {'propriedade_id': pid, 'brinco': '$i', 'status': 'Ativo', 'piquete_id': i < 3 ? p1 : p2});
      await pumpEventQueue();
      await Db.registrarSaida({'tipo': 'Morte', 'data': '2026-06-0${i + 1}', 'causa': 'Raio'}, [a]);
    }
    await Db.inserir('saidas', {'tipo': 'Morte', 'data': '2026-07-01', 'quantidade': 2, 'propriedade_id': pid});
    await pumpEventQueue();
    final l = mortesPorPasto(2026, causaDaMorte);
    expect([for (final x in l) (x.nome, x.mortes)], [('Brejo', 3), ('Sede', 1), (semPasto, 2)]);
    expect(pastoComMaisMortes(l)!.nome, 'Brejo');
    expect(l.first.causaPrincipal, 'Raio');
    expect(mortesPorPasto(2025, causaDaMorte), isEmpty);
  });

  testWidgets('Retrospectiva: só o que tem número, e o dinheiro começa escondido', (t) async {
    final ano = DateTime.now().year;
    await t.runAsync(() async {
      final a = await Db.inserir('animais', {'propriedade_id': pid, 'brinco': '1', 'status': 'Ativo', 'sexo': 'M'});
      await Db.inserir('pesagens', {'animal_id': a, 'data': '$ano-01-01', 'peso': 300});
      await Db.registrarSaida({'tipo': 'Venda', 'data': '$ano-01-01', 'valor_total': 5000.0}, [a]);
      await pumpEventQueue();
    });
    expect([for (final n in retrospectiva(ano)) n.chave], ['vendidos', 'pesagens', 'receita']);
    expect((anoDaRetrospectiva(DateTime(2027, 2, 10)), anoDaRetrospectiva(DateTime(2026, 12, 29))), (2026, 2026));
    t.view.physicalSize = const Size(1000, 3000);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: temaEito(), home: RetrospectivaPage(ano: ano)));
    await t.pumpAndSettle();
    expect(find.text('em gado vendido'), findsNothing);
    await t.tap(find.text('Mostrar o dinheiro das vendas'));
    await t.pumpAndSettle();
    expect(find.text('em gado vendido'), findsOneWidget);
  });
}
