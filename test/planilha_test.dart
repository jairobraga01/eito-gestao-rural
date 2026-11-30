import 'dart:io';
import 'dart:typed_data';

import 'package:eito_gestao_rural/dados/pesagem_avulsa.dart';
import 'package:eito_gestao_rural/util/planilha.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List arquivo(String nome) => File('test/arquivos/$nome').readAsBytesSync();

void main() {
  const esperado = 'Nº;Brinco;Peso (kg);Data;Obs\n'
      '1;45;452.5;28/12/2026;"Nelore; macho"\n'
      '2;46;460;28/12/2026\n'
      '3;47;;;sem peso\n'
      '4;48;471;29/12/2026;"Ação ""boa"""';

  for (final nome in ['pesagem.xlsx', 'pesagem-libreoffice.xlsx', 'pesagem.ods']) {
    test('lê $nome (primeira aba, datas e textos)', () {
      final csv = planilhaParaCsv(arquivo(nome));
      expect(csv, esperado);
      expect(pesosDoArquivo(csv!), [452.5, 460, 471]);
    });
  }

  test('CSV e texto passam direto', () {
    expect(planilhaParaCsv(Uint8List.fromList('peso\n450'.codeUnits)), isNull);
  });

  test('xls antigo pede para salvar como xlsx', () {
    final xls = Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0, 0]);
    expect(() => planilhaParaCsv(xls), throwsFormatException);
  });

  test('planilha com título em cima e coluna Peso (@): pega só Peso (kg)', () {
    final pesos = pesosDoArquivo(planilhaParaCsv(arquivo('pesagem-caderneta.xlsx'))!);
    expect(pesos.take(4), [428, 323, 320, 360]);
    expect(pesos, hasLength(194)); // sem as linhas de total e média do fim
    expect(pesos.every((p) => p >= 100), isTrue);
  });

  test('para no total embaixo da tabela', () {
    expect(pesosDoArquivo('Brinco;Peso\n1;400\n2;410\nPeso médio;405\nTotal;810'), [400, 410]);
  });

  test('tabela sem cabeçalho: ignora a numeração', () {
    expect(pesosDoArquivo('1;428;28.5\n2;323;21.5\n3;320;21.3\n4;360;24'), [428, 323, 320, 360]);
  });
}
