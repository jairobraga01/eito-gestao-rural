// Lucro e prejuízo da pecuária (ideias 48 a 60): resultado do ano mês a mês,
// onde se perdeu dinheiro, lucro por categoria e finalidade, por hectare e
// por UA, custo da arroba produzida contra o preço, ponto de equilíbrio,
// ranking de lotes e animais, comparação com o ano (ou safra) anterior,
// rentabilidade do capital, custo do bezerro desmamado, caixa previsto e o
// relatório para imprimir ou salvar em PDF.
import 'dart:math' as math;

import 'comercial.dart' show comparaQuebra, quebraEsperada, taxaDinheiroParado;
import 'cria.dart' show configCria;
import 'db.dart';
import 'dividas.dart' show parcelasAVencer;
import 'financeiro.dart';
import 'gestao.dart' show ajustesArroba, contasPorLote;
import 'mapa.dart' show areaDePastagem;
import 'negocio.dart';
import 'patrimonio.dart' show categoriaDoAnimal;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _n(Object? v) => v is num ? v.toDouble() : 0;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

const mesesCurtos = ['Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun', 'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez'];

// ---------- 48 e 56. Resultado do ano (DRE) e comparação ----------

/// Um período: o ano civil ou a safra (julho de [ano] a junho do ano seguinte).
class Periodo {
  const Periodo(this.ano, {this.safra = false});
  final int ano;
  final bool safra;

  String get de => safra ? '$ano-07-01' : '$ano-01-01';
  String get ate => safra ? '${ano + 1}-06-30' : '$ano-12-31';
  String get nome => safra ? 'Safra $ano/${(ano + 1) % 100}' : '$ano';
  Periodo get anterior => Periodo(ano - 1, safra: safra);
  bool contem(String dia) => dia.length == 10 && dia.compareTo(de) >= 0 && dia.compareTo(ate) <= 0;

  /// Os 12 meses do período, como 'AAAA-MM'.
  List<String> get meses => [
        for (var i = 0; i < 12; i++)
          () {
            final m = (safra ? 6 : 0) + i;
            return '${ano + m ~/ 12}-${(m % 12 + 1).toString().padLeft(2, '0')}';
          }(),
      ];
}

class MesResultado {
  MesResultado(this.mes, this.receitas, this.despesas);
  final String mes; // AAAA-MM
  final double receitas, despesas;
  double get resultado => receitas - despesas;
  String get rotulo => '${mesesCurtos[int.parse(mes.substring(5)) - 1]}/${mes.substring(2, 4)}';
}

/// Resultado de caixa do período: contas pagas e o que foi lançado no rebanho
/// (vendas, compras, custos) e ainda não virou conta, como no relatório financeiro.
class ResultadoPeriodo {
  ResultadoPeriodo(this.periodo, this.movimentos);
  final Periodo periodo;
  final List<Reg> movimentos;

  Iterable<Reg> get _rec => movimentos.where((m) => m['tipo'] == 'Receita');
  Iterable<Reg> get _desp => movimentos.where((m) => m['tipo'] != 'Receita');
  double get receitas => _rec.fold(0, (s, m) => s + _n(m['valor']));
  double get despesas => _desp.fold(0, (s, m) => s + _n(m['valor']));
  double get resultado => receitas - despesas;

  /// Despesas sem a compra de gado (o custo de produzir).
  double get despesasProducao => _desp.where((m) => m['categoria'] != 'Compra de gado').fold(0, (s, m) => s + _n(m['valor']));
  double get compraDeGado => despesas - despesasProducao;

