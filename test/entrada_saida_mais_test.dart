import 'package:eito_gestao_rural/dados/compras_extras.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/indicadores.dart' show emCarencia;
import 'package:eito_gestao_rural/dados/negocio.dart' show reajustarParcelas;
import 'package:eito_gestao_rural/dados/recibo_venda.dart';
import 'package:eito_gestao_rural/dados/vendas_extras.dart';
import 'package:eito_gestao_rural/telas/vendas.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  Future<int> boi(String brinco) =>
      Db.inserir('animais', {'propriedade_id': Db.pid, 'status': 'Ativo', 'sexo': 'M', 'brinco': brinco});

  test('compra por cabeça, lote, kg e arroba', () {
    expect(subtotalCompra('cabeca', 2500, cabecas: 10), 25000);
    expect(subtotalCompra('lote', 30000, cabecas: 10), 30000);
    expect(subtotalCompra('kg', 12, cabecas: 10, pesoTotal: 2000), 24000);
    expect(subtotalCompra('arroba', 300, cabecas: 10, pesoTotal: 3000), 30000);
    expect(subtotalCompra('kg', 12, cabecas: 10), isNull);
  });

  test('nota fiscal de compra de gado (XML)', () {
    const xml = '<nfeProc><NFe><infNFe><ide><nNF>4521</nNF><dhEmi>2026-12-10T10:00:00-03:00</dhEmi></ide>'
        '<emit><xNome>FAZENDA SANTA ROSA</xNome></emit>'
        '<det nItem="1"><prod><xProd>BOVINO MACHO NELORE</xProd><uCom>CB</uCom><qCom>20.0000</qCom><vUnCom>2500.00</vUnCom></prod></det>'
        '<total><ICMSTot><vNF>50000.00</vNF></ICMSTot></total><transp><vol><pesoL>5400.000</pesoL></vol></transp></infNFe></NFe></nfeProc>';
    final n = lerNotaGado(xml);
    expect(n.numero, '4521');
    expect(n.total, 50000);
    expect(n.cabecas, 20);
    expect(n.pesoTotal, 5400);
  });

  test('tarefas de chegada e resumo das compras do ano', () {
    final t = tarefasDeChegada(20, '2026-12-01', 'Faz. Rosa');
    expect(t.length, 4);
    expect(t.last['prazo'], '2026-12-31');
    final r = resumoCompras([
      {'tipo': 'Compra', 'data': '2026-02-01', 'quantidade': 10, 'valor_total': 25000, 'peso_total': 2000},
      {'tipo': 'Compra', 'data': '2026-05-01', 'quantidade': 5, 'valor_total': 15000},
      {'tipo': 'Transferência', 'data': '2026-05-01', 'quantidade': 3},
      {'tipo': 'Compra', 'data': '2025-05-01', 'quantidade': 9, 'valor_total': 1},
    ], 2026)!;
    expect(r.compras, 2);
    expect(r.cabecas, 15);
    expect(r.porCabeca, closeTo(40000 / 15, 0.001));
    expect(r.pesoMedio, 200);
    expect(r.porKg, 12.5);
    expect(resumoCompras(const [], 2026), isNull);
  });

  test('resultado do lote comprado depois de vendido', () async {
    final e = await Db.registrarEntrada({'tipo': 'Compra', 'data': '2026-01-01', 'peso_total': 600, 'valor_total': 6000}, ['1', '2'],
        {'sexo': 'M'});
    await pumpEventQueue();
    final ids = [for (final a in Db.registros('animais')) if (a['entrada_id'] == e) a['id'] as int];
    await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-07-01', 'peso_total': 900, 'valor_total': 9000}, [ids.first],
        pesagemDeSaida: true);
    await pumpEventQueue();
    final r = resultadoDaCompra(Db.registro('entradas', e)!);
    expect(r.animais, 2);
    expect(r.vendidos, 1);
    expect(r.ativos, 1);
    expect(r.receita, 9000);
    expect(r.custo, 3000);
    expect(r.resultado, 6000);
    expect(r.ganhoMedio, 600, reason: '900 − 300 kg do vendido');
  });

  test('conferência da GTA e brincos colados', () async {
    expect(conferirGta(10, '', null), contains('Sem o número'));
    expect(conferirGta(10, '123', 9), contains('9 cabeças'));
    expect(conferirGta(10, '123', 10), isNull);
    await boi('12');
    await boi('015');
    await pumpEventQueue();
    final r = animaisDosBrincos('12, 15\n99');
    expect(r.achados.length, 2);
    expect(r.faltando, ['99']);
  });

  test('carência do remédio dado na origem entra no aviso da venda', () async {
    final a = await Db.inserir('animais',
        {'propriedade_id': Db.pid, 'status': 'Ativo', 'sexo': 'M', 'brinco': '7', 'carencia_ate': '2026-12-30'});
    await pumpEventQueue();
    expect(emCarencia([a], '2026-12-20').single.libera, '2026-12-31');
    // "Em carência até 30/12": o dia 30 ainda conta.
    expect(emCarencia([a], '2026-12-30').length, 1);
    expect(emCarencia([a], '2026-12-31'), isEmpty);
  });

  test('transferência entre as fazendas da conta', () async {
    final origem = Db.pid;
    final outra = await Db.inserir('propriedades', {'nome': 'Fazenda Lavrinha'});
    final a = await boi('5'), b = await boi('6');
    await pumpEventQueue();
    await Db.transferirAnimais([a, b], outra, {'data': '2026-12-20', 'gta': 'G1', 'peso_total': 800});
    await pumpEventQueue();
    expect(Db.registro('animais', a)!['propriedade_id'], outra);
    expect(Db.registro('animais', a)!['status'], 'Ativo');
    final s = (await Db.saidas()).single;
    expect(s['tipo'], 'Transferência');
    expect(s['destino'], 'Fazenda Lavrinha');
    expect(s['brincos'], '5, 6');
    await Db.selecionarPropriedade(outra);
    await pumpEventQueue();
    final e = (await Db.entradas()).single;
    expect(e['interna_de'], origem);
    expect(e['gta'], 'G1');
    expect(() => Db.transferirAnimais([a], outra, {'data': '2026-12-21'}), throwsA(isA<RegistroDuplicado>()));
  });

  test('desaparecido volta ao rebanho e parcelas do gado a vencer', () async {
    final a = await boi('8');
    await pumpEventQueue();
    final id = await Db.registrarSaida({'tipo': 'Desaparecido', 'data': '2026-12-01'}, [a]);
    await pumpEventQueue();
    expect(Db.registro('animais', a)!['status'], 'Desaparecido');
    expect(saidasQueVoltam, contains('Desaparecido'));
    await Db.excluirSaida(id);
    await pumpEventQueue();
    expect(Db.registro('animais', a)!['status'], 'Ativo');

    await Db.inserir('contas', {'propriedade_id': Db.pid, 'origem': 'saida:1', 'pago': false, 'vencimento': '2026-12-22', 'valor': 10});
    await Db.inserir('contas', {'propriedade_id': Db.pid, 'origem': 'saida:1', 'pago': false, 'vencimento': '2027-02-01', 'valor': 10});
    await Db.inserir('contas', {'propriedade_id': Db.pid, 'origem': 'manual', 'pago': false, 'vencimento': '2026-12-21', 'valor': 10});
    await pumpEventQueue();
    expect(parcelasDeGadoVencendo('2026-12-20').length, 1);
  });

  test('recibo, planilha, previsão e mortalidade', () {
    final s = {
      'tipo': 'Venda', 'data': '2026-12-20', 'destino': 'Frigorífico X', 'quantidade': 10, 'peso_total': 5000,
      'por_arroba': true, 'arrobas': 173.3, 'preco': 320, 'bruto': 55456, 'funrural': 900, 'valor_total': 54556, 'gta': '123',
    };
    final t = textoRecibo(s, produtor: 'Jairo', fazenda: 'Tamboril');
    expect(t, contains('Comprador: Frigorífico X'));
    expect(t, contains('R\$ 54.556,00'));
    expect(htmlRecibo(s), contains('Recibo de venda de gado'));
    final l = linhasEntradasSaidas([
      {'tipo': 'Compra', 'data': '2026-03-01', 'quantidade': 5},
    ], [s, {'tipo': 'Venda', 'data': '2025-01-01'}], 2026);
    expect(l.length, 2);
    expect(l.first[1], 'Entrada');
    expect(l.last[2], 'Venda');
    final p = prontosAte([0, 10, 45, 80, 200, null]);
    expect((p.ja, p.d30, p.d60, p.d90, p.semGmd), (1, 2, 3, 4, 1));
    expect(taxaMortalidade(2, 98), 2);
  });

  test('voltou ao rebanho guarda o histórico', () async {
    final a = await boi('41');
    await pumpEventQueue();
    final id = await Db.registrarSaida({'tipo': 'Empréstimo', 'data': '2026-11-01', 'retorno': '2026-12-01'}, [a]);
    await pumpEventQueue();
    await Db.voltarAoRebanho(id, '2026-12-02');
    await pumpEventQueue();
    expect(Db.registro('animais', a)!['status'], 'Ativo');
    final s = (await Db.saidas()).single;
    expect(s['voltou_em'], '2026-12-02');
    expect(s['brincos'], '41');
  });

  test('desfazer e corrigir a transferência entre fazendas', () async {
    final origem = Db.pid;
    final outra = await Db.inserir('propriedades', {'nome': 'Lavrinha'});
    final a = await boi('51');
    await pumpEventQueue();
    final id = await Db.transferirAnimais([a], outra, {'data': '2026-12-20', 'gta': 'G1'});
    await pumpEventQueue();
    await Db.corrigirTransferencia(id, {'data': '2026-12-21', 'gta': 'G2'});
    await pumpEventQueue();
    final ent = Db.registro('entradas', (Db.registro('saidas', id)!['entrada_id'] as num).toInt())!;
    expect((ent['gta'], ent['data']), ('G2', '2026-12-21'));
    await Db.desfazerTransferencia(id);
    await pumpEventQueue();
    expect(Db.registro('animais', a)!['propriedade_id'], origem);
    expect(Db.registro('saidas', id), isNull);
    expect(Db.registros('entradas'), isEmpty);
  });

  test('parcelas se ajustam ao corrigir o valor', () async {
    Future<int> conta(String venc, num valor, bool pago) => Db.inserir('contas',
        {'propriedade_id': Db.pid, 'origem': 'saida:9', 'pago': pago, 'vencimento': venc, 'valor': valor});
    await conta('2026-10-01', 1000, true);
    final b = await conta('2026-11-01', 1000, false);
    final c = await conta('2026-12-01', 1000, false);
    await pumpEventQueue();
    expect(await reajustarParcelas('saida:9', 3500), 2);
    await pumpEventQueue();
    expect(Db.registro('contas', b)!['valor'], 1250);
    expect(Db.registro('contas', c)!['valor'], 1250);
    expect(await reajustarParcelas('saida:9', 3500), 0);
    expect(await reajustarParcelas('saida:77', 10), 0);
  });

  testWidgets('corrigir a venda muda os valores e mantém os animais', (tester) async {
    late int id;
    await tester.runAsync(() async {
      final a = await boi('31');
      await pumpEventQueue();
      id = await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-12-20', 'destino': 'Fulano', 'peso_total': 500}, [a]);
      await pumpEventQueue();
    });
    await tester.binding.setSurfaceSize(const Size(900, 2600));
    await tester.pumpWidget(MaterialApp(home: SaidaFormPage(editar: Db.registro('saidas', id))));
    await tester.pump();
    expect(find.text('Corrigir venda'), findsOneWidget);
    expect(find.text('1 animal(is) nesta saída'), findsOneWidget);
    expect(find.text('Fulano'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Nº da GTA'), 'G-77');
    await tester.tap(find.text('Salvar'));
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
    expect(Db.registro('saidas', id)!['gta'], 'G-77');
    expect(Db.registro('saidas', id)!['destino'], 'Fulano');
  });
}
