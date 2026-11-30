import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/pesagem_avulsa.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('resumo: total, média, menor, maior e arrobas', () {
    final r = ResumoPesagemAvulsa([450, 470, 430]);
    expect(r.cabecas, 3);
    expect(r.total, 1350);
    expect(r.media, 450);
    expect(r.menor, 430);
    expect(r.maior, 470);
    expect(ResumoPesagemAvulsa.arrobas(450, 50), 15);
    final t = r.texto(data: '30/11/2026', descricao: 'Garrotes do vizinho', valorArroba: 300);
    expect(t, contains('Cabeças: 3'));
    expect(t, contains('Garrotes do vizinho'));
    expect(t, contains('3) 430'));
    expect(t, contains('13.500,00'));
  });

  test('lista vazia não quebra', () {
    final r = ResumoPesagemAvulsa([]);
    expect(r.media, isNull);
    expect(r.texto(data: 'hoje'), contains('Cabeças: 0'));
  });

  test('pesos falados', () {
    expect(pesosDaFrase('452, 460 e 471,5'), [452, 460, 471.5]);
    expect(pesosDaFrase('452,460'), [452, 460]);
    expect(pesosDaFrase('1.250 e 5'), [1250]);
  });

  test('planilha com coluna Peso', () {
    expect(pesosDoArquivo('Nº;Brinco;Peso (kg)\n1;45;452,5\n2;46;"460"\n3;47;\n'), [452.5, 460]);
    expect(pesosDoArquivo('brinco,peso\n12,380\n13,401.5'), [380, 401.5]);
  });

  test('anotação lida de foto ou PDF', () {
    expect(pesosDoArquivo('Pesagem 30/11/2026\n1) 452\n2 - 460\n3. 471,5\n10) 380\n'), [452, 460, 471.5, 380]);
    expect(pesosDoArquivo('452\n460\n'), [452, 460]);
  });

  group('salvamento automático', () {
    setUp(() async {
      Db.bancoTeste = FakeFirebaseFirestore();
      await Db.iniciar('teste');
    });
    tearDown(Db.encerrar);

    test('cria, atualiza e dá nome com cabeças e data', () async {
      final id = await salvarPesagemAvulsa(data: '2026-12-28', pesos: [452, 460.5]);
      await salvarPesagemAvulsa(id: id, data: '2026-12-28', pesos: [452, 460.5, 471], descricao: 'Vizinho');
      final lista = pesagensAvulsas();
      expect(lista, hasLength(1));
      expect(pesosDoTexto(lista.first['pesos']), [452, 460.5, 471]);
      expect(nomePesagemAvulsa(lista.first), 'Pesagem Avulsa - 3 cabeças - 28/12/2026 - Vizinho');
      expect(Db.registros('pesagens'), isEmpty); // não lança no rebanho
    });

    test('id escolhido antes de gravar (salva no primeiro peso)', () async {
      final id = Db.novoId();
      expect(await salvarPesagemAvulsa(id: id, data: '2026-12-28', pesos: [400]), id);
      expect(nomePesagemAvulsa(Db.registro(tabelaPesagensAvulsas, id)!), 'Pesagem Avulsa - 1 cabeça - 28/12/2026');
    });
  });
}