  Map<String, double> _cat(Iterable<Reg> l) {
    final r = <String, double>{};
    for (final m in l) {
      final c = _t(m['categoria']).isEmpty ? 'Sem categoria' : _t(m['categoria']);
      r[c] = (r[c] ?? 0) + _n(m['valor']);
    }
    return Map.fromEntries(r.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
  }

  Map<String, double> get receitasPorCategoria => _cat(_rec);
  Map<String, double> get despesasPorCategoria => _cat(_desp);

  List<MesResultado> get porMes => [
        for (final mes in periodo.meses)
          () {
            final doMes = movimentos.where((x) => _dia(x['pago_em']).startsWith(mes));
            return MesResultado(
              mes,
              doMes.where((x) => x['tipo'] == 'Receita').fold(0.0, (s, x) => s + _n(x['valor'])),
              doMes.where((x) => x['tipo'] != 'Receita').fold(0.0, (s, x) => s + _n(x['valor'])),
            );
          }(),
      ];
}

ResultadoPeriodo resultadoDo(Periodo p) {
  final anos = {int.parse(p.de.substring(0, 4)), int.parse(p.ate.substring(0, 4))};
  final movs = [
    for (final a in anos)
      for (final m in relatorioFinanceiro(a).movimentos)
        if (p.contem(_dia(m['pago_em']))) m,
  ]..sort((a, b) => _dia(a['pago_em']).compareTo(_dia(b['pago_em'])));
  return ResultadoPeriodo(p, movs);
}

/// Variação em % de [atual] sobre [anterior] (null quando o anterior é zero).
double? variacaoPct(double atual, double anterior) => anterior == 0 ? null : (atual - anterior) / anterior.abs() * 100;

// ---------- Vendas do período com o custo de cada animal ----------

/// Um animal vendido: o que rendeu (o líquido da venda dividido pelas
/// cabeças) e o que custou até sair.
class AnimalVendido {
  AnimalVendido(this.animal, this.venda, this.receita, this.custo);
  final Reg animal, venda;
  final double receita, custo;
  double get lucro => receita - custo;
  String get categoria => categoriaDoAnimal(animal);
  String get finalidade => _t(venda['finalidade']).isEmpty ? 'Sem finalidade' : _t(venda['finalidade']);
}

List<AnimalVendido> animaisVendidos(Periodo p, {Map<int, double>? custos}) {
  final cpa = custos ?? custoPorAnimal();
  final porSaida = <int, List<Reg>>{};
  for (final a in Db.registros('animais')) {
    final s = _int(a['saida_id']);
    if (s != null) porSaida.putIfAbsent(s, () => []).add(a);
  }
  final r = <AnimalVendido>[];
  for (final s in Db.registros('saidas')) {
    if (_int(s['propriedade_id']) != Db.pid || s['tipo'] != 'Venda' || s['voltou_em'] != null) continue;
    if (!p.contem(_dia(s['data'])) || s['valor_total'] is! num) continue;
    final animais = porSaida[_int(s['id'])] ?? const [];
    final q = _int(s['quantidade']) ?? animais.length;
    if (animais.isEmpty || q <= 0) continue;
    for (final a in animais) {
      final c = cpa[_int(a['id'])] ?? 0;
      if (c <= 0) continue; // sem custo para comparar
      r.add(AnimalVendido(a, s, _n(s['valor_total']) / q, c));
    }
  }
  return r;
}

/// O que o animal vendido deixou. Null quando não foi venda, a venda voltou ou
/// falta o valor ou o custo.
AnimalVendido? vendaDoAnimal(Reg a, {Map<int, double>? custos}) {
  final s = Db.registro('saidas', a['saida_id']);
  if (s == null || s['tipo'] != 'Venda' || s['voltou_em'] != null || s['valor_total'] is! num) return null;
  final id = _int(a['id']);
  final q = _int(s['quantidade']) ?? Db.registros('animais').where((x) => _int(x['saida_id']) == _int(s['id'])).length;
  final custo = (custos ?? custoPorAnimal())[id] ?? 0;
  return q <= 0 || custo <= 0 ? null : AnimalVendido(a, s, _n(s['valor_total']) / q, custo);
}

/// Lucro médio por cabeça dos vendidos (null sem nenhum).
GrupoLucro? mediaPorCabeca(List<AnimalVendido> vendidos) =>
    vendidos.isEmpty ? null : agruparLucro(vendidos, (_) => 'Vendidos').single;

/// Cabeças vendidas no período que ficam fora da conta do lucro por cabeça:
/// sem custo, sem valor ou vendidas sem dizer qual animal.
int vendidosSemConta(Periodo p, List<AnimalVendido> vendidos) {
  var total = 0;
  for (final s in Db.registros('saidas')) {
    if (_int(s['propriedade_id']) != Db.pid || s['tipo'] != 'Venda' || s['voltou_em'] != null) continue;
    if (p.contem(_dia(s['data']))) total += _int(s['quantidade']) ?? 0;
  }
  return math.max(0, total - vendidos.length);
}

// ---------- 51. Lucro por categoria e por finalidade ----------

class GrupoLucro {
  GrupoLucro(this.nome);
  final String nome;
  int cabecas = 0;
  double receita = 0, custo = 0;
  double get lucro => receita - custo;
  double get porCabeca => cabecas == 0 ? 0 : lucro / cabecas;
  double? get margemPct => custo == 0 ? null : lucro / custo * 100;
}

List<GrupoLucro> agruparLucro(List<AnimalVendido> vendidos, String Function(AnimalVendido) chave) {
  final g = <String, GrupoLucro>{};
  for (final v in vendidos) {
    final x = g.putIfAbsent(chave(v), () => GrupoLucro(chave(v)));
    x.cabecas++;
    x.receita += v.receita;
    x.custo += v.custo;
  }
  return g.values.toList()..sort((a, b) => b.lucro.compareTo(a.lucro));
}

// ---------- 49. Onde perdi dinheiro ----------

class Perda {
  Perda(this.nome, this.valor, this.detalhe);
  final String nome, detalhe;
  final double valor;
}

/// Mortes (custo do animal), condenação e hematomas no frigorífico, quebra de
/// peso acima do esperado e vendas que não pagaram o custo.
List<Perda> perdasDo(Periodo p, {Map<int, double>? custos}) {
  final cpa = custos ?? custoPorAnimal();
  final (rend, arrobaDia) = ajustesArroba();
  final perdas = <Perda>[];

  var mortes = 0, valorMortes = 0.0;
  final animaisDe = <int, List<Reg>>{};
  for (final a in Db.registros('animais')) {
    final s = _int(a['saida_id']);
    if (s != null) animaisDe.putIfAbsent(s, () => []).add(a);
  }
  for (final s in Db.registros('saidas')) {
    if (_int(s['propriedade_id']) != Db.pid || s['tipo'] != 'Morte' || !p.contem(_dia(s['data']))) continue;
    final animais = animaisDe[_int(s['id'])] ?? const [];
    mortes += animais.isEmpty ? (_int(s['quantidade']) ?? 0) : animais.length;
    for (final a in animais) {
      valorMortes += cpa[_int(a['id'])] ?? 0;
    }
  }
  if (mortes > 0) perdas.add(Perda('Mortes', valorMortes, '$mortes cabeça(s), pelo custo de cada uma'));

  var kgCond = 0.0, valorCond = 0.0, kgHem = 0.0, valorHem = 0.0;
  for (final r in Db.registros('abates')) {
    final s = Db.registro('saidas', r['saida_id']);
    final dia = _dia(r['data']).length == 10 ? _dia(r['data']) : _dia(s?['data']);
    if (s == null || _int(s['propriedade_id']) != Db.pid || !p.contem(dia)) continue;
    final preco = r['preco_arroba'] is num ? _n(r['preco_arroba']) : (arrobaDia ?? 0);
    kgCond += _n(r['condenado_kg']);
    valorCond += _n(r['condenado_kg']) / 15 * preco;
    kgHem += _n(r['hematomas_kg']);
    valorHem += _n(r['hematomas_kg']) / 15 * preco;
  }
  if (kgCond > 0) perdas.add(Perda('Condenação no frigorífico', valorCond, '${kgCond.toStringAsFixed(0)} kg de carcaça'));
  if (kgHem > 0) perdas.add(Perda('Hematomas (aparas)', valorHem, '${kgHem.toStringAsFixed(0)} kg de carcaça'));

  var vendasQuebra = 0, valorQuebra = 0.0;
  for (final s in Db.registros('saidas')) {
    if (_int(s['propriedade_id']) != Db.pid || s['tipo'] != 'Venda' || !p.contem(_dia(s['data']))) continue;
    if (s['quebra_pct'] is! num || s['peso_fazenda'] is! num) continue;
    final ab = [for (final r in Db.registros('abates')) if (_int(r['saida_id']) == _int(s['id'])) r];
    final km = ab.isNotEmpty && ab.first['distancia_km'] is num ? _n(ab.first['distancia_km']) : 100.0;
    final q = _n(s['quebra_pct']);
    if (comparaQuebra(q, km) != 'acima') continue;
    final excesso = (q - quebraEsperada(km).$2) / 100 * _n(s['peso_fazenda']);
    final precoKg = _n(s['peso_total']) > 0 ? _n(s['valor_total']) / _n(s['peso_total']) : (arrobaDia ?? 0) * rend / 100 / 15;
    vendasQuebra++;
    valorQuebra += excesso * precoKg;
  }
  if (vendasQuebra > 0) {
    perdas.add(Perda('Quebra de peso acima do esperado', valorQuebra, '$vendasQuebra venda(s), além do normal para a distância'));
  }

  final noPrejuizo = animaisVendidos(p, custos: cpa).where((v) => v.lucro < 0).toList();
  if (noPrejuizo.isNotEmpty) {
    perdas.add(Perda('Vendas abaixo do custo', -noPrejuizo.fold(0.0, (s, v) => s + v.lucro),
        '${noPrejuizo.length} cabeça(s) vendidas por menos do que custaram'));
  }
  return perdas..sort((a, b) => b.valor.compareTo(a.valor));
}

// ---------- 50. Aviso de prejuízo na venda ----------

/// Custo somado dos animais que vão sair. Null quando nenhum tem custo.
double? custoDosAnimais(Iterable<int> ids, {Map<int, double>? custos}) {
  final cpa = custos ?? custoPorAnimal();
  final total = ids.fold(0.0, (s, id) => s + (cpa[id] ?? 0));
  return total > 0 ? total : null;
}

/// Texto do aviso quando o líquido da venda não paga o custo dos animais.
String? avisoPrejuizoVenda(double liquido, double? custo, int cabecas) {
  if (custo == null || liquido >= custo) return null;
  final perda = custo - liquido;
  return 'Esta venda dá prejuízo de ${_reais(perda)}'
      '${cabecas > 0 ? ' (${_reais(perda / cabecas)} por cabeça)' : ''}: '
      'os animais custaram ${_reais(custo)} e a venda rende ${_reais(liquido)} líquido.';
}

// ---------- 52. Lucro por hectare e por UA ----------

/// Unidades animais (450 kg) do rebanho ativo, pelo último peso de cada um.
/// Sem peso: 1 UA para adultos e 0,5 para bezerros.
double unidadesAnimais() {
  final ultimo = <int, (String, double)>{};
  for (final p in Db.registros('pesagens')) {
    final id = _int(p['animal_id']);
    if (id == null || p['peso'] is! num) continue;
    final d = _dia(p['data']);
    if (ultimo[id] == null || d.compareTo(ultimo[id]!.$1) > 0) ultimo[id] = (d, _n(p['peso']));
  }
  var ua = 0.0;
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid || a['status'] != 'Ativo') continue;
    final peso = ultimo[_int(a['id'])]?.$2;
    final cat = _t(a['categoria']).toLowerCase();
    ua += peso != null ? peso / 450 : (cat.startsWith('bezerr') ? 0.5 : 1);
  }
  return ua;
}

