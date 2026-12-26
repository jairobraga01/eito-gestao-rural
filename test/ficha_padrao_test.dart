import 'package:eito_gestao_rural/dados/contatos.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart' show salvarConta, sincronizarGadoNasContas;
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/dados/lista_contas.dart';
import 'package:eito_gestao_rural/dados/voz.dart';
import 'package:eito_gestao_rural/telas/contas_extras.dart' show LancarVariasPage;
import 'package:eito_gestao_rural/telas/financeiro.dart' show ContaFormPage;
import 'package:eito_gestao_rural/telas/funcionarios.dart';
import 'package:eito_gestao_rural/telas/lancar_documento.dart';
import 'package:eito_gestao_rural/telas/lancar_whatsapp.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// A mesma ficha e o mesmo cadastro em toda forma de lançar. Dados fictícios.
void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  Future<void> abrir(WidgetTester t, Widget tela) async {
    t.view.physicalSize = const Size(1200, 7000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: tela));
    await t.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  const lista = 'Despesas em 10/12/2025:\n• Loja Modelo: arame - R\$ 90,00';

  testWidgets('WhatsApp: a ficha corrigida grava todos os campos e o fornecedor', (t) async {
    final lote = await Db.inserir('lotes', {'nome': 'Novilhas Teste', 'propriedade_id': Db.pid, 'ativo': true});
    await abrir(t, const LancarWhatsAppPage());
    await t.enterText(find.widgetWithText(TextField, 'Mensagens'), lista);
    await tocar(t, find.text('CONFERIR'));
    await tocar(t, find.byTooltip('Corrigir'));
    expect(find.text('Conferir despesa'), findsOneWidget);
    await tocar(t, find.byKey(const Key('cat-Frete')));
    await tocar(t, find.byKey(const Key('atividade')));
    await t.tap(find.text('Gado').last);
    await t.pumpAndSettle();
    await tocar(t, find.text('Novilhas Teste'));
    await t.enterText(find.widgetWithText(TextField, 'CPF ou CNPJ'), '00.000.000/0001-00');
    await t.enterText(find.widgetWithText(TextField, 'Número'), '123');
    await tocar(t, find.text('PRONTO'));
    // Abrir de novo mantém o que foi corrigido.
    await tocar(t, find.byTooltip('Corrigir'));
    expect(find.text('123'), findsOneWidget);
    await tocar(t, find.text('PRONTO'));
    expect(Db.registros('contas'), isEmpty);
    await tocar(t, find.text('LANÇAR 1'));
    final c = Db.registros('contas').single;
    expect((c['categoria'], c['num_doc'], c['participante_doc'], c['pago_em'], c['valor']),
        ('Frete', '123', '00.000.000/0001-00', '2025-12-10', 90));
    expect((Db.registros('custos').single['lote_id'], Db.registros('custos').single['conta_id']), (lote, c['id']));
    expect((contatos().single['nome'], contatos().single['documento']), ('Loja Modelo', '00.000.000/0001-00'));
    // Já lançada: o lápis abre a conta gravada.
    await tocar(t, find.byTooltip('Alterar'));
    expect(t.widget<ContaFormPage>(find.byType(ContaFormPage)).conta?['id'], c['id']);
  });

  testWidgets('foto: a ficha completa lança pelo Salvar, parcelada', (t) async {
    await abrir(t, const LancarDocumentoPage(
        textoInicial: 'Pix enviado\nValor R\$ 300,00\nData 10/12/2025\nFavorecido Loja Modelo\nCNPJ 00.000.000/0001-00'));
    await tocar(t, find.text('Abrir a ficha completa'));
    expect(find.text('00.000.000/0001-00'), findsOneWidget);
    await tocar(t, find.text('Parcelado'));
    await tocar(t, find.text('SALVAR'));
    expect([for (final c in Db.registros('contas')) c['valor']], [100, 100, 100]);
    expect(find.text('Despesa lançada'), findsOneWidget);
    expect(contatos().single['nome'], 'Loja Modelo');
  });

  testWidgets('Pix recebido vira receita, com o comprador no cadastro', (t) async {
    await abrir(t, const LancarDocumentoPage(
        textoInicial: 'Pix recebido\nR\$ 300,00\n10/12/2025\nDe\nMaria Modelo\nPara\nJoão Exemplo'));
    await tocar(t, find.text('Lançar como receita'));
    final c = Db.registros('contas').single;
    expect((c['tipo'], c['participante'], c['valor']), ('Receita', 'Maria Modelo', 300));
    expect((contatos().single['nome'], contatos().single['tipo']), ('Maria Modelo', 'Comprador'));
  });

  testWidgets('digitada: pessoa nova vai para funcionários', (t) async {
    await abrir(t, const ContaFormPage());
    await t.enterText(find.byKey(const Key('conta-valor')), '150');
    await t.enterText(find.widgetWithText(TextField, 'Para quem (fornecedor, funcionário, prestador)'), 'Maria Exemplo');
    await t.pumpAndSettle();
    await tocar(t, find.text('Carteira assinada'));
    await tocar(t, find.text('SALVAR'));
    expect(Db.registros('contas').single['participante'], 'Maria Exemplo');
    expect((funcionarios().single['nome'], funcionarios().single['vinculo']), ('Maria Exemplo', 'Carteira assinada'));
  });

  testWidgets('digitada: pagamento a funcionário entra em Mão de obra', (t) async {
    await abrir(t, const ContaFormPage());
    final quem = find.widgetWithText(TextField, 'Para quem (fornecedor, funcionário, prestador)');
    await t.enterText(find.byKey(const Key('conta-valor')), '150');
    await t.enterText(quem, 'Maria Exemplo');
    await t.pumpAndSettle();
    expect(find.textContaining('Categoria sugerida: Mão de obra'), findsOneWidget);
    // Empresa não é mão de obra; a descrição e o toque na categoria mandam mais.
    await t.enterText(quem, 'Loja Modelo');
    await t.pumpAndSettle();
    expect(find.textContaining('Categoria sugerida'), findsNothing);
    await tocar(t, find.text('Funcionário'));
    expect(find.textContaining('Categoria sugerida: Mão de obra'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Descrição (histórico)'), 'Frete do sal');
    await t.pumpAndSettle();
    expect(find.textContaining('Categoria sugerida: Frete'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Descrição (histórico)'), 'Serviço');
    await t.pumpAndSettle();
    await tocar(t, find.byKey(const Key('cat-Mão de obra')));
    await tocar(t, find.text('SALVAR'));
    expect(Db.registros('contas').single['categoria'], 'Mão de obra');
    expect(funcionarios().single['nome'], 'Loja Modelo');
  });

  testWidgets('Mão de obra: escolhe o funcionário com um toque e o pagamento entra na ficha dele', (t) async {
    final id = await salvarFuncionario({'nome': 'João Exemplo', 'forma': 'Mensal', 'salario': 2000});
    await abrir(t, const ContaFormPage());
    await t.enterText(find.byKey(const Key('conta-valor')), '500');
    expect(find.widgetWithText(ActionChip, 'João Exemplo'), findsNothing);
    await tocar(t, find.byKey(const Key('cat-Mão de obra')));
    await tocar(t, find.widgetWithText(ActionChip, 'João Exemplo'));
    expect(find.widgetWithText(TextField, 'João Exemplo'), findsOneWidget);
    expect(find.text('Funcionário do cadastro'), findsOneWidget);
    await tocar(t, find.text('SALVAR'));
    final c = Db.registros('contas').single;
    await salvarConta({'pago': true, 'pago_em': '2025-12-10'}, id: c['id'] as int);
    expect((lancamentosDe(id).single['conta_id'], contaDoMes(Db.registro('funcionarios', id)!, '2025-12').saldo), (c['id'], 1500));
  });

  test('despesa de mão de obra e pagamento na ficha do funcionário contam uma vez só', () async {
    final id = await salvarFuncionario({'nome': 'João Exemplo', 'forma': 'Mensal', 'salario': 2000});
    Reg f() => Db.registro('funcionarios', id)!;
    Future<int> conta(String cat, num valor, {String quem = 'joao  exemplo', bool pago = true}) => salvarConta({
          'tipo': 'Despesa', 'categoria': cat, 'participante': quem, 'valor': valor,
          'vencimento': '2025-12-10', 'pago': pago, 'pago_em': pago ? '2025-12-10' : null,
        });
    await conta('Vale / adiantamento', 200);
    final salario = await conta('Mão de obra', 800);
    await conta('Mão de obra', 70, pago: false);
    await conta('Mão de obra', 60, quem: 'Maria Modelo');
    await conta('Frete', 50);
    var m = contaDoMes(f(), '2025-12');
    expect((m.pago, m.adiantado, m.saldo), (1000, 200, 1000));
    // Lançado na ficha dele, vira despesa sem dobrar.
    await lancarPagamento(f(), {'tipo': 'Salário', 'data': '2025-12-20', 'valor': 300});
    await sincronizarGadoNasContas();
    expect(Db.registros('contas').where((c) => '${c['origem']}'.startsWith('custo:')).length, 1);
    expect((contaDoMes(f(), '2025-12').pago, folhaDoAno(2025)), (1300, 1300));
    // O nome corrigido no cadastro não perde o que já foi pago; excluir a despesa volta o saldo.
    await salvarFuncionario({'nome': 'João Modelo Exemplo'}, id: id);
    expect(contaDoMes(f(), '2025-12').pago, 1300);
    await Db.excluir('contas', salario);
    expect(contaDoMes(f(), '2025-12').pago, 500);
  });

  testWidgets('a ficha do funcionário mostra a despesa e abre ela', (t) async {
    final id = await salvarFuncionario({'nome': 'João Exemplo', 'forma': 'Mensal', 'salario': 2000});
    final conta = await salvarConta({'tipo': 'Despesa', 'categoria': 'Mão de obra', 'participante': 'João Exemplo', 'valor': 800, 'vencimento': '2025-12-10', 'pago': true, 'pago_em': '2025-12-10'});
    await abrir(t, const FuncionariosPage());
    await tocar(t, find.text('João Exemplo'));
    expect(t.widget<FuncionarioPage>(find.byType(FuncionarioPage)).id, id);
    await tocar(t, find.byTooltip('Alterar a despesa'));
    expect(t.widget<ContaFormPage>(find.byType(ContaFormPage)).conta?['id'], conta);
  });

  test('diarista sem diárias anotadas fica em dia', () async {
    final id = await salvarFuncionario({'nome': 'Maria Exemplo', 'forma': 'Diária'});
    await salvarConta({'tipo': 'Despesa', 'categoria': 'Mão de obra', 'participante': 'Maria Exemplo', 'valor': 150, 'vencimento': '2025-12-10', 'pago': true, 'pago_em': '2025-12-10'});
    final m = contaDoMes(Db.registro('funcionarios', id)!, '2025-12');
    expect((m.pago, m.saldo), (150, 0));
  });

  testWidgets('lançar várias: cadastro e ficha completa por linha', (t) async {
    await abrir(t, const LancarVariasPage());
    await t.enterText(find.widgetWithText(TextField, 'Para quem').first, 'Posto Modelo');
    await t.enterText(find.widgetWithText(TextField, 'Descrição 1'), 'Diesel');
    await t.enterText(find.widgetWithText(TextField, 'Valor').first, '200');
    await t.pumpAndSettle();
    await tocar(t, find.text('Abrir a ficha completa').first);
    await t.enterText(find.widgetWithText(TextField, 'Número'), '55');
    await tocar(t, find.text('PRONTO'));
    await tocar(t, find.textContaining('SALVAR'));
    final c = Db.registros('contas').single;
    expect((c['descricao'], c['num_doc'], c['categoria']), ('Diesel', '55', 'Combustível e manutenção'));
    expect(contatos().single['nome'], 'Posto Modelo');
  });

  test('voz: entra em despesas e no custo do gado, uma vez só', () async {
    await executarVoz(interpretarVoz('despesa 350 reais diesel')!, data: '2025-12-10');
    final c = Db.registros('contas').single;
    expect((c['valor'], c['categoria']), (350, 'Combustível e manutenção'));
    expect(Db.registros('custos').single['conta_id'], c['id']);
  });

  test('CPF ou CNPJ e atividade vêm do cadastro e da última vez; retirada fica fora do resultado', () async {
    await Db.inserir('contatos', {'nome': 'Loja Modelo', 'tipo': 'Fornecedor', 'documento': '00.000.000/0001-00', 'propriedade_id': Db.pid});
    final c = ContaColada(receita: false, participante: 'Loja Modelo', descricao: 'Arame', valor: 10, data: '2025-12-10')..buscarCadastro();
    expect(c.paraConta('2025-12-10')['participante_doc'], '00.000.000/0001-00');
    c.categoria = 'Retirada do produtor';
    expect((c.paraConta('2025-12-10')['pessoal'], c.paraConta('2025-12-10')['retirada']), (true, true));
  });
}
