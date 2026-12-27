// Contas da compra e da venda de gado (comissão, nota, frete, Funrural,
// Fundepec), lucro de cada venda com custo por cabeça-dia e parcelas a prazo.
import 'db.dart';
import 'dividas.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;

/// Compra: subtotal = cabeças × valor por cabeça (ou o valor do lote);
/// total pago = subtotal + comissão do comprador + nota + frete.
class ContaCompra {
  ContaCompra({required this.cabecas, required this.subtotal, this.comissaoPct = 0, this.nota = 0, this.frete = 0});

  final int cabecas;
  final double subtotal, comissaoPct, nota, frete;

  double get comissao => subtotal * comissaoPct / 100;
  double get total => subtotal + comissao + nota + frete;
  double? get media => cabecas > 0 ? total / cabecas : null;
}

/// Venda: bruto por cabeça ou por arroba (peso × rendimento ÷ 15);
/// líquido = bruto − (Funrural + Fundepec + nota + frete + outros).
class ContaVenda {
  ContaVenda({
    required this.cabecas,
    required this.porArroba,
    required this.preco,
    this.pesoTotal,
    this.rendimentoPct = 100,
    this.funruralPct = 0,
    this.fundepec = 0,
    this.nota = 0,
    this.frete = 0,
    this.outros = 0,
    this.leilaoPct = 0,
  });

  final int cabecas;
  final bool porArroba;

  /// Comissão do leiloeiro (% do bruto), na venda em leilão.
  final double leilaoPct;

  /// Preço da arroba ou da cabeça.
  final double preco;
  final double? pesoTotal;
  final double rendimentoPct, funruralPct, fundepec, nota, frete, outros;

  double? get arrobas => pesoTotal == null || pesoTotal! <= 0 ? null : pesoTotal! * rendimentoPct / 100 / 15;
  double get bruto => porArroba ? (arrobas ?? 0) * preco : cabecas * preco;
  double get funrural => bruto * funruralPct / 100;
  double get comissaoLeilao => bruto * leilaoPct / 100;
  double get descontos => funrural + fundepec + nota + frete + outros + comissaoLeilao;
  double get liquido => bruto - descontos;
}

/// Últimos percentuais usados (comissão, Funrural, rendimento da venda).
Reg ajustesNegocio() => Db.configFin('negocio') ?? const {};

Future<void> lembrarAjustesNegocio(Reg v) => Db.salvarConfig('negocio', {...ajustesNegocio(), ...v});

double comissaoPadrao() => _num(ajustesNegocio()['comissao_pct']) ?? 2;
/// Funrural da pessoa física: 1,63% desde 01/04/2026 (LC nº 224/2025: 1,32% +
/// 0,11% RAT + 0,2% Senar) e 1,76% desde 01/03/2027 (LC nº 239/2026: 1,44% +
/// 0,12% RAT + 0,2% Senar).
const funruralPfNovo = 1.76, funruralPfNovoDesde = '2027-03-01';
double funruralPfNaData(String dia) => dia.compareTo(funruralPfNovoDesde) >= 0 ? funruralPfNovo : 1.63;
double funruralPadrao({String? hoje}) => _num(ajustesNegocio()['funrural_pct']) ?? funruralPfNaData(hoje ?? _hojeIso());
double rendimentoVendaPadrao() => _num(ajustesNegocio()['rendimento_pct']) ?? 100;

String _dia(Object? v) {
  final t = v == null ? '' : '$v';
  return t.length >= 10 ? t.substring(0, 10) : t;
}

int _dias(String de, String ate) {
  final a = DateTime.tryParse(de), b = DateTime.tryParse(ate);
  if (a == null || b == null) return 1;
  final d = DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  return d < 1 ? 1 : d;
}

