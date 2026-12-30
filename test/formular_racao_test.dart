import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/formular_racao.dart';
import 'package:eito_gestao_rural/dados/proteinado.dart';
import 'package:eito_gestao_rural/dados/racoes_mercado.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Ingrediente ing(String n) => ingredientes.firstWhere((i) => i.nome == n);
Volumoso vol(String n) => volumosos.firstWhere((i) => i.nome.startsWith(n));

const precos = {'Milho': 1.2, 'Farelo de soja': 2.4, 'Ureia': 3.5, 'Calcário calcítico': 0.6, 'Fosfato bicálcico': 5.0, 'Núcleo mineral': 4.0};
List<Oferta> ofertas([Map<String, double> p = precos]) => [for (final e in p.entries) Oferta(ing(e.key), e.key, e.value)];
double kgDe(RacaoSugerida r, String n) => r.itens.where((i) => i.oferta.nome == n).fold(0, (s, i) => s + i.kg);

RacaoSugerida corte(String v, double peso, double ganho, {String cat = 'Macho inteiro', List<Oferta>? o}) => formularRacao(
    PedidoRacao(tipo: TipoRacao.corte, categoria: cat, peso: peso, ganho: ganho, volumoso: vol(v), precoVolumosoTon: 200, ofertas: o ?? ofertas()));

