import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:eito_gestao_rural/dados/contas_extras.dart' show fecharMes;
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/documentos_fazenda.dart';
import 'package:eito_gestao_rural/dados/extrato_banco.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/dados/lista_contas.dart';
import 'package:eito_gestao_rural/dados/preco_alto.dart';
import 'package:eito_gestao_rural/dados/proteinado.dart';
import 'package:eito_gestao_rural/dados/recibo_funcionario.dart';
import 'package:eito_gestao_rural/dados/tarefa_mensagem.dart';
import 'package:eito_gestao_rural/telas/atalhos_app.dart';
import 'package:eito_gestao_rural/telas/funcionarios.dart';
import 'package:eito_gestao_rural/telas/lancar_documento.dart';
import 'package:eito_gestao_rural/telas/recibo_funcionario.dart';
import 'package:eito_gestao_rural/telas/tarefa_mensagem.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _pix = '''Comprovante de Pix
Valor R\$ 480,00
Data 20/12/2026 10:15
Quem recebeu
Nome Loja Modelo Ltda
CNPJ 11.222.333/0001-81
Quem pagou
Nome Fazendeiro Teste''';

Future<int> _conta(String quem, double valor, String vence, {bool pago = false, String descricao = 'Compra', Map<String, Object?> mais = const {}}) =>
    salvarConta({
      'tipo': 'Despesa', 'categoria': 'Outra despesa', 'participante': quem, 'descricao': descricao, 'valor': valor, //
      'vencimento': vence, 'pago': pago, 'pago_em': pago ? vence : null, ...mais,
    });

ContaColada _mov(String quem, double valor, String data) =>
    ContaColada(receita: false, participante: quem, descricao: 'Pix', valor: valor, data: data);

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  void telaGrande(WidgetTester t) {
    t.view.physicalSize = const Size(900, 5000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
  }

  group('extrato dá baixa', () {
    test('acha a conta em aberto pelo valor e nome, uma para cada movimento', () async {
      final a = await _conta('Loja Modelo', 300, '2026-12-05'), b = await _conta('Loja Modelo', 300, '2026-12-19');
      final m = [_mov('Loja Modelo Produtos', 300, '2026-12-20'), _mov('Loja Modelo Produtos', 300, '2026-12-20')];
      acharContasAbertas(m, '2026-12-26');
      expect([for (final c in m) c.aberta!['id']], [b, a]);
      expect(m.every((c) => c.darBaixa), isTrue);
    });

    test('não oferece com outro nome, longe da data, já paga ou no cartão', () async {
      await _conta('Outra Pessoa', 100, '2026-12-20');
      await _conta('', 200, '2026-12-01');
      await _conta('Maria Exemplo', 300, '2026-12-20');
      await _conta('Maria Exemplo', 300, '2026-12-20', pago: true);
      await _conta('Maria Exemplo', 400, '2026-12-20', mais: {'cartao': 'Verde'});
      final m = [for (final v in [100.0, 200.0, 300.0, 400.0]) _mov('Maria Exemplo', v, '2026-12-20')];
      acharContasAbertas(m, '2026-12-26');
      expect([for (final c in m) c.aberta], [null, null, null, null]);
    });

    test('dá baixa com a data do banco, sem criar outra; não paga duas vezes', () async {
      final id = await _conta('Maria Exemplo', 300, '2026-12-10');
      final c = _mov('Maria Exemplo', 300, '2026-12-20');
      acharContasAbertas([c], '2026-12-26');
      await lancarContaColada(c, '2026-12-26');
      expect((Db.registros('contas').length, c.idLancada), (1, id));
      expect((Db.registro('contas', id)!['pago'], Db.registro('contas', id)!['pago_em']), (true, '2026-12-20'));
      await expectLater(lancarContaColada(c, '2026-12-26'), throwsStateError);
    });

    test('mês fechado não recebe a baixa', () async {
      await _conta('Maria Exemplo', 300, '2026-12-10');
      final c = _mov('Maria Exemplo', 300, '2026-11-20');
      acharContasAbertas([c], '2026-12-26');
      expect(c.aberta, isNotNull);
      await fecharMes('2026-11');
      await expectLater(lancarContaColada(c, '2026-12-26'), throwsStateError);
    });
  });

  testWidgets('comprovante de Pix: dá baixa na conta em aberto e guarda o arquivo nela', (t) async {
    telaGrande(t);
    final id = await _conta('Loja Modelo Ltda', 480, '2026-12-18');
    await t.pumpWidget(MaterialApp(
        home: LancarDocumentoPage(
            textoInicial: _pix, arquivoInicial: (nome: 'pix.pdf', tipo: 'application/pdf', bytes: Uint8List.fromList([1, 2, 3])))));
    await t.pumpAndSettle();
    await t.tap(find.text('Dar baixa nesta conta'));
    await t.pumpAndSettle();
    expect((Db.registros('contas').length, Db.registro('contas', id)!['pago']), (1, true));
    final d = (await documentosDaConta(id)).single;
    expect((d.nome, d.campo), ('pix.pdf', 'comprovante'));
    expect(find.text('Comprovante guardado neste lançamento.'), findsOneWidget);
    expect(find.text('Lançar como despesa'), findsNothing);
  });

  testWidgets('foto lançada como despesa fica guardada na conta nova', (t) async {
    telaGrande(t);
    await t.pumpWidget(MaterialApp(
        home: LancarDocumentoPage(
            textoInicial: 'Recibo\nServico de cerca\nVALOR TOTAL 350,00',
            arquivoInicial: (nome: 'foto.png', tipo: 'image/png', bytes: Uint8List.fromList([1, 2, 3])))));
    await t.pumpAndSettle();
    await t.tap(find.text('Lançar como despesa'));
    await t.pumpAndSettle();
    expect((await documentosDaConta(Db.registros('contas').single['id'] as int)).single.campo, 'recibo');
  });

  group('preço alto', () {
    test('quantidade na descrição', () {
      ({double qtd, String unidade})? q(String s) => switch (quantidadeNaDescricao(s)) {
            null => null,
            final x => (qtd: x.qtd, unidade: x.unidade),
          };
      expect(q('Diesel S10 1.200 litros'), (qtd: 1200, unidade: 'litro'));
      expect(q('10 sacos de sal mineral de 25 kg'), (qtd: 10, unidade: 'saco'));
      expect(q('Milho 2,5 ton'), (qtd: 2.5, unidade: 'tonelada'));
      expect(q('Conserto da cerca'), isNull);
      expect(q('200 litros'), isNull);
    });

    test('compara com a última do mesmo produto', () async {
      await _conta('Posto', 1000, '2026-10-01', descricao: 'Diesel 200 litros');
      await _conta('Posto', 1160, '2026-11-01', descricao: 'diesel S10 200 L');
      await _conta('Posto', 700, '2026-12-01', descricao: 'Gasolina 100 litros');
      final a = precoDaDespesa('Diesel 100 litros', 638, '2026-12-26')!;
      expect((a.antes, a.agora, a.data, a.pct.round(), a.subiu), (5.8, 6.38, '2026-11-01', 10, true));
      expect(a.texto, startsWith('Subiu 10%.'));
      expect(precoDaDespesa('Diesel 100 litros', 500, '2026-12-26')!.texto, startsWith('Baixou 14%.'));
      expect(precoDaDespesa('Sal mineral 10 sacos', 500, '2026-12-26'), isNull);
    });

    test('item da nota contra o insumo do estoque; abastecimento contra o anterior', () async {
      final id = await Db.inserir('insumos', {'nome': 'Sal mineral', 'unidade': 'kg', 'categoria': 'Sal mineral', 'propriedade_id': Db.pid});
      await lancarPrecoInsumo(id, data: '2026-11-01', precoEmbalagem: 100, kgEmbalagem: 25);
      expect(precoDoItem('Sal mineral', 'kg', 150, 30, '2026-12-26')!.pct.round(), 25);
      await Db.inserir('manutencoes', {'tipo': 'Abastecimento', 'litros': 100, 'valor': 600, 'data': '2026-12-01', 'propriedade_id': Db.pid});
      expect(precoDoAbastecimento(50, 330, '2026-12-26')!.pct.round(), 10);
      expect(precoDoAbastecimento(null, 330, '2026-12-26'), isNull);
    });
  });

  test('valor por extenso', () {
    expect({for (final v in [1, 100, 101, 1000, 1200, 1250.5, 2021, 35000, 0.75, 1000000]) v: valorPorExtenso(v)}, {
      1: 'um real', 100: 'cem reais', 101: 'cento e um reais', 1000: 'mil reais', 1200: 'mil e duzentos reais', //
      1250.5: 'mil duzentos e cinquenta reais e cinquenta centavos', 2021: 'dois mil e vinte e um reais',
      35000: 'trinta e cinco mil reais', 0.75: 'setenta e cinco centavos', 1000000: 'um milhão de reais',
    });
  });

  testWidgets('recibo do funcionário sai da lista de lançamentos, assina e guarda', (t) async {
    telaGrande(t);
    final f = await salvarFuncionario({'nome': 'João Exemplo', 'forma': 'Diária', 'diaria': 120, 'documento': '000.000.000-00'});
    await salvarConta({
      'tipo': 'Despesa', 'categoria': 'Mão de obra', 'participante': 'João Exemplo', 'descricao': '3 diárias', 'valor': 360, //
      'vencimento': '2026-12-20', 'pago': true, 'pago_em': '2026-12-20',
    });
    await t.pumpWidget(MaterialApp(home: FuncionarioPage(id: f)));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Recibo para assinar'));
    await t.pumpAndSettle();
    expect(find.byType(ReciboFuncionarioPage), findsOneWidget);
    expect(find.textContaining('trezentos e sessenta reais), referente a mão de obra: 3 diárias.'), findsOneWidget);
    await t.tap(find.byKey(const Key('recibo-assinar')));
    await t.pumpAndSettle();
    await t.drag(find.byKey(const Key('quadro-assinatura')), const Offset(80, 40));
    await t.runAsync(() async {
      await t.tap(find.byKey(const Key('assinatura-pronto')));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await t.pumpAndSettle();
    expect(find.text('Assinar de novo'), findsOneWidget);
    expect(await Db.foto(Db.registros('contas').single['id'] as int), contains('Funcionário'));
  });

  test('tarefa por mensagem', () {
    // 26/12/2026 é sábado.
    (String?, String, String?) ler(String s) {
      final t = lerTarefa(s, ['João Exemplo', 'Maria Teste', 'Maria Modelo'], '2026-12-26')!;
      return (t.quem, t.titulo, t.prazo);
    }

    expect(ler('João, vacinar o lote 3 amanhã'), ('João Exemplo', 'Vacinar o lote 3', '2026-12-27'));
    expect(ler('pede pro João consertar a cerca do piquete 3 até sexta'), ('João Exemplo', 'Consertar a cerca do piquete 3', '2027-01-01'));
    expect(ler('Maria Teste: pesar os bezerros na segunda-feira'), ('Maria Teste', 'Pesar os bezerros', '2026-12-28'));
    expect(ler('Maria, limpar o cocho'), (null, 'Maria, limpar o cocho', null)); // duas Marias
    expect(ler('comprar sal dia 5'), (null, 'Comprar sal', '2027-01-05'));
    expect(ler('Amanhã João buscar o trator'), ('João Exemplo', 'Buscar o trator', '2026-12-27'));
    expect(ler('pagar a conta 10/01'), (null, 'Pagar a conta', '2027-01-10'));
    expect(lerTarefa('João, amanhã', ['João Exemplo'], '2026-12-26'), isNull);
    expect(textoDaTarefa('Vacinar o lote 3', quem: 'João Exemplo', prazo: '2026-12-27'), contains('Olá, João!\n*Vacinar o lote 3*\nPrazo: 27/12/2026'));
  });

  testWidgets('tela da tarefa cria com o nome do funcionário', (t) async {
    telaGrande(t);
    await salvarFuncionario({'nome': 'João Exemplo', 'forma': 'Mensal'});
    await t.pumpWidget(const MaterialApp(home: TarefaMensagemPage()));
    await t.enterText(find.byKey(const Key('tarefa-mensagem')), 'João, vacinar o lote 3');
    await t.pumpAndSettle();
    await t.tap(find.text('Só criar a tarefa'));
    await t.pumpAndSettle();
    final x = Db.registros('tarefas').single;
    expect((x['titulo'], x['responsavel_nome'], x['responsavel'], x['feita']), ('Vacinar o lote 3', 'João Exemplo', null, false));
  });

  test('compartilhar com o Eito: manifest, service worker e app falam a mesma língua', () {
    final m = jsonDecode(File('web/manifest.json').readAsStringSync()) as Map;
    final alvo = m['share_target'] as Map, sw = File('web/sw.js').readAsStringSync();
    expect((alvo['method'], alvo['action']), ('POST', './compartilhar'));
    expect(sw, contains("endsWith('/compartilhar')"));
    expect(sw, contains("getAll('${((alvo['params'] as Map)['files'] as List).single['name']}')"));
    expect(sw, contains('?atalho=$atalhoCompartilhado'));
    expect(atalhoDaUrl(Uri.parse('https://x/?atalho=compartilhado')), atalhoCompartilhado);
  });
}
