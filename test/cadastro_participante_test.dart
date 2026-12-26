import 'package:eito_gestao_rural/dados/cadastro_participante.dart';
import 'package:eito_gestao_rural/dados/comprovante_pix.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/funcionarios.dart';
import 'package:eito_gestao_rural/telas/funcionarios.dart';
import 'package:eito_gestao_rural/telas/lancar_documento.dart';
import 'package:eito_gestao_rural/util/util.dart' show BotaoSalvar;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Nomes e documentos fictícios.
String _pix(String nome, String doc) => 'Pix enviado\nValor R\$ 150,00\nData 10/12/2026\nFavorecido $nome\n$doc\nChave Pix';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  Future<void> abrir(WidgetTester t, String texto) async {
    t.view.physicalSize = const Size(900, 6000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: LancarDocumentoPage(key: UniqueKey(), textoInicial: texto)));
    await t.pumpAndSettle();
  }

  test('empresa ou pessoa, pelo documento e pelo nome', () {
    expect(pareceEmpresa('Cerealista Modelo'), isTrue);
    expect(pareceEmpresa('Modelo S/A'), isTrue);
    expect(pareceEmpresa('Maria Exemplo de Sá'), isFalse);
    expect(pareceEmpresa('Maria Exemplo', documento: '00.000.000/0001-00'), isTrue);
    final c = lerComprovantePix(_pix('Maria Exemplo', 'CPF ***.111.222-**'))!;
    expect((c.documento, c.empresa), (null, false));
    expect(lerComprovantePix(_pix('Loja', 'CNPJ 00.000.000/0001-00'))!.documento, '00.000.000/0001-00');
  });

  test('acha pelo documento, pelo nome e pelo nome cortado; em dúvida, não', () async {
    await Db.inserir('contatos', {'nome': 'Loja Modelo Ltda', 'tipo': 'Fornecedor', 'documento': '00000000000100', 'propriedade_id': Db.pid});
    await salvarFuncionario({'nome': 'João Exemplo Silva'});
    expect(acharNoCadastro('Outro Nome', documento: '00.000.000/0001-00')?.nome, 'Loja Modelo Ltda');
    expect(acharNoCadastro('LOJA MODELO')?.tipo, 'Fornecedor');
    expect(acharNoCadastro('Joao Exemplo')?.tipo, 'Funcionário');
    expect(acharNoCadastro('João'), isNull);
    await salvarFuncionario({'nome': 'João Exemplo Souza'});
    expect(acharNoCadastro('João Exemplo'), isNull);
  });

  testWidgets('empresa nova entra como fornecedor, e depois já vem do cadastro', (t) async {
    await abrir(t, _pix('Cerealista Modelo', 'CNPJ 00.000.000/0001-00'));
    await t.tap(find.text('Lançar como despesa'));
    await t.pumpAndSettle();
    final c = Db.registros('contatos').single;
    expect((c['nome'], c['tipo'], c['documento'], c['propriedade_id']), ('Cerealista Modelo', 'Fornecedor', '00.000.000/0001-00', Db.pid));
    expect(funcionarios(), isEmpty);
    await abrir(t, _pix('CEREALISTA MODELO LT', 'CNPJ 00.000.000/0001-00'));
    expect(find.text('Fornecedor do cadastro'), findsOneWidget);
    expect(find.text('Cerealista Modelo'), findsOneWidget);
  });

  testWidgets('pessoa nova entra como funcionário, com o vínculo', (t) async {
    await abrir(t, _pix('Maria Exemplo', 'CPF ***.111.222-**'));
    expect(find.text('Mão de obra'), findsOneWidget);
    await t.tap(find.text('Tarefeiro'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lançar como despesa'));
    await t.pumpAndSettle();
    final f = funcionarios().single;
    expect((f['nome'], f['vinculo'], f['funcao'], f['documento']), ('Maria Exemplo', 'Tarefeiro', null, null));
    expect(Db.registros('contas').single['categoria'], 'Mão de obra');
  });

  testWidgets('pode ser de carteira assinada, ou não incluir', (t) async {
    await abrir(t, _pix('Maria Exemplo', 'CPF ***.111.222-**'));
    await t.tap(find.text('Carteira assinada'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lançar como despesa'));
    await t.pumpAndSettle();
    expect((funcionarios().single['vinculo'], funcionarios().single['forma']), ('Carteira assinada', 'Mensal'));
    await abrir(t, _pix('Pedro Teste', 'CPF ***.333.444-**'));
    await t.tap(find.text('Não incluir'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lançar como despesa'));
    await t.pumpAndSettle();
    expect(funcionarios(), hasLength(1));
    expect(Db.registros('contas'), hasLength(2));
  });

  testWidgets('extrato: a mesma pessoa duas vezes entra uma só', (t) async {
    await abrir(t, 'Extrato\nPix - Enviado -R\$ 500,00\n10/12 16:35 Maria Exemplo\nPix - Enviado -R\$ 90,00\n11/12 16:35 Maria Exemplo\n'
        'Pix - Enviado -R\$ 70,00\n11/12 17:00 Posto Modelo');
    await t.tap(find.text('Incluir no cadastro: funcionário, diarista').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Prestador de Serviço: Fretista'));
    await t.pumpAndSettle();
    expect(find.text('Incluir no cadastro: prestador de serviço, fretista'), findsNWidgets(2));
    await t.tap(find.text('Lançar 3 movimento(s)'));
    await t.pumpAndSettle();
    expect((prestadores().single['nome'], prestadores().single['funcao']), ('Maria Exemplo', 'Fretista'));
    expect(funcionarios(), isEmpty);
    expect(Db.registros('contatos').single['nome'], 'Posto Modelo');
    expect(Db.registros('contas'), hasLength(3));
  });

  testWidgets('cadastro de funcionário ou de prestador', (t) async {
    t.view.physicalSize = const Size(900, 3000);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: FuncionarioFormPage()));
    await t.enterText(find.widgetWithText(TextField, 'Nome'), 'Ana Teste');
    await t.tap(find.text('Prestador de Serviço'));
    await t.pumpAndSettle();
    expect(find.text('Novo prestador'), findsOneWidget);
    expect(find.text('Diarista'), findsNothing);
    await t.tap(find.text('Veterinário'));
    await t.pumpAndSettle();
    await t.tap(find.byType(BotaoSalvar));
    await t.pumpAndSettle();
    final f = prestadores().single;
    expect((f['nome'], f['vinculo'], f['funcao'], f['forma']), ('Ana Teste', 'Prestador de Serviço', 'Veterinário', 'Diária'));
  });
}
