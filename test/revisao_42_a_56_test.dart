import 'package:eito_gestao_rural/dados/balanco_rebanho.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/equipe.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/dados/importar_animais.dart';
import 'package:eito_gestao_rural/dados/importar_historico.dart';
import 'package:eito_gestao_rural/dados/importar_iatf.dart';
import 'package:eito_gestao_rural/dados/imposto_renda.dart';
import 'package:eito_gestao_rural/dados/itr.dart';
import 'package:eito_gestao_rural/telas/itr.dart';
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
  Reg porBrinco(String b) => Db.registros('animais').firstWhere((a) => a['brinco'] == b);

  test('42. vacina importada: um lançamento por data e produto; os antigos sem grupo também', () async {
    final a = await animal('101'), b = await animal('102');
    await espera();
    await gravarHistorico(conferirHistorico(TipoHistorico.sanidade,
        'brinco;data;produto\n101;10/02/2026;Aftosa\n102;10/02/2026;Aftosa\n101;10/04/2026;Ivermectina', hoje: hoje));
    // Importada na versão antiga: sem grupo.
    await Db.inserir('sanidade', {'animal_id': a, 'data': '2025-05-01', 'produto': 'Raiva'});
    await Db.inserir('sanidade', {'animal_id': b, 'data': '2025-05-01', 'produto': 'Raiva'});
    await Db.inserir('sanidade', {'animal_id': b, 'data': '2025-06-01', 'produto': 'Raiva'});
    await espera();
    final g = await Db.sanidadeGrupos();
    expect([for (final x in g) '${x['data']} ${x['produto']} ${x['qtd']}'],
        ['2026-04-10 Ivermectina 1', '2026-02-10 Aftosa 2', '2025-06-01 Raiva 1', '2025-05-01 Raiva 2']);
    await Db.excluirGrupoSanidade(g[1]['grupo'] as String);
    await Db.excluirGrupoSanidade(g[3]['grupo'] as String);
    await espera();
    expect([for (final x in await Db.sanidadeGrupos()) x['data']], ['2026-04-10', '2025-06-01']);
  });

  test('43. IATF: a mesma vaca nova em dois D0 é cadastrada uma vez e entra nos dois lotes', () async {
    final c = conferirIatf('BRINCO;DATA D0\n500;01/02/2026\n500;10/03/2026\n7;01/02/2026\n07;01/02/2026', hoje: hoje);
    expect(c.novos, 2);
    expect(c.linhas.last.erros, ['linha repetida na planilha']);
    await gravarIatf(c);
    await espera();
    expect(Db.registros('animais').length, 2);
    final lotes = {for (final p in Db.registros('protocolos')) p['inicio']: (p['femeas'] as List).length};
    expect(lotes, {'2026-02-01': 2, '2026-03-10': 1});
  });

  test('44. prenhez antiga importada fecha com a cria, com perda ou com parto estimado', () async {
    final v = await animal('101'), w = await animal('102'), y = await animal('103');
    final bez = await animal('bez', {'mae_id': v, 'nascimento': '2024-08-20', 'categoria': 'Bezerra'});
    await espera();
    await gravarHistorico(conferirHistorico(TipoHistorico.reproducao,
        'brinco;data;diagnostico\n101;05/11/2023;Prenhe\n101;05/11/2024;Prenhe\n'
        '102;05/11/2025;Prenhe\n102;20/12/2025;Vazia\n103;01/09/2026;Prenhe', hoje: hoje));
    await espera();
    Reg servico(int f, String d) => Db.registros('reproducoes').firstWhere((r) => r['femea_id'] == f && r['data'] == d);
    expect(servico(v, '2023-11-05')['cria_id'], bez);
    expect(servico(v, '2023-11-05')['parto_data'], '2024-08-20');
    expect(servico(v, '2024-11-05')['parto_estimado'], isTrue);
    expect(servico(w, '2025-11-05')['diagnostico'], 'Vazia');
    expect(servico(w, '2025-11-05')['perda'], isTrue);
    expect(servico(y, '2026-09-01')['parto_data'], isNull); // esta está prenhe mesmo
    await Db.registrarInseminacao(femeaId: v, data: '2026-12-01', tipo: 'IA');
    await expectLater(Db.registrarInseminacao(femeaId: y, data: '2026-12-01', tipo: 'IA'), throwsA(isA<RegistroDuplicado>()));
  });

  test('44. a que já tinha sido importada também não barra a inseminação nova', () async {
    final v = await animal('101');
    Reg prenhe(String obs) => {'femea_id': v, 'data': '2024-01-10', 'diagnostico': 'Prenhe', 'parto_previsto': '2024-10-28', 'obs': obs};
    final id = await Db.inserir('reproducoes', prenhe('Importado de planilha'));
    await espera();
    await Db.registrarInseminacao(femeaId: v, data: '2026-12-01', tipo: 'IA');
    await espera();
    expect(reg('reproducoes', id)['parto_data'], '2024-10-28');
    // Lançada no app: segue pedindo o parto.
    final outra = await animal('102');
    await Db.inserir('reproducoes', {...prenhe(''), 'femea_id': outra});
    await espera();
    await expectLater(Db.registrarInseminacao(femeaId: outra, data: '2026-12-01', tipo: 'IA'), throwsA(isA<RegistroDuplicado>()));
  });

  test('45 e 56. o limite de fazendas vale no convite e continua na senha nova', () async {
    await Equipe.convidar(dono: 'dono', donoNome: 'J', email: 'g@x.com', nome: 'G', papel: 'gerente', fazendas: [5]);
    var m = (await Equipe.membros('dono')).single;
    expect(m.pendente, isTrue);
    expect(m.fazendas, [5]);
    await Equipe.limitarFazendas('dono', m, [7]);
    m = (await Equipe.membros('dono')).single;
    expect(m.fazendas, [7]);
    final a = await Equipe.procurarAcesso('g', 'g@x.com', aceitar: (_, _) async => true);
    expect(a?.fazendas, [7]);
    m = (await Equipe.membros('dono')).single;
    expect(m.fazendas, [7]);
    // Login novo com o que o antigo tinha, como em "Senha nova".
    await Equipe.convidar(dono: 'dono', donoNome: 'J', email: 'ze@$dominioPeao', nome: 'Zé', papel: 'peao',
        uid: 'u2', usuario: 'ze', fazendas: m.fazendas, pausado: true);
    final ze = (await Equipe.membros('dono')).firstWhere((x) => x.uid == 'u2');
    expect(ze.fazendas, [7]);
    expect(ze.pausado, isTrue);
    await Equipe.limitarFazendas('dono', ze, null);
    expect((await Equipe.membros('dono')).firstWhere((x) => x.uid == 'u2').fazendas, isNull);
  });

  test('46. o IR leva só a parte do produtor nas receitas e despesas', () async {
    await Db.atualizar('propriedades', Db.pid, {'lcdpr_participacao': 50});
    await salvarConta({'tipo': 'Receita', 'valor': 1000, 'vencimento': '2025-03-01', 'pago': true, 'pago_em': '2025-03-05'});
    await salvarConta({'tipo': 'Despesa', 'categoria': 'Mão de obra', 'valor': 300, 'vencimento': '2025-03-01', 'pago': true, 'pago_em': '2025-03-05'});
    await espera();
    final a = atividadeRural(2025);
    expect((a.receitaBruta, a.despesas), (500, 150));
    expect(a.avisos.where((x) => x.contains('participação de 50%')), hasLength(1));
  });

  test('47. transferência entre fazendas próprias aparece no IR de cada uma e na média do ITR', () async {
    final a = Db.pid, b = await Db.inserir('propriedades', {'nome': 'Dois'});
    final x = await animal('1', {'origem': 'Nascimento', 'nascimento': '2023-05-01'});
    await espera();
    await Db.transferirAnimais([x], b, {'data': '2026-06-10'});
    await espera();
    final ra = movimentacaoRebanho(2026, fazendas: {a}), rb = movimentacaoRebanho(2026, fazendas: {b});
    expect((ra.estoqueInicial, ra.transferidos, ra.consumoPerdas, ra.estoqueFinal), (1, 1, 0, 0));
    expect((rb.estoqueInicial, rb.outrasEntradas, rb.estoqueFinal), (0, 1, 1));
    final juntas = movimentacaoRebanho(2026, fazendas: {a, b});
    expect((juntas.estoqueInicial, juntas.outrasEntradas, juntas.transferidos, juntas.estoqueFinal), (1, 0, 0, 1));
    expect(movimentacaoRebanho(2025, fazendas: {b}).estoqueInicial, 0);
    expect(movimentacaoRebanho(2027, fazendas: {b}).estoqueInicial, 1);
    expect(mediaCabecasAno(2026, '2026-12-31'), closeTo(5 / 12, 0.001)); // janeiro a maio
  });

  test('48 e 50. mãe achada com "1" e "A-07"; sem origem é rebanho existente ou nascido aqui', () async {
    final m1 = await animal('1'), m2 = await animal('A-07');
    await espera();
    final c = conferirImportacao(
        'brinco;sexo;nascimento;mae;origem\n301;M;10/08/2026;1;\n302;M;10/08/2026;a07;\n303;F;10/08/2020;;\n304;F;10/08/2020;;comprada\n305;F;01/02/2026;;',
        propriedadeId: Db.pid, hoje: hoje);
    expect([for (final l in c.linhas) ...l.avisos], isEmpty);
    await gravarImportacao(c, propriedadeId: Db.pid);
    await espera();
    expect(porBrinco('301')['mae_id'], m1);
    expect(porBrinco('302')['mae_id'], m2);
    expect([for (final b in ['301', '303', '304', '305']) porBrinco(b)['origem']],
        ['Nascimento', origemRebanhoExistente, 'Compra', origemRebanhoExistente]);
    // Importados em 2026: os de 2026 são nascidos no ano; os outros já estavam.
    for (final b in ['301', '302', '303', '304', '305']) {
      await Db.atualizar('animais', porBrinco(b)['id'] as int, {'criado_em': '2026-12-20'});
    }
    await Db.atualizar('animais', m1, {'criado_em': '2020-01-01'});
    await Db.atualizar('animais', m2, {'criado_em': '2020-01-01'});
    await espera();
    final r = movimentacaoRebanho(2026);
    expect((r.estoqueInicial, r.nascimentos, r.aquisicoes, r.outrasEntradas), (4, 3, 0, 0));
  });

  test('49. vaca cadastrada pela planilha de IATF já estava no rebanho', () async {
    await gravarIatf(conferirIatf('BRINCO;DATA D0\n101;10/10/2026', hoje: hoje));
    await espera();
    final r = movimentacaoRebanho(DateTime.now().year);
    expect((r.estoqueInicial, r.outrasEntradas), (1, 0));
  });

  test('51. data no futuro não entra', () async {
    await animal('101');
    await espera();
    for (final t in TipoHistorico.values) {
      final h = conferirHistorico(t, 'brinco;data;peso;produto\n101;10/10/2030;300;Aftosa\n101;$hoje;300;Aftosa', hoje: hoje);
      expect(h.linhas.first.erros, ['data no futuro']);
      expect(h.linhas.last.ok, isTrue);
    }
    final a = conferirImportacao('brinco;sexo;peso;data do peso\n2;F;200;10/10/2030', propriedadeId: Db.pid, hoje: hoje);
    expect(a.linhas.single.erros, ['Data do peso no futuro.']);
    final i = conferirIatf('BRINCO;DATA D0;DATA IATF\n101;10/10/2030;\n102;22/12/2026;01/01/2027', hoje: hoje);
    expect(i.linhas.first.ok, isFalse);
    // Lote em andamento: entra, mas a IATF marcada não conta como feita.
    expect(i.linhas.last.entraNoProtocolo, isTrue);
    expect(i.linhas.last.inseminacao, isNull);
  });

  test('52 e 53. nascimento em número do Excel e CSV com vírgula depois de um título', () {
    expect(dataImportada('44270'), '2021-03-15');
    expect(dataImportada('44270.0'), '2021-03-15');
    expect(dataImportada('12345'), isNull);
    expect(conferirIatf('Fazenda X\nBRINCO,DATA D0\n101,10/10/2026', hoje: hoje).linhas.single.brinco, '101');
    expect(lerCsv('Fazenda X, Goiás\nbrinco;peso\n1;452,5')[2], ['1', '452,5']);
  });

  testWidgets('54 e 55. a simulação do ITR guarda o que mudou e não calcula com área a mais', (t) async {
    t.view.physicalSize = const Size(700, 5000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Future<void> pausa() => Future<void>.delayed(const Duration(milliseconds: 100));
    Future<void> abrir() async {
      await t.runAsync(() async {
        await t.pumpWidget(MaterialApp(home: SimuladorItrPage(key: UniqueKey())));
        await tabelaItr();
        await pausa();
      });
      await t.pumpAndSettle();
    }

    await t.runAsync(() => Db.salvarPropriedade({'nome': 'Boa Vista', 'uf': 'TO', 'area_pastagem': 300.0, 'area_app': 0.0}));
    await abrir();
    await t.tap(find.byKey(const Key('itr-municipio')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('itr-busca')), 'guarai');
    await t.pumpAndSettle();
    await t.tap(find.text('Guaraí (TO)'));
    await t.pumpAndSettle();
    Finder campo(String r) => find.widgetWithText(TextField, r);
    String texto(String r) => t.widget<TextField>(campo(r)).controller!.text;
    await t.enterText(campo('Pastagem usada pelo gado'), '900');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('itr-valor')), findsNothing);
    expect(find.textContaining('As áreas somam mais que a área total'), findsOneWidget);
    await t.enterText(campo('Área total'), '1000');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('itr-valor')), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Lotação mínima do município'), '0,77');
    await t.enterText(find.textContaining('Média de cabeças em').evaluate().isEmpty
        ? campo('Lavoura')
        : find.ancestor(of: find.textContaining('Média de cabeças em'), matching: find.byType(TextField)), '55');
    await t.pumpAndSettle();
    await t.runAsync(() async {
      await t.tap(find.text('SALVAR A SIMULAÇÃO'));
      await pausa();
    });
    await t.pumpAndSettle();
    await abrir();
    expect((texto('Área total'), texto('Pastagem usada pelo gado'), texto('Lotação mínima do município')),
        ('1000,00', '900,00', '0,77'));
    expect(itrSalvo()['cabecas'], 55);
    // Cadastro mudou depois: a área nova do cadastro vale mais que a simulação antiga.
    await t.runAsync(() async {
      await Db.salvarPropriedade({'nome': 'Boa Vista', 'uf': 'TO', 'area_pastagem': 400.0, 'area_app': 0.0}, id: Db.pid);
      await pausa();
    });
    await abrir();
    expect(texto('Pastagem usada pelo gado'), '400,00');
  });
}