double areaDePasto() => areaDePastagem();

// ---------- 53. Custo da arroba produzida contra o preço ----------

class CustoArroba {
  CustoArroba(this.custo, this.arrobas, this.preco);
  final double custo, arrobas;
  final double? preco;
  double? get custoPorArroba => arrobas <= 0 ? null : custo / arrobas;
  bool get acimaDoPreco => custoPorArroba != null && preco != null && custoPorArroba! > preco!;
}

/// Custos de produção (sem a compra dos animais) por arroba ganha nas pesagens,
/// de todos os lotes juntos, contra a arroba do dia.
CustoArroba custoDaArroba() {
  var custo = 0.0, arrobas = 0.0;
  for (final c in contasPorLote()) {
    custo += c.custos + c.semen;
    arrobas += c.arrobasProduzidas;
  }
  return CustoArroba(custo, arrobas, ajustesArroba().$2);
}

// ---------- 54. Ponto de equilíbrio ----------

class PontoEquilibrio {
  PontoEquilibrio(this.custos, this.precoArroba, this.arrobasPorCabeca, this.vendido);
  final double custos, vendido;
  final double? precoArroba, arrobasPorCabeca;
  double? get arrobas => precoArroba == null || precoArroba! <= 0 ? null : custos / precoArroba!;
  int? get cabecas => arrobas == null || arrobasPorCabeca == null || arrobasPorCabeca! <= 0
      ? null
      : (arrobas! / arrobasPorCabeca!).ceil();
  double get falta => math.max(0, custos - vendido);
}

