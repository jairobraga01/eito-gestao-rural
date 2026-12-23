import 'dart:io';

import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/romaneio.dart';
import 'package:eito_gestao_rural/dados/romaneio_leitura.dart';
import 'package:eito_gestao_rural/telas/romaneio.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  test('números do romaneio', () {
    expect(numeroDoRomaneio('1.234,56'), 1234.56);
    expect(numeroDoRomaneio('285,4'), 285.4);
    expect(numeroDoRomaneio('285.4'), 285.4);
    expect(numeroDoRomaneio('1.234'), 1234);
  });

  test('romaneio com brinco, carcaça e acabamento por animal', () {
    const texto = '''
FRIGORÍFICO BOM BOI LTDA  CNPJ 00.000.000/0001-00
ROMANEIO DE ABATE
Data do abate: 15/12/2026
Preço da @: R\$ 318,50
Seq  Brinco  Peso carcaça  Acabamento
1    0012    289,4 kg      Mediana
2    15      301,2 kg      Uniforme
3    077     275,0 kg      Escassa
Total carcaça: 865,6 kg
Total de descontos: R\$ 412,30
Bônus Hilton: R\$ 150,00
''';
    final r = lerRomaneioTexto(texto, brincosConhecidos: ['12', '15', '77', '80']);
    expect(r.frigorifico, startsWith('FRIGORÍFICO BOM BOI'));
    expect(r.data, '2026-12-15');
    expect(r.precoArroba, 318.5);
    expect(r.descontos, 412.3);
    expect(r.bonus, 150);
    expect(r.carcacaTotal, 865.6);
    expect(r.brincos, ['12', '15', '77']);
    expect([for (final i in r.itens) i.carcaca], [289.4, 301.2, 275.0]);
    expect(r.itens.first.acabamento, '3 - Mediana');
    expect(r.cabecas, 3);
  });

  test('meias-carcaças e peso vivo na linha', () {
    const texto = '''
Minerva Foods - Unidade Mozarlândia
20/12/26
101  145,2  146,0
102  290,5  540
''';
    final r = lerRomaneioTexto(texto, brincosConhecidos: ['101', '102']);
    expect(r.frigorifico, startsWith('Minerva'));
    expect(r.data, '2026-12-20');
    expect(r.itens[0].carcaca, closeTo(291.2, 0.01)); // banda A + B
    expect(r.itens[1].carcaca, 290.5);
    expect(r.itens[1].pesoVivo, 540);
  });

  test('sem brincos conhecidos: pega só os totais e as linhas com peso', () {
    final r = lerRomaneioTexto('JBS S.A.\nTotal carcaça 4.520,0 kg\n15 cabeças\nPreço R\$/@ 320,00');
    expect(r.carcacaTotal, 4520);
    expect(r.cabecas, 15);
    expect(r.precoArroba, 320);
    expect(r.itens, isEmpty);
  });

  testWidgets('romaneio lido acha a venda pelos brincos e preenche a tela', (tester) async {
    late Reg venda;
    await tester.runAsync(() async {
      final a = await Db.inserir('animais', {'propriedade_id': Db.pid, 'status': 'Ativo', 'sexo': 'M', 'brinco': '12'});
      final b = await Db.inserir('animais', {'propriedade_id': Db.pid, 'status': 'Ativo', 'sexo': 'M', 'brinco': '15'});
      await Db.inserir('pesagens', {'animal_id': a, 'data': '2026-12-10', 'peso': 540});
      await Db.inserir('pesagens', {'animal_id': b, 'data': '2026-12-10', 'peso': 560});
      await pumpEventQueue();
      final id = await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-12-15', 'quantidade': 2, 'propriedade_id': Db.pid}, [a, b]);
      await pumpEventQueue();
      venda = Db.registro('saidas', id)!;
    });
    final l = lerRomaneioTexto('Frigorífico Bom Boi\n15/12/2026\nPreço da @ R\$ 318,50\n1 0012 289,4 kg Mediana\n2 15 301,2 kg',
        brincosConhecidos: ['12', '15']);
    expect(vendaDoRomaneio(l, vendasParaRomaneio())!['id'], venda['id']);

    await tester.binding.setSurfaceSize(const Size(900, 2400));
    await tester.pumpWidget(MaterialApp(home: RomaneioFormPage(venda: venda, lido: l)));
    await tester.pump();
    expect(find.byKey(const Key('romaneio-lido')), findsOneWidget);
    expect(find.textContaining('2 de 2 animais'), findsOneWidget);
    expect(find.text('289,4'), findsOneWidget);
    expect(find.text('301,2'), findsOneWidget);
    expect(find.text('318,50'), findsOneWidget);
  });

  test('romaneio de balança (foto real lida pelo OCR): peso vivo do lote e cabeças', () {
    final r = lerRomaneioTexto(File('test/arquivos/romaneio-balanca-ocr.txt').readAsStringSync());
    expect(r.frigorifico, 'VERA CRUZ AGROPECUÁRIA LTDA');
    expect(r.data, '2026-12-22');
    expect(r.cabecas, 7);
    expect(r.pesoVivoTotal, 2640);
    expect(r.deBalanca, isTrue);
    expect(r.pesoMedio, closeTo(377.1, 0.1));
    expect(r.itens, isEmpty);
  });

  testWidgets('romaneio de balança abre a venda com peso, data e empresa', (tester) async {
    final l = lerRomaneioTexto(File('test/arquivos/romaneio-balanca-ocr.txt').readAsStringSync());
    await tester.binding.setSurfaceSize(const Size(900, 2400));
    await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (c) => Scaffold(body: TextButton(onPressed: () => vendaPelaBalanca(c, l, const []), child: const Text('ir'))))));
    await tester.tap(find.text('ir'));
    await tester.pumpAndSettle();
    expect(find.textContaining('peso vivo'), findsWidgets);
    await tester.tap(find.byKey(const Key('balanca-venda')));
    await tester.pumpAndSettle();
    expect(find.text('VERA CRUZ AGROPECUÁRIA LTDA'), findsOneWidget);
    expect(find.textContaining('Romaneio de balança'), findsWidgets);
    expect(find.text('22/12/2026'), findsWidgets);
    expect(find.text('Para abate'), findsOneWidget);
    expect(find.text('Nº da GTA'), findsOneWidget);
    expect(find.text('Nº da nota fiscal'), findsOneWidget);
  });
}
