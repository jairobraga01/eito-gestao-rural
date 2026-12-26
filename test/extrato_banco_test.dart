import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/extrato_banco.dart';
import 'package:eito_gestao_rural/telas/lancar_documento.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Nomes e valores fictícios, com as falhas comuns da leitura da foto.
const _extrato = '''21:454 21! SP 95%
< Extrato oo:

Saldo do dia R\$0,

Conta-corrente

OX) Pix - Enviado -R\$2.750,00
22/12 16:35 Adubos Modelo Comercio >
Agricol

OX) Pix - Enviado -R\$400,00 >
22/12 16:35 Maria Exemplo Souza

e Resgate Poupança R\$3.1150,00 >
Poupança (var.51)

21 DEZEMBRO DE 2026

Saldo do dia R\$0,00

Conta-corrente

OX) Pix - Enviado -R\$ 60,00
20/12 16:45 Pedro Teste >
Batista

OX) Pix - Recebido R\$1.000,00 >
21/12 21:13 João Modelo

OX) Pix - Enviado -R\$1.2345,00 >
21/12 22:00 Ana Teste''';

void main() {
  test('extrato: nome, data e valor de cada movimento', () {
    final e = lerExtratoBanco(_extrato, hoje: '2026-12-25')!;
    expect([for (final c in e.contas) (c.participante, c.descricao, c.valor, c.data, c.receita)], [
      ('Adubos Modelo Comercio Agricol', 'Pix', 2750.0, '2026-12-22', false),
      ('Maria Exemplo Souza', 'Pix', 400.0, '2026-12-22', false),
      ('Pedro Teste Batista', 'Pix', 60.0, '2026-12-20', false),
      ('João Modelo', 'Pix', 1000.0, '2026-12-21', true),
    ]);
    expect(e.ilegiveis, 1);
    expect(e.fora, ['Resgate Poupança']);
  });

  test('extrato sem linhas em branco, e dezembro lido em janeiro', () {
    final e = lerExtratoBanco('Extrato\nPix - Enviado -R\$ 90,00\n28/12 10:00 Loja Modelo\nPix - Enviado -R\$ 80,00\n02/01 09:00 Posto Modelo\nConta-corrente',
        hoje: '2027-01-03')!;
    expect([for (final c in e.contas) (c.participante, c.data)], [('Loja Modelo', '2026-12-28'), ('Posto Modelo', '2027-01-02')]);
  });

  test('comprovante e lista de despesas não são extrato', () {
    expect(lerExtratoBanco('Pix enviado\nValor R\$ 480,00\nData 10/12/2026\nFavorecido Loja Modelo'), isNull);
    expect(lerExtratoBanco('Despesas em 20/12:\nMaria: frete - R\$ 500,00\nLoja: arame - R\$ 90,00'), isNull);
  });

  testWidgets('a tela lança o extrato e deixa desmarcado o que já foi lançado', (t) async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    addTearDown(Db.encerrar);
    await Db.inserir('contas', {
      'tipo': 'Despesa', 'categoria': 'Pastagem e adubo', 'descricao': 'Adubo', 'participante': 'Adubos Modelo',
      'valor': 2750, 'vencimento': '2026-12-22', 'pago': true, 'pago_em': '2026-12-22', 'propriedade_id': Db.pid,
    });
    t.view.physicalSize = const Size(900, 6000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: LancarDocumentoPage(textoInicial: '22 DEZEMBRO DE 2026\n$_extrato')));
    await t.pumpAndSettle();
    expect(find.text('Lançar como despesa'), findsNothing);
    expect(find.textContaining('parece já lançada'), findsOneWidget);
    await t.tap(find.text('Lançar 3 movimento(s)'));
    await t.pumpAndSettle();
    final novas = Db.registros('contas').where((c) => c['descricao'] == 'Pix').toList();
    expect({for (final c in novas) (c['participante'], c['valor'], c['pago_em'], c['tipo'])}, {
      ('Maria Exemplo Souza', 400, '2026-12-22', 'Despesa'),
      ('Pedro Teste Batista', 60, '2026-12-20', 'Despesa'),
      ('João Modelo', 1000, '2026-12-21', 'Receita'),
    });
  });
}
