import 'dart:io';

import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/importar_iatf.dart';
import 'package:eito_gestao_rural/util/planilha.dart';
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

  Future<int> vaca(String brinco) =>
      Db.inserir('animais', {'propriedade_id': pid, 'brinco': brinco, 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca'});

  List<Map<String, Object?>> servicos(int id) =>
      [for (final r in Db.registros('reproducoes')) if (r['femea_id'] == id) r];

  test('meses de gestação e diagnóstico', () {
    expect(mesesGestacao(' prenha 6/7'), 6.5);
    expect(mesesGestacao('prenha 4'), 4);
    expect(mesesGestacao('prenha'), isNull);
    expect(diagnosticoIatf('PRENHA 5/6'), 'Prenhe');
    expect(diagnosticoIatf('vazia'), 'Vazia');
    expect(diagnosticoIatf(' '), isNull);
  });

  test('planilha do manejo do D0 (formato do produtor)', () async {
    final v1 = await vaca('1');
    final v3 = await vaca('3');
    await vaca('48');
    const csv = 'AUDITORIA MANEJO 1\n'
        'RG;CATEGORIA;RAÇA;SERVIÇO;DG;LOTE;DATA DG+D0;OBS\n'
        '1;vaca;cruzada;IMPLANTADA;;leiteira;03/12/2026;\n'
        '3;vaca;nelore;NÃO IMPLANTADA; prenha 6/7;PASTO DA ESTRADA;03/12/2026;\n'
        '12;novilha;nelorada;NÃO IMPLANTADA;prenha;PASTO DA ESTRADA;03/12/2026;\n'
        '14;novilha;nelorada;IMPLANTADA;;PASTO DA ESTRADA;03/12/2026;\n'
        '48;vaca;nelorada;NÃO IMPLANTADA;vazia;PASTO DA ESTRADA;03/12/2026;descarte\n'
        'sn;vaca;cruzada;IMPLANTADA;;leiteira;03/12/2026;vizinho\n';
    final c = conferirIatf(csv);
    expect(c.erroGeral, isNull);
    expect(c.semNumero, hasLength(1));
    expect(c.boas, hasLength(5));
    expect(c.novos, 2); // 12 e 14
    expect(c.noProtocolo, 2);
    expect(c.prenhesAntes, 2);
    expect(c.descartes, 1);
    await gravarIatf(c);

    final p = Db.registros('protocolos').single;
    expect(p['inicio'], '2026-12-03');
    expect(p['nome'], 'D0-D8-D10');
    expect((p['femeas'] as List), hasLength(2));
    expect((p['femeas'] as List), contains(v1));

    final prenhe = servicos(v3).single;
    expect(prenhe['diagnostico'], 'Prenhe');
    expect(prenhe['data'], '2026-05-19'); // 198 dias (6,5 meses) antes do D0
    expect(prenhe['parto_previsto'], Db.partoPrevisto('2026-05-19'));
    // Brinco de um dígito novo entra com o zero ("1" vira "01").
    expect(conferirIatf('RG;DATA D0\n5;03/12/2026\n').boas.single.novoAnimal!['brinco'], '05');
    final novilha = Db.registros('animais').firstWhere((a) => a['brinco'] == '12');
    expect(novilha['categoria'], 'Novilha');
    expect(servicos(novilha['id'] as int).single['parto_previsto'], isNull);
    expect(Db.registros('animais').firstWhere((a) => a['brinco'] == '48')['descarte'], true);

    // Implantada que vira descarte sai do lote como descarte.
    const desc = 'RG;DATA D0;SERVIÇO D0;DESCARTE\n1;03/12/2026;IMPLANTADA;SIM\n';
    await gravarIatf(conferirIatf(desc));
    expect(Db.registros('protocolos').single['descartes'], [v1]);

    // Importar de novo não repete nada.
    final de2 = conferirIatf(csv);
    expect(de2.boas, isEmpty);
    expect(de2.jaNoEito, hasLength(5));
  });

  test('modelo do Eito: todas as fases e reimportação com o DG', () async {
    final v101 = await vaca('101');
    final v102 = await vaca('102');
    final bytes = File('web/modelos/modelo-inseminacao-eito.xlsx').readAsBytesSync();
    final csv = planilhaParaCsv(bytes)!;
    final c = conferirIatf(csv);
    expect(c.erroGeral, isNull);
    expect(c.ignoradas, isEmpty);
    expect(c.boas, hasLength(5));
    expect(c.inseminacoes, 2);
    expect(c.diagnosticos, 2);
    await gravarIatf(c);

    final p = Db.registros('protocolos').single;
    expect(p['inicio'], '2026-11-01');
    expect((p['femeas'] as List), hasLength(3)); // 101, 102 e 105
    final ia = servicos(v101).single;
    expect(ia['custo_dose'], isNull); // touro Bravo não cadastrado em Sêmen
    expect(ia['tipo'], 'IATF');
    expect(ia['touro'], 'Bravo');
    expect(ia['partida'], '0042');
    expect(ia['protocolo_id'], p['id']);
    expect(ia['escore_cio'], startsWith('3'));
    expect(ia['ecc'], 3);
    expect(ia['diagnostico'], 'Prenhe');
    expect(ia['sexo_feto'], 'Fêmea');
    expect(ia['data_confirmacao'], '2027-01-10');
    expect(ia['parto_previsto'], Db.partoPrevisto('2026-11-11'));
    expect(servicos(v102).single['diagnostico'], 'Vazia');

    // Só o D0 lançado antes; depois a planilha volta com a IA e o DG1.
    await Db.encerrar();
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    pid = Db.pid;
    final v = await vaca('7');
    const d0 = 'RG;DATA D0;SERVIÇO D0;DATA IATF;TOURO;DATA DG1;DG1\n7;01/11/2026;IMPLANTADA;;;;\n';
    await gravarIatf(conferirIatf(d0));
    expect(servicos(v), isEmpty);
    const ia1 = 'RG;DATA D0;SERVIÇO D0;DATA IATF;TOURO;DATA DG1;DG1\n7;01/11/2026;IMPLANTADA;11/11/2026;Bravo;;\n';
    await gravarIatf(conferirIatf(ia1));
    expect(servicos(v).single['diagnostico'], 'Pendente');
    const dg = 'RG;DATA D0;SERVIÇO D0;DATA IATF;TOURO;DATA DG1;DG1\n7;01/11/2026;IMPLANTADA;11/11/2026;Bravo;11/12/2026;P\n';
    final c3 = conferirIatf(dg);
    expect(c3.boas.single.acoes, ['DG1 Prenhe']);
    await gravarIatf(c3);
    expect(servicos(v).single['diagnostico'], 'Prenhe');
    expect((Db.registros('protocolos').single['femeas'] as List), [v]);
  });

  test('brinco 1 na planilha acha o 01 do Eito e junta duplicadas antigas', () async {
    final v01 = await vaca('01');
    expect(codigoBrinco(' 007 '), '7');
    expect(codigoBrinco('0'), '0');
    expect(codigoBrinco('A01'), 'a1');
    final c = conferirIatf('RG;DATA D0;SERVIÇO D0\n1;03/12/2026;IMPLANTADA\n');
    expect(c.novos, 0);
    expect(c.boas.single.animalId, v01);

    // Cópia feita pela versão antiga: "2" cadastrada de novo ao lado da "02".
    final v02 = await vaca('02');
    await Db.inserir('reproducoes', {'femea_id': v02, 'data': '2026-05-01', 'diagnostico': 'Prenhe', 'tipo': 'IA'});
    final dup = await Db.inserir('animais', {
      'propriedade_id': pid, 'brinco': '2', 'sexo': 'F', 'status': 'Ativo', 'origem': origemImportacaoIatf, 'descarte': true,
    });
    final dup3 = await Db.inserir('animais', {
      'propriedade_id': pid, 'brinco': '1', 'sexo': 'F', 'status': 'Ativo', 'origem': origemImportacaoIatf,
    });
    await Db.inserir('reproducoes', {'femea_id': dup, 'data': '2026-06-01', 'data_estimada': true, 'diagnostico': 'Prenhe'});
    await Db.inserir('reproducoes', {'femea_id': dup3, 'data': '2026-12-13', 'diagnostico': 'Pendente', 'tipo': 'IATF'});
    await Db.salvarProtocolo(nome: 'D0-D8-D10', inicio: '2026-12-03', etapas: const [], femeas: [dup3, dup]);
    expect(duplicadasDaImportacao(), {dup: v02, dup3: v01});
    expect(await juntarDuplicadas(), 2);
    expect(Db.registro('animais', dup), isNull);
    expect(Db.registro('animais', dup3), isNull);
    expect(Db.registros('protocolos').single['femeas'], [v01, v02]);
    expect(servicos(v02), hasLength(1)); // a prenhez estimada da cópia não repete
    expect(servicos(v01).single['data'], '2026-12-13');
    expect(Db.registro('animais', v02)!['descarte'], true);
    expect(duplicadasDaImportacao(), isEmpty);
  });

  test('touro cadastrado em Sêmen puxa o preço da dose na importação', () async {
    final v = await vaca('07');
    final semen = await Db.salvarSemen({'touro': 'Bravo', 'partida': '0042', 'preco_dose': 38.5, 'doses': 10});
    await pumpEventQueue();
    const csv = 'RG;DATA D0;SERVIÇO D0;DATA IATF;TOURO\n7;01/11/2026;IMPLANTADA;11/11/2026;bravo\n';
    await gravarIatf(conferirIatf(csv));
    final ia = servicos(v).single;
    expect(ia['semen_id'], semen);
    expect(ia['custo_dose'], 38.5);
    expect(ia['partida'], '0042');
    expect(Db.registro('semens', semen)!['doses'], 10); // estoque não muda na importação
  });

  test('vaca já cadastrada recebe os dados da planilha e reimportar completa o que faltou', () async {
    final v = await Db.inserir('animais', {'propriedade_id': pid, 'brinco': 'A-07', 'sexo': 'F', 'status': 'Ativo'});
    final lote = await Db.inserir('lotes', {'propriedade_id': pid, 'nome': 'Retiro'});
    await pumpEventQueue();
    expect(codigoBrinco('a07'), codigoBrinco('A-07'));
    expect(codigoBrinco('23.0'), '23');
    expect(codigoBrinco('Nº 015'), '15');
    const d0 = 'RG;CATEGORIA;RAÇA;LOTE;ECC;DATA D0;SERVIÇO D0\nA07;Multípara;Nelore;Retiro;3,5;03/12/2026;IMPLANTADA\n';
    final c = conferirIatf(d0);
    expect(c.boas.single.novoAnimal, isNull);
    await gravarIatf(c);
    await pumpEventQueue();
    final a = Db.registro('animais', v)!;
    expect((a['raca'], a['categoria'], a['lote_id']), ('Nelore', 'Vaca', lote));
    expect(Db.registros('escores').where((e) => e['animal_id'] == v).single['ecc'], 3.5);
    expect(conferirIatf(d0).jaNoEito, hasLength(1)); // nada repetido

    // Inseminação lançada sem touro: a planilha completa.
    await Db.inserir('reproducoes', {'femea_id': v, 'tipo': 'IATF', 'data': '2026-12-13', 'diagnostico': 'Pendente'});
    await pumpEventQueue();
    await gravarIatf(conferirIatf('RG;DATA D0;DATA IATF;TOURO;INSEMINADOR\nA07;03/12/2026;13/12/2026;Bravo;Igor\n'));
    await pumpEventQueue();
    expect((servicos(v).single['touro'], servicos(v).single['inseminador']), ('Bravo', 'Igor'));
  });

  test('juntar duplicada passa a raça e o lote para a original', () async {
    final o = await vaca('01');
    final d = await Db.inserir('animais', {'propriedade_id': pid, 'brinco': '1', 'sexo': 'F', 'status': 'Ativo',
      'categoria': 'Vaca', 'raca': 'Nelore', 'origem': origemImportacaoIatf});
    await pumpEventQueue();
    expect(await juntarDuplicadas(), 1);
    await pumpEventQueue();
    expect(Db.registro('animais', d), isNull);
    expect(Db.registro('animais', o)!['raca'], 'Nelore');
  });
}
