import 'package:eito_gestao_rural/dados/caixa.dart' show possivelRepetida;
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/voz.dart';
import 'package:eito_gestao_rural/dados/lista_contas.dart';
import 'package:eito_gestao_rural/telas/financeiro.dart';
import 'package:eito_gestao_rural/telas/lancar_whatsapp.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const lista = '''
Lançamentos de Despesa em 22/12:

• Agro Modelo Insumos: adudo - R\$ 3.812,00
• Maria Exemplo: Frete - R\$ 500,00

Lançamentos de Despesas em 21/12:

• José Modelo: Peão - R\$ 2.480,00
• Maria Exemplo: Frete - R\$ 1.000,00
• Pedro Teste: Pintos Angola - R\$ 130,00 (Pix feito em 20/12)
• Ana Teste: Nota GadoR\$ 60,00
''';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  List<MensagemWhatsApp> ler(String t, {String hoje = '2026-12-25'}) => lerConversaWhatsApp(t, hoje: hoje);

  test('lista de despesas com cabeçalho de data', () {
    final m = ler(lista);
    expect(m.length, 6); // os cabeçalhos não contam como mensagem
    expect(m.every((x) => x.entendida), isTrue);
    expect([for (final x in m) x.conta!.valor], [3812, 500, 2480, 1000, 130, 60]);
    expect([for (final x in m) x.conta!.data],
        ['2026-12-22', '2026-12-22', '2026-12-21', '2026-12-21', '2026-12-21', '2026-12-21']);
    expect([for (final x in m) x.conta!.categoriaFinal],
        ['Pastagem e adubo', 'Frete', 'Mão de obra', 'Frete', 'Outra despesa', 'Outra despesa']);
    expect((m[0].conta!.participante, m[0].conta!.descricao), ('Agro Modelo Insumos', 'Adudo'));
    expect((m[5].conta!.participante, m[5].conta!.descricao), ('Ana Teste', 'Nota Gado'));
    // A observação fica na descrição e a data do Pix é a do pagamento.
    final pix = m[4].conta!.paraConta('2026-12-25', hoje: '2026-12-25');
    expect((pix['descricao'], pix['vencimento'], pix['pago_em']),
        ('Pintos Angola (Pix feito em 20/12)', '2026-12-21', '2026-12-20'));
  });

  test('ano, receita, total, em aberto e valores duvidosos', () {
    expect(ler('Despesas em 28/12:\n• A: sal - R\$ 10', hoje: '2027-01-05').single.conta!.data, '2026-12-28');
    expect(ler('*Despesas 02/01/27:*\n- A: sal - R\$ 10,5').single.conta!.valor, 10.5);
    final r = ler('Lançamentos de Receita em 20/12:\n• Laticínio: leite - R\$ 1.234,56\nTotal: R\$ 1.234,56');
    expect((r.single.conta!.receita, r.single.conta!.valor), (true, 1234.56));
    final aberta = ler('Despesas em 20/12:\n• Loja: arame - R\$ 90,00 (vence 10/03)').single.conta!;
    final v = aberta.paraConta('2026-12-25', hoje: '2026-12-25');
    expect((v['pago'], v['pago_em'], v['vencimento']), (false, null, '2027-03-10'));
    expect(ler('Despesas:\nsal R\$ 50').single.conta!.data, isNull); // vale a data da tela
    // Dois valores na linha: não adivinha.
    expect(ler('Despesas em 20/12:\n• A: sal R\$ 50 + frete R\$ 20').single.entendida, isFalse);
    // Sem cabeçalho: com fornecedor, marcador ou traço, vale a data da mensagem ou da tela.
    final solta = ler('Maria: frete - R\$ 500,00').single.conta!;
    expect((solta.participante, solta.descricao, solta.valor, solta.data), ('Maria', 'Frete', 500, null));
    expect(ler('[24/12/2026 08:00] Zé: Boi Forte: vacina aftosa - R\$ 300').single.conta!.data, '2026-12-24');
    expect(ler('Despesa: diesel - R\$ 90').single.conta!.participante, isNull);
    expect(ler('Frigorífico: venda de gado - R\$ 9.000,00').single.conta!.receita, isTrue);
    expect(ler('Despesa 350 reais diesel').single.conta!.valor, 350);
    // Conversa com um preço no meio não é lançamento.
    expect(ler('a arroba tá R\$ 300 hoje').single.entendida, isFalse);
    expect(ler('pedi R\$ 50 pra ele').single.entendida, isFalse);
  });

  test('a lista acaba na mensagem seguinte e o manejo continua entendido', () {
    final m = ler('[22/12/2026 19:00] Zé: Lançamentos de Despesa em 22/12:\n• A: sal - R\$ 50\nbrinco 45 peso 450\n'
        '[22/12/2026 19:05] Zé: vou pagar R\$ 50 depois');
    expect(m[0].conta!.valor, 50);
    expect(m[1].comando!.tipo, TipoVoz.pesagem);
    expect(m[2].entendida, isFalse);
  });

  test('mensagem corrigida mantém a data da lista e a marca do WhatsApp', () {
    final m = ler('Despesas em 20/12:\n• Loja: arame 90 reais').single;
    expect(m.entendida, isFalse);
    final n = m.reler('Loja: arame - R\$ 90,00');
    expect((n.conta!.data, n.conta!.valor), ('2026-12-20', 90));
    final w = ler('[22/12/2026 19:00] Zé: brinco 45 peco 450').single;
    final x = w.reler('brinco 45 peso 450');
    expect(x.comando!.valor, 450);
    expect(x.chave, w.chave);
  });

  test('grava em Despesas e Receitas e reconhece a repetida', () async {
    final c = ler(lista).first.conta!;
    expect(possivelRepetida(c.paraConta('2026-12-25')), isNull);
    await lancarContaColada(c, '2026-12-25');
    await pumpEventQueue();
    final x = Db.registros('contas').single;
    expect((x['tipo'], x['valor'], x['participante'], x['vencimento'], x['propriedade_id']),
        ('Despesa', 3812, 'Agro Modelo Insumos', '2026-12-22', Db.pid));
    expect(possivelRepetida(c.paraConta('2026-12-25')), isNotNull);
  });

  testWidgets('tela confere, soma e lança a lista', (t) async {
    t.view.physicalSize = const Size(900, 3000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: LancarWhatsAppPage()));
    await t.enterText(find.byType(TextField).first, lista);
    await t.tap(find.text('CONFERIR'));
    await t.pumpAndSettle();
    expect(find.text('6 de 6 mensagem(ns) entendida(s)'), findsOneWidget);
    expect(find.textContaining('7.982,00'), findsOneWidget);
    await t.tap(find.text('Gado').first);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('LANÇAR 6'));
    await t.pumpAndSettle();
    expect(Db.registros('contas').length, 6);
    // Só a marcada como Gado entra no custo do rebanho, ligada à conta.
    final custo = Db.registros('custos').single;
    final conta = Db.registro('contas', custo['conta_id'])!;
    expect((custo['valor'], custo['lote_id'], conta['participante']), (3812, null, 'Agro Modelo Insumos'));
    // Desfazer tira tudo e deixa marcado para lançar de novo.
    await t.tap(find.textContaining('Desfazer o último (6)'));
    await t.pumpAndSettle();
    expect(Db.registros('contas'), isEmpty);
    expect(Db.registros('custos'), isEmpty);
    expect(find.textContaining('LANÇAR 6'), findsOneWidget);
  });

  testWidgets('corrige a despesa e a mensagem não entendida; botão Colar', (t) async {
    t.view.physicalSize = const Size(900, 3000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async =>
        c.method == 'Clipboard.getData' ? {'text': 'Despesas em 20/12/2025:\n• Loja: arame - R\$ 90,00\nsal 50'} : null);
    await t.pumpWidget(const MaterialApp(home: LancarWhatsAppPage()));
    await t.tap(find.text('Colar e conferir'));
    await t.pumpAndSettle();
    expect(find.text('1 de 2 mensagem(ns) entendida(s)'), findsOneWidget);
    await t.tap(find.text('Não entendi. Toque para corrigir.'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'sal 50').last, 'Loja: sal - R\$ 50');
    await t.tap(find.text('Conferir'));
    await t.pumpAndSettle();
    expect(find.text('2 de 2 mensagem(ns) entendida(s)'), findsOneWidget);
    await t.tap(find.byTooltip('Corrigir').first);
    await t.pumpAndSettle();
    expect(find.text('Conferir despesa'), findsOneWidget);
    await t.enterText(find.byKey(const Key('conta-valor')), '95,50');
    await t.tap(find.textContaining('PRONTO'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('LANÇAR 2'));
    await t.pumpAndSettle();
    expect([for (final c in Db.registros('contas')) c['valor']]..sort(), [50, 95.5]);
    expect([for (final c in Db.registros('contas')) c['pago_em']], ['2025-12-20', '2025-12-20']);
  });

  testWidgets('editar a conta não perde o custo de todo o gado', (t) async {
    t.view.physicalSize = const Size(900, 6000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final c = ler(lista).first.conta!..gado = true;
    await lancarContaColada(c, '2026-12-25');
    await t.pump();
    await t.pumpWidget(MaterialApp(home: ContaFormPage(conta: Db.registros('contas').single)));
    await t.pumpAndSettle();
    final chip = find.widgetWithText(FilterChip, 'Todo o gado');
    await t.ensureVisible(chip);
    expect(t.widget<FilterChip>(chip).selected, isTrue);
    await t.tap(find.textContaining('SALVAR'));
    await t.pumpAndSettle();
    expect(Db.registros('custos').single['lote_id'], isNull);
  });

  test('lembra a categoria e o Geral ou Gado da última despesa com o fornecedor', () async {
    ContaColada nova(String t) => ler(t).single.conta!;
    final a = nova('Despesas em 10/12:\n• Loja Teste: arame - R\$ 90,00');
    expect((a.gado, a.lembrada), (false, false));
    await lancarContaColada(a
      ..gado = true
      ..categoria = 'Compra de gado', '2026-12-25');
    await pumpEventQueue();
    final b = nova('Despesas em 15/12:\n• loja teste: prego - R\$ 20,00');
    expect((b.gado, b.categoriaFinal, b.lembrada), (true, 'Compra de gado', true));
    // A pessoa muda, e a mudança vira a nova lembrança.
    b.gado = false;
    expect((b.gado, b.lembrada), (false, false));
    await lancarContaColada(b, '2026-12-25');
    await pumpEventQueue();
    expect(nova('Despesas em 16/12:\n• Loja Teste: tinta - R\$ 30,00').gado, isFalse);
    // Outro fornecedor não herda.
    expect(nova('Despesas em 16/12:\n• Outra: tinta - R\$ 30,00').lembrada, isFalse);
  });

  test('lista de receitas entra como receita, sem custo do gado', () async {
    final m = ler('Lançamentos de Receita em 22/12:\n• Frigorífico Modelo: venda de boi - R\$ 9.000,00\n'
        '• Laticínio Teste: leite - R\$ 1.200,00\n\nLançamentos de Despesa em 21/12:\n• Loja: sal - R\$ 50,00');
    expect([for (final x in m) x.conta!.receita], [true, true, false]);
    expect([for (final x in m) x.conta!.categoriaFinal], ['Venda de gado', 'Venda de leite', 'Ração, sal e suplemento']);
    final r = m.first.conta!..gado = true;
    expect(r.gado, isFalse);
    await lancarContaColada(r, '2026-12-25');
    await pumpEventQueue();
    final c = Db.registros('contas').single;
    expect((c['tipo'], c['valor'], c['pago_em']), ('Receita', 9000, '2026-12-22'));
    expect(Db.registros('custos'), isEmpty);
    expect(ler('Recebimentos em 22/12:\n• A: leite - R\$ 10').single.conta!.receita, isTrue);
  });

  test('despesa que nasceu de um custo conta como Gado na lembrança', () async {
    await Db.inserir('contas', {'tipo': 'Despesa', 'participante': 'Loja Teste', 'valor': 50, 'pago': true, 'pago_em': '2026-12-01',
      'vencimento': '2026-12-01', 'origem': 'custo:1', 'propriedade_id': Db.pid});
    await pumpEventQueue();
    expect(ler('Loja Teste: arame - R\$ 90,00').single.conta!.gado, isTrue);
  });
}
