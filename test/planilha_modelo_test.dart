import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/iatf.dart';
import 'package:eito_gestao_rural/dados/importar_iatf.dart';
import 'package:eito_gestao_rural/dados/relatorio_iatf.dart';
import 'package:eito_gestao_rural/util/planilha.dart';
import 'package:eito_gestao_rural/util/planilha_modelo.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  Future<int> vaca(String brinco) => Db.inserir('animais',
      {'propriedade_id': Db.pid, 'brinco': brinco, 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca', 'raca': 'Nelore'});

  String textoDoZip(Uint8List bytes) => [
        for (final f in ZipDecoder().decodeBytes(bytes).files)
          if (f.name.endsWith('.xml')) utf8.decode(f.content as List<int>),
      ].join().replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)));

  test('implantadas e não implantadas no lote, nos relatórios e na planilha do modelo (vai e volta)', () async {
    final v1 = await vaca('1');
    final v2 = await vaca('2');
    final v3 = await vaca('3');
    await vaca('10');
    await pumpEventQueue();
    const csv = 'RG;DATA D0;SERVIÇO D0;DG NO D0;DATA IATF;TOURO;ESCORE DE CIO;CIO;DATA DG1;DG1\n'
        '1;01/11/2026;IMPLANTADA;;11/11/2026;Bravo;2,5;SIM;11/12/2026;P\n'
        '10;01/11/2026;IMPLANTADA;;;;;;;\n'
        '2;01/11/2026;NÃO IMPLANTADA;PRENHA 5/6;;;;;;\n'
        '3;01/11/2026;NÃO IMPLANTADA;VAZIA;;;;;;\n';
    final c = conferirIatf(csv);
    expect(c.erroGeral, isNull);
    expect((c.noProtocolo, c.naoImplantadas), (2, 2));
    await gravarIatf(c);
    await pumpEventQueue();

    final p = Db.registros('protocolos').single;
    expect(p['nao_implantadas'], containsAll([v2, v3]));
    final r = resultadoProtocolo(p);
    expect(r.vacas, hasLength(2));
    expect((r.naoImplantadas.length, r.prenhesNoD0, r.vaziasNoD0, r.vacasNoD0), (2, 1, 1, 4));
    final prenhe = r.naoImplantadas.firstWhere((v) => v.prenhe);
    expect((prenhe.animal['id'], prenhe.meses, prenhe.dgNoD0), (v2, 5.5, 'PRENHA 5/6'));
    expect(r.naoImplantadas.firstWhere((v) => !v.prenhe).dgNoD0, 'VAZIA');
    // Taxa da IATF só com as implantadas.
    expect(r.taxaPrenhez, 1);

    // Reimportar a mesma planilha não repete nada.
    expect(conferirIatf(csv).boas, isEmpty);

    // Relatórios.
    final whats = relatorioProtocolo(p);
    expect(whats, contains('Implantadas: 2 · Não implantadas: 2'));
    expect(whats, contains('Prenhes no lote (IATF + D0): 2 de 4 vacas'));
    final html = htmlRelatorioIatf(p, hoje: '2026-12-15');
    expect(html, contains('Não implantadas'));
    expect(html, contains('Prenhe no D0'));
    expect(html, contains('Vazia no D0'));
    final t = tabelaProtocolo(p);
    expect(t.linhas.map((l) => l[0]), ['1', '2', '3', '10']);
    expect(t.linhas.map((l) => l[t.cabecalho.indexOf('Serviço D0')]),
        ['Implantada', 'Não implantada', 'Não implantada', 'Implantada']);

    // Planilha no formato do modelo: mesmas colunas, uma linha por vaca, e volta sem repetir nada.
    final linhas = linhasModeloIatf(p);
    expect(linhas.every((l) => l.length == 36), isTrue);
    expect(linhas.map((l) => l[0]), ['1', '2', '3', '10']);
    // ESCORE DE CIO (com meio ponto) e CIO nas colunas P e Q do modelo.
    expect((linhas.first[15], linhas.first[16]), (2.5, 'SIM'));
    expect(linhas.map((l) => (l[7], l[8])).toList(), [
      ('IMPLANTADA', null),
      ('NÃO IMPLANTADA', 'PRENHA 5/6'),
      ('NÃO IMPLANTADA', 'VAZIA'),
      ('IMPLANTADA', null),
    ]);
    for (final ext in ['xlsx', 'ods']) {
      final modelo = File('web/modelos/modelo-inseminacao-eito.$ext').readAsBytesSync();
      final cheia = preencherModelo(modelo, linhas, titulo: tituloModeloIatf(p));
      final xml = textoDoZip(cheia);
      // Continua com a aba de opções, as listas e o título novo.
      expect(xml, contains('Pardo-Suíço'), reason: ext);
      expect(xml, contains(ext == 'xlsx' ? 'dataValidation' : 'content-validation'), reason: ext);
      expect(xml, contains('LOTE ${p['nome']}'), reason: ext);
      final lida = planilhaParaCsv(cheia)!;
      expect(lida, contains('PRENHA 5/6'), reason: ext);
      expect(lida, contains('11/11/2026'), reason: ext);
      final volta = conferirIatf(lida);
      expect(volta.erroGeral, isNull, reason: ext);
      expect([for (final l in volta.linhas) l.brinco], ['1', '2', '3', '10'], reason: ext);
      expect([for (final l in volta.boas) '${l.brinco}: ${l.acoes}'], isEmpty, reason: ext);
      expect(volta.linhas.every((l) => l.erros.isEmpty), isTrue, reason: ext);
    }
    expect(v1, isNot(v3));
  });

  test('prenhe lançada no D0 por planilhas antigas aparece como não implantada', () async {
    final v1 = await vaca('1');
    final v2 = await vaca('2');
    await pumpEventQueue();
    await gravarIatf(conferirIatf('RG;DATA D0;SERVIÇO D0;DG NO D0\n1;01/11/2026;IMPLANTADA;\n'));
    await pumpEventQueue();
    // Como as importações antigas gravavam: só o serviço estimado, sem ligar ao lote.
    await Db.inserir('reproducoes', {
      'femea_id': v2, 'tipo': 'Monta natural', 'data': '2026-05-20', 'data_estimada': true, 'diagnostico': 'Prenhe',
      'data_diagnostico': '2026-11-01', 'parto_previsto': Db.partoPrevisto('2026-05-20'),
    });
    await pumpEventQueue();
    final r = resultadoProtocolo(Db.registros('protocolos').single);
    expect(r.vacas.single.animal['id'], v1);
    expect(r.naoImplantadas.single.animal['id'], v2);
    expect(r.naoImplantadas.single.dgNoD0, 'PRENHA 5/6');
  });

  test('trocar entre Implantada e Não implantada; descarte entra nas não implantadas', () async {
    final v1 = await vaca('1');
    final v2 = await vaca('2');
    final v3 = await vaca('3');
    await pumpEventQueue();
    await gravarIatf(conferirIatf('RG;DATA D0;SERVIÇO D0;DATA IATF;TOURO\n'
        '1;01/11/2026;IMPLANTADA;11/11/2026;Bravo\n2;01/11/2026;IMPLANTADA;;\n3;01/11/2026;IMPLANTADA;;\n'));
    await pumpEventQueue();
    int pid() => Db.registros('protocolos').single['id'] as int;
    ResultadoIatf r() => resultadoProtocolo(Db.registros('protocolos').single);
    // Com inseminação no lote não troca.
    expect(await passarParaNaoImplantada(pid(), v1), isNotNull);
    expect(await passarParaNaoImplantada(pid(), v2), isNull);
    await pumpEventQueue();
    expect((r().implantadas.length, r().naoImplantadasTotal), (2, 1));
    expect(r().naoImplantadas.single.dgNoD0, 'VAZIA');
    // Descarte antes da IA vai para as não implantadas e conta no Descarte.
    await descartarDoProtocolo(pid(), v3);
    await pumpEventQueue();
    expect((r().implantadas.length, r().naoImplantadasTotal, r().descarteTotal), (1, 2, 1));
    expect(relatorioProtocolo(Db.registros('protocolos').single), contains('Implantadas: 1 · Não implantadas: 2 · Descarte: 1'));
    // E voltam para Implantada (a descartada sai do descarte).
    await passarParaImplantada(pid(), v2);
    await passarParaImplantada(pid(), v3);
    await pumpEventQueue();
    expect((r().implantadas.length, r().naoImplantadasTotal, r().descarteTotal), (3, 0, 0));
    expect(Db.registro('animais', v3)!['descarte'], false);
    expect([for (final v in r().vacas) v.animal['brinco']], ['1', '2', '3']);
  });

  test('vaca descartada ou não implantada no D0 não vira implantada pela planilha (vaca 48 do Jairo)', () async {
    final v1 = await vaca('1');
    final v48 = await vaca('48');
    final v49 = await vaca('49');
    await pumpEventQueue();
    // Lote antigo: a 48 ficou no lote como descartada antes da IA.
    await gravarIatf(conferirIatf('RG;DATA D0;SERVIÇO D0\n1;03/12/2026;IMPLANTADA\n48;03/12/2026;IMPLANTADA\n'));
    await gravarIatf(conferirIatf('RG;DATA D0;SERVIÇO D0;DG NO D0\n49;03/12/2026;NÃO IMPLANTADA;VAZIA\n'));
    await pumpEventQueue();
    var p = Db.registros('protocolos').single;
    await descartarDoProtocolo(p['id'] as int, v48);
    await pumpEventQueue();
    p = Db.registros('protocolos').single;
    expect((resultadoProtocolo(p).implantadas.length, resultadoProtocolo(p).naoImplantadasTotal), (1, 2));
    // A planilha do lote mostra a descartada como NÃO IMPLANTADA, com DESCARTE SIM.
    final l48 = linhasModeloIatf(p).firstWhere((l) => l[0] == '48');
    expect((l48[7], l48[22]), ('NÃO IMPLANTADA', 'SIM'));

    // Planilha com IMPLANTADA e a IATF preenchida para todas (copiada para baixo).
    final c = conferirIatf('RG;DATA D0;SERVIÇO D0;DATA IATF;TIPO;INSEMINADOR;DESCARTE\n'
        '1;03/12/2026;IMPLANTADA;13/12/2026;IATF;Igor Soares;\n'
        '48;03/12/2026;IMPLANTADA;13/12/2026;IATF;Igor Soares;SIM\n'
        '49;03/12/2026;IMPLANTADA;13/12/2026;IATF;Igor Soares;\n');
    for (final b in ['48', '49']) {
      final l = c.linhas.firstWhere((l) => l.brinco == b);
      expect(l.entraNoProtocolo, isFalse, reason: b);
      expect(l.inseminacao, isNull, reason: b);
      expect(l.avisos.join(), contains('Não implantada'), reason: b);
    }
    await gravarIatf(c);
    await pumpEventQueue();
    p = Db.registros('protocolos').single;
    expect((resultadoProtocolo(p).implantadas.length, resultadoProtocolo(p).naoImplantadasTotal), (1, 2));
    expect(Db.registros('reproducoes').where((r) => r['femea_id'] == v48 || r['femea_id'] == v49), isEmpty);
    expect(Db.registros('reproducoes').where((r) => r['femea_id'] == v1), hasLength(1));
  });

  test('passar para Não implantada apaga a IA sem diagnóstico (conserta a vaca 48 já importada)', () async {
    await vaca('1');
    final v48 = await vaca('48');
    await pumpEventQueue();
    await gravarIatf(conferirIatf('RG;DATA D0;SERVIÇO D0;DATA IATF\n1;03/12/2026;IMPLANTADA;13/12/2026\n48;03/12/2026;IMPLANTADA;13/12/2026\n'));
    await pumpEventQueue();
    var p = Db.registros('protocolos').single;
    expect(resultadoProtocolo(p).implantadas.length, 2);
    expect(await passarParaNaoImplantada(p['id'] as int, v48), isNotNull);
    expect(await passarParaNaoImplantada(p['id'] as int, v48, apagarIa: true), isNull);
    await pumpEventQueue();
    p = Db.registros('protocolos').single;
    expect((resultadoProtocolo(p).implantadas.length, resultadoProtocolo(p).naoImplantadasTotal), (1, 1));
    expect(Db.registros('reproducoes').where((r) => r['femea_id'] == v48), isEmpty);
  });
}
