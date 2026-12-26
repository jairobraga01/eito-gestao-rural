import 'package:eito_gestao_rural/dados/agendas_extras.dart';
import 'package:eito_gestao_rural/dados/calendario_fiscal.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/dia_a_dia.dart';
import 'package:eito_gestao_rural/dados/folha.dart';
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/telas/calendario_fiscal.dart';
import 'package:eito_gestao_rural/telas/funcionarios.dart';
import 'package:eito_gestao_rural/telas/lancar_documento.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _darf = '''Documento de Arrecadação de Receitas Federais
Período de Apuração Data de Vencimento Número do Documento Pagar este documento até
31/12/2026 20/01/2027 07.01.27001.1234567-8 20/01/2027
1082 CP SEGURADOS 1.082,00 1138 CP PATRONAL 300,00
Valor Total do Documento 1.382,00''';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  test('prazos: eSocial passa para o dia útil seguinte; FGTS e DARF antecipam', () {
    expect((prazoEsocial(2026, 12), prazoFgtsEDarf(2026, 12)), ('2027-01-15', '2027-01-20'));
    expect(prazoEsocial(2027, 4), '2027-05-17'); // 15/05/2027 é sábado
    expect(prazoFgtsEDarf(2027, 5), '2027-06-18'); // 20/06/2027 é domingo
    expect(prazoEsocial(2027, 10), '2027-11-16'); // feriado de 15/11
    expect(prazoFgtsEDarf(2026, 10), '2026-11-19'); // feriado de 20/11
    expect(prazoDecimo(2026, 12), '2026-12-18'); // 20/12/2026 é domingo
    expect(ehDiaUtil(DateTime(2027, 2, 9)), isFalse); // terça de Carnaval
    expect(ehDiaUtil(DateTime(2027, 3, 26)), isFalse); // Sexta-feira Santa
    expect(ehDiaUtil(DateTime(2027, 5, 27)), isFalse); // Corpus Christi
  });

  test('pagamento não marca a folha como feita, e o que foi marcado antes continua valendo', () async {
    final f = await salvarFuncionario({'nome': 'João', 'vinculo': vinculoCarteira, 'forma': 'Mensal', 'salario': 2000});
    await pumpEventQueue();
    await lancarPagamento(Db.registro('funcionarios', f)!, {'tipo': 'Salário', 'data': '2027-01-05', 'valor': 2000.0});
    await pumpEventQueue();
    expect(checklistAutomatico(2027, 1), isEmpty);

    await Db.salvarConfig('checklist_fiscal_2026', {'feitos': ['11|folha', '12|folha'], 'ignorar': <String>[], 'por': {'11|folha': 'Dono · 2026-12-10'}});
    await Db.salvarConfig('checklist_fiscal_2025', {'feitos': <String>[], 'ignorar': ['folha'], 'por': <String, String>{}});
    await pumpEventQueue();
    expect(checklistFeitos(2026), {'11|folha_esocial', '11|folha_fgts', '11|folha_darf', '12|folha_13', '12|folha_esocial', '12|folha_fgts', '12|folha_darf'});
    expect(checklistPor(2026)['11|folha_fgts'], 'Dono · 2026-12-10');
    await marcarChecklist(2026, 11, 'folha_fgts', false);
    await pumpEventQueue();
    expect(checklistFeitos(2026), isNot(contains('11|folha_fgts')));
    expect(checklistFeitos(2026), contains('11|folha_darf'));
    expect(checklistIgnorados(2025), containsAll(['folha_13', 'folha_esocial', 'folha_fgts', 'folha_darf']));
    await ignorarItemChecklist(2025, grupoFolha, false);
    await pumpEventQueue();
    expect(checklistIgnorados(2025), isEmpty);
  });

  test('aviso do prazo: só com empregado, 5 dias antes, até marcar', () async {
    expect(avisoFolha('2027-01-12'), isNull);
    await salvarFuncionario({'nome': 'João', 'vinculo': vinculoCarteira, 'forma': 'Mensal', 'salario': 2000});
    await pumpEventQueue();
    expect(avisoFolha('2027-01-08'), isNull);
    expect(avisoFolha('2027-01-12')!.texto, 'eSocial: vence em 15/01');
    expect(avisoFolha('2026-12-17')!.texto, 'Guia do FGTS, DARF da DCTFWeb e Folha do 13º: vencem amanhã');
    await marcarChecklist(2026, 12, 'folha_esocial', true);
    await pumpEventQueue();
    expect(avisoFolha('2027-01-20')!.texto, 'Guia do FGTS e DARF da DCTFWeb: vencem hoje');
    await ignorarItemChecklist(2026, grupoFolha, true);
    await pumpEventQueue();
    expect(avisoFolha('2027-01-20'), isNull);
  });

  test('folha do contador: salário, vales, 13º e ponto; prestador fica fora', () async {
    final f = await salvarFuncionario({'nome': 'João Modelo', 'vinculo': vinculoCarteira, 'forma': 'Mensal', 'salario': 2000, 'documento': '111.222.333-44'});
    final p = await salvarFuncionario({'nome': 'Zé Fretista', 'vinculo': vinculoPrestador, 'forma': 'Diária'});
    await pumpEventQueue();
    Reg r(int id) => Db.registro('funcionarios', id)!;
    await lancarPagamento(r(f), {'tipo': 'Adiantamento', 'data': '2026-12-10', 'valor': 300.0});
    await lancarPagamento(r(f), {'tipo': '13º salário', 'data': '2026-12-18', 'valor': 1000.0});
    await lancarPagamento(r(p), {'tipo': 'Serviço', 'data': '2026-12-18', 'valor': 900.0});
    await salvarNoDiario('ponto', {'data': '2026-12-01', 'pessoa': 'joao modelo', 'entrada': '07:00', 'saida': '16:30'});
    await salvarNoDiario('ponto', {'data': '2026-12-01', 'pessoa': 'Pedro', 'entrada': '07:00', 'saida': '11:00'});
    await pumpEventQueue();
    final folha = folhaDoMes(2026, 12);
    expect((folha.devido, folha.pago), (2000, 1300));
    final t = textoFolha(folha);
    expect(t, allOf(contains('Salário: R\$ 2.000,00'), contains('Vales: R\$ 300,00'), contains('13º salário (pago): R\$ 1.000,00'), contains('Ponto: 1 dia(s), 9h30')));
    expect(t, contains('Pedro: 1 dia(s), 4h00'));
    expect(t, contains('eSocial 15/01'));
    expect(t, isNot(contains('Fretista')));
    expect(htmlFechamento(2026, 12), allOf(contains('Folha (1)'), contains('111.222.333-44')));
  });

  test('lê DARF, guia do FGTS e DAE; comprovante e recibo não são guia', () {
    final d = lerGuia(_darf)!;
    expect((d.descricao, d.vencimento, d.valor, d.categoria), ('DARF da folha 12/2026', '2027-01-20', 1382.0, 'Mão de obra'));
    final f = lerGuia('FGTS Digital\nGFD - Guia do FGTS Digital\nCompetência: Dezembro/2026\nPagar até 20/01/2027\nValor a recolher R\$ 160,00')!;
    expect((f.descricao, f.vencimento, f.valor, f.recebedor), ('Guia do FGTS 12/2026', '2027-01-20', 160.0, 'FGTS Digital'));
    final ir = lerGuia('DARF\nImposto de renda 0211\nVencimento 31/05/2027\nValor total 500,00')!;
    expect((ir.nome, ir.categoria), ('DARF', 'Impostos e taxas'));
    expect(lerGuia('Documento de Arrecadação do eSocial\nVencimento 20/01/2027\nValor total 250,00')!.nome, 'DAE do eSocial');
    // A linha digitável manda no valor.
    expect(lerGuia('DARF\nVencimento 20/01/2027\n85800000013-1 82000385270-2 20070127001-3 12345678900-4')!.valor, 1382.0);
    expect(lerGuia('Comprovante de pagamento\nDARF\nValor total 500,00'), isNull);
    expect(lerGuia('Recibo\nServico de cerca\nVALOR TOTAL 350,00'), isNull);
  });

  test('contrato curto: 2 meses menos o que já trabalhou, e avisa 10 dias antes', () async {
    Reg c(String adm, [int? antes]) => {'contrato_curto': true, 'admissao': adm, 'curto_dias_antes': antes};
    expect(limiteContratoCurto(c('2026-11-10')), '2027-01-09');
    expect(limiteContratoCurto(c('2026-11-10', 15)), '2026-12-25');
    expect(limiteContratoCurto(c('2026-12-31')), '2027-02-27');
    expect(limiteContratoCurto({'admissao': '2026-11-10'}), isNull);
    expect(textoContratoCurto(c('2026-11-10'), '2027-01-08'), contains('(falta 1 dia)'));
    expect(textoContratoCurto(c('2026-11-10'), '2027-01-10'), contains('prazo indeterminado'));
    await salvarFuncionario({'nome': 'Ana', 'vinculo': vinculoCarteira, ...c('2026-11-10')});
    await pumpEventQueue();
    expect(contratosCurtosNoFim('2026-12-29'), isEmpty);
    expect(contratosCurtosNoFim('2026-12-30').single['nome'], 'Ana');
  });

  test('custo real: FGTS, 13º, terço de férias e encargos', () {
    final v = CustoFuncionario(2400, naFolha: false), f = CustoFuncionario(2400, naFolha: true);
    expect((v.decimo, v.tercoFerias.toStringAsFixed(2)), (200, '66.67'));
    expect(v.total.toStringAsFixed(2), '2952.00');
    expect(v.guardar.toStringAsFixed(2), (266.6666666 * 1.107).toStringAsFixed(2));
    expect((f.total - v.total).toStringAsFixed(2), (2666.6666666 * .23).toStringAsFixed(2));
  });

  Future<void> tela(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(1000, 5000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: w));
    await t.pumpAndSettle();
  }

  testWidgets('lista do mês: caixinhas com data, NÃO SE APLICA e VOLTAR', (t) async {
    await tela(t, const Scaffold(body: ChecklistMesView(hoje: '2026-12-26')));
    expect(find.byIcon(Icons.block), findsNothing);
    expect(find.text('Até 15/01/2027'), findsOneWidget);
    expect(find.text('Até 20/01/2027'), findsNWidgets(2));
    expect(find.text('Venceu em 18/12/2026'), findsOneWidget);
    await t.tap(find.text('Guia do FGTS'));
    await t.pumpAndSettle();
    expect(checklistFeitos(2026), {'12|folha_fgts'});
    await t.tap(find.text('NÃO SE APLICA'));
    await t.pumpAndSettle();
    expect(find.text('Guia do FGTS'), findsNothing);
    await t.tap(find.text('VOLTAR'));
    await t.pumpAndSettle();
    expect(find.text('Guia do FGTS'), findsOneWidget);
  });

  testWidgets('a foto da guia entra em Despesas, em aberto e com o vencimento', (t) async {
    await tela(t, const LancarDocumentoPage(textoInicial: _darf));
    expect(find.text('Guia a pagar'), findsOneWidget);
    await t.tap(find.text('Lançar como despesa'));
    await t.pumpAndSettle();
    final c = Db.registros('contas').single;
    expect((c['pago'], c['vencimento'], c['valor'], c['categoria'], c['participante']), (false, '2027-01-20', 1382, 'Mão de obra', 'Receita Federal'));
    expect(Db.registros('contatos'), isEmpty);
  });

  testWidgets('ficha do funcionário: contrato curto e custo real', (t) async {
    final id = await salvarFuncionario({'nome': 'Ana', 'vinculo': vinculoCarteira, 'forma': 'Mensal', 'salario': 2400, 'contrato_curto': true, 'admissao': '2020-01-10'});
    await tela(t, FuncionarioPage(id: id));
    expect(find.textContaining('passou do limite em 09/03/2020'), findsOneWidget);
    await t.tap(find.textContaining('Custo real'));
    await t.pumpAndSettle();
    expect(find.textContaining('20% + 3%'), findsNothing);
    await t.tap(find.text('Na folha'));
    await t.pumpAndSettle();
    expect(find.textContaining('20% + 3%'), findsOneWidget);
  });
}