String _hojeIso() {
  final d = DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Dias que o animal ficou (ou está) na fazenda: da entrada (ou nascimento,
/// ou cadastro) até a saída ou [hoje].
int diasNaFazenda(Reg a, String hoje) {
  final e = Db.registro('entradas', a['entrada_id']);
  final de = [_dia(e?['data']), _dia(a['nascimento']), _dia(a['criado_em'])].firstWhere((x) => x.length == 10,
      orElse: () => hoje);
  final s = Db.registro('saidas', a['saida_id']);
  return _dias(de, s != null && _dia(s['data']).length == 10 ? _dia(s['data']) : hoje);
}

/// Custo de cada animal da propriedade aberta: a compra dele, o sêmen e as
/// despesas. Despesa do lote com data vai só para os animais que estavam no
/// lote naquele dia (pesando os dias de cada um nos 30 dias antes dela):
/// assim, na venda parcial, quem saiu leva o custo até o dia da venda e o que
/// vier depois fica só com quem continuou. Despesa geral (ou sem data) é
/// dividida por cabeça-dia entre todos, como antes (decisão do Jairo: a
/// despesa geral de um ano entra também nos vendidos de outros anos).
Map<int, double> custoPorAnimal({String? hoje}) {
  final h = hoje ?? _hojeIso();
  final animais = [
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == Db.pid && _int(a['id']) != null) a,
  ];
  final dias = {for (final a in animais) _int(a['id'])!: diasNaFazenda(a, h)};
  final custo = <int, double>{};
  for (final a in animais) {
    final id = _int(a['id'])!;
    final e = Db.registro('entradas', a['entrada_id']);
    final q = _int(e?['quantidade']) ?? 0;
    custo[id] = e != null && e['tipo'] == 'Compra' && q > 0
        ? (_num(e['valor_total']) ?? 0) / q
        // Sem a entrada lançada: o valor de compra escrito no cadastro do animal.
        : (_num(a['valor_entrada']) ?? 0);
  }
  for (final r in Db.registros('reproducoes')) {
    final f = _int(r['femea_id']);
    if (custo.containsKey(f) && r['custo_dose'] is num) custo[f!] = custo[f]! + (r['custo_dose'] as num);
  }
  final periodo = {for (final a in animais) _int(a['id'])!: periodoNaFazenda(a, h)};
  List<Reg>? doLote(int? lote) {
    if (lote == null) return null;
    final g = animais.where((a) => _int(a['lote_id']) == lote).toList();
    return g.isEmpty ? null : g; // lote sem animais: entra como custo geral
  }

  void porCabecaDia(List<Reg> grupo, double total) {
    final somaDias = grupo.fold<int>(0, (s, a) => s + dias[_int(a['id'])]!);
    if (somaDias == 0) return;
    for (final a in grupo) {
      final id = _int(a['id'])!;
      custo[id] = custo[id]! + total * dias[id]! / somaDias;
    }
  }

  for (final c in Db.registros('custos')) {
    if (_int(c['propriedade_id']) != Db.pid || c['valor'] is! num) continue;
    final total = (c['valor'] as num).toDouble();
    final grupo = doLote(_int(c['lote_id']));
    final dc = _dia(c['data']);
    if (grupo == null || dc.length != 10) {
      porCabecaDia(grupo ?? animais, total);
      continue;
    }
    // Quem estava na fazenda no dia da despesa, pesado pelos dias nos 30 dias antes.
    final pesos = <int, int>{};
    for (final a in grupo) {
      final id = _int(a['id'])!;
      final (de, ate) = periodo[id]!;
      if (de.compareTo(dc) > 0 || ate.compareTo(dc) < 0) continue;
      final dias30 = _dias(de, dc);
      pesos[id] = dias30 > 30 ? 30 : dias30;
    }
    final soma = pesos.values.fold<int>(0, (s, v) => s + v);
    if (soma == 0) {
      porCabecaDia(grupo, total); // ninguém no dia (lançada antes da compra): como antes
      continue;
    }
    for (final MapEntry(key: id, value: p) in pesos.entries) {
      custo[id] = custo[id]! + total * p / soma;
    }
  }
  return custo;
}

/// Primeiro e último dia do animal na fazenda (entrada ou nascimento ou
/// cadastro, até a saída ou [hoje]).
(String, String) periodoNaFazenda(Reg a, String hoje) {
  final e = Db.registro('entradas', a['entrada_id']);
  final de = [_dia(e?['data']), _dia(a['nascimento']), _dia(a['criado_em'])].firstWhere((x) => x.length == 10,
      orElse: () => hoje);
  final s = Db.registro('saidas', a['saida_id']);
  return (de, s != null && _dia(s['data']).length == 10 ? _dia(s['data']) : hoje);
}

/// Custo dos animais de uma venda (compra + despesas por cabeça-dia + sêmen)
/// e o lucro: líquido − custo. Null quando não há custo para comparar.
/// Com custo só em parte das cabeças, a conta é só delas ([cabecas]), com a
/// parte delas no líquido ([recebido]): senão o lucro sairia maior do que é.
({double custo, double lucro, double recebido, int cabecas})? lucroDaVenda(Reg saida, {Map<int, double>? custos, String? hoje}) {
  final liquido = _num(saida['valor_total']);
  if (saida['tipo'] != 'Venda' || liquido == null) return null;
  final cpa = custos ?? custoPorAnimal(hoje: hoje);
  var custo = 0.0, cabecas = 0;
  for (final a in Db.registros('animais')) {
    if (_int(a['saida_id']) != _int(saida['id'])) continue;
    final c = cpa[_int(a['id'])] ?? 0;
    if (c <= 0) continue;
    custo += c;
    cabecas++;
  }
  if (cabecas == 0) return null;
  final q = _int(saida['quantidade']) ?? 0;
  final recebido = q > cabecas ? liquido * cabecas / q : liquido;
  return (custo: custo, lucro: recebido - custo, recebido: recebido, cabecas: cabecas);
}

/// Lucro (ou prejuízo, negativo) das vendas de gado de cada mês do ano, só
/// dos meses com venda que tem custo para comparar. Chave: 1 a 12.
Map<int, double> lucroPorMes(int ano, {String? hoje}) {
  final custos = custoPorAnimal(hoje: hoje);
  final r = <int, double>{};
  for (final s in Db.registros('saidas')) {
    final d = _dia(s['data']);
    if (_int(s['propriedade_id']) != Db.pid || !d.startsWith('$ano-') || s['voltou_em'] != null) continue;
    final l = lucroDaVenda(s, custos: custos);
    if (l == null) continue;
    final m = int.parse(d.substring(5, 7));
    r[m] = (r[m] ?? 0) + l.lucro;
  }
  return r;
}

/// Uma venda (parcial ou final) de um lote: cabeças, custo delas até o dia da
/// venda, líquido recebido e lucro.
class VendaDoLote {
  VendaDoLote(this.saida, this.cabecas, this.custo);
  final Reg saida;
  final int cabecas;
  final double custo;
  double? get liquido {
    final total = _num(saida['valor_total']);
    final q = _int(saida['quantidade']) ?? 0;
    if (total == null || q <= 0) return null;
    return q == cabecas ? total : total * cabecas / q; // venda que levou animais de outros lotes
  }

  double? get lucro => liquido == null ? null : liquido! - custo;
}

/// Conta das vendas parciais de um lote: cada venda leva o custo dos seus
/// animais até o dia dela; o que ficou no pasto carrega o custo acumulado até
/// hoje e segue somando até a venda final.
class ContaVendaParcial {
  final vendas = <VendaDoLote>[];
  int ficaram = 0;
  double custoFicaram = 0;
  double get custoVendido => vendas.fold(0, (s, v) => s + v.custo);
  double get lucroVendas => vendas.fold(0, (s, v) => s + (v.lucro ?? 0));
  double? get custoPorCabecaFicou => ficaram == 0 ? null : custoFicaram / ficaram;
  bool get parcial => vendas.isNotEmpty && ficaram > 0;
}

ContaVendaParcial contaVendaParcial(int loteId, {String? hoje}) {
  final custos = custoPorAnimal(hoje: hoje);
  final r = ContaVendaParcial();
  final porVenda = <int, List<int>>{};
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid || _int(a['lote_id']) != loteId) continue;
    final id = _int(a['id'])!;
    final s = Db.registro('saidas', a['saida_id']);
    if (a['status'] == 'Ativo') {
      r.ficaram++;
      r.custoFicaram += custos[id] ?? 0;
    } else if (s != null && s['tipo'] == 'Venda') {
      porVenda.putIfAbsent(_int(s['id'])!, () => []).add(id);
    }
  }
  for (final MapEntry(key: sid, value: ids) in porVenda.entries) {
    r.vendas.add(VendaDoLote(
        Db.registro('saidas', sid)!, ids.length, ids.fold(0.0, (t, id) => t + (custos[id] ?? 0))));
  }
  r.vendas.sort((a, b) => _dia(a.saida['data']).compareTo(_dia(b.saida['data'])));
  return r;
}

