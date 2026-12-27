import 'dart:convert';
import 'dart:typed_data';

import 'package:eito_gestao_rural/dados/caixa.dart';
import 'package:eito_gestao_rural/dados/contas_extras.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/dividas.dart';
import 'package:eito_gestao_rural/dados/cria.dart';
import 'package:eito_gestao_rural/dados/dia_a_dia.dart' show salvarNoDiario;
import 'package:eito_gestao_rural/dados/documentos_fazenda.dart';
import 'package:eito_gestao_rural/dados/estoque.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/dados/gestao.dart' show linhasParaOuvir;
import 'package:eito_gestao_rural/dados/lixeira.dart';
import 'package:eito_gestao_rural/dados/manejo.dart';
import 'package:eito_gestao_rural/dados/tarefas.dart';
import 'package:eito_gestao_rural/dados/visita_vet.dart';
import 'package:eito_gestao_rural/telas/modo_curral.dart';
import 'package:eito_gestao_rural/telas/projecao_abate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<void> espera() => Future<void>.delayed(const Duration(milliseconds: 80));
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  test('A parcela de financiamento paga sai do caixa', () async {
    await salvarSaldoInicial(0, 10000);
    final id = await Db.inserir('dividas', {'propriedade_id': Db.pid, 'credor': 'Banco', 'parcelas': gerarParcelas(4000, 1, '2026-12-20')});
    await pagarParcela(Db.registro('dividas', id)!, 0, true, data: '2026-12-20');
    await espera();
    final desp = relatorioFinanceiro(2026).despesas;
    expect([saldoEmCaixa(), desp], [6000, 4000]);
  });

  test('fôlego com conta nova (1 mes de uso)', () async {
    await salvarSaldoInicial(0, 9000);
    await salvarConta({'tipo': 'Despesa', 'categoria': 'Outra despesa', 'valor': 3000, 'vencimento': '2026-12-10', 'pago': true, 'pago_em': '2026-12-10'});
    await espera();
    expect(mesesDeFolego('2027-01-05'), 2);
  });

  test('comprovante escolhe o vencimento mais perto', () async {
    await salvarConta({'tipo': 'Despesa', 'descricao': 'velha', 'valor': 350, 'vencimento': '2026-06-10'});
    await salvarConta({'tipo': 'Despesa', 'descricao': 'certa', 'valor': 350, 'vencimento': '2026-12-19'});
    await espera();
    expect(contaDoComprovante(Comprovante(350, '2026-12-20', null))?['descricao'], 'certa');
  });

  test('desfazer exclusao do animal traz a foto', () async {
    ItemLixeira? item;
    Db.aoExcluir = (t, a, antes) => item = ItemLixeira(quando: 'x', titulo: 't', registros: [for (final e in antes.entries) (e.key.$1, e.key.$2, e.value)]);
    final id = await Db.inserir('animais', {'brinco': '10', 'sexo': 'F', 'status': 'Ativo', 'propriedade_id': Db.pid});
    await Db.salvarFoto(id, 'Zm90bw==');
    await espera();
    await Db.excluir('animais', id);
    await espera();
    await Lixeira.restaurar(item!);
    await espera();
    expect(Db.registro('animais', id)?['brinco'], '10');
    expect(await Db.foto(id), 'Zm90bw==');
  });

  test('papel sem permissao: nada vai para a lixeira', () async {
    final id = await Db.inserir('lotes', {'nome': 'L', 'propriedade_id': Db.pid});
    var n = 0;
    Db.aoExcluir = (_, __, ___) => n++;
    Db.papel.value = 'peao';
    await Db.excluir('lotes', id);
    expect(Db.registro('lotes', id), isNotNull);
    expect(n, 0);
  });

  test('riscar vacina numa fazenda nao risca na outra', () async {
    final a = Db.pid;
    final b = await Db.inserir('propriedades', {'nome': 'B'});
    for (final (p, br) in [(a, '1'), (b, '2')]) {
      final id = await Db.inserir('animais', {'brinco': br, 'sexo': 'F', 'status': 'Ativo', 'propriedade_id': p});
      await Db.inserir('sanidade', {'animal_id': id, 'produto': 'Vacina X', 'tipo': 'Vacinação', 'data': '2026-01-01', 'proxima': '2026-12-27', 'grupo': br});
    }
    await espera();
    final item = filaDoDia('2026-12-27').firstWhere((i) => i.titulo.startsWith('Vacina X'));
    await Db.marcarFila(item.chave, true);
    await Db.selecionarPropriedade(b);
    await espera();
    final outro = filaDoDia('2026-12-27').firstWhere((i) => i.titulo.startsWith('Vacina X'));
    expect(outro.detalhe.contains('2'), true);
    expect(Db.filaFeitos().contains(outro.chave), false);
  });

  test('frasco velho guardado continua avisando validade', () async {
    final i = await Db.inserir('insumos', {'nome': 'Vacina', 'propriedade_id': Db.pid, 'unidade': 'dose', 'categoria': 'Vacina'});
    await entradaEstoque(i, 50, data: '2026-06-01', validade: '2027-01-10');
    await entradaEstoque(i, 50, data: '2026-12-20', validade: '2028-01-10');
    await espera();
    expect(alertasEstoque('2026-12-27').where((a) => a.texto.contains('Vence')).length, 1);
  });

  test('aviso de caixa negativo conta as contas fixas', () async {
    await salvarSaldoInicial(0, 1000);
    await salvarContaFixa({'descricao': 'Salario', 'tipo': 'Despesa', 'categoria': 'Mão de obra', 'valor': 2000, 'dia': 5});
    await espera();
    expect(fluxoDeCaixa('2026-12', '2026-12-27', meses: 3, comVendaPrevista: false).last.saldoFim < 0, true);
    expect(quandoFicaNegativo('2026-12-27'), isNotNull);
  });

  Reg divida(int id) => Db.registro('dividas', id)!;
  Future<int> comDivida(List<Map<String, Object?>> ps) =>
      Db.inserir('dividas', {'propriedade_id': Db.pid, 'credor': 'Banco', 'tipo': 'Custeio', 'parcelas': ps});

  test('parcela desmarcada devolve o dinheiro; fica fora do IR e do LCDPR', () async {
    await salvarSaldoInicial(0, 10000);
    final id = await comDivida(gerarParcelas(8000, 2, '2026-06-20'));
    await pagarParcela(divida(id), 0, true, data: '2026-06-20');
    await espera();
    expect(relatorioFinanceiro(2026, fiscal: true).despesas, 0);
    expect(livroCaixa(2026), isEmpty);
    await pagarParcela(divida(id), 0, false);
    await espera();
    expect(saldoEmCaixa(), 10000);
    expect(Db.registros('contas'), isEmpty);
  });

  test('parcela que já foi lançada à mão espera a conferência e não conta em dobro', () async {
    await salvarSaldoInicial(0, 10000);
    await salvarConta({'tipo': 'Despesa', 'categoria': 'Outra despesa', 'valor': 4000, 'vencimento': '2026-06-19', 'pago': true, 'pago_em': '2026-06-19'});
    final id = await comDivida(gerarParcelas(4000, 1, '2026-06-20'));
    await pagarParcela(divida(id), 0, true, data: '2026-06-20');
    await espera();
    expect(saldoEmCaixa(), 6000);
    final l = pagamentosParaConferir();
    expect(l.single['valor'], 4000);
    await deixarForaDoCaixa(l);
    await espera();
    expect(pagamentosParaConferir(), isEmpty);
    expect(saldoEmCaixa(), 6000);
  });

  test('parcelas pagas antes desta versão só entram quando o produtor confirma', () async {
    await salvarSaldoInicial(0, 10000);
    final id = await comDivida([
      {'vencimento': '2025-06-20', 'valor': 1000.0, 'pago': true, 'pago_em': '2025-06-20'},
      {'vencimento': '2026-06-20', 'valor': 1000.0, 'pago': false},
    ]);
    await pagarParcela(divida(id), 1, true, data: '2026-06-20');
    await espera();
    expect(saldoEmCaixa(), 9000);
    expect(await levarPagamentos(pagamentosParaConferir()), 1);
    expect(saldoEmCaixa(), 8000);
    expect(pagamentosParaConferir(), isEmpty);
  });

  test('exclusão barrada não apaga a foto; esvaziar a lixeira apaga', () async {
    final id = await Db.inserir('animais', {'brinco': '10', 'sexo': 'F', 'status': 'Ativo', 'propriedade_id': Db.pid});
    await Db.salvarFoto(id, 'Zm90bw==');
    Db.papel.value = 'contador';
    await Db.excluir('animais', id);
    expect(await Db.foto(id), 'Zm90bw==');
    Db.papel.value = 'dono';
    Db.aoExcluir = (t, a, antes) => Lixeira.guardar(ItemLixeira(
        quando: DateTime.now().toIso8601String(), titulo: 't', registros: [for (final e in antes.entries) (e.key.$1, e.key.$2, e.value)]));
    await Db.excluir('animais', id);
    expect(await Db.foto(id), 'Zm90bw==');
    Lixeira.esvaziar();
    await espera();
    expect(await Db.foto(id), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 450)); // o aviso "Desfazer"
  });

  test('validade corrigida no cadastro vale para a entrada', () async {
    final i = await Db.inserir('insumos', {'nome': 'Vacina', 'propriedade_id': Db.pid, 'unidade': 'dose', 'validade': '2027-01-05'});
    await entradaEstoque(i, 10, data: '2026-05-01');
    await espera();
    await entradaEstoque(i, 10, data: '2026-12-01', validade: '2028-01-01');
    await espera();
    expect(validadesNoEstoque(Db.registro('insumos', i)!), ['2027-01-05', '2028-01-01']);
    await corrigirValidade(i, '2028-01-01', '2028-02-01');
    await espera();
    await Db.atualizar('insumos', i, {'validade': '2028-02-01'});
    await espera();
    await saidaEstoque(i, 10, data: '2026-12-10');
    await espera();
    expect(validadesNoEstoque(Db.registro('insumos', i)!), ['2028-02-01']); // o velho saiu primeiro
  });

  test('backup leva a assinatura do recibo e os documentos, e volta numa conta vazia', () async {
    final venda = await Db.inserir('saidas', {'tipo': 'Venda', 'data': '2026-12-01', 'propriedade_id': Db.pid});
    await Db.salvarFoto(venda, '{"Comprador":"YQ=="}');
    final conta = await salvarConta({'tipo': 'Despesa', 'valor': 10, 'vencimento': '2026-12-01'});
    final arquivo = Uint8List.fromList(List.generate(900000, (i) => i % 251)); // mais de um pedaço
    await guardarDocumentoConta(conta, 'comprovante', nome: 'pix.pdf', tipo: 'application/pdf', bytes: arquivo);
    expect(await tamanhoDosAnexos(), (quantos: 1, bytes: 900000));
    final texto = Db.exportarJson(documentos: await lerAnexosDoBackup());
    final b = Db.conferirBackup(texto);
    expect([b.fotos, b.documentos], [1, 1]);
    expect(jsonDecode(Db.exportarJson())['documentos'], isNull);

    await Db.encerrar();
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('outra');
    await Db.importarJson(texto);
    expect(await restaurarAnexos(texto), 1);
    expect(await Db.foto(venda), '{"Comprador":"YQ=="}');
    final d = (await documentosDaConta(conta)).single;
    expect((await lerDocumento(d.id))!.bytes, arquivo);
    expect(() => Db.conferirBackup('{"app":'), throwsFormatException);
    expect(() => Db.conferirBackup('[1]'), throwsFormatException);
  });

  test('lembrete de pesagem por idade', () async {
    Future<int> nasc(String brinco, String dia) =>
        Db.inserir('animais', {'brinco': brinco, 'sexo': 'M', 'status': 'Ativo', 'propriedade_id': Db.pid, 'nascimento': dia});
    await nasc('1', '2025-12-20');
    final b = await nasc('2', '2025-12-22');
    await nasc('3', '2026-09-20'); // 3 meses: ainda não
    await Db.lancarPesagens([{'animal_id': b, 'data': '2026-12-20', 'peso': 300}]);
    final f = filaDoDia('2026-12-27').where((i) => i.tipo == TipoFila.pesagem).toList();
    expect(f.single.titulo, 'Pesar aos 12 meses · 1 animal');
    expect(f.single.detalhe, contains('1'));
    await salvarConfigCria(configCria()..pesagem = false);
    expect(filaDoDia('2026-12-27').where((i) => i.tipo == TipoFila.pesagem), isEmpty);
  });

  test('visita do veterinário junta o serviço do dia e avisa na fila', () async {
    final v = await Db.inserir('animais', {'brinco': '77', 'sexo': 'F', 'status': 'Ativo', 'propriedade_id': Db.pid, 'nascimento': '2022-01-01'});
    await Db.inserir('animais', {'brinco': '88', 'sexo': 'F', 'status': 'Ativo', 'propriedade_id': Db.pid, 'nascimento': '2026-08-01'});
    await Db.inserir('reproducoes', {'femea_id': v, 'data': '2026-11-28', 'tipo': 'IATF', 'diagnostico': 'Pendente'});
    final id = await salvarNoDiario('visita_vet', {'data': '2026-12-29', 'veterinario': 'Dr. Paulo', 'pedido': 'Ver a vaca 12', 'feito': false});
    expect(servicoDaVisita('2026-12-29').map((g) => g.titulo), ['Diagnóstico de gestação', 'Vacina de brucelose']);
    final t = textoVisitaVet(Db.registro('diario', id)!);
    expect(t, allOf(contains('29/12/2026'), contains('Brinco 77'), contains('Brinco 88'), contains('Ver a vaca 12')));
    expect(filaDoDia('2026-12-26').where((i) => i.tipo == TipoFila.visita), isEmpty);
    expect(filaDoDia('2026-12-27').firstWhere((i) => i.tipo == TipoFila.visita).titulo, 'Veterinário · em 2 dias');
    await Db.atualizar('diario', id, {'feito': true});
    expect(filaDoDia('2026-12-29').where((i) => i.tipo == TipoFila.visita), isEmpty);
  });

  test('resumo em voz: sem figuras nem asteriscos', () {
    expect(linhasParaOuvir('*Boa Vista*\n\n⚖️ Pesagens: 3 · GMD médio 0,512 kg/dia\n🌧️ Chuva: 12 mm'),
        ['Boa Vista', 'Pesagens: 3, ganho por dia médio 0,512 quilos', 'Chuva: 12 milímetros']);
  });

  test('meta de peso: quem não chega até a venda do lote', () async {
    final lote = await Db.inserir('lotes', {'nome': 'Bois', 'propriedade_id': Db.pid, 'venda_em': '2027-03-27'});
    for (final (b, p1, p2) in [('1', 400, 500), ('2', 400, 440), ('3', 540, 545)]) {
      final id = await Db.inserir('animais', {'brinco': b, 'sexo': 'M', 'status': 'Ativo', 'propriedade_id': Db.pid, 'lote_id': lote});
      await Db.lancarPesagens([{'animal_id': id, 'data': '2026-09-18', 'peso': p1}, {'animal_id': id, 'data': '2026-12-27', 'peso': p2}]);
    }
    final l = projecaoAbate(540).single;
    expect(l.atrasados(540).map((a) => a.animal['brinco']), ['2']); // 440 + 0,4 × 90 = 476
    expect(l.atrasados(540).single.pesoEm('2027-03-27'), closeTo(476, 0.01));
    expect(l.atrasados(540).single.gmdPreciso(540, '2027-03-27', '2026-12-27'), closeTo(100 / 90, 0.001));
  });

  testWidgets('curral do peão mostra as tarefas de hoje e dá baixa', (t) async {
    Db.papel.value = 'peao';
    await salvarTarefa({'titulo': 'Consertar a cerca', 'prazo': '2026-01-01'});
    await salvarTarefa({'titulo': 'Só no futuro', 'prazo': '2999-01-01'});
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: TarefasNoCurral())));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Consertar a cerca'), findsOneWidget);
    expect(find.text('Só no futuro'), findsNothing);
    await t.tap(find.byType(Checkbox));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Nenhuma tarefa para hoje'), findsOneWidget);
    await t.pump(const Duration(seconds: 10));
  });

  testWidgets('projeção de abate: o botão da data da venda aparece no lote', (t) async {
    final lote = await Db.inserir('lotes', {'nome': 'Bois', 'propriedade_id': Db.pid});
    final id = await Db.inserir('animais', {'brinco': '1', 'sexo': 'M', 'status': 'Ativo', 'propriedade_id': Db.pid, 'lote_id': lote});
    await Db.lancarPesagens([{'animal_id': id, 'data': '2026-09-18', 'peso': 300}]);
    await t.pumpWidget(const MaterialApp(home: ProjecaoAbatePage()));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Pôr a data da venda'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  });
}
