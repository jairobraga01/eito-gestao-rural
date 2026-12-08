import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/iatf.dart';
import 'package:eito_gestao_rural/dados/patrimonio.dart' show calcularPatrimonio;
import 'package:eito_gestao_rural/dados/importar_iatf.dart';
import 'package:eito_gestao_rural/dados/modo_ia.dart' show jaLancadoNoDia, loteDoCartao, protocolosEmAndamento;
import 'package:eito_gestao_rural/dados/sem_brinco.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  const et = [{'dia': 0, 'nome': 'Implante'}, {'dia': 8, 'nome': 'Retirada'}, {'dia': 10, 'nome': 'IATF'}];

  test('vaca sem brinco entra no protocolo existente e o brinco novo atualiza IATF e ficha', () async {
    final v1 = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '10', 'sexo': 'F', 'status': 'Ativo'});
    await pumpEventQueue();
    final p = await Db.salvarProtocolo(nome: 'D0-D8-D10', inicio: '2026-12-01', etapas: et, femeas: [v1]);
    await pumpEventQueue();
    expect(brincoProvisorio('SN-01'), isTrue);
    expect(brincoProvisorio('sn 7'), isTrue);
    expect(brincoProvisorio('15'), isFalse);

    final sn1 = await incluirNoProtocolo(p);
    await pumpEventQueue();
    final sn2 = await incluirNoProtocolo(p, categoria: 'Novilha');
    await pumpEventQueue();
    final nova = await incluirNoProtocolo(p, brinco: '77');
    await pumpEventQueue();
    expect([for (final a in semBrincoNoProtocolo(Db.registro('protocolos', p)!)) a['brinco']], ['SN-01', 'SN-02']);
    expect(Db.registro('animais', nova)!['brinco'], '77');
    // Lote em ordem crescente do brinco; os SN no fim.
    expect(Db.registro('protocolos', p)!['femeas'], [v1, nova, sn1, sn2]);

    // IA e DG lançados com o número provisório.
    await inseminarComFicha(femeaId: sn1, data: '2026-12-11', tipo: 'IATF', inseminador: 'Zé');
    await pumpEventQueue();
    expect(resultadoProtocolo(Db.registro('protocolos', p)!).vacas.length, 4);

    // Brinco novo: tudo continua ligado à vaca.
    await darBrinco(sn1, '123');
    await pumpEventQueue();
    final a = Db.registro('animais', sn1)!;
    expect((a['brinco'], a['brinco_provisorio']), ('123', 'SN-01'));
    final r = resultadoProtocolo(Db.registro('protocolos', p)!);
    expect(r.vacas.firstWhere((x) => x.animal['id'] == sn1).animal['brinco'], '123');
    expect((await Db.reproducoes(femeaId: sn1)).single['brinco'], '123');
    expect([for (final x in semBrincoNoProtocolo(Db.registro('protocolos', p)!)) x['brinco']], ['SN-02']);
    // Com o brinco 123 ela vai para depois do 77, e a lista do lote segue a ordem.
    expect(Db.registro('protocolos', p)!['femeas'], [v1, nova, sn1, sn2]);
    await darBrinco(sn2, '9');
    await pumpEventQueue();
    expect(Db.registro('protocolos', p)!['femeas'], [sn2, v1, nova, sn1]);
    expect([for (final x in resultadoProtocolo(Db.registro('protocolos', p)!).vacas) x.animal['brinco']], ['9', '10', '77', '123']);
    // O próximo provisório não repete o SN-01 já usado.
    expect(proximoProvisorio(), 'SN-03');
    // Brinco de outro animal: recusa.
    expect(() => darBrinco(sn2, '10'), throwsA(isA<RegistroDuplicado>()));
    expect([...['10', 'SN-01', '2', 'A-10', 'A-2', '01']..sort(Db.compararBrinco)], ['01', '2', '10', 'A-2', 'A-10', 'SN-01']);
  });

  test('planilha: linhas SN entram no lote com número provisório e voltam para as mesmas na reimportação', () async {
    const csv = 'RG;DATA D0;SERVIÇO D0;CATEGORIA\n'
        '5;01/12/2026;IMPLANTADA;Vaca\n'
        'SN;01/12/2026;IMPLANTADA;Novilha\n'
        's/n;01/12/2026;IMPLANTADA;Vaca\n';
    final c = conferirIatf(csv);
    expect(c.semNumero, isEmpty);
    expect([for (final l in c.boas) l.brinco], ['5', 'SN-01', 'SN-02']);
    await gravarIatf(c);
    await pumpEventQueue();
    final p = Db.registros('protocolos').single;
    expect([for (final a in semBrincoNoProtocolo(p)) (a['brinco'], a['categoria'])], [('SN-01', 'Novilha'), ('SN-02', 'Vaca')]);

    // Reimportação com a IA: as linhas SN caem nas mesmas vacas (pela ordem), sem cadastrar de novo.
    const csv2 = 'RG;DATA D0;SERVIÇO D0;DATA IATF;TOURO\n'
        '5;01/12/2026;IMPLANTADA;11/12/2026;Bravo\n'
        'SN;01/12/2026;IMPLANTADA;11/12/2026;Bravo\n'
        'SN;01/12/2026;IMPLANTADA;11/12/2026;Bravo\n';
    final c2 = conferirIatf(csv2);
    expect(c2.novos, 0);
    await gravarIatf(c2);
    await pumpEventQueue();
    expect(Db.registros('animais'), hasLength(3));
    expect(Db.registros('reproducoes'), hasLength(3));

    // Sem a opção, ficam de fora como antes.
    expect(conferirIatf(csv, semNumeroNoLote: false).semNumero, hasLength(2));
  });

  test('aviso de SN pendente, brinco lido duas vezes no dia e coluna do provisório', () async {
    final p = await Db.salvarProtocolo(nome: 'D0-D8-D10', inicio: '2026-12-01', etapas: et, femeas: []);
    await pumpEventQueue();
    final sn1 = await incluirNoProtocolo(p);
    await pumpEventQueue();
    await incluirNoProtocolo(p);
    await pumpEventQueue();
    expect([for (final (l, n) in lotesComSemBrinco()) (l['id'], n)], [(p, 2)]);

    expect(jaLancadoNoDia(sn1, '2026-12-11', diagnostico: false), isNull);
    await inseminarComFicha(femeaId: sn1, data: '2026-12-11', tipo: 'IATF', inseminador: 'Zé');
    await pumpEventQueue();
    expect(jaLancadoNoDia(sn1, '2026-12-11', diagnostico: false), contains('hoje'));
    expect(jaLancadoNoDia(sn1, '2026-12-12', diagnostico: false), isNull);
    expect(jaLancadoNoDia(sn1, '2026-12-11', diagnostico: true), isNull);

    await darBrinco(sn1, '300');
    await pumpEventQueue();
    expect([for (final (l, n) in lotesComSemBrinco()) (l['id'], n)], [(p, 1)]);
    final t = tabelaProtocolo(Db.registro('protocolos', p)!);
    expect(t.cabecalho.take(2), ['Brinco', 'Brinco provisório']);
    expect([for (final l in t.linhas) l.take(2).toList()], [['300', 'SN-01'], ['SN-02', 'SN-02']]);
  });

  test('cartão do lote não some sem lote em andamento na etapa', () async {
    final p = await Db.salvarProtocolo(nome: 'D0-D8-D10', inicio: '2026-12-03', etapas: et, femeas: []);
    await pumpEventQueue();
    await incluirNoProtocolo(p);
    await pumpEventQueue();
    // Antes da IA: no Diagnóstico não há lote em andamento, mas o cartão mostra o lote.
    expect(protocolosEmAndamento('2026-12-07', diagnostico: true), isEmpty);
    expect(loteDoCartao('2026-12-07', diagnostico: true)?['id'], p);
    expect(loteDoCartao('2026-12-07', diagnostico: false)?['id'], p);
    // Muito depois do D0 ou antes dele: nenhum.
    expect(loteDoCartao('2027-08-01', diagnostico: false), isNull);
    expect(loteDoCartao('2026-11-01', diagnostico: false), isNull);
  });

  test('SN digitado acha a vaca provisória; protocolo escolhido na ficha', () async {
    expect(codigoBrinco('SN-3'), codigoBrinco('SN-03'));
    expect(codigoBrinco('sn3'), codigoBrinco('SN-03'));
    final v = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '40', 'sexo': 'F', 'status': 'Ativo'});
    await pumpEventQueue();
    final velho = await Db.salvarProtocolo(nome: 'Antigo', inicio: '2025-01-10', etapas: et, femeas: []);
    final p = await Db.salvarProtocolo(nome: 'D0-D8-D10', inicio: '2026-12-03', etapas: et, femeas: []);
    await pumpEventQueue();
    expect([for (final x in protocolosParaEscolher(v, '2026-12-08')) x['id']], [p]);
    await porNoProtocolo(p, v);
    await pumpEventQueue();
    expect(Db.registro('protocolos', p)!['femeas'], [v]);
    expect(await tirarDoProtocolo(p, v), isTrue);
    await pumpEventQueue();
    expect(Db.registro('protocolos', p)!['femeas'], isEmpty);
    // Com IA lançada no lote, não sai.
    await porNoProtocolo(p, v);
    await pumpEventQueue();
    await inseminarComFicha(femeaId: v, data: '2026-12-13', tipo: 'IATF', inseminador: 'Zé');
    await pumpEventQueue();
    expect(await tirarDoProtocolo(p, v), isFalse);
    expect(Db.registro('protocolos', p)!['femeas'], [v]);
    expect(velho, isNot(p));
  });

  test('primípara: cadastro, IA, parto, patrimônio e planilha', () async {
    final prim = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '50', 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Primípara'});
    final vaca = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '51', 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca'});
    final nov = await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '52', 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Novilha'});
    await pumpEventQueue();
    // Sem parto lançado, vale o cadastro.
    expect(categoriaReprodutiva(prim, '2026-12-10'), 'Primípara');
    expect(categoriaReprodutiva(vaca, '2026-12-10'), 'Multípara');
    expect(categoriaReprodutiva(nov, '2026-12-10'), 'Novilha');
    // Patrimônio: primípara conta como vaca.
    expect(calcularPatrimonio().rebanho.map((l) => (l.categoria, l.cabecas)), contains(('Vaca', 2)));
    // 1º parto da novilha: primípara; 2º parto: vaca.
    await Db.registrarNascimento(maeId: nov, data: '2026-12-01', brinco: '900', sexo: 'M');
    await pumpEventQueue();
    expect(Db.registro('animais', nov)!['categoria'], 'Primípara');
    await Db.registrarNascimento(maeId: nov, data: '2027-11-01', brinco: '901', sexo: 'F');
    await pumpEventQueue();
    expect(Db.registro('animais', nov)!['categoria'], 'Vaca');
    // Planilha da IATF: "primípara" entra como Primípara.
    final c = conferirIatf('RG;DATA D0;SERVIÇO D0;CATEGORIA\n77;01/12/2026;IMPLANTADA;Primípara\n');
    await gravarIatf(c);
    await pumpEventQueue();
    expect(Db.registros('animais').firstWhere((a) => a['brinco'] == '77')['categoria'], 'Primípara');
  });
}
