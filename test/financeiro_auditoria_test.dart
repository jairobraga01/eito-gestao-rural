import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/dividas.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart' show csv;
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/dados/imposto_renda.dart';
import 'package:eito_gestao_rural/dados/nota_compra.dart';
import 'package:eito_gestao_rural/dados/romaneio.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// Financeiro e fiscal corrigidos na auditoria interna nº 2 (PR 6).
void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(() async {
    Db.papel.value = 'dono';
    await Db.encerrar();
  });

  test('condição do IRPF segue o tipo de exploração do LCDPR (9.6)', () {
    expect(condicoesExploracao[1], 'Proprietário');
    expect(condicoesExploracao[2], 'Condômino');
    expect(condicoesExploracao[3], 'Arrendatário');
    expect(condicoesExploracao[4], 'Parceiro');
    expect(condicoesExploracao[5], 'Comodatário');
  });

  test('CSV não deixa texto virar fórmula (2.13)', () {
    final t = csv(['Histórico', 'Valor'], [
      ['=HYPERLINK("x")', -10.5],
      ['-100', 1.0],
    ]);
    expect(t, contains("'=HYPERLINK"));
    expect(t, contains('-10,50'));
    expect(t, contains('\r\n-100;'));
  });

  test('parcelas de todas as propriedades no dossiê (2.7)', () async {
    await Db.inserir('dividas', {
      'propriedade_id': Db.pid + 999,
      'valor_total': 1000,
      'parcelas': gerarParcelas(1000, 2, '2026-12-20', intervaloMeses: 1),
    });
    expect(parcelasAVencer('2026-12-07', dias: 365), isEmpty);
    expect(parcelasAVencer('2026-12-07', dias: 365, todasPropriedades: true).length, 2);
  });

  test('nota repetida é avisada (2.9)', () async {
    final xml = '<NFe><infNFe Id="NFe${'1' * 44}"><emit><xNome>Agro X</xNome></emit><dhEmi>2026-12-01T10:00:00</dhEmi>'
        '<det nItem="1"><prod><xProd>SAL MINERAL 25KG</xProd><qCom>2.000</qCom><uCom>SC</uCom><vUnCom>100.00</vUnCom></prod></det></infNFe></NFe>';
    final n = lerNotaXml(xml)!;
    expect(n.chave, '1' * 44);
    for (final i in n.itens) {
      if (i.embalagem <= 0) i.embalagem = 25;
    }
    await lancarNota(n, data: '2026-12-01');
    expect(notaJaLancada(lerNotaXml(xml)!), '2026-12-01');
    await expectLater(lancarNota(n, data: '2026-12-02'), throwsA(isA<NotaRepetida>()));
  });

  test('romaneio: pesagem antiga não vale e rendimento fora do normal é recusado (2.8)', () async {
    final a = await Db.inserir('animais', {'brinco': '1', 'sexo': 'M', 'propriedade_id': Db.pid});
    await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-01-01', 'peso': 380});
    expect(pesoVivoAte(a, '2026-09-01'), isNull);
    await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-08-20', 'peso': 530});
    expect(pesoVivoAte(a, '2026-09-01'), 530);
    await expectLater(usarRendimentoNaProjecao(0.737), throwsArgumentError);
  });

  test('salário: desligado não deve e admitido no mês é proporcional (10.6)', () async {
    final f = {'id': 1, 'forma': 'Mensal', 'salario': 3000, 'admissao': '2026-11-16'};
    expect(contaDoMes(f, '2026-11').devido, 1500);
    expect(contaDoMes(f, '2026-10').devido, 0);
    expect(contaDoMes(f, '2026-12').devido, 3000);
    expect(contaDoMes({...f, 'ativo': false}, '2026-12').devido, 0);
  });
}
