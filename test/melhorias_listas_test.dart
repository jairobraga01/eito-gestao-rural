import 'dart:typed_data';

import 'package:eito_gestao_rural/dados/contas_extras.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/documentos_fazenda.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/telas/financeiro.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> espera() => Future<void>.delayed(const Duration(milliseconds: 60));

Future<int> conta(String oQue, double valor, String dia, {bool pago = true, String categoria = 'Outra despesa', Reg mais = const {}}) =>
    salvarConta({
      'tipo': 'Despesa', 'categoria': categoria, 'descricao': oQue, 'valor': valor, 'vencimento': dia, //
      'pago': pago, 'pago_em': pago ? dia : null, ...mais,
    });

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  test('arrumar várias: troca nome e categoria, respeita mês fechado e outra tela, e volta atrás', () async {
    await Db.inserir('contatos', {'nome': 'Loja Modelo', 'tipo': 'Fornecedor', 'documento': '11222333000181', 'propriedade_id': Db.pid});
    final a = await conta('Pix', 10, '2026-12-20', mais: {'participante': 'Lj Mod', 'participante_doc': '999'});
    final gado = await conta('Compra', 30, '2026-12-20', mais: {'auto': true, 'participante': 'Vendedor'});
    final velha = await conta('Pix', 20, '2026-10-20');
    await espera();
    await ligarCustos(a, Db.registro('contas', a)!, const [], todoGado: true);
    await fecharMes('2026-10');
    await espera();
    final r = await arrumarContas(contas(), nome: 'loja modelo', categoria: 'Pastagem e adubo');
    await espera();
    expect((r.mudou, r.fechadas, r.nomeDeOutraTela), (2, 1, 1));
    Reg c(int id) => Db.registro('contas', id)!;
    expect((c(a)['participante'], c(a)['participante_doc'], c(a)['categoria']), ('Loja Modelo', '11222333000181', 'Pastagem e adubo'));
    expect((c(gado)['participante'], c(gado)['categoria']), ('Vendedor', 'Pastagem e adubo'));
    expect(c(velha)['categoria'], 'Outra despesa');
    expect(Db.registros('custos').single['categoria'], categoriaDoCusto('Pastagem e adubo'));
    await voltarComoEstava(r.antes);
    await espera();
    expect((c(a)['participante'], c(a)['participante_doc'], c(a)['categoria']), ('Lj Mod', '999', 'Outra despesa'));
    expect(Db.registros('custos').single['categoria'], categoriaDoCusto('Outra despesa'));
  });

  test('resumo do mês: categorias, comparação e texto do WhatsApp', () async {
    await conta('Adubo', 300, '2026-11-10', categoria: 'Pastagem e adubo');
    await conta('Sal', 50, '2026-11-12');
    await conta('Sal', 100, '2026-10-12');
    await espera();
    final [nov, out] = contasPorMes(contas(pagas: true).reversed.toList());
    expect(nov.categorias, [('Pastagem e adubo', 300.0), ('Outra despesa', 50.0)]);
    expect(comparadoComAnterior(nov, out, '2026-12-26'), r'R$ 250,00 a mais que em outubro (R$ 100,00)');
    expect(comparadoComAnterior(nov, out, '2026-11-15'), r'Em outubro inteiro: R$ 100,00');
    expect(comparadoComAnterior(out, null, '2026-12-26'), isNull);
    final t = textoDoMes(nov, receita: false, fazenda: 'Modelo', hoje: '2026-12-26', anterior: out);
    expect(t, startsWith('*Despesas de Novembro de 2026*\nModelo\n'));
    expect(t, contains(r'• Pastagem e adubo: R$ 300,00'));
  });

  testWidgets('na lista: clipe, desfazer a baixa e marcar as pagas', (t) async {
    t.view.physicalSize = const Size(800, 2200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // No teste não há a consulta do sinal de internet.
    for (final (canal, resposta) in [('connectivity', ['wifi']), ('connectivity_status', null)]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel('dev.fluttercommunity.plus/$canal'), (_) async => resposta);
    }
    late int aberta;
    await t.runAsync(() async {
      aberta = await conta('Luz', 40, '2026-01-10', pago: false);
      final paga = await conta('Adubo', 10, '2026-12-22');
      await conta('Sal', 20, '2026-12-21');
      await guardarDocumentoConta(paga, 'recibo', nome: 'nota.pdf', tipo: 'application/pdf', bytes: Uint8List.fromList([1, 2]));
      await espera();
    });
    Future<void> assenta() async {
      await t.runAsync(espera);
      await t.pumpAndSettle();
    }

    await t.pumpWidget(const MaterialApp(home: ContasPage()));
    await assenta();
    expect(find.byIcon(Icons.attach_file), findsOneWidget);
    expect(find.text('Contas fixas do mês'), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget);

    await t.tap(find.byType(Checkbox));
    await assenta();
    expect(Db.registro('contas', aberta)!['pago'], isTrue);
    await t.tap(find.text('DESFAZER'));
    await assenta();
    expect((Db.registro('contas', aberta)!['pago'], Db.registro('contas', aberta)!['pago_em']), (false, null));

    await t.longPress(find.text('Sal'));
    await t.pumpAndSettle();
    expect(find.textContaining('Dar baixa em'), findsNothing); // já está paga
    await t.tap(find.text('Todos'));
    await t.pumpAndSettle();
    expect(find.text('Dar baixa em 1'), findsOneWidget);
    await t.tap(find.text('Nome e categoria'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Para quem'), 'Loja Modelo');
    await t.pumpAndSettle();
    await t.tap(find.text('Trocar'));
    await assenta();
    expect({for (final c in contas()) c['participante']}, {'Loja Modelo'});
  });
}