/// Quantas arrobas (e cabeças) é preciso vender para pagar as despesas do período.
PontoEquilibrio pontoDeEquilibrio(Periodo p, ResultadoPeriodo r) {
  var arrobas = 0.0, cabecas = 0, valor = 0.0;
  for (final s in Db.registros('saidas')) {
    if (_int(s['propriedade_id']) != Db.pid || s['tipo'] != 'Venda') continue;
    final arr = s['arrobas'] is num ? _n(s['arrobas']) : (_n(s['peso_total']) > 0 ? _n(s['peso_total']) / 30 : 0.0);
    final q = _int(s['quantidade']) ?? 0;
    if (arr <= 0 || q <= 0) continue;
    arrobas += arr;
    cabecas += q;
    valor += _n(s['valor_total']);
  }
  final preco = arrobas > 0 ? valor / arrobas : ajustesArroba().$2;
  return PontoEquilibrio(r.despesas, preco, cabecas > 0 ? arrobas / cabecas : null, r.receitas);
}

// ---------- 55. Ranking de lotes e animais ----------

typedef ItemRanking = ({String nome, double lucro, String detalhe});

List<ItemRanking> rankingLotes() => [
      for (final c in contasPorLote())
        if (c.loteId != null && (c.vendas > 0 || c.estoque != null))
          (nome: c.nome, lucro: c.margem, detalhe: '${c.cabecas} cab. · ${c.vendidos} vendidas'),
    ]..sort((a, b) => b.lucro.compareTo(a.lucro));

