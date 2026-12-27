import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/importar_iatf.dart';
import 'package:eito_gestao_rural/util/planilha.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  /// Animal com o mesmo brinco de outro ("1" ao lado do "01"), como ficou em
  /// cadastros antigos: hoje o app não deixa cadastrar, por isso troca o brinco
  /// direto no banco.
  Future<int> repetido(Reg v) async {
    final id = await Db.inserir('animais', {...v, 'brinco': 'antigo ${v['brinco']}'});
    await pumpEventQueue();
    await (Db.bancoTeste! as FakeFirebaseFirestore)
        .collection('usuarios').doc('teste').collection('animais').doc('$id').update({'brinco': v['brinco']});
    await pumpEventQueue();
    return id;
  }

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

  test('DG no D0 com as opções do modelo: parto pelos meses de gestação', () async {
    const opcoes = {'PRENHA 1/2': 1.5, 'PRENHA 3/4': 3.5, 'PRENHA 5/6': 5.5, 'PRENHA 7/8': 7.5, 'PRENHA 9': 9.0};
    final ids = <String, int>{};
    var n = 1;
    for (final o in opcoes.keys) {
      ids[o] = await vaca('${n++}');
    }
    final vazia = await vaca('$n');
    await pumpEventQueue();
    final linhas = [
      'RG;DATA D0;SERVIÇO D0;DG NO D0',
      for (final (i, o) in opcoes.keys.indexed) '${i + 1};01/12/2026;NÃO IMPLANTADA;$o',
      '$n;01/12/2026;NÃO IMPLANTADA;VAZIA',
    ];
    final c = conferirIatf(linhas.join('\n'));
    expect(c.erroGeral, isNull);
    await gravarIatf(c);
    await pumpEventQueue();
    for (final MapEntry(key: o, value: meses) in opcoes.entries) {
      expect(mesesGestacao(o), meses);
      final s = servicos(ids[o]!).single;
      final servico = DateTime(2026, 12, 1 - (meses * 30.4).round());
      expect(s['diagnostico'], 'Prenhe', reason: o);
      expect(s['parto_previsto'], Db.partoPrevisto(servico.toIso8601String().substring(0, 10)), reason: o);
    }
    // Prenha 9: parto em cerca de duas semanas; Prenha 1/2: uns 8 meses depois.
    expect(DateTime.parse('${servicos(ids['PRENHA 9']!).single['parto_previsto']}').difference(DateTime(2026, 12, 1)).inDays,
        inInclusiveRange(10, 20));
    expect(servicos(vazia), isEmpty);
  });

  test('mais detalhes da IA da planilha vão para a inseminação (Painel da Inseminação)', () async {
    final v = await vaca('7');
    await pumpEventQueue();
    const csv = 'RG;DATA IATF;TOURO;BEZERRO AO PÉ;CICLICIDADE;SAÍDA DO BRETE;TRATAMENTOS;PESO (KG);TEMPERATURA;FOLÍCULO D (MM);FOLÍCULO E (MM);HORA DA IA;TÉCNICO/VETERINÁRIO\n'
        '07;10/12/2026;Bravo;SIM;não avaliado;trot;P4, vacina;452,5;38,6;12;9,5;7h40;Dr. Igor\n';
    final c = conferirIatf(csv);
    expect(c.erroGeral, isNull);
    await gravarIatf(c);
    await pumpEventQueue();
    final ia = servicos(v).single;
    expect((ia['bezerro'], ia['ciclicidade'], ia['saida_brete']), (true, 'Não avaliado', 'Trotando'));
    expect(ia['tratamentos'], ['Suplemento P4', 'Vacina reprodutiva']);
    expect((ia['peso'], ia['temperatura'], ia['foliculo_d'], ia['foliculo_e']), (452.5, 38.6, 12, 9.5));
    expect((ia['hora'], ia['tecnico'], ia['inseminador']), ('07:40', 'Dr. Igor', null));
    // Touro de repasse do lote.
    const csv2 = 'RG;DATA D0;SERVIÇO D0;TOURO DE REPASSE;ENTRADA DO TOURO\n07;01/12/2026;IMPLANTADA;Nelore Bravo;20/12/2026\n';
    await gravarIatf(conferirIatf(csv2));
    await pumpEventQueue();
    final p = Db.registros('protocolos').firstWhere((x) => x['inicio'] == '2026-12-01');
    expect((p['repasse_touro'], p['repasse_inicio']), ('Nelore Bravo', '2026-12-20'));
    expect(detalhesIa({'hora': '0,3125', 'bezerro': 'não', 'peso': '20'}), {'bezerro': false, 'hora': '07:30'});
  });

  test('modelos (Excel e Calc) oferecem as opções de DG no D0', () {
    for (final (arq, xml) in [('xlsx', 'xl/worksheets/sheet1.xml'), ('ods', 'content.xml')]) {
      final zip = ZipDecoder().decodeBytes(File('web/modelos/modelo-inseminacao-eito.$arq').readAsBytesSync());
      // Textos ficam na planilha ou em sharedStrings (Excel): junta todos os XML.
      final texto = [for (final f in zip.files) if (f.name.endsWith('.xml')) utf8.decode(f.content as List<int>)]
          .join()
          .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)));
      expect(zip.findFile(xml), isNotNull);
      for (final o in ['PRENHA 1/2', 'PRENHA 3/4', 'PRENHA 5/6', 'PRENHA 7/8', 'PRENHA 9', 'VAZIA']) {
        expect(texto, contains(o), reason: '$arq: $o');
      }
      expect(texto, isNot(contains('PRENHA 6/7')), reason: arq);
      for (final c in ['TOURO DE REPASSE', 'ENTRADA DO TOURO', 'Opções', 'BEZERRO AO PÉ', 'CICLICIDADE', 'SAÍDA DO BRETE', 'TRATAMENTOS', 'FOLÍCULO D (MM)', 'HORA DA IA', 'TÉCNICO/VETERINÁRIO']) {
        expect(texto, contains(c), reason: '$arq: $c');
      }
    }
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
    // Com a opção padrão, a linha SN entraria no lote como SN-01 (ver sem_brinco_test).
    expect([for (final l in conferirIatf(csv).boas) l.brinco], contains('SN-01'));
    final c = conferirIatf(csv, semNumeroNoLote: false);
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
    final de2 = conferirIatf(csv, semNumeroNoLote: false);
    expect(de2.boas, isEmpty);
    expect(de2.jaNoEito, hasLength(5));
  });

  test('modelo do Eito: todas as fases e reimportação com o DG', () async {
    final v101 = await vaca('101');
    final v102 = await vaca('102');
    final bytes = File('test/arquivos/iatf-exemplo.xlsx').readAsBytesSync();
    final csv = planilhaParaCsv(bytes)!;
    // O DG2 do arquivo é de 10/01/2027.
    final c = conferirIatf(csv, hoje: '2027-02-01');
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
    final dup = await repetido({
      'propriedade_id': pid, 'brinco': '2', 'sexo': 'F', 'status': 'Ativo', 'origem': origemImportacaoIatf, 'descarte': true,
    });
    final dup3 = await repetido({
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
    expect(Db.registro('semens', semen)!['doses'], 9); // a dose sai do estoque, como no Modo Inseminação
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
    final d = await repetido({'propriedade_id': pid, 'brinco': '1', 'sexo': 'F', 'status': 'Ativo',
      'categoria': 'Vaca', 'raca': 'Nelore', 'origem': origemImportacaoIatf});
    await pumpEventQueue();
    expect(await juntarDuplicadas(), 1);
    await pumpEventQueue();
    expect(Db.registro('animais', d), isNull);
    expect(Db.registro('animais', o)!['raca'], 'Nelore');
  });

  test('colunas ESCORE DE CIO (meio ponto) e CIO (manifestou: SIM/NÃO); planilha antiga com o escore na coluna CIO', () async {
    final v1 = await vaca('1');
    final v2 = await vaca('2');
    final v3 = await vaca('3');
    await pumpEventQueue();
    await gravarIatf(conferirIatf('RG;DATA D0;SERVIÇO D0;DATA IATF;ESCORE DE CIO;CIO\n'
        '1;03/12/2026;IMPLANTADA;13/12/2026;2,5;SIM\n'
        '2;03/12/2026;IMPLANTADA;13/12/2026;2;NÃO\n'));
    await pumpEventQueue();
    expect((servicos(v1).single['escore_cio'], servicos(v1).single['cio']), ('2,5 · Manifestação média', 'Sim'));
    expect((servicos(v2).single['escore_cio'], servicos(v2).single['cio']), ('2 · Pouca manifestação', 'Não'));
    final c = conferirIatf('RG;DATA D0;SERVIÇO D0;DATA IATF;CIO\n3;03/12/2026;IMPLANTADA;13/12/2026;3\n');
    expect(c.ignoradas, isEmpty);
    await gravarIatf(c);
    await pumpEventQueue();
    expect((servicos(v3).single['escore_cio'], servicos(v3).single['cio']), ('3 · Boa manifestação', null));
  });

  test('modelos (Excel e Calc) têm a coluna CIO depois do ESCORE DE CIO', () {
    for (final ext in ['xlsx', 'ods']) {
      final csv = planilhaParaCsv(File('web/modelos/modelo-inseminacao-eito.$ext').readAsBytesSync())!;
      final cab = csv.split('\n').firstWhere((l) => l.startsWith('RG'));
      expect(cab, contains('ESCORE DE CIO;CIO;DATA DG1'), reason: ext);
      expect(conferirIatf('$cab\n').ignoradas, isEmpty, reason: ext);
    }
  });

  test('doses de sêmen saem do estoque na importação, com o nome do touro escrito diferente', () async {
    final v1 = await vaca('1');
    await vaca('2');
    await vaca('3');
    await vaca('27');
    final valor = await Db.inserir('semens', {'propriedade_id': Db.pid, 'touro': 'Valor FIV V3 NEJA 1801', 'doses': 40, 'preco_dose': 43});
    final lla = await Db.inserir('semens', {'propriedade_id': Db.pid, 'touro': 'LLA Anthony 454 Canela Strauss', 'doses': 10});
    await pumpEventQueue();
    const csv = 'RG;DATA D0;SERVIÇO D0;DATA IATF;TOURO\n'
        '1;03/12/2026;IMPLANTADA;13/12/2026;VALOR V3\n'
        '2;03/12/2026;IMPLANTADA;13/12/2026;LLA ANTONY\n'
        '3;03/12/2026;IMPLANTADA;13/12/2026;RAGAZO\n'
        '27;03/12/2026;NÃO IMPLANTADA;;\n';
    await gravarIatf(conferirIatf(csv));
    await pumpEventQueue();
    expect((Db.registro('semens', valor)!['doses'], Db.registro('semens', lla)!['doses']), (39, 9));
    expect(servicos(v1).single['custo_dose'], 43);
    final p = Db.registros('protocolos').single;
    // RAGAZO não está em Sêmen e touros: fica pendente até cadastrar.
    expect(dosesPendentesDoLote(p).map((s) => s['touro']), ['RAGAZO']);
    expect((await baixarDosesDoLote(p['id'] as int)).$2, {'RAGAZO'});
    final ragazo = await Db.inserir('semens', {'propriedade_id': Db.pid, 'touro': 'Ragazo', 'doses': 5});
    await pumpEventQueue();
    expect((await baixarDosesDoLote(p['id'] as int)).$1, 1);
    expect(Db.registro('semens', ragazo)!['doses'], 4);
    // Reimportar não baixa de novo.
    await gravarIatf(conferirIatf(csv));
    await pumpEventQueue();
    expect((Db.registro('semens', valor)!['doses'], Db.registro('semens', lla)!['doses']), (39, 9));
    // NÃO IMPLANTADA sem DG anotado também fica no lote, como não implantada.
    expect(Db.registros('protocolos').single['nao_implantadas'], hasLength(1));
    // Apagar a IA importada devolve a dose que saiu.
    await Db.excluir('reproducoes', servicos(v1).single['id'] as int);
    await pumpEventQueue();
    expect(Db.registro('semens', valor)!['doses'], 40);
  });

  test('prenhe do D0 lançada sem os meses recebe os meses da planilha nova', () async {
    final v = await vaca('12');
    await pumpEventQueue();
    await gravarIatf(conferirIatf('RG;DATA D0;SERVIÇO D0;DG NO D0\n12;03/12/2026;NÃO IMPLANTADA;prenha\n'));
    await pumpEventQueue();
    expect(servicos(v).single['parto_previsto'], isNull);
    final c = conferirIatf('RG;DATA D0;SERVIÇO D0;DG NO D0\n12;03/12/2026;NÃO IMPLANTADA;PRENHA 5/6\n');
    expect(c.boas, hasLength(1));
    await gravarIatf(c);
    await pumpEventQueue();
    expect(servicos(v), hasLength(1));
    expect(servicos(v).single['parto_previsto'], isNotNull);
  });

  test('vaca parida com prenhez antiga sem parto lançado recebe a IA (vaca 41)', () async {
    final v41 = await vaca('41');
    final v42 = await vaca('42');
    await Db.inserir('reproducoes', {'femea_id': v41, 'data': '2025-11-20', 'tipo': 'IATF', 'diagnostico': 'Prenhe'});
    await Db.inserir('reproducoes', {'femea_id': v42, 'data': '2026-09-01', 'tipo': 'IATF', 'diagnostico': 'Prenhe'});
    await pumpEventQueue();
    final c = conferirIatf('RG;DATA D0;SERVIÇO D0;DATA IATF;TOURO\n'
        '41;03/12/2026;IMPLANTADA;13/12/2026;VALOR V3\n'
        '42;03/12/2026;IMPLANTADA;13/12/2026;VALOR V3\n');
    final l41 = c.linhas.firstWhere((l) => l.brinco == '41');
    expect(l41.erros, isEmpty);
    expect(l41.avisos.join(), contains('sem parto lançado'));
    expect(c.linhas.firstWhere((l) => l.brinco == '42').erros.join(), contains('já está prenhe'));
    await gravarIatf(c);
    await pumpEventQueue();
    expect(servicos(v41).where((s) => s['data'] == '2026-12-13'), hasLength(1));
  });

  test('bezerro 4.1 não casa com a vaca 41; brinco repetido fica com a fêmea', () async {
    await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '4.1', 'sexo': 'M', 'status': 'Ativo', 'categoria': 'Bezerro'});
    final v41 = await vaca('41');
    await pumpEventQueue();
    final c = conferirIatf('RG;DATA D0;SERVIÇO D0;DATA IATF\n41;03/12/2026;IMPLANTADA;13/12/2026\n');
    final l = c.linhas.single;
    expect(l.erros, isEmpty);
    expect(l.animalId, v41);
    // 4.1 (cria da vaca 4) não é o 41.
    expect(codigoBrinco('4.1'), isNot(codigoBrinco('41')));
    expect(codigoBrinco('4-01'), codigoBrinco('4.1'));
    expect(codigoBrinco('41.0'), '41');
    await gravarIatf(c);
    await pumpEventQueue();
    expect(servicos(v41), hasLength(1));
  });

  test('brinco repetido de verdade (041 e 41): fica a fêmea, com aviso', () async {
    await Db.inserir('animais', {'propriedade_id': Db.pid, 'brinco': '041', 'sexo': 'M', 'status': 'Ativo'});
    final v41 = await repetido({'propriedade_id': pid, 'brinco': '41', 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca'});
    await pumpEventQueue();
    final l = conferirIatf('RG;DATA D0;SERVIÇO D0\n41;03/12/2026;IMPLANTADA\n').linhas.single;
    expect(l.animalId, v41);
    expect(l.erros, isEmpty);
    expect(l.avisos.join(), contains('brinco repetido'));
  });

  test('planilha diferente do Eito (touro e DG): avisa e não muda', () async {
    final v = await vaca('7');
    await pumpEventQueue();
    await gravarIatf(conferirIatf('RG;DATA D0;SERVIÇO D0;DATA IATF;TOURO;DATA DG1;DG1\n7;01/11/2026;IMPLANTADA;11/11/2026;Bravo;11/12/2026;P\n'));
    await pumpEventQueue();
    // Mesmo touro escrito de outro jeito não avisa.
    final igual = conferirIatf('RG;DATA D0;SERVIÇO D0;DATA IATF;TOURO;DATA DG1;DG1\n7;01/11/2026;IMPLANTADA;11/11/2026;BRAVO;11/12/2026;P\n');
    expect(igual.linhas.single.avisos, isEmpty);
    final c = conferirIatf('RG;DATA D0;SERVIÇO D0;DATA IATF;TOURO;DATA DG1;DG1\n7;01/11/2026;IMPLANTADA;11/11/2026;Valente;11/12/2026;VAZIA\n');
    final avisos = c.linhas.single.avisos.join(' | ');
    expect(avisos, contains('touro no Eito é Bravo, na planilha Valente'));
    expect(avisos, contains('DG no Eito é Prenhe, na planilha Vazia'));
    await gravarIatf(c);
    await pumpEventQueue();
    expect((servicos(v).single['touro'], servicos(v).single['diagnostico']), ('Bravo', 'Prenhe'));
  });

  test('desfazer a última importação volta tudo o que ela lançou', () async {
    SharedPreferences.setMockInitialValues({});
    final v1 = await vaca('1');
    final semen = await Db.inserir('semens', {'propriedade_id': Db.pid, 'touro': 'Bravo', 'doses': 10});
    await pumpEventQueue();
    final antes = Db.registros('animais').length;
    await gravarIatf(conferirIatf('RG;CATEGORIA;ECC;DATA D0;SERVIÇO D0;DATA IATF;TOURO\n'
        '1;Novilha;3;01/11/2026;IMPLANTADA;11/11/2026;Bravo\n'
        '2;;;01/11/2026;IMPLANTADA;11/11/2026;Bravo\n'));
    await pumpEventQueue();
    expect(Db.registros('animais').length, antes + 1);
    expect(Db.registros('protocolos'), hasLength(1));
    expect(Db.registro('semens', semen)!['doses'], 8);
    expect(ultimaImportacaoIatf?.animais, 2);
    // Fechou e abriu o app: o Desfazer vem do que ficou guardado no aparelho.
    ultimaImportacaoIatf = null;
    expect((await carregarUltimaImportacao())?.animais, 2);
    ultimaImportacaoIatf = null;
    expect(await desfazerUltimaImportacao(), greaterThan(0));
    await pumpEventQueue();
    expect(Db.registros('animais').length, antes);
    expect(Db.registros('reproducoes'), isEmpty);
    expect(Db.registros('protocolos'), isEmpty);
    expect(Db.registros('escores'), isEmpty);
    expect(Db.registro('semens', semen)!['doses'], 10);
    expect(Db.registro('animais', v1)!['categoria'], 'Vaca');
    expect(ultimaImportacaoIatf, isNull);
    expect(await desfazerUltimaImportacao(), 0);
  });
}