/// Compras e vendas de gado do ano na propriedade aberta, com o lucro das vendas.
class ResumoGado {
  int cabecasCompradas = 0, cabecasVendidas = 0;
  double totalCompras = 0, liquidoVendas = 0, lucroVendas = 0;
  bool temLucro = false;
}

ResumoGado resumoGado(int ano) {
  final r = ResumoGado();
  bool doAno(Reg x) => _int(x['propriedade_id']) == Db.pid && '${x['data'] ?? ''}'.startsWith('$ano-');
  for (final e in Db.registros('entradas')) {
    if (e['tipo'] != 'Compra' || !doAno(e)) continue;
    r.cabecasCompradas += _int(e['quantidade']) ?? 0;
    r.totalCompras += _num(e['valor_total']) ?? 0;
  }
  final custos = custoPorAnimal();
  for (final s in Db.registros('saidas')) {
    if (s['tipo'] != 'Venda' || !doAno(s)) continue;
    r.cabecasVendidas += _int(s['quantidade']) ?? 0;
    r.liquidoVendas += _num(s['valor_total']) ?? 0;
    final l = lucroDaVenda(s, custos: custos);
    if (l != null) {
      r.lucroVendas += l.lucro;
      r.temLucro = true;
    }
  }
  return r;
}

// ---------- Venda e compra a prazo ----------