List<ItemRanking> rankingAnimais(List<AnimalVendido> vendidos) => [
      for (final v in vendidos)
        (
          nome: 'Brinco ${_t(v.animal['brinco']).isEmpty ? '?' : _t(v.animal['brinco'])}',
          lucro: v.lucro,
          detalhe: '${v.categoria} · vendido em ${_br(_dia(v.venda['data']))}',
        ),
    ]..sort((a, b) => b.lucro.compareTo(a.lucro));

// ---------- 57. Rentabilidade do capital ----------

class Rentabilidade {
  Rentabilidade(this.lucro, this.capital, this.taxaMesPct);
  final double lucro, capital, taxaMesPct;
  double? get pct => capital <= 0 ? null : lucro / capital * 100;
  double get aplicacaoAnoPct => (math.pow(1 + taxaMesPct / 100, 12) - 1) * 100;
  bool get ganhouDaAplicacao => pct != null && pct! > aplicacaoAnoPct;
}

/// Lucro do período sobre o dinheiro investido no gado que está na fazenda
/// (compra e despesas de cada animal ativo, mais o custo dos vendidos no período).
Rentabilidade rentabilidade(ResultadoPeriodo r, {Map<int, double>? custos}) {
  final cpa = custos ?? custoPorAnimal();
  var capital = 0.0;
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) == Db.pid && a['status'] == 'Ativo') capital += cpa[_int(a['id'])] ?? 0;
  }
  return Rentabilidade(r.resultado, capital, taxaDinheiroParado());
}

// ---------- 58. Custo do bezerro desmamado ----------

class CustoBezerro {
  CustoBezerro(this.custoVacas, this.desmamados, this.vacas);
  final double custoVacas;
  final int desmamados, vacas;
  double? get porBezerro => desmamados == 0 ? null : custoVacas / desmamados;
}

