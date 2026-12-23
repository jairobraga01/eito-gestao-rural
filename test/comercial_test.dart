import 'package:eito_gestao_rural/dados/comercial.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/negocio.dart';
import 'package:eito_gestao_rural/telas/comercial.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
  });
  tearDown(Db.encerrar);

  int idDo(String brinco) => Db.registros('animais').firstWhere((a) => a['brinco'] == brinco)['id'] as int;

  test('lista de embarque: carência, quarentena e habilitação barram', () async {
    await Db.registrarEntrada({'tipo': 'Compra', 'data': '2026-01-01', 'valor_total': 6000.0}, ['10', '11', '12'], {'sexo': 'M'});
    await Db.inserir('sanidade', {'animal_id': idDo('11'), 'data': '2026-05-01', 'produto': 'Ivermectina', 'carencia': 35});
    await Db.atualizar('animais', idDo('12'), {'quarentena_ate': '2026-05-10'});
    await marcarHabilitacao('China', [idDo('10')]);
    expect(animalPeloBrinco('010')?['brinco'], '10');
    expect(situacaoEmbarque(Db.registro('animais', idDo('10'))!, '2026-05-05', exigir: {'China'}).pode, isTrue);
    final c = situacaoEmbarque(Db.registro('animais', idDo('11'))!, '2026-05-05');
    expect(c.bloqueios.single, contains('Carência de Ivermectina'));
    expect(situacaoEmbarque(Db.registro('animais', idDo('11'))!, '2026-05-05', abate: false).pode, isTrue);
    expect(situacaoEmbarque(Db.registro('animais', idDo('12'))!, '2026-05-05').bloqueios.single, contains('quarentena'));
    expect(situacaoEmbarque(Db.registro('animais', idDo('11'))!, '2026-07-01', exigir: {'China'}).bloqueios,
        ['Sem habilitação China']);
    await marcarHabilitacao('China', const [], tirar: [idDo('10')]);
    expect(habilitacoesDo(Db.registro('animais', idDo('10'))!), isEmpty);
  });

  test('escala: aviso 3 dias antes e checklist', () async {
    final id = await salvarEscala({'data': '2026-06-10', 'frigorifico': 'Frigo X', 'cabecas': 30});
    expect(escalasProximas('2026-06-06'), isEmpty);
    expect(escalasProximas('2026-06-07').length, 1);
    await marcarChecklist(Db.registro('escalas', id)!, 'gta', true);
    expect(feitosChecklist(Db.registro('escalas', id)!), 1);
    expect(totalItensChecklist, 11);
  });

  test('trava a termo e na B3 contra a arroba de hoje', () {
    final t = resultadoTrava({'tipo': 'termo', 'arrobas': 600.0, 'preco': 320.0}, arrobaHoje: 300);
    expect(t.ganho, 12000);
    final b = resultadoTrava({'tipo': 'b3', 'contratos': 2, 'preco': 310.0}, arrobaHoje: 330);
    expect(b.arrobas, 660);
    expect(b.ganho, -13200);
  });

  test('comparar frigoríficos pelos romaneios, com hematomas e condenação', () async {
    await Db.registrarEntrada({'tipo': 'Compra', 'data': '2026-01-01', 'valor_total': 4000.0}, ['1', '2'], {'sexo': 'M'});
    await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-06-01', 'valor_total': 10000.0, 'destino': 'Frigo A', 'quebra_pct': 3.0}, [idDo('1')]);
    await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-06-02', 'valor_total': 9000.0, 'destino': 'Frigo B'}, [idDo('2')]);
    final s1 = Db.registros('saidas').firstWhere((s) => s['destino'] == 'Frigo A');
    final s2 = Db.registros('saidas').firstWhere((s) => s['destino'] == 'Frigo B');
    await Db.inserir('abates', {'propriedade_id': Db.pid, 'saida_id': s1['id'], 'frigorifico': 'Frigo A', 'preco_arroba': 320.0,
      'carcaca_total': 300.0, 'peso_vivo_total': 560.0, 'cabecas': 1, 'hematomas': 1, 'condenado_kg': 15.0});
    await Db.inserir('abates', {'propriedade_id': Db.pid, 'saida_id': s2['id'], 'frigorifico': 'Frigo B', 'preco_arroba': 300.0,
      'carcaca_total': 290.0, 'peso_vivo_total': 560.0, 'cabecas': 1, 'bonus': 50.0});
    final l = compararFrigorificos();
    expect(l.first.nome, 'Frigo A');
    expect(l.first.precoMedio, closeTo(320, 0.001));
    expect(l.first.condenadoValor, closeTo(320, 0.001));
    expect(l.first.hematomasPct, 100);
    expect(l.first.quebraMedia, 3);
    expect(l.last.bonusPorCabeca, 50);
  });

  test('quebra esperada, lotação, propostas e leilão', () {
    expect(quebraEsperada(80), (2, 4));
    expect(quebraEsperada(400), (4, 8));
    expect(comparaQuebra(5, 80), 'acima');
    final l = lotacao(veiculos.first, pesoMedio: 500, cabecas: 40, fretePorViagem: 1700, rendimento: 0.5);
    expect(l.porViagem, 17);
    expect(l.viagens, 3);
    expect(l.fretePorCabeca, closeTo(127.5, 0.001));
    final kg = Proposta(nome: 'kg', modo: 'kg', preco: 10);
    expect(kg.conta(cabecas: 2, pesoTotal: 1000, funruralPct: 0).liquido, 10000);
    final prazo = Proposta(nome: 'p', modo: 'cabeca', preco: 5000, prazoDias: 30);
    expect(prazo.liquidoHoje(cabecas: 2, pesoTotal: 1000, funruralPct: 0, taxaMesPct: 1), closeTo(10000 / 1.01, 0.01));
    final v = ContaVenda(cabecas: 1, porArroba: false, preco: 10000, leilaoPct: 5);
    expect(v.liquido, 9500);
  });

  test('conta da reposição e dinheiro parado', () {
    final c = ContaReposicao(pesoCompra: 200, precoKg: 15, freteCab: 50, comissaoPct: 2, mortalidadePct: 0, diasAdaptacao: 15,
        gmd: 0.5, dias: 315, custoDia: 2, rendimentoPct: 50, arrobaMedia: 300, variacaoPct: 10, taxaMesPct: 1);
    expect(c.compra, closeTo(3110, 0.001));
    expect(c.pesoVenda, 350);
    expect(c.custoTotal, closeTo(3740, 0.001));
    expect(c.cenarios[1].receita, closeTo(3500, 0.001));
    expect(c.cenarios[2].margem, closeTo(3850 - 3740, 0.001));
    expect(c.aplicacao, closeTo(3110 * 0.01 * 10.5, 0.001));
    expect(custoOportunidade(1000, 60, taxaMesPct: 1), 20);
  });

  test('garantia de peso, dossiê e dados da nota', () async {
    await Db.registrarEntrada({'tipo': 'Compra', 'data': '2026-01-01', 'valor_total': 30000.0, 'peso_total': 1900.0,
      'peso_garantido': 200.0, 'preco_garantia': 15.0}, ['A1', 'A2', 'A3', 'A4', 'A5', 'A6', 'A7', 'A8', 'A9', 'A10'], {'sexo': 'M'});
    final g = garantiaDePeso(Db.registros('entradas').single)!;
    expect(g.diferencaKg, -100);
    expect(g.acerto, -1500);
    await Db.inserir('sanidade', {'animal_id': idDo('A1'), 'data': '2026-02-01', 'produto': 'Vacina aftosa'});
    await Db.registrarSaida({'tipo': 'Venda', 'data': '2026-06-01', 'valor_total': 8000.0, 'destino': 'João <b>', 'gta': '123'}, [idDo('A1')]);
    final s = Db.registros('saidas').single;
    final html = htmlDossieVenda(s, fazenda: 'Fazenda Boa');
    expect(html, contains('Vacina aftosa'));
    expect(html, contains('João &lt;b&gt;'));
    expect(textoDadosNota(s), contains('GTA: 123'));
    expect(gtasDaFazenda().single.numero, '123');
    expect(oportunidadeDaVenda(s, taxaMesPct: 1), closeTo(3000 * 0.01 * 151 / 30, 0.01));
  });

  testWidgets('tela Venda e embarque abre a lista de embarque', (t) async {
    await t.pumpWidget(const MaterialApp(home: EmbarquePage()));
    expect(find.text('Lista de embarque'), findsOneWidget);
    await t.enterText(find.byKey(const Key('embarque-brinco')), '999');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(find.textContaining('não encontrado'), findsOneWidget);
  });
}
