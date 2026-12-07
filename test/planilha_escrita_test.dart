import 'dart:io';

import 'package:eito_gestao_rural/dados/custos_iatf.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/iatf.dart';
import 'package:eito_gestao_rural/dados/importar_animais.dart' show lerCsv;
import 'package:eito_gestao_rural/dados/importar_iatf.dart' show conferirIatf;
import 'package:eito_gestao_rural/util/planilha.dart';
import 'package:eito_gestao_rural/util/planilha_escrita.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  final t = TabelaPlanilha(
    aba: 'Teste',
    titulo: 'TÍTULO & "AÇÃO"',
    cabecalho: ['Brinco', 'Peso', 'Obs'],
    linhas: [
      ['07', 452.5, 'Nelore; <macho>'],
      ['8', 460, null],
    ],
  );

  for (final f in FormatoPlanilha.values) {
    test('${f.extensao}: abre e volta igual pelo leitor das importações', () {
      final csv = planilhaParaCsv(gerarPlanilha(t, f))!;
      final linhas = lerCsv(csv);
      expect(linhas[0].first, 'TÍTULO & "AÇÃO"');
      expect(linhas[1], ['Brinco', 'Peso', 'Obs']);
      expect(linhas[2], ['07', '452.5', 'Nelore; <macho>']);
      expect(linhas[3].take(2), ['8', '460']);
    });
  }

  test('orçamento baixado em Excel e Calc importa de volta com os mesmos itens', () async {
    final id = await Db.inserir('protocolos', {'propriedade_id': Db.pid, 'nome': 'Lote 1', 'inicio': '2026-10-01'});
    final itens = [
      ItemCustoIatf(fase: 'D0', tipo: 'Hormônios', descricao: 'Benzoato de estradiol', qtd: 2, valor: 35.5),
      ItemCustoIatf(tipo: 'Serviço', descricao: 'Veterinário', valor: 12, porAnimal: true, fornecedor: 'Dr. Igor'),
    ];
    await salvarOrcamento(id, 40, itens);
    await pumpEventQueue();
    final p = Db.registro('protocolos', id)!;
    final tab = tabelaCustosIatf(p, orcamento: true);
    expect(tab.linhas.last.last, closeTo((71 + 480) / 40, 0.01)); // total por animal
    for (final f in FormatoPlanilha.values) {
      final (lidos, _) = lerPlanilhaCustos(p, lerCsv(planilhaParaCsv(gerarPlanilha(tab, f))!));
      expect([for (final i in lidos) (i.descricao, i.total(40))],
          [('Benzoato de estradiol', 71.0), ('Veterinário', 480.0)], reason: f.extensao);
      expect(lidos.last.fornecedor, 'Dr. Igor');
    }
    expect(tabelaProtocolo(p).cabecalho, isNotEmpty);
  });

  test('modelos em branco do site saem limpos, sem dados de exemplo', () async {
    final id = await Db.inserir('protocolos', {'propriedade_id': Db.pid, 'nome': 'Lote 1', 'inicio': '2026-10-01'});
    await pumpEventQueue();
    for (final ext in ['xlsx', 'ods']) {
      final ia = planilhaParaCsv(File('web/modelos/modelo-inseminacao-eito.$ext').readAsBytesSync())!;
      expect(conferirIatf(ia).boas, isEmpty, reason: ext);
      expect(ia, contains('DATA IATF'));
      final custos = planilhaParaCsv(File('web/modelos/modelo-despesas-iatf-eito.$ext').readAsBytesSync())!;
      expect(lerPlanilhaCustos(Db.registro('protocolos', id)!, lerCsv(custos)).$1, isEmpty, reason: ext);
      expect(custos, contains('PRESTADOR/FORNECEDOR'));
    }
  });
}