void main() {
  test('exigência de corte bate com a tabela do BR-CORTE', () {
    final e = exigenciaCorte(categoria: 'Macho inteiro', peso: 390, ganho: 0.8, pasto: false);
    expect(e.ms, closeTo(7.7, 0.05));
    expect(e.ndt, closeTo(4.6, 1e-9));
    expect(e.pb, closeTo(0.793, 1e-9));
    expect(e.p, closeTo(13.16, 1e-9));
    // No meio de duas linhas e duas colunas.
    expect(exigenciaCorte(categoria: 'Fêmea', peso: 300, ganho: 1.05, pasto: false).ndt, closeTo((3.9 + 5.1 + 4.5 + 5.8) / 4, 1e-9));
    expect(exigenciaCorte(categoria: 'Macho inteiro', peso: 630, ganho: 1.8, pasto: false).ndt, closeTo(9.6, 1e-9));
  });

  test('exigência de leite fica perto da tabela da Embrapa para mestiças', () {
    for (final (peso, litros, ndt) in [(450.0, 10.0, 6.79), (500.0, 15.0, 8.41), (550.0, 20.0, 10.15), (550.0, 25.0, 11.62)]) {
      expect(exigenciaLeite(peso: peso, litros: litros).ndt, closeTo(ndt, ndt * 0.06), reason: '$peso kg, $litros L');
    }
  });

  test('a mistura cumpre energia, proteína, minerais e os tetos da ureia', () {
    for (final (v, peso, ganho) in [('Pasto na seca', 300.0, 0.6), ('Pasto passado', 250.0, 0.3), ('Silagem de milho', 400.0, 1.5), ('Cana', 380.0, 1.2), ('Pasto nas', 350.0, 0.9)]) {
      final r = corte(v, peso, ganho);
      final volumoso = vol(v);
      final e = exigenciaCorte(categoria: 'Macho inteiro', peso: peso, ganho: ganho, pasto: volumoso.pasto);
      double soma(double Function(Ingrediente) f, double doVol) =>
          r.itens.fold(0.0, (s, i) => s + i.kg * i.oferta.ing.ms / 100 * f(i.oferta.ing)) + r.kgVolumoso * volumoso.ms / 100 * doVol;
      expect(r.faltas, isEmpty, reason: v);
      expect(soma((i) => i.ndt / 100, volumoso.ndt / 100), greaterThanOrEqualTo(e.ndt - 1e-6), reason: v);
      expect(soma((i) => i.pb / 100, volumoso.pb / 100), greaterThanOrEqualTo(e.pb - 1e-6), reason: v);
      expect(soma((i) => i.ca * 10, volumoso.ca * 10), greaterThanOrEqualTo(e.ca - 1e-4), reason: v);
      final u = kgDe(r, 'Ureia');
      expect(u, lessThanOrEqualTo(peso * 0.0004 / 0.98 + 1e-9));
      if (r.kgDia > 0) expect(kgDe(r, 'Núcleo mineral') / r.kgDia, closeTo(0.04, 1e-6));
    }
  });

  test('recria usa a conta do corte', () {
    RacaoSugerida r(TipoRacao t) => formularRacao(PedidoRacao(tipo: t, peso: 220, ganho: 0.5, volumoso: vol('Pasto na seca'), ofertas: ofertas()));
    expect(r(TipoRacao.recria).kgDia, closeTo(r(TipoRacao.corte).kgDia, 1e-9));
    expect(r(TipoRacao.recria).kgDia, inInclusiveRange(0.3, 2));
    expect(r(TipoRacao.recria).faltas, isEmpty);
  });

  test('mais ganho pede mais ração, e ingrediente mais barato entra no lugar', () {
    expect(corte('Pasto na seca', 300, 0.8).kgDia, greaterThan(corte('Pasto na seca', 300, 0.5).kgDia));
    final comSorgo = corte('Pasto na seca', 300, 0.8, o: ofertas({...precos, 'Sorgo': 0.5}));
    expect(kgDe(comSorgo, 'Sorgo'), greaterThan(0));
    expect(comSorgo.custoDia, lessThan(corte('Pasto na seca', 300, 0.8).custoDia));
  });

  test('avisa quando não alcança e quando o pasto já dá conta', () {
    expect(corte('Pasto na seca', 300, 0.8, o: ofertas({'Milho': 1.2})).faltas, contains('proteína'));
    expect(corte('Pasto na seca', 300, 0.8, o: ofertas({'Milho': 1.2})).kgDia, lessThan(4));
    expect(corte('Pasto passado', 300, 1.8).faltas, isNotEmpty);
    // Só com os minerais no saleiro: ração nenhuma, ou quase.
    final aguas = corte('Pasto nas', 350, 0.4, o: ofertas({'Milho': 1.2, 'Farelo de soja': 2.4}));
    expect(aguas.kgDia, lessThan(0.6));
  });

  test('leite: mais litros pedem mais ração, dentro do que se usa no campo', () {
    RacaoSugerida leite(double l, String v) =>
        formularRacao(PedidoRacao(tipo: TipoRacao.leite, peso: 450, litros: l, volumoso: vol(v), precoVolumosoTon: 200, nucleoPct: 3, ofertas: ofertas()));
    for (final (l, v) in [(8.0, 'Pasto nas'), (15.0, 'Pasto nas'), (15.0, 'Pasto na seca'), (20.0, 'Silagem de milho')]) {
      final r = leite(l, v);
      expect(r.faltas, isEmpty);
      if (!r.dispensa) expect(r.minerais, isEmpty);
      expect(kgDe(r, 'Ureia'), lessThanOrEqualTo(r.kgDia * 0.021));
    }
    expect(leite(8, 'Pasto nas').dispensa, isTrue); // pasto bom sustenta 8 litros
    expect(leite(15, 'Pasto nas').kgDia, inInclusiveRange(1.5, 5));
    expect(leite(15, 'Pasto na seca').kgDia, greaterThan(leite(15, 'Pasto nas').kgDia));
  });

  test('sem mineral na lista, avisa o cálcio e não estraga a mistura', () {
    final r = formularRacao(PedidoRacao(tipo: TipoRacao.leite, peso: 450, litros: 12, volumoso: vol('Pasto na seca'),
        ofertas: ofertas({'Milho': 1.6, 'Farelo de soja': 2.5, 'Farelo de algodão': 3, 'Ureia': 2.3})));
    expect(r.faltas, isEmpty);
    expect(r.minerais, contains('cálcio'));
    expect(kgDe(r, 'Milho'), greaterThan(r.kgDia * 0.5));
    expect(r.pb, lessThan(28));
  });

  test('creep: 18% de proteína e nunca ureia nem algodão', () {
    final r = formularRacao(PedidoRacao(
        tipo: TipoRacao.creep, peso: 120, mercado: racoesMercado[TipoRacao.creep]!.first, kgFixo: 0.6, pbAlvo: 18, nucleoPct: 10, ofertas: ofertas({...precos, 'Ureia': 0.01, 'Farelo de algodão': 0.01, 'Caroço de algodão': 0.01})));
    expect(r.kgDia, closeTo(0.6, 1e-6));
    expect(r.pb, greaterThanOrEqualTo(17.99));
    expect(r.ndt, greaterThanOrEqualTo(74.9));
    expect(r.itens.any((i) => !i.oferta.ing.bezerro), isFalse);
    expect(r.faltas, isEmpty);
  });

  test('toda ração do mercado fecha com milho, soja e minerais, nos números dela', () {
    for (final MapEntry(key: tipo, value: lista) in racoesMercado.entries) {
      for (final m in lista) {
        final kg = m.kgDia(peso: m.animal, quanto: m.quanto, litros: 15);
        final r = formularRacao(PedidoRacao(tipo: tipo, peso: m.animal, mercado: m, kgFixo: kg, pbAlvo: m.pb, salPct: m.sal, nucleoPct: m.nucleo,
            ofertas: ofertas({...precos, 'Sal branco': 0.8, 'Farelo de algodão': 1.5})));
        final nome = '${tipo.titulo}: ${m.nome}';
        expect(r.faltas, isEmpty, reason: nome);
        expect(r.kgDia, closeTo(kg, 1e-6), reason: nome);
        expect(r.pb, greaterThanOrEqualTo(m.pb * 0.99), reason: nome);
        if (m.ndt > 0) expect(r.ndt, greaterThanOrEqualTo(m.ndt * 0.985), reason: nome);
        expect(kgDe(r, 'Sal branco') / kg, closeTo(m.sal / 100, 1e-6), reason: nome);
        expect(kgDe(r, 'Ureia') / kg, lessThanOrEqualTo(m.ureiaMax / 100 / 0.98 + 1e-6), reason: nome);
        expect(kgDe(r, 'Ureia'), lessThanOrEqualTo(m.animal * 0.0004 / 0.98 + 1e-6), reason: nome);
        if (m.jovem) expect(r.itens.any((i) => !i.oferta.ing.bezerro), isFalse, reason: nome);
        if (m.preParto) expect(kgDe(r, 'Calcário calcítico') + kgDe(r, 'Fosfato bicálcico'), 0);
        expect(m.quanto, inInclusiveRange(m.de, m.ate), reason: nome);
      }
    }
  });

  test('reconhece os insumos pelo nome', () {
    expect(ingredienteDoInsumo('Farelo de Soja 46%')?.nome, 'Farelo de soja');
    expect(ingredienteDoInsumo('Farelo de arroz/torta de algodão')?.nome, 'Farelo de algodão');
    expect(ingredienteDoInsumo('Núcleo Guedcy'), nucleo);
    expect(ingredienteDoInsumo('Sal branco'), salBranco);
    for (final n in ['Silagem de milho', 'Semente de milho', 'Vacina', 'Calcário dolomítico']) {
      expect(ingredienteDoInsumo(n), isNull, reason: n);
    }
  });

  test('salvar cria os insumos que faltam e a fórmula com o mesmo custo', () async {
    Db.bancoTeste = FakeFirebaseFirestore();
    await Db.iniciar('teste');
    addTearDown(Db.encerrar);
    final milho = await Db.inserir('insumos', {'propriedade_id': Db.pid, 'nome': 'Milho', 'preco_saco': 50, 'kg_saco': 50});
    await pumpEventQueue();
    final r = corte('Pasto na seca', 300, 0.6,
        o: [for (final o in ofertas()) o.nome == 'Milho' ? Oferta(o.ing, o.nome, o.precoKg, insumoId: milho) : o]);
    final f = await salvarRacao(r, tipo: TipoRacao.corte, nome: 'Seca', kgBatida: 500, cabecas: 40, meses: 4, data: '2026-12-30');
    await pumpEventQueue();
    final c = CalculoFormula(formulas().single);
    expect(f['id'], formulas().single['id']);
    expect(c.kgBatida, closeTo(500, 0.3));
    expect(c.precoKg, closeTo(r.precoKg!, 0.01));
    expect(c.cabecas, 40);
    expect(insumos().where((i) => i['nome'] == 'Milho').length, 1);
    expect(precoKgInsumo(Db.registro('insumos', milho)), closeTo(1.2, 1e-9)); // preço da tela virou o de hoje
  });
}