/// Despesas de produção do período na parte das vacas (pela proporção de
/// vacas no rebanho) divididas pelos bezerros que chegaram à desmama no período.
CustoBezerro custoDoBezerro(Periodo p, ResultadoPeriodo r) {
  final desmamaDias = configCria().desmamaDias;
  var vacas = 0, ativos = 0, desmamados = 0;
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid) continue;
    if (a['status'] == 'Ativo') {
      ativos++;
      final c = categoriaDoAnimal(a).toLowerCase();
      if (a['sexo'] == 'F' && (c.startsWith('vaca') || c.startsWith('matriz'))) vacas++;
    }
    final nasc = _dia(a['nascimento']);
    if (nasc.length != 10 || a['entrada_id'] != null) continue;
    final desmama = DateTime.parse(nasc).add(Duration(days: desmamaDias));
    final d = desmama.toIso8601String().substring(0, 10);
    if (!p.contem(d)) continue;
    final saida = Db.registro('saidas', a['saida_id']);
    if (saida != null && saida['tipo'] == 'Morte' && _dia(saida['data']).compareTo(d) < 0) continue;
    desmamados++;
  }
  final parte = ativos == 0 ? 0.0 : r.despesasProducao * vacas / ativos;
  return CustoBezerro(parte, desmamados, vacas);
}

// ---------- 59. Caixa previsto ----------

class MesCaixa {
  MesCaixa(this.mes);
  final String mes;
  double entra = 0, sai = 0;
  double get saldo => entra - sai;
  String get rotulo => '${mesesCurtos[int.parse(mes.substring(5)) - 1]}/${mes.substring(2, 4)}';
}

/// Os próximos [meses]: contas a receber e a pagar em aberto (parcelas de
/// venda e compra a prazo incluídas) e parcelas das dívidas. As vencidas
/// entram no mês atual.
List<MesCaixa> caixaPrevisto(String hoje, {int meses = 6}) {
  final ini = DateTime.parse(hoje);
  final lista = [
    for (var i = 0; i < meses; i++)
      MesCaixa('${DateTime(ini.year, ini.month + i).year}-${DateTime(ini.year, ini.month + i).month.toString().padLeft(2, '0')}'),
  ];
  MesCaixa? doMes(String dia) {
    final m = dia.length >= 7 ? dia.substring(0, 7) : '';
    if (m.compareTo(lista.first.mes) < 0) return lista.first;
    for (final x in lista) {
      if (x.mes == m) return x;
    }
    return null;
  }

  for (final c in contas(pagas: false)) {
    if (c['aprovar'] == true) continue; // espera o dono aprovar
    final x = doMes(_dia(c['vencimento']));
    if (x == null) continue;
    if (c['tipo'] == 'Receita') {
      x.entra += _n(c['valor']);
    } else {
      x.sai += _n(c['valor']);
    }
  }
  for (final p in parcelasAVencer(hoje, dias: meses * 31)) {
    doMes(p.vencimento)?.sai += p.valor;
  }
  return lista;
}

// ---------- 60. Relatório em PDF ----------