/// Cria as parcelas (em aberto) de uma venda ou compra a prazo nas contas a
/// receber ou a pagar, uma por mês a partir de [primeiro]. A [origem]
/// (saida:id / entrada:id) evita que o "trazer do rebanho" conte de novo.
Future<void> lancarParcelas({
  required bool receita,
  required String origem,
  required double total,
  required int parcelas,
  required String primeiro,
  required String descricao,
  String? participante,
}) async {
  final ps = gerarParcelas(total, parcelas, primeiro, intervaloMeses: 1);
  for (final (i, p) in ps.indexed) {
    await Db.inserir('contas', {
      'propriedade_id': Db.pid,
      'tipo': receita ? 'Receita' : 'Despesa',
      'categoria': receita ? 'Venda de gado' : 'Compra de gado',
      'descricao': ps.length > 1 ? '$descricao (${i + 1}/${ps.length})' : descricao,
      'participante': participante,
      'valor': p['valor'],
      'vencimento': p['vencimento'],
      'pago': false,
      'tipo_doc': 1,
      'origem': origem,
    });
  }
}

/// Venda ou compra corrigida: as parcelas em aberto de [origem] passam a
/// somar o novo total menos o que já foi pago (dividido igual entre elas).
/// Devolve quantas mudaram; 0 se não há parcela em aberto ou nada mudou.
Future<int> reajustarParcelas(String origem, double novoTotal) async {
  final abertas = [
    for (final c in Db.registros('contas'))
      if ('${c['origem'] ?? ''}' == origem && c['pago'] != true && _int(c['id']) != null) c,
  ]..sort((a, b) => '${a['vencimento'] ?? ''}'.compareTo('${b['vencimento'] ?? ''}'));
  if (abertas.isEmpty) return 0;
  final pago = [
    for (final c in Db.registros('contas'))
      if ('${c['origem'] ?? ''}' == origem && c['pago'] == true) (c['valor'] as num?)?.toDouble() ?? 0,
  ].fold(0.0, (a, b) => a + b);
  final restante = novoTotal - pago < 0 ? 0.0 : novoTotal - pago;
  final cada = (restante / abertas.length * 100).floorToDouble() / 100;
  var n = 0;
  for (final (i, c) in abertas.indexed) {
    final v = i == abertas.length - 1 ? ((restante - cada * (abertas.length - 1)) * 100).roundToDouble() / 100 : cada;
    if (((c['valor'] as num?)?.toDouble() ?? 0) == v) continue;
    await Db.atualizar('contas', _int(c['id'])!, {'valor': v});
    n++;
  }
  return n;
}

/// Apaga as parcelas ainda em aberto de uma venda ou compra excluída.
/// Contas já pagas (livro caixa) que vieram de [origem].
List<Reg> contasPagasDe(String origem) => [
      for (final c in Db.registros('contas'))
        // Inclui os descontos da venda (origem "saida:id:funrural" etc.).
        if (('${c['origem'] ?? ''}' == origem || '${c['origem'] ?? ''}'.startsWith('$origem:')) &&
            c['pago'] == true &&
            _int(c['id']) != null)
          c,
    ];

/// Apaga as contas já pagas de [origem] (quando a venda ou compra foi lançada por engano).
Future<int> apagarContasPagas(String origem) async {
  final l = contasPagasDe(origem);
  for (final c in l) {
    await Db.excluir('contas', _int(c['id'])!);
  }
  return l.length;
}

Future<int> apagarParcelasAbertas(String origem) async {
  var n = 0;
  for (final c in Db.registros('contas')) {
    if ('${c['origem'] ?? ''}' == origem && c['pago'] != true && _int(c['id']) != null) {
      await Db.excluir('contas', _int(c['id'])!);
      n++;
    }
  }
  return n;
}
