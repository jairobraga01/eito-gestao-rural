// Prestador de serviço (fretista...) separado de funcionário (carteira
// assinada, diarista, horista e tarefeiro). Nomes fictícios.
import 'package:eito_gestao_rural/dados/agendas_extras.dart' show receitaEFolha12Meses;
import 'package:eito_gestao_rural/dados/cadastro_participante.dart';
import 'package:eito_gestao_rural/dados/caixa.dart' show contasDosFuncionarios;
import 'package:eito_gestao_rural/dados/contas_extras.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/telas/financeiro.dart';
import 'package:eito_gestao_rural/telas/funcionarios.dart';
import 'package:eito_gestao_rural/telas/recibo_funcionario.dart';
import 'package:eito_gestao_rural/util/util.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  final hoje = hojeIso(), ano = int.parse(hoje.substring(0, 4));

  Future<int> despesa(String cat, num valor, String quem) => salvarConta({
        'tipo': 'Despesa', 'categoria': cat, 'participante': quem, 'valor': valor, 'vencimento': hoje, 'pago': true, 'pago_em': hoje,
      });

  /// Como o cadastro era gravado antes desta separação.
  Future<int> antigo(String nome, String funcao) =>
      salvarFuncionario({'nome': nome, 'vinculo': 'Temporário', 'funcao': funcao, 'forma': 'Diária'});

  Future<void> abrir(WidgetTester t, Widget tela) async {
    t.view.physicalSize = const Size(900, 6000);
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

  test('vínculo do cadastro novo e do antigo', () {
    String v(String? vinculo, {String? funcao, String forma = 'Diária'}) => vinculoDe({'vinculo': vinculo, 'funcao': funcao, 'forma': forma});
    expect(v('Temporário', funcao: 'Prestador de serviço'), vinculoPrestador);
    expect(v('Temporário', funcao: 'Fretista'), vinculoPrestador);
    expect(v('Temporário', funcao: 'Diarista'), 'Diarista');
    expect(v('Temporário', funcao: 'Peão'), 'Diarista');
    expect(v('Fixo', funcao: 'Veterinário', forma: 'Mensal'), 'Carteira assinada');
    expect(v(null, forma: 'Mensal'), 'Carteira assinada');
    expect(v(null), 'Diarista');
    for (final x in [...vinculosFuncionario, vinculoPrestador]) {
      expect(v(x, funcao: 'Fretista'), x);
    }
  });

  test('o prestador antigo sai da folha sem perder o que já recebeu', () async {
    final fretista = await antigo('João Exemplo', 'Prestador de serviço');
    final diarista = await antigo('Maria Exemplo', 'Diarista');
    await despesa('Mão de obra', 300, 'João Exemplo');
    await despesa('Frete', 50, 'João Exemplo');
    await despesa('Mão de obra', 100, 'Maria Exemplo');
    await Db.inserir('pagamentos_func', {'funcionario_id': fretista, 'data': hoje, 'tipo': 'Diárias pagas', 'valor': 20, 'propriedade_id': Db.pid});
    expect([for (final f in funcionarios()) f['id']], [diarista]);
    expect([for (final f in prestadores()) f['id']], [fretista]);
    expect((folhaDoAno(ano), pagoPrestadoresNoAno(ano)), (100, 370));
    expect(receitaEFolha12Meses(hoje).$2, 0);
    expect(contasDosFuncionarios(hoje.substring(0, 7)), hasLength(1));
    expect(Db.registro('funcionarios', fretista)!['vinculo'], 'Temporário'); // nada foi regravado
    expect([for (final c in contas()) (c['participante'], grupoDaConta(c))].toSet(), {('João Exemplo', 'Prestadores'), ('Maria Exemplo', 'Funcionários')});
    expect(acharNoCadastro('João Exemplo')?.tipo, 'Prestador de Serviço');
    expect(categoriaDoParticipante('Mão de obra', 'João Exemplo'), 'Prestador de Serviço');
    expect(categoriaDoParticipante('Mão de obra', 'Maria Exemplo'), 'Mão de obra');
    // Passou a ser funcionário: vai para a folha com os pagamentos.
    await salvarFuncionario({'nome': 'João Exemplo', 'vinculo': 'Horista'}, id: fretista);
    expect((folhaDoAno(ano), pagoPrestadoresNoAno(ano)), (420, 0));
  });

  test('pagamento lançado na ficha do prestador sai na categoria dele, uma vez só', () async {
    final id = await salvarFuncionario({'nome': 'João Exemplo', 'vinculo': vinculoPrestador, 'funcao': 'Fretista', 'forma': 'Diária'});
    await lancarPagamento(Db.registro('funcionarios', id)!, {'tipo': 'Serviço', 'data': hoje, 'valor': 250});
    await sincronizarGadoNasContas();
    final c = Db.registros('contas').single;
    expect((c['categoria'], c['valor'], grupoDaConta(c)), ('Prestador de Serviço', 250, 'Prestadores'));
    expect((pagoPrestadoresNoAno(ano), folhaDoAno(ano)), (250, 0));
    expect(contaDoMes(Db.registro('funcionarios', id)!, hoje.substring(0, 7)).saldo, 0);
  });

  test('o texto da despesa diz se é prestador', () {
    expect((sugerirCadastro('João Exemplo', texto: 'Frete do sal')!.tipo, sugerirCadastro('João Exemplo', texto: 'Frete do sal')!.funcao),
        ('Prestador de Serviço', 'Fretista'));
    expect(sugerirCadastro('João Exemplo', texto: 'Cerca')!.tipo, 'Funcionário');
    expect(sugerirCadastro('Loja Modelo', texto: 'Frete')!.tipo, 'Fornecedor');
  });

  testWidgets('despesa: escolhe Prestador de Serviço, e a pessoa não entra em Funcionários', (t) async {
    await abrir(t, const ContaFormPage());
    await t.enterText(find.byKey(const Key('conta-valor')), '150');
    await t.enterText(find.widgetWithText(TextField, 'Para quem (fornecedor, funcionário, prestador)'), 'João Exemplo');
    await t.pumpAndSettle();
    await tocar(t, find.widgetWithText(ChoiceChip, 'Prestador de Serviço'));
    expect(find.textContaining('Categoria sugerida: Prestador de Serviço'), findsOneWidget);
    await tocar(t, find.text('SALVAR'));
    expect(Db.registros('contas').single['categoria'], 'Prestador de Serviço');
    expect((prestadores().single['nome'], funcionarios().length), ('João Exemplo', 0));
  });

  testWidgets('despesa: "frete" na descrição já sugere o fretista', (t) async {
    await abrir(t, const ContaFormPage());
    await t.enterText(find.byKey(const Key('conta-valor')), '150');
    await t.enterText(find.widgetWithText(TextField, 'Para quem (fornecedor, funcionário, prestador)'), 'João Exemplo');
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Descrição (histórico)'), 'Frete do sal');
    await t.pumpAndSettle();
    expect(find.text('Fretista'), findsOneWidget);
    await tocar(t, find.text('SALVAR'));
    expect((Db.registros('contas').single['categoria'], prestadores().single['funcao']), ('Frete', 'Fretista'));
  });

  testWidgets('ficha: pagamentos por mês, com o total e só o mais novo aberto', (t) async {
    final id = await salvarFuncionario({'nome': 'Maria Exemplo', 'vinculo': 'Diarista', 'forma': 'Diária'});
    for (final (dia, valor) in [('2026-03-05', 100), ('2026-03-20', 50), ('2025-12-10', 70)]) {
      await salvarConta({'tipo': 'Despesa', 'categoria': 'Mão de obra', 'participante': 'Maria Exemplo', 'valor': valor, 'vencimento': dia, 'pago': true, 'pago_em': dia});
    }
    await lancarPagamento(Db.registro('funcionarios', id)!, {'tipo': diariasTrabalhadas, 'data': '2026-03-31', 'dias': 2, 'valor': 160});
    final m = porMes(lancamentosDe(id));
    expect([for (final x in m) (x.nome, x.pago, x.trabalhado)], [('Março de 2026', 150, 160), ('Dezembro de 2025', 70, 0)]);
    await abrir(t, FuncionarioPage(id: id));
    expect(find.text('Pago ${moeda(150)}'), findsOneWidget);
    expect(find.text('Mão de obra · 20/03/2026'), findsOneWidget);
    expect(find.text('Mão de obra · 10/12/2025'), findsNothing);
    await tocar(t, find.text('Dezembro de 2025'));
    expect(find.text('Mão de obra · 10/12/2025'), findsOneWidget);
  });

  testWidgets('listas separadas, e o recibo do prestador continua', (t) async {
    await antigo('João Exemplo', 'Prestador de serviço');
    await antigo('Maria Exemplo', 'Diarista');
    await despesa('Mão de obra', 300, 'João Exemplo');
    await abrir(t, const FuncionariosPage());
    expect((find.text('Maria Exemplo').evaluate().length, find.text('João Exemplo').evaluate().length), (1, 0));
    await tocar(t, find.text('Prestadores de Serviço (1)'));
    expect(find.text('Maria Exemplo'), findsNothing);
    await tocar(t, find.text('João Exemplo'));
    await tocar(t, find.byTooltip('Recibo para assinar'));
    expect(find.byType(ReciboFuncionarioPage), findsOneWidget);
    await tocar(t, find.byKey(const Key('recibo-assinar')));
    expect(find.textContaining('Prestador de Serviço'), findsWidgets);
  });
}
