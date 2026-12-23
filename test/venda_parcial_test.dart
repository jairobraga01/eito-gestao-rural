import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/negocio.dart';
import 'package:eito_gestao_rural/telas/grafico_lucro.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  test('venda parcial: vendidos levam o custo até a venda, o resto segue somando', () async {
    await Db.registrarEntrada(
        {'tipo': 'Compra', 'data': '2026-01-01', 'valor_total': 8000.0}, ['1', '2', '3', '4'], {'sexo': 'M'});
    final ids = [for (final a in Db.registros('animais')) a['id'] as int]..sort();
    final lote = await Db.salvarLote({'nome': 'Garrotes'}, animais: ids);
    // Antes da venda os 4 estavam no lote: 100 para cada.
    await Db.inserir('custos', {'propriedade_id': Db.pid, 'lote_id': lote, 'valor': 400.0, 'data': '2026-02-01'});
    await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-03-01', 'valor_total': 6000.0}, ids.take(2).toList());
    // Depois da venda: só os 2 que ficaram, 300 para cada.
    await Db.inserir('custos', {'propriedade_id': Db.pid, 'lote_id': lote, 'valor': 600.0, 'data': '2026-04-01'});

    final c = custoPorAnimal(hoje: '2026-05-01');
    expect(c[ids[0]], closeTo(2100, 0.001));
    expect(c[ids[3]], closeTo(2400, 0.001));

    final r = contaVendaParcial(lote, hoje: '2026-05-01');
    expect(r.parcial, isTrue);
    expect(r.vendas.single.cabecas, 2);
    expect(r.vendas.single.custo, closeTo(4200, 0.001));
    expect(r.vendas.single.lucro, closeTo(1800, 0.001));
    expect(r.ficaram, 2);
    expect(r.custoFicaram, closeTo(4800, 0.001));
    expect(r.custoPorCabecaFicou, closeTo(2400, 0.001));

    // Venda final do resto: lote fechado, lucro das duas vendas.
    await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-05-01', 'valor_total': 6000.0}, ids.skip(2).toList());
    final f = contaVendaParcial(lote, hoje: '2026-05-01');
    expect(f.parcial, isFalse);
    expect(f.vendas.length, 2);
    expect(f.lucroVendas, closeTo(1800 + 1200, 0.001));
    expect(lucroPorMes(2026, hoje: '2026-05-01'), {3: closeTo(1800, 0.001), 5: closeTo(1200, 0.001)});
  });

  testWidgets('gráfico mostra lucro em verde e prejuízo em vermelho', (t) async {
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: GraficoLucro(titulo: 'Vendas', [(rotulo: 'mar', valor: 1800), (rotulo: 'mai', valor: -500)]))));
    expect(find.text('Vendas'), findsOneWidget);
    expect(find.text('mar'), findsOneWidget);
    expect(find.textContaining('500'), findsOneWidget);
    final cores = t
        .widgetList<Container>(find.byType(Container))
        .map((c) => (c.decoration as BoxDecoration?)?.color)
        .whereType<Color>()
        .toSet();
    expect(cores, containsAll([GraficoLucro.verde, GraficoLucro.vermelho]));
  });
}
