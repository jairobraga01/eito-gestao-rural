import 'dart:io';

import 'package:eito_gestao_rural/dados/agenda_sanitaria.dart';
import 'package:eito_gestao_rural/dados/calendario_fiscal.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/fiscal.dart';
import 'package:eito_gestao_rural/telas/calendario_fiscal.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  test('calendário 2027: em ordem, um prazo por mês ao menos nos meses-chave e datas certas', () {
    final c = calendarioFiscal(2027);
    final datas = [for (final p in c) p.data];
    expect(datas, [...datas]..sort());
    expect(datas.every((d) => d.startsWith('2027-')), isTrue);
    final irpf = c.firstWhere((p) => p.titulo.startsWith('Fim do prazo do Imposto de Renda'));
    expect(irpf.data, '2027-05-31'); // último dia útil de maio
    expect(irpf.fonte, Fonte.estimada);
    expect(c.firstWhere((p) => p.titulo.contains('ITR 2027')).data, '2027-09-30');
    expect(c.any((p) => p.data == '2027-03-01' && p.titulo.contains('1,76%')), isTrue);
    expect(c.every((p) => p.tema == TemaNorma.impostos), isTrue);
    for (final m in [1, 3, 5, 6, 7, 9, 12]) {
      expect(c.any((p) => p.mes == m), isTrue, reason: 'mês $m');
    }
    // 2026 usa as datas que a Receita publicou.
    final c26 = calendarioFiscal(2026);
    expect(c26.firstWhere((p) => p.titulo.startsWith('Fim do prazo do Imposto')).data, '2026-05-29');
    expect(c26.firstWhere((p) => p.titulo.startsWith('Fim do prazo do Imposto')).fonte, Fonte.oficial);
    expect(c26.any((p) => p.titulo.contains('1,76%')), isFalse);
  });

  test('agenda sanitária: obrigações oficiais e boas práticas, todos os meses', () {
    final c = calendarioSanitario(2027);
    final datas = [for (final p in c) p.data];
    expect(datas, [...datas]..sort());
    expect(c.every((p) => p.tema == TemaNorma.sanitario), isTrue);
    expect(c.any((p) => p.data == '2027-01-01' && p.titulo.startsWith('PNIB')), isTrue);
    expect(c.any((p) => p.data == '2027-06-30' && p.fonte == Fonte.oficial), isTrue); // brucelose
    expect([for (final p in c) if (p.titulo.startsWith('Vermífugo estratégico')) p.mes], [5, 7, 9]);
    for (var m = 1; m <= 12; m++) {
      expect(c.any((p) => p.mes == m), isTrue, reason: 'mês $m');
    }
    expect(mesComPrazoOficial(c, 6), isTrue);
    expect(mesComPrazoOficial(c, 8), isFalse); // só boas práticas
  });

  test('checklists separados por agenda', () async {
    await marcarChecklist(2027, 3, 'vacinas', true, agenda: agendaSanitariaDef);
    await pumpEventQueue();
    expect(checklistFeitos(2027, agenda: agendaSanitariaDef), {'03|vacinas'});
    expect(checklistFeitos(2027), isEmpty);
    expect(faltamNoMes(2027, 3, agenda: agendaSanitariaDef), checklistSanitario.length - 1);
  });

  test('próximos prazos por tema e com boas práticas', () {
    final f = agendaFiscal(hoje: '2027-04-01', meses: 6, tema: TemaNorma.impostos);
    expect(f.every((p) => p.tema == TemaNorma.impostos), isTrue);
    final s = agendaFiscal(hoje: '2027-04-01', meses: 6, tema: TemaNorma.sanitario, recomendadas: true);
    expect(s.any((p) => p.recomendada && p.titulo.startsWith('Vermífugo')), isTrue);
    expect(agendaFiscal(hoje: '2027-04-01', meses: 6).any((p) => p.recomendada), isFalse);
  });

  test('último dia útil', () {
    expect(ultimoDiaUtil(2027, 5), '2027-05-31');
    expect(ultimoDiaUtil(2027, 7), '2027-07-30'); // 31/07/2027 é sábado
  });

  test('checklist: marca, ignora e acha o mês pendente', () async {
    expect(checklistPendente('2027-02-10'), (2027, 1));
    expect(checklistPendente('2027-02-26'), (2027, 2));
    await marcarVariosChecklist(2027, 1, [for (final i in checklistMensal) if (i.id != 'folha') i.id], true);
    await pumpEventQueue();
    expect(faltamNoMes(2027, 1), 1);
    await ignorarItemChecklist(2027, 'folha', true);
    await pumpEventQueue();
    expect(faltamNoMes(2027, 1), 0);
    expect(checklistPendente('2027-02-10'), isNull);
    expect(checklistFeitos(2027), contains('01|notas_compra'));
    await marcarChecklist(2027, 1, 'extrato', false);
    await pumpEventQueue();
    expect(faltamNoMes(2027, 1), 1);
  });

  testWidgets('checklist: botão NÃO SE APLICA no lugar do símbolo de proibido, e VOLTAR desfaz', (t) async {
    t.view.physicalSize = const Size(500, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: ChecklistMesView(hoje: '2026-12-26'))));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.block), findsNothing);
    await t.tap(find.text('NÃO SE APLICA'));
    await t.pumpAndSettle();
    expect(find.text('Não se aplica a esta fazenda'), findsOneWidget);
    expect(find.text('NÃO SE APLICA'), findsNothing);
    expect(find.byIcon(Icons.block), findsNothing);
    await t.tap(find.text('VOLTAR'));
    await t.pumpAndSettle();
    expect(find.text('NÃO SE APLICA'), findsOneWidget);
  });

  test('agenda do app traz o calendário e esconde as datas genéricas do estado se houver as do produtor', () {
    final a = agendaFiscal(hoje: '2027-01-02', meses: 12);
    expect(a.any((p) => p.titulo.startsWith('CCIR 2027')), isTrue);
    expect(a.any((p) => p.titulo.startsWith('Atualização do rebanho no órgão do estado')), isTrue);
  });

  test('arquivos do site (.ics e .json) iguais às agendas', () {
    for (final ag in [agendaFiscalDef, agendaSanitariaDef]) {
      final ics = calendarioIcs(2027, agenda: ag), json = calendarioJson(2027, agenda: ag);
      expect(ics, startsWith('BEGIN:VCALENDAR'));
      expect('BEGIN:VEVENT'.allMatches(ics).length, ag.prazos(2027).length);
      expect(ics, contains('TRIGGER:-P7D'));
      final fIcs = File('web/${ag.arquivo}-2027.ics'), fJson = File('web/${ag.arquivo}-2027.json');
      if (Platform.environment['ATUALIZAR_CALENDARIO'] == '1') {
        fIcs.writeAsStringSync(ics);
        fJson.writeAsStringSync(json);
      }
      expect(fIcs.readAsStringSync(), ics, reason: 'Rode com ATUALIZAR_CALENDARIO=1 para regravar.');
      expect(fJson.readAsStringSync(), json, reason: 'Rode com ATUALIZAR_CALENDARIO=1 para regravar.');
    }
  });
}
