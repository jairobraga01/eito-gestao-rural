import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/reforma_2027.dart';
import 'package:eito_gestao_rural/telas/reforma_2027.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _espera() => Future<void>.delayed(const Duration(milliseconds: 60));

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });

  tearDown(Db.encerrar);

  test('simular a mesma venda fora e dentro do IBS/CBS', () {
    const a = Aliquotas2027(cbs: 10.5, ibs: 0.1, reducao: 60, creditoPresumido: 3);
    expect(a.efetiva, closeTo(4.24, 0.0001));
    final s = simularVenda(100000, aliquotas: a, funruralPct: 1.76, creditosCompras: 1000);
    // Fora: recebe 100 mil, paga o Funrural; o comprador tem 3% de crédito presumido.
    expect(s.naoContribuinte.produtorFica, closeTo(98240, 0.01));
    expect(s.naoContribuinte.creditoComprador, closeTo(3000, 0.01));
    expect(s.naoContribuinte.custoComprador, closeTo(97000, 0.01));
    // Regular: nota de 104.240, recolhe 4.240 - 1.000 de crédito das compras.
    expect(s.regular.precoCobrado, closeTo(104240, 0.01));
    expect(s.regular.impostoDevido, closeTo(3240, 0.01));
    expect(s.regular.produtorFica, closeTo(99240, 0.01));
    expect(s.regular.custoComprador, closeTo(100000, 0.01));
    expect(s.diferencaProdutor, closeTo(1000, 0.01));
    expect(s.vantagemComprador, closeTo(3000, 0.01));
    // Crédito maior que o imposto não deixa o devido negativo.
    expect(simularVenda(1000, aliquotas: a, funruralPct: 0, creditosCompras: 999).regular.impostoDevido, 0);
  });

  test('preço mínimo da arroba e ofertas por comprador', () {
    expect(precoMinimoArroba(custoArroba: 200, margemPct: 10, funruralPct: 1.76, comissaoPct: 2, freteArroba: 5),
        closeTo(225 / (1 - 0.0376), 0.001));
    final l = compararOfertas([
      PrecoComprador(id: '1', nome: 'A prazo', precoArroba: 320, prazoDias: 60),
      PrecoComprador(id: '2', nome: 'À vista', precoArroba: 315),
    ], aliquotas: const Aliquotas2027(taxaMes: 1, creditoPresumido: 2), funruralPct: 1.76);
    expect(l.first.oferta.nome, 'À vista');
    expect(l.first.liquidoArroba, closeTo(315 * (1 - 0.0176), 0.001));
    expect(l.first.creditoCompradorArroba, closeTo(6.3, 0.001));
    expect(l.last.valorHojeArroba, closeTo(320 * (1 - 0.0176) / 1.0201, 0.001));
  });

  test('cenários de 2026 a 2029', () {
    final l = cenariosTransicao(1000000, aliquotas: const Aliquotas2027(ibsReferencia: 17.7));
    expect([for (final c in l) c.ano.ano], [2026, 2027, 2028, 2029]);
    // 2026 é teste: nada a recolher.
    expect(l.first.simulacao.regular.impostoDevido, 0);
    expect(l[3].ano.ibs, closeTo(1.77, 0.0001));
  });

  test('limite: mês em que passa e receita do grupo', () async {
    await Db.inserir('contas', {'tipo': 'Receita', 'pago': true, 'valor': 3000000, 'pago_em': '2027-03-10', 'vencimento': '2027-03-10', 'categoria': 'Venda de gado'});
    await Db.inserir('contas', {'tipo': 'Receita', 'pago': true, 'valor': 500000, 'pago_em': '2026-08-10', 'vencimento': '2026-08-10', 'categoria': 'Venda de gado'});
    await _espera();
    var p = projetarLimite('2027-05-15');
    expect(p.totalPrevisto, closeTo(3500000, 0.01));
    expect(p.mesQuePassa, isNull);
    expect(p.semaforo, 'amarelo');
    await salvarOutrasReceitas([OutraReceita('Esposa', '', 1000000)]);
    await _espera();
    p = projetarLimite('2027-05-15');
    expect(p.totalPrevisto, closeTo(4500000, 0.01));
    expect(p.mesQuePassa, 3);
    expect(p.mesQuePassaTolerancia, 8);
    expect(p.resumo, contains('outubro de 2027'));
  });

  test('conferir o Funrural das vendas', () async {
    await Db.inserir('saidas', {'tipo': 'Venda', 'data': '2027-04-10', 'bruto': 100000, 'funrural': 1760, 'nota_fiscal': '12'});
    await Db.inserir('saidas', {'tipo': 'Venda', 'data': '2027-04-11', 'bruto': 100000, 'funrural': 1500});
    await _espera();
    final l = conferirVendas('2027-05-01');
    expect(l.length, 2);
    expect(l.where((c) => c.ok).length, 1);
    final ruim = l.firstWhere((c) => !c.ok);
    expect(ruim.problemas.join(' '), allOf(contains('nota fiscal'), contains('esperado')));
  });

  test('decisões, perguntas e fechamento ficam guardados', () async {
    await salvarDecisao(DecisaoFiscal('1', '2026-12-20', 'Funrural: venda ou folha', 'Recolher pela venda', ''));
    await marcarPergunta('limite', true);
    await marcarFechamento(2026, 'inventario', true);
    await _espera();
    expect(decidiuFunrural(2027), isTrue);
    expect(decidiuFunrural(2028), isFalse);
    expect(mensagemPerguntas(), isNot(contains('R\$ 3,6 milhões? Quem')));
    expect(fechamentoFeitos(2026), {'inventario'});
    expect(fechamentoPeloApp(2026)['funrural'], 'Decisão registrada');
  });

  test('declaração e aditivo saem com a cláusula', () {
    expect(htmlDeclaracaoComprador(comprador: 'Frigorífico X', contribuinte: false, ano: 2027, hoje: '2026-12-25'),
        allOf(contains('não é contribuinte'), contains('Frigorífico X'), contains('art. 168')));
    expect(htmlAditivoTributos({'tipo': 'Arrendamento', 'parte': 'João', 'inicio': '2026-01-01'}, hoje: '2026-12-25'),
        allOf(contains('arrendamento'), contains('CLÁUSULA DE TRIBUTOS'), contains('João')));
    expect(regras2027.length, 10);
  });

  testWidgets('todas as telas abrem', (t) async {
    t.view.physicalSize = const Size(420 * 3, 900 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    for (final p in const <Widget>[
      Reforma2027Page(),
      SimularVenda2027Page(),
      LimiteReceitaPage(),
      ConferirVendasPage(),
      DeclaracaoCompradorPage(),
      ContratosTributosPage(),
      PrecoMinimoPage(),
      Cenarios2027Page(),
      PrecosCompradoresPage(),
      DecisoesFiscaisPage(),
      PerguntasContadorPage(),
      FechamentoAnoPage(),
      CartasProntasPage(),
      Aliquotas2027Page(),
      Regras2027Page(),
    ]) {
      await t.pumpWidget(MaterialApp(home: p));
      await t.pump(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull, reason: '${p.runtimeType}');
    }
  });
}
