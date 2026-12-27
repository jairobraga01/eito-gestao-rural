import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/estacao.dart';
import 'package:eito_gestao_rural/dados/estoque.dart';
import 'package:eito_gestao_rural/dados/financeiro.dart';
import 'package:eito_gestao_rural/dados/importar_animais.dart';
import 'package:eito_gestao_rural/dados/manejo.dart';
import 'package:eito_gestao_rural/dados/painel_indicadores.dart';
import 'package:eito_gestao_rural/dados/proteinado.dart';
import 'package:eito_gestao_rural/telas/dia_a_dia.dart';
import 'package:eito_gestao_rural/telas/dividas.dart';
import 'package:eito_gestao_rural/telas/escolher_vacas.dart';
import 'package:eito_gestao_rural/telas/modo_curral.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show DocumentReference;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

String iso(int dias) {
  final h = DateTime.now();
  return DateTime(h.year, h.month, h.day + dias).toIso8601String().substring(0, 10);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<void> espera() => Future<void>.delayed(const Duration(milliseconds: 80));
  late FakeFirebaseFirestore banco;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Db.bancoTeste = banco = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);
  final hoje = iso(0);

  Future<int> femea(String brinco, String categoria, int? diasDeVida, [Reg extra = const {}]) => Db.inserir('animais', {
        'propriedade_id': Db.pid, 'brinco': brinco, 'sexo': 'F', 'status': 'Ativo', 'categoria': categoria,
        if (diasDeVida != null) 'nascimento': iso(-diasDeVida), ...extra,
      });

  testWidgets('15. bezerra fica fora das prontas e do "Selecionar todas"', (t) async {
    await t.runAsync(() async {
      await femea('1', 'Bezerra', 120);
      await femea('2', 'Bezerra', null);
      await femea('3', 'Novilha', 700);
      await femea('4', 'Vaca', null);
      await espera();
    });
    await t.pumpWidget(const MaterialApp(home: EscolherVacasPage()));
    await t.pumpAndSettle();
    expect(find.text('Só as prontas (2)'), findsOneWidget);
    expect(find.text('SELECIONAR TODAS (2)'), findsOneWidget);
    expect(find.textContaining('nova demais'), findsNWidgets(2));
  });

  test('16. vaca comprada sem parto lançado não vira novilha para descarte', () async {
    await femea('1', 'Vaca', 1900);
    final novilha = await femea('2', 'Novilha', 1200);
    final mae = await femea('3', 'Vaca', 3000);
    await femea('5', 'Bezerra', 60, {'mae_id': mae});
    final daqui = await femea('4', 'Vaca', 1900, {'mae_id': mae});
    await espera();
    final l = {for (final v in vacasProblema(hoje)) v.vaca['id']: v.motivos.single};
    expect(l.keys, unorderedEquals([novilha, daqui]));
    expect(l[novilha], contains('não emprenhou'));
    expect(l[daqui], contains('nenhum parto lançado'));
  });

  group('17. gastos da produção', () {
    Future<int> paga(String categoria, double valor, [Reg extra = const {}]) => salvarConta(
        {'tipo': 'Despesa', 'categoria': categoria, 'valor': valor, 'vencimento': iso(-30), 'pago': true, 'pago_em': iso(-30), ...extra});
    double total() => gastosDaProducao(iso(-60), hoje).fold(0, (s, g) => s + g.valor);

    test('despesa sem o gado marcado entra no Desembolso', () async {
      await femea('1', 'Vaca', 1900);
      await paga('Mão de obra', 1200);
      await paga('Compra de gado', 9000);
      await paga('Investimento (máquinas, cercas, benfeitorias)', 5000);
      await espera();
      expect(painelIndicadores(hoje).indicadores.first.valor, closeTo(100, 0.01));
    });

    test('a despesa ligada ao gado conta uma vez só', () async {
      final id = await paga('Mão de obra', 1200);
      await Db.inserir('custos', {'propriedade_id': Db.pid, 'valor': 1200.0, 'data': iso(-30), 'categoria': 'Mão de obra', 'conta_id': id});
      await espera();
      expect(total(), 1200);
    });

    test('a ração comprada e depois usada do estoque não conta em dobro', () async {
      await paga('Ração, sal e suplemento', 1000);
      final sal = await Db.inserir('insumos', {'propriedade_id': Db.pid, 'nome': 'Sal', 'unidade': 'kg', 'preco': 4.0});
      await entradaEstoque(sal, 250, data: iso(-30));
      await espera();
      await baixarTrato(insumo: Db.registro('insumos', sal), kg: 100, data: iso(-10), texto: 'Trato');
      await espera();
      expect(Db.registros('custos'), hasLength(1));
      expect(total(), 1000);
    });
  });

  test('19. brucelose aparece uma vez na Fila, com os brincos', () async {
    await femea('77', 'Bezerra', 150);
    await espera();
    final l = filaDoDia(hoje).where((i) => i.titulo.startsWith('Brucelose')).toList();
    expect(l, hasLength(1));
    expect(l.single.detalhe, contains('77'));
  });

  test('20. excluir a venda devolve o animal ao pasto', () async {
    final pasto = await Db.inserir('piquetes', {'propriedade_id': Db.pid, 'nome': 'Sede'});
    final outro = await Db.inserir('piquetes', {'propriedade_id': Db.pid, 'nome': 'Baixada'});
    final a = await femea('1', 'Vaca', 1900, {'piquete_id': pasto});
    final b = await femea('2', 'Vaca', 1900, {'piquete_id': outro});
    final venda = await Db.registrarSaida({'tipo': 'Venda', 'data': hoje}, [a, b]);
    await espera();
    expect(Db.registro('animais', a)!['piquete_id'], isNull);
    await Db.excluir('piquetes', outro);
    await Db.excluirSaida(venda);
    await espera();
    expect(Db.registro('animais', a)!['piquete_id'], pasto);
    expect(Db.registro('animais', b)!['piquete_id'], isNull);
    expect(Db.registro('animais', b)!['status'], 'Ativo');
  });

  group('21. "01" e "1" são o mesmo brinco', () {
    test('não cadastra os dois, nem pela planilha', () async {
      await femea('1', 'Vaca', 1900);
      await espera();
      await expectLater(femea('01', 'Vaca', 1900), throwsA(isA<RegistroDuplicado>()));
      final c = conferirImportacao('brinco;sexo\n001;F\n2;F', propriedadeId: Db.pid);
      expect(c.boas.map((l) => l.brinco), ['02']);
    });

    test('quem já tinha os dois continua editando', () async {
      await femea('1', 'Vaca', 1900);
      await banco.collection('usuarios').doc('teste').collection('animais').doc('999').set(
          {'id': 999, 'propriedade_id': Db.pid, 'brinco': '01', 'sexo': 'F', 'status': 'Ativo', 'categoria': 'Vaca'});
      await espera();
      await Db.atualizar('animais', 999, {'nome': 'Mimosa'});
      expect(Db.registro('animais', 999)!['nome'], 'Mimosa');
    });
  });

  group('22. Fila do dia em dois celulares', () {
    DocumentReference<Map<String, dynamic>> docFila() => banco.collection('usuarios').doc('teste').collection('config').doc('fila');

    test('riscar aqui não apaga o que o outro riscou', () async {
      await Db.marcarFila('a', true);
      await espera();
      // O outro celular riscou "b" e este ainda não soube.
      final antes = (await docFila().get()).data()!;
      final hojeItem = '${(antes['feitos'] as List).single}';
      await docFila().update({'feitos': [hojeItem, hojeItem.replaceFirst(RegExp(r'a$'), 'b')]});
      await Db.marcarFila('c', true);
      await espera();
      expect(Db.filaFeitos(), {'a', 'b', 'c'});
      await Db.marcarFila('a', false);
      await espera();
      expect(Db.filaFeitos(), {'b', 'c'});
    });

    test('vale o que foi riscado hoje na versão anterior, e o de ontem sai', () async {
      await docFila().set({'id': 'fila', 'dia': hoje, 'feitos': ['${Db.pid}|velho', '${iso(-1)}|${Db.pid}|ontem']});
      await espera();
      expect(Db.filaFeitos(), {'velho'});
      await Db.marcarFila('novo', true);
      await espera();
      expect(Db.filaFeitos(), {'velho', 'novo'});
      expect(((await docFila().get()).data()!['feitos'] as List).where((x) => '$x'.contains('ontem')), isEmpty);
      await Db.marcarFila('velho', false);
      await espera();
      expect(Db.filaFeitos(), {'novo'});
    });
  });

  testWidgets('23. Quanto o gado vale hoje usa a cotação lançada', (t) async {
    await t.runAsync(() async {
      await registrarCotacao(data: iso(-2), valor: 318.5);
      await espera();
    });
    await t.pumpWidget(const MaterialApp(home: ValorGadoPage()));
    await t.pump();
    expect(find.text('318,50'), findsOneWidget);
    expect(find.textContaining('A sua cotação de'), findsOneWidget);
  });

  testWidgets('24. curral e Dívidas cabem em celular estreito', (t) async {
    t.view.physicalSize = const Size(390, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final canal in ['connectivity', 'connectivity_status']) {
      t.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel('dev.fluttercommunity.plus/$canal'), (_) async => canal == 'connectivity' ? ['wifi'] : null);
    }
    await t.runAsync(() async {
      await Db.inserir('dividas', {'propriedade_id': Db.pid, 'credor': 'Banco', 'parcelas': [{'vencimento': iso(20), 'valor': 60000, 'pago': false}]});
      await espera();
    });
    for (final tela in <Widget>[const ModoCurral(), const DividasPage()]) {
      await t.pumpWidget(MaterialApp(
          key: UniqueKey(),
          home: tela));
      await t.runAsync(espera);
      await t.pump(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull);
    }
  });
}
