import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/resultado.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  test('safra vai de julho a junho', () {
    const s = Periodo(2026, safra: true);
    expect(s.meses.first, '2026-07');
    expect(s.meses.last, '2027-06');
    expect(s.nome, 'Safra 2026/27');
    expect(s.contem('2027-03-10'), isTrue);
    expect(s.contem('2026-06-30'), isFalse);
    expect(const Periodo(2026).anterior.nome, '2025');
  });

  test('resultado, perdas, categorias, finalidade, equilíbrio e caixa', () async {
    await Db.registrarEntrada({'tipo': 'Compra', 'data': '2026-01-10', 'valor_total': 8000.0, 'quantidade': 4},
        ['1', '2', '3', '4'], {'sexo': 'M', 'categoria': 'Garrote'});
    final ids = [for (final a in Db.registros('animais')) a['id'] as int]..sort();
    await Db.inserir('contas', {
      'propriedade_id': Db.pid, 'tipo': 'Despesa', 'categoria': 'Medicamentos e vacinas', 'valor': 400.0,
      'vencimento': '2026-02-01', 'pago': true, 'pago_em': '2026-02-01',
    });
    // Dois vendidos com lucro, um com prejuízo, um morreu.
    await Db.registrarSaida({
      'tipo': 'Venda', 'data': '2026-05-01', 'valor_total': 6000.0, 'quantidade': 2, 'finalidade': 'Abate',
      'arrobas': 40.0, 'peso_total': 1200.0,
    }, ids.take(2).toList());
    await Db.registrarSaida(
        {'tipo': 'Venda', 'data': '2026-06-01', 'valor_total': 1500.0, 'quantidade': 1, 'finalidade': 'Recria'},
        [ids[2]]);
    await Db.registrarSaida({'tipo': 'Morte', 'data': '2026-06-15', 'causa': 'Raio'}, [ids[3]]);
    await Db.inserir('contas', {
      'propriedade_id': Db.pid, 'tipo': 'Receita', 'valor': 900.0, 'vencimento': '2026-08-10', 'pago': false,
    });

    final a = AnaliseLucro(const Periodo(2026), hoje: '2026-07-01');
    expect(a.atual.receitas, closeTo(7500, 0.01));
    expect(a.atual.despesas, closeTo(8400, 0.01));
    expect(a.atual.resultado, closeTo(-900, 0.01));
    expect(a.atual.compraDeGado, closeTo(8000, 0.01));
    expect(a.atual.porMes[4].receitas, closeTo(6000, 0.01));

    // Custo por animal: 2000 (a conta paga não entra no custo do animal).
    expect(a.vendidos.length, 3);
    final abate = a.porFinalidade.firstWhere((g) => g.nome == 'Abate');
    expect(abate.lucro, closeTo(2000, 0.01));
    final recria = a.porFinalidade.firstWhere((g) => g.nome == 'Recria');
    expect(recria.lucro, closeTo(-500, 0.01));
    expect(a.porCategoria.single.nome, 'Garrote');
    expect(a.porCategoria.single.cabecas, 3);

    final mortes = a.perdas.firstWhere((p) => p.nome == 'Mortes');
    expect(mortes.valor, closeTo(2000, 0.01));
    expect(a.perdas.firstWhere((p) => p.nome == 'Vendas abaixo do custo').valor, closeTo(500, 0.01));

    // Ponto de equilíbrio: 8400 de despesas ÷ 150/@ = 56 @; 20 @ por cabeça → 3 cab.
    expect(a.equilibrio.precoArroba, closeTo(150, 0.01));
    expect(a.equilibrio.arrobas, closeTo(56, 0.01));
    expect(a.equilibrio.cabecas, 3);
    expect(a.equilibrio.falta, closeTo(900, 0.01));

    expect(a.animais.first.lucro, closeTo(1000, 0.01));
    expect(a.animais.last.lucro, closeTo(-500, 0.01));

    final caixa = caixaPrevisto('2026-07-01');
    expect(caixa.length, 6);
    expect(caixa[1].mes, '2026-08');
    expect(caixa[1].entra, closeTo(900, 0.01));

    final html = htmlResultado(a);
    expect(html, contains('Resultado da pecuária · 2026'));
    expect(html, contains('Prejuízo'));
    expect(html, contains('Onde se perdeu dinheiro'));
  });

  test('aviso de prejuízo na venda', () {
    expect(avisoPrejuizoVenda(5000, 4000, 2), isNull);
    expect(avisoPrejuizoVenda(5000, null, 2), isNull);
    final t = avisoPrejuizoVenda(3000, 4000, 2)!;
    expect(t, contains('R\$ 1.000,00'));
    expect(t, contains('R\$ 500,00 por cabeça'));
  });

  test('rentabilidade compara com a aplicação', () {
    final r = Rentabilidade(1500, 10000, 1);
    expect(r.pct, closeTo(15, 0.001));
    expect(r.aplicacaoAnoPct, closeTo(12.68, 0.01));
    expect(r.ganhouDaAplicacao, isTrue);
  });
}