String _reais(double v) {
  final partes = v.abs().toStringAsFixed(2).split('.');
  final inteiro = partes[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${v < 0 ? '−' : ''}R\$ $inteiro,${partes[1]}';
}

String _br(String iso) => iso.length == 10 ? '${iso.substring(8)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}' : iso;

String _esc(Object? v) =>
    '${v ?? ''}'.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// Tudo o que a tela mostra, calculado uma vez.
class AnaliseLucro {
  AnaliseLucro(this.periodo, {String? hoje}) : hoje = hoje ?? DateTime.now().toIso8601String().substring(0, 10) {
    custos = custoPorAnimal(hoje: this.hoje);
    atual = resultadoDo(periodo);
    anterior = resultadoDo(periodo.anterior);
    vendidos = animaisVendidos(periodo, custos: custos);
    porCabeca = mediaPorCabeca(vendidos);
    semConta = vendidosSemConta(periodo, vendidos);
    perdas = perdasDo(periodo, custos: custos);
    porCategoria = agruparLucro(vendidos, (v) => v.categoria);
    porFinalidade = agruparLucro(vendidos, (v) => v.finalidade);
    arroba = custoDaArroba();
    equilibrio = pontoDeEquilibrio(periodo, atual);
    lotes = rankingLotes();
    animais = rankingAnimais(vendidos);
    capital = rentabilidade(atual, custos: custos);
    bezerro = custoDoBezerro(periodo, atual);
    caixa = caixaPrevisto(this.hoje);
    ua = unidadesAnimais();
    area = areaDePasto();
  }

  final Periodo periodo;
  final String hoje;
  late final Map<int, double> custos;
  late final ResultadoPeriodo atual, anterior;
  late final List<AnimalVendido> vendidos;
  late final GrupoLucro? porCabeca;
  late final int semConta;
  late final List<Perda> perdas;
  late final List<GrupoLucro> porCategoria, porFinalidade;
  late final CustoArroba arroba;
  late final PontoEquilibrio equilibrio;
  late final List<ItemRanking> lotes, animais;
  late final Rentabilidade capital;
  late final CustoBezerro bezerro;
  late final List<MesCaixa> caixa;
  late final double ua, area;

  double? get lucroPorHa => area <= 0 ? null : atual.resultado / area;
  double? get lucroPorUa => ua <= 0 ? null : atual.resultado / ua;
  double get totalPerdas => perdas.fold(0, (s, p) => s + p.valor);
}

String htmlResultado(AnaliseLucro a) {
  final prop = _esc(Db.registro('propriedades', Db.pid)?['nome']);
  String cls(double v) => v < 0 ? ' class="n neg"' : ' class="n"';
  String linhas(Map<String, double> m) =>
      m.entries.map((e) => '<tr><td>${_esc(e.key)}</td><td class="n">${_reais(e.value)}</td></tr>').join();
  String barra(double v, double maior) {
    final w = maior <= 0 ? 0 : (v.abs() / maior * 100).clamp(0, 100);
    return '<div class="bar ${v < 0 ? 'neg' : 'pos'}" style="width:${w.toStringAsFixed(0)}%"></div>';
  }

  final meses = a.atual.porMes;
  final maior = meses.fold<double>(0, (m, x) => math.max(m, x.resultado.abs()));
  final mes = StringBuffer();
  final ant = a.anterior.porMes;
  for (var i = 0; i < 12; i++) {
    final x = meses[i];
    if (x.receitas == 0 && x.despesas == 0 && ant[i].receitas == 0 && ant[i].despesas == 0) continue;
    mes.write('<tr><td>${x.rotulo}</td><td class="n">${_reais(x.receitas)}</td><td class="n">${_reais(x.despesas)}</td>'
        '<td${cls(x.resultado)}>${_reais(x.resultado)}</td><td class="g">${barra(x.resultado, maior)}</td>'
        '<td class="n muted">${_reais(ant[i].resultado)}</td></tr>');
  }
  String grupos(List<GrupoLucro> g) => g
      .map((x) => '<tr><td>${_esc(x.nome)}</td><td class="n">${x.cabecas}</td><td class="n">${_reais(x.receita)}</td>'
          '<td class="n">${_reais(x.custo)}</td><td${cls(x.lucro)}>${_reais(x.lucro)}</td><td${cls(x.porCabeca)}>${_reais(x.porCabeca)}</td></tr>')
      .join();
  final v = variacaoPct(a.atual.resultado, a.anterior.resultado);
  final ca = a.arroba;
  return '''<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8">
<title>Resultado da pecuária ${_esc(a.periodo.nome)}</title>
<style>
body{font-family:Arial,sans-serif;color:#0B1F14;margin:24px;font-size:13px}
h1{color:#00602A;font-size:20px;margin:0}h2{color:#00602A;font-size:15px;margin:22px 0 6px;border-bottom:2px solid #009C3B}
table{border-collapse:collapse;width:100%}td,th{padding:4px 6px;border-bottom:1px solid #ddd;text-align:left}
.n{text-align:right;white-space:nowrap}.neg{color:#C62828}.pos{color:#2E7D32}.muted{color:#777}
.g{width:22%}.bar{height:10px;border-radius:3px}.bar.pos{background:#2E7D32}.bar.neg{background:#C62828}
.cards{display:flex;gap:10px;flex-wrap:wrap}.card{border:1px solid #ccc;border-radius:8px;padding:8px 12px;min-width:150px}
.card b{display:block;font-size:16px}@media print{button{display:none}}
</style></head><body>
<button onclick="print()">Imprimir ou salvar em PDF</button>
<h1>Resultado da pecuária · ${_esc(a.periodo.nome)}</h1>
<p>$prop · emitido em ${_br(a.hoje)}</p>
<div class="cards">
<div class="card">Receitas<b>${_reais(a.atual.receitas)}</b></div>
<div class="card">Despesas<b>${_reais(a.atual.despesas)}</b></div>
<div class="card">${a.atual.resultado < 0 ? 'Prejuízo' : 'Lucro'}<b class="${a.atual.resultado < 0 ? 'neg' : 'pos'}">${_reais(a.atual.resultado)}</b>${v == null ? '' : '${v >= 0 ? '+' : ''}${v.toStringAsFixed(0)}% sobre ${_esc(a.periodo.anterior.nome)}'}</div>
${a.porCabeca == null ? '' : '<div class="card">Por cabeça vendida<b class="${a.porCabeca!.lucro < 0 ? 'neg' : 'pos'}">${_reais(a.porCabeca!.porCabeca)}</b>${a.porCabeca!.cabecas} cab.</div>'}
${a.lucroPorHa == null ? '' : '<div class="card">Por hectare de pasto<b>${_reais(a.lucroPorHa!)}</b></div>'}
${a.lucroPorUa == null ? '' : '<div class="card">Por UA<b>${_reais(a.lucroPorUa!)}</b></div>'}
${a.capital.pct == null ? '' : '<div class="card">Rentabilidade do capital<b>${a.capital.pct!.toStringAsFixed(1)}%</b>aplicação: ${a.capital.aplicacaoAnoPct.toStringAsFixed(1)}%</div>'}
</div>
<h2>Mês a mês</h2>
<table><tr><th>Mês</th><th class="n">Receitas</th><th class="n">Despesas</th><th class="n">Resultado</th><th></th><th class="n">${_esc(a.periodo.anterior.nome)}</th></tr>$mes</table>
<h2>Receitas</h2><table>${linhas(a.atual.receitasPorCategoria)}</table>
<h2>Despesas</h2><table>${linhas(a.atual.despesasPorCategoria)}</table>
${a.porCategoria.isEmpty ? '' : '<h2>Lucro das vendas por categoria</h2><table><tr><th>Categoria</th><th class="n">Cab.</th><th class="n">Recebido</th><th class="n">Custo</th><th class="n">Lucro</th><th class="n">Por cabeça</th></tr>${grupos(a.porCategoria)}</table>'}
${a.porFinalidade.isEmpty ? '' : '<h2>Lucro das vendas por finalidade</h2><table><tr><th>Finalidade</th><th class="n">Cab.</th><th class="n">Recebido</th><th class="n">Custo</th><th class="n">Lucro</th><th class="n">Por cabeça</th></tr>${grupos(a.porFinalidade)}</table>'}
${a.perdas.isEmpty ? '' : '<h2>Onde se perdeu dinheiro</h2><table>${a.perdas.map((p) => '<tr><td>${_esc(p.nome)}</td><td class="muted">${_esc(p.detalhe)}</td><td class="n neg">${_reais(p.valor)}</td></tr>').join()}</table>'}
<h2>Indicadores</h2><table>
${ca.custoPorArroba == null ? '' : '<tr><td>Custo da arroba produzida</td><td class="n">${_reais(ca.custoPorArroba!)}${ca.preco == null ? '' : ' (arroba ${_reais(ca.preco!)})'}</td></tr>'}
${a.equilibrio.arrobas == null ? '' : '<tr><td>Ponto de equilíbrio</td><td class="n">${a.equilibrio.arrobas!.toStringAsFixed(0)} @${a.equilibrio.cabecas == null ? '' : ' · ${a.equilibrio.cabecas} cab.'}</td></tr>'}
${a.bezerro.porBezerro == null ? '' : '<tr><td>Custo do bezerro desmamado</td><td class="n">${_reais(a.bezerro.porBezerro!)} (${a.bezerro.desmamados} desmamados)</td></tr>'}
</table>
</body></html>''';
}
