import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/iatf.dart';
import 'package:eito_gestao_rural/telas/retirada_implante.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'rede_falsa.dart';

const etapas = [
  {'dia': 0, 'nome': 'Implante + benzoato de estradiol'},
  {'dia': 8, 'nome': 'Retirada do implante + PGF + eCG + cipionato'},
  {'dia': 10, 'nome': 'IATF'},
];

void main() {
  late int p;
  late List<int> vacas;

  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    vacas = [
      for (final b in ['3', '10', '22'])
        await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': b, 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca'}),
    ];
    p = await Db.salvarProtocolo(nome: 'D0-D8-D10', inicio: '2026-12-01', etapas: etapas, femeas: vacas);
    await pumpEventQueue();
  });

  tearDown(Db.encerrar);

  Reg lote() => Db.registro('protocolos', p)!;

  test('retirada por vaca no lote, troca, desfaz e preenche a ficha da IA', () async {
    expect(dataRetirada(lote()), '2026-12-09');
    expect(lotesDaRetirada('2026-12-09').single['id'], p);
    expect(lotesDaRetirada('2026-12-07').single['id'], p);
    expect(lotesDaRetirada('2026-12-13'), isEmpty);
    expect(vacasDaRetirada(lote()).$2, hasLength(3));

    await lancarRetirada(p, vacas[0], 'Retirado normal', '2026-12-09');
    await lancarRetirada(p, vacas[1], 'Perda antecipada', '2026-12-09');
    await lancarRetirada(p, vacas[1], 'Não retirado', '2026-12-09'); // troca, não repete
    await pumpEventQueue();
    expect(retiradasDo(lote()).length, 2);
    expect(retiradasDo(lote())[vacas[1]]!['status'], 'Não retirado');
    expect([for (final a in vacasDaRetirada(lote()).$2) a['brinco']], ['22']);

    // A ficha da IA já vem com o implante da retirada.
    expect(fichaAutomatica(vacas[1], '2026-12-11')['implante'], 'Não retirado');
    expect(fichaAutomatica(vacas[2], '2026-12-11').containsKey('implante'), isFalse);
    await inseminarComFicha(femeaId: vacas[1], data: '2026-12-11', tipo: 'IATF', protocolo: 'D0-D8-D10');
    await pumpEventQueue();
    final ia = Db.registros('reproducoes').single;
    expect(ia['implante'], 'Não retirado');

    // Retirada lançada depois da IA completa a inseminação; e aparece na planilha.
    await Db.atualizar('reproducoes', ia['id'] as int, {'protocolo_id': p});
    await lancarRetirada(p, vacas[1], 'Perda antecipada', '2026-12-09');
    await pumpEventQueue();
    expect(Db.registros('reproducoes').single['implante'], 'Perda antecipada');
    final linhas = linhasModeloIatf(lote());
    expect(linhas.firstWhere((l) => l[0] == '3')[9], 'Retirado normal');

    await desfazerRetirada(p, vacas[0]);
    await pumpEventQueue();
    expect(retiradasDo(lote()).containsKey(vacas[0]), isFalse);
  });

  testWidgets('tela da retirada: tocar no brinco e lançar', (t) async {
    redeFalsa();
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: RetiradaImplantePage(loteId: p, data: '2026-12-09')));
    await t.pumpAndSettle();
    expect(find.text('Faltam 3 de 3'), findsOneWidget);
    await t.tap(find.widgetWithText(ActionChip, '10'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('retirada-Perda antecipada')));
    await t.tap(find.byKey(const Key('retirada-Perda antecipada')));
    await t.runAsync(pumpEventQueue);
    await t.pumpAndSettle();
    expect(retiradasDo(lote())[vacas[1]]!['status'], 'Perda antecipada');
    expect(find.text('Faltam 2 de 3'), findsOneWidget);
  });
}
