import 'package:eito_gestao_rural/dados/comprovante_pix.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/telas/lancar_documento.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Dados fictícios, no formato de cada tipo de comprovante.
const _mesmaLinha = '''á DR

Pix enviado
Valor R\$ 480,00
Forma de pagamento Conta-corrente
Data 10/12/2026
Favorecido Agropecuária Modelo
CNPJ 00.000.000/0001-00
Chave Pix

D
00.000.000/0001-00''';

void main() {
  final formatos = <String, String>{
    'favorecido na mesma linha': _mesmaLinha,
    'destino e origem, mês por extenso': 'Comprovante de transferência\n10 DEZ 2026 - 14:32:10\nValor R\$ 480,00\n'
        'Tipo de transferência Pix\nDestino\nNome Agropecuária Modelo\nCNPJ 00.000.000/0001-00\nInstituição BANCO TESTE\n'
        'Agência 0001\nConta 12345-6\nOrigem\nNome João Exemplo\nInstituição BANCO TESTE\nCPF •••.111.222-••',
    'quem pagou vem antes': 'Comprovante Pix\nData e hora: 10/12/2026 - 08:15\nDados de quem pagou\nNome: João Exemplo\n'
        'CPF: ***.111.222-**\nDados de quem recebeu\nNome: Agropecuária Modelo\nCNPJ: 00.000.000/0001-00\nValor: R\$ 480,00\nTarifa: R\$ 0,00',
    'de e para, valor solto': 'Pix realizado\nR\$ 480,00\n10/12/2026 às 08:15\nde\nJoão Exemplo\nCPF ***.111.222-**\n'
        'para\nAgropecuária Modelo\nCNPJ 00.000.000/0001-00',
    'rótulo em cima, dado embaixo': 'Comprovante do Pix\nValor pago\nR\$ 480,00\nDados do pagador\nDe\nJoão Exemplo\n'
        'Dados do recebedor\nPara\nAgropecuária Modelo\nChave\nloja@exemplo.com\nData e hora da transação\n10/12/2026 - 08:15:00',
    'nome do destinatário': 'Comprovante de Pix\nNome do pagador: João Exemplo\nNome do destinatário: Agropecuária Modelo\n'
        'Valor: 480,00\nData: 10/12/2026',
    'maiúsculas, pago para': 'COMPROVANTE PIX\nCLIENTE: JOAO EXEMPLO\nPAGO PARA: Agropecuária Modelo\nVALOR: 480,00\nDATA: 10/12/2026',
    'quem recebeu, sem centavos': 'Pix enviado\nR\$ 480\nQuinta, 10 de dezembro de 2026\nQuem recebeu\nNome\nAgropecuária Modelo\n'
        'Quem pagou\nNome\nJoão Exemplo\nSaldo R\$ 9.000,00',
    'frase': 'Comprovante\nVocê transferiu R\$ 480,00 para Agropecuária Modelo\nPix em 10/12/2026',
  };
  for (final MapEntry(key: nome, value: texto) in formatos.entries) {
    test('comprovante: $nome', () {
      final c = lerComprovantePix(texto)!;
      expect((c.valor, c.participante, c.data, c.descricao, c.recebido), (480.0, 'Agropecuária Modelo', '2026-12-10', 'Pix', false));
    });
  }

  test('sem ler quem recebeu, não usa o nome de quem pagou nem o rodapé', () {
    final c = lerComprovantePix('Pix enviado\nValor R\$ 1.250,00\nQuem recebeu\nCNPJ 00.000.000/0001-00\nQuem pagou\nJoão Exemplo\n'
        'Para mais informações, ligue 0800')!;
    expect((c.valor, c.participante), (1250.0, ''));
  });

  test('mensagem do Pix vira a descrição e documento sai do nome', () {
    final c = lerComprovantePix('Comprovante Pix\nPara: Maria Modelo - ***.111.222-**\nValor R\$ 90,00\nMensagem: Conserto da cerca')!;
    expect((c.participante, c.descricao), ('Maria Modelo', 'Conserto da cerca'));
  });

  test('Pix recebido é receita, de quem pagou', () {
    final c = lerComprovantePix('Pix recebido\nR\$ 300,00\nDe\nMaria Modelo\nPara\nJoão Exemplo')!;
    expect((c.recebido, c.participante, c.valor), (true, 'Maria Modelo', 300.0));
  });

  test('nota, cupom e anotação que falam de Pix não são comprovante', () {
    expect(lerComprovantePix('CUPOM FISCAL\nTOTAL 100,00\nForma de pagamento Pix\nID da transacao 1'), isNull);
    expect(lerComprovantePix('Recibo\nServico de cerca\nVALOR TOTAL 350,00\nPago no Pix'), isNull);
    expect(lerComprovantePix('Despesas em 20/12:\nMaria: frete - R\$ 500,00 (Pix feito em 20/12)'), isNull);
  });

  testWidgets('a tela preenche fornecedor e valor, e lembra categoria e Gado', (t) async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    addTearDown(Db.encerrar);
    final id = await Db.inserir('contas', {
      'tipo': 'Despesa', 'categoria': 'Ração, sal e suplemento', 'descricao': 'Sal', 'participante': 'Agropecuária Modelo',
      'valor': 100, 'vencimento': '2026-11-01', 'pago': true, 'pago_em': '2026-11-01',
    });
    await Db.inserir('custos', {'conta_id': id, 'valor': 100, 'data': '2026-11-01'});
    t.view.physicalSize = const Size(900, 4000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: LancarDocumentoPage(textoInicial: _mesmaLinha)));
    await t.pumpAndSettle();
    expect(find.text('Como na última vez com Agropecuária Modelo'), findsOneWidget);
    await t.tap(find.text('Lançar como despesa'));
    await t.pumpAndSettle();
    final c = Db.registros('contas').firstWhere((x) => x['id'] != id);
    expect((c['valor'], c['participante'], c['descricao'], c['categoria'], c['vencimento'], c['tipo_doc']),
        (480, 'Agropecuária Modelo', 'Pix', 'Ração, sal e suplemento', '2026-12-10', 3));
    expect(Db.registros('custos').where((x) => x['conta_id'] == c['id']), hasLength(1));
  });
}
