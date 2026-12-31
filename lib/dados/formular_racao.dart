// Formulação de ração: diz o que o gado precisa por dia e acha a mistura mais
// barata, com os ingredientes da fazenda, que completa o pasto ou o volumoso.
//
// Exigências do gado de corte: BR-CORTE 2023, cap. 17 (zebuínos, tabelas 17.3 a
// 17.5 e 17.12) e consumo do cap. 2 (equações 2.1 e 2.6). Vaca de leite: energia
// e proteína por peso e por litro das tabelas do NRC, conferidas com a tabela da
// Embrapa Gado de Leite para vacas mestiças. As rações do mercado (proteinado,
// semiconfinamento, creep...) têm proteína, energia e quantidade em racoes_mercado.dart.
// Composição dos alimentos: médias de Valadares Filho (2005), Goes (2013) e Embrapa.
import 'dart:math' as math;

import '../util/util.dart' show semAcento;
import 'db.dart';
import 'proteinado.dart';
import 'racoes_mercado.dart';

enum TipoRacao {
  corte('Corte', 'Engorda no pasto ou confinado'),
  recria('Recria', 'Da desmama até a engorda'),
  leite('Leite', 'Vaca em lactação'),
  creep('Ração Creep', 'Bezerro ao pé da vaca');

  const TipoRacao(this.titulo, this.resumo);
  final String titulo, resumo;

  /// Corte e recria usam a mesma conta: peso e ganho por dia.
  bool get porGanho => this == corte || this == recria;
}

/// Alimento do cocho. Valores em % da matéria seca; [ms] em % do que se pesa.
class Ingrediente {
  const Ingrediente(this.nome, this.ms, this.pb, this.ndt, this.ee, this.ca, this.p,
      {this.kgSaco = 50, this.maxDieta = 1, this.maxRacao = 1, this.bezerro = true});
  final String nome;
  final double ms, pb, ndt, ee, ca, p, kgSaco;

  /// Teto na matéria seca da dieta toda e da ração (fração).
  final double maxDieta, maxRacao;

  /// Pode ir para bezerro mamando (ureia e algodão não podem).
  final bool bezerro;
}

const ureia = Ingrediente('Ureia', 98, 281, 0, 0, 0, 0, maxDieta: 0.01, bezerro: false);
const salBranco = Ingrediente('Sal branco', 98, 0, 0, 0, 0, 0, kgSaco: 25);
const nucleo = Ingrediente('Núcleo mineral', 97, 0, 0, 0, 15, 4, kgSaco: 25);

const ingredientes = <Ingrediente>[
  Ingrediente('Milho', 88, 9.1, 87, 4.1, 0.03, 0.25),
  Ingrediente('Sorgo', 88, 9.6, 78, 3, 0.07, 0.28),
  Ingrediente('Farelo de soja', 89, 48.8, 81.5, 1.7, 0.34, 0.58),
  Ingrediente('Farelo de algodão', 90, 32, 69, 1.9, 0.26, 0.84, maxDieta: 0.2, bezerro: false),
  Ingrediente('Caroço de algodão', 91, 23, 82, 18.9, 0.3, 0.8, maxDieta: 0.15, bezerro: false),
  Ingrediente('Farelo de trigo', 88, 16.8, 72.7, 3.7, 0.15, 0.99, kgSaco: 30, maxRacao: 0.4),
  Ingrediente('Farelo de arroz', 88, 14.4, 70, 16.1, 0.11, 1.54, kgSaco: 30, maxRacao: 0.3),
  Ingrediente('Polpa cítrica', 86, 6.9, 79.8, 3, 1.92, 0.12, maxDieta: 0.3, maxRacao: 0.4),
  Ingrediente('Casca de soja', 91, 13.9, 77, 2.7, 0.5, 0.15, maxDieta: 0.2),
  Ingrediente('DDG de milho', 90, 31, 80, 9, 0.05, 0.75, maxDieta: 0.2, maxRacao: 0.4),
  Ingrediente('Raspa de mandioca', 87, 3.3, 80, 0.7, 0.15, 0.08, maxRacao: 0.4),
  ureia,
  Ingrediente('Calcário calcítico', 99, 0, 0, 0, 37, 0, kgSaco: 25, maxRacao: 0.04),
  Ingrediente('Fosfato bicálcico', 98, 0, 0, 0, 24, 18, kgSaco: 25, maxRacao: 0.04),
  salBranco,
  nucleo,
];

/// Qual alimento da tabela é este insumo da fazenda, pelo nome. Null quando não dá para saber.
Ingrediente? ingredienteDoInsumo(String nome) {
  final n = semAcento(nome);
  bool tem(String s) => n.contains(s);
  Ingrediente acha(String s) => ingredientes.firstWhere((i) => i.nome == s);
  // Não são o concentrado: volumoso, semente, adubo e misturas prontas.
  for (final x in ['silagem', 'semente', 'oleo', 'palha', 'espiga', 'feno', 'gluten', 'racao', 'proteinado', 'adubo', 'fertiliz', 'protegida']) {
    if (tem(x)) return null;
  }
  if (tem('nucleo') || tem('premix')) return nucleo;
  if (tem('ureia')) return ureia;
  if (tem('sal branco') || tem('sal comum')) return salBranco;
  if (tem('algodao')) return acha(tem('caroco') ? 'Caroço de algodão' : 'Farelo de algodão');
  if (tem('ddg')) return acha('DDG de milho');
  if (tem('polpa')) return acha('Polpa cítrica');
  if (tem('soja')) return tem('casca') || tem('casquinha') ? acha('Casca de soja') : (tem('farelo') ? acha('Farelo de soja') : null);
  if (tem('trigo')) return acha('Farelo de trigo');
  if (tem('arroz')) return acha('Farelo de arroz');
  if (tem('mandioca') && !tem('casca')) return acha('Raspa de mandioca');
  if (tem('milho') || tem('fuba')) return acha('Milho');
  if (tem('sorgo')) return acha('Sorgo');
  if (tem('calcario') && !tem('dolomitico')) return acha('Calcário calcítico');
  if (tem('bicalcico')) return acha('Fosfato bicálcico');
  return null;
}

/// Pasto ou volumoso: % da matéria seca.
class Volumoso {
  const Volumoso(this.nome, this.ms, this.pb, this.ndt, this.ca, this.p, {this.pasto = false});
  final String nome;
  final double ms, pb, ndt, ca, p;
  final bool pasto;
}

const volumosos = <Volumoso>[
  Volumoso('Pasto nas águas (verde)', 25, 11, 60, 0.4, 0.18, pasto: true),
  Volumoso('Pasto na seca', 45, 7, 53, 0.35, 0.12, pasto: true),
  Volumoso('Pasto passado (muito seco)', 60, 4, 48, 0.3, 0.07, pasto: true),
  Volumoso('Silagem de milho', 31, 7.3, 64, 0.3, 0.19),
  Volumoso('Silagem de sorgo', 31, 6.7, 57, 0.3, 0.18),
  Volumoso('Cana picada', 28, 2.7, 60, 0.2, 0.06),
  Volumoso('Capim-elefante picado', 27, 5.8, 55, 0.35, 0.13),
];

// ---------- Exigências ----------

const categoriasCorte = ['Macho inteiro', 'Macho castrado', 'Fêmea'];
const _pesos = <double>[210, 270, 330, 390, 450, 510, 570, 630];
const _ganhos = <double>[0.3, 0.8, 1.3, 1.8];

// BR-CORTE 2023: NDT (kg/dia) e proteína bruta (g/dia), por peso (linha) e ganho (coluna).
const _ndtCorte = <List<List<double>>>[
  [[2.2, 3.1, 4.1, 5.0], [2.7, 3.7, 4.7, 5.7], [3.1, 4.2, 5.3, 6.4], [3.4, 4.6, 5.9, 7.1], [3.8, 5.1, 6.4, 7.7], [4.2, 5.5, 6.9, 8.3], [4.5, 6.0, 7.5, 9.0], [4.9, 6.4, 8.0, 9.6]],
  [[2.2, 3.2, 4.2, 5.2], [2.7, 3.8, 4.9, 6.0], [3.1, 4.3, 5.6, 6.8], [3.5, 4.9, 6.2, 7.6], [3.9, 5.4, 6.9, 8.3], [4.3, 5.9, 7.5, 9.1], [4.7, 6.4, 8.1, 9.8], [5.1, 6.8, 8.6, 10.5]],
  [[2.3, 3.3, 4.3, 5.4], [2.7, 3.9, 5.1, 6.2], [3.2, 4.5, 5.8, 7.1], [3.6, 5.0, 6.4, 7.9], [4.0, 5.5, 7.1, 8.7], [4.4, 6.0, 7.7, 9.4], [4.8, 6.5, 8.3, 10.2], [5.2, 7.0, 9.0, 10.9]],
];
const _pbCorte = <List<List<double>>>[
  [[380, 553, 727, 900], [449, 635, 822, 1008], [516, 719, 922, 1125], [578, 793, 1007, 1220], [628, 839, 1048, 1256], [677, 883, 1088, 1291], [724, 926, 1126, 1324], [769, 967, 1163, 1356]],
  [[385, 566, 748, 929], [457, 658, 859, 1059], [531, 759, 986, 1212], [576, 786, 995, 1202], [626, 831, 1034, 1234], [674, 874, 1071, 1265], [721, 915, 1107, 1295], [766, 955, 1141, 1323]],
  [[388, 575, 762, 948], [463, 673, 883, 1092], [541, 785, 1028, 1270], [575, 782, 988, 1192], [625, 827, 1026, 1223], [673, 869, 1063, 1253], [719, 910, 1097, 1281], [765, 950, 1131, 1307]],
];
// Cálcio e fósforo (g/dia), até 510 kg; acima disso vale a linha de 510.
const _caCorte = <List<double>>[[9.84, 19.26, 28.77, 38.34], [10.41, 18.68, 27.04, 35.45], [11.17, 18.63, 26.17, 33.75], [12.05, 18.89, 25.81, 32.77], [13.0, 19.36, 25.79, 32.25], [14.0, 19.97, 25.99, 32.05]];
const _pCorte = <List<double>>[[6.69, 10.96, 15.28, 19.63], [7.66, 11.55, 15.49, 19.45], [8.69, 12.31, 15.96, 19.63], [9.76, 13.16, 16.59, 20.05], [10.85, 14.07, 17.33, 20.61], [11.96, 15.04, 18.15, 21.27]];

/// Entre os valores da tabela; fora dela, segue a reta das duas pontas mais próximas.
double _tabela(List<List<double>> t, double peso, double ganho) {
  (int, double) pos(List<double> eixo, int n, double v) {
    var i = 0;
    while (i < n - 2 && v > eixo[i + 1]) {
      i++;
    }
    return (i, (v - eixo[i]) / (eixo[i + 1] - eixo[i]));
  }

  final (l, fl) = pos(_pesos, t.length, peso);
  final (c, fc) = pos(_ganhos, 4, ganho);
  double linha(int i) => t[i][c] + (t[i][c + 1] - t[i][c]) * fc;
  return linha(l) + (linha(l + 1) - linha(l)) * fl;
}

/// O que o animal precisa por dia: matéria seca, NDT e proteína em kg; cálcio e fósforo em g.
class Exigencia {
  const Exigencia(this.ms, this.ndt, this.pb, this.ca, this.p);
  final double ms, ndt, pb, ca, p;
}

double _pesoMet(double peso) => math.pow(peso, 0.75).toDouble();

/// Gado de corte zebuíno. A pasto, [Exigencia.ms] é o consumo sem contar a ração.
Exigencia exigenciaCorte({required String categoria, required double peso, required double ganho, required bool pasto}) {
  final s = math.max(0, categoriasCorte.indexOf(categoria));
  final ms = pasto
      ? -0.4684 + 0.0742 * _pesoMet(peso) + 0.7953 * ganho - 0.9047 * ganho * ganho
      : -2.1948 + 0.08338 * _pesoMet(peso) + 3.9328 * ganho - 0.9030 * ganho * ganho;
  final leve = math.min(peso, 510.0);
  return Exigencia(
    ms,
    _tabela(_ndtCorte[s], peso, ganho),
    // A pasto a tabela pede uns 4% a mais de proteína.
    _tabela(_pbCorte[s], peso, ganho) / 1000 * (pasto ? 1.04 : 1),
    _tabela(_caCorte, leve, ganho),
    _tabela(_pCorte, leve, ganho),
  );
}

/// Vaca em lactação: mantença pelo peso mais o que cada litro leva, conforme a gordura.
Exigencia exigenciaLeite({required double peso, required double litros, double gordura = 3.5, double mesesParida = 4}) {
  final m = _pesoMet(peso), g = gordura - 3.5;
  final corrigido = litros * (0.4 + 0.15 * gordura); // leite a 4% de gordura
  final semanas = mesesParida * 4.345;
  final ms = (0.372 * corrigido + 0.0968 * m) * (1 - math.exp(-0.192 * (semanas + 3.67)));
  return Exigencia(
    // Vaca mestiça raramente passa de 3,5% do peso.
    math.min(ms, peso * 0.035),
    0.035 * m + litros * (0.304 + 0.041 * g),
    0.00344 * m + litros * (0.082 + 0.012 * g),
    0.04 * peso + litros * (2.97 + 0.48 * g),
    0.028 * peso + litros * (1.83 + 0.3 * g),
  );
}

// ---------- Mistura mais barata ----------

/// Ingrediente que a fazenda tem ou pode comprar, com o preço do quilo.
class Oferta {
  const Oferta(this.ing, this.nome, this.precoKg, {this.insumoId});
  final Ingrediente ing;
  final String nome;
  final double precoKg;
  final int? insumoId;
}

class ItemRacao {
  const ItemRacao(this.oferta, this.kg);
  final Oferta oferta;

  /// Quilos por cabeça por dia, como se pesa.
  final double kg;
}

class PedidoRacao {
  const PedidoRacao({
    required this.tipo,
    required this.peso,
    this.categoria = 'Macho inteiro',
    this.ganho = 0,
    this.litros = 0,
    this.gordura = 3.5,
    this.mesesParida = 4,
    this.mercado,
    this.kgFixo = 0,
    this.pbAlvo = 0,
    this.salPct = 0,
    this.volumoso,
    this.precoVolumosoTon = 0,
    this.nucleoPct = 4,
    required this.ofertas,
  });
  final TipoRacao tipo;
  final String categoria;
  final double peso, ganho, litros, gordura, mesesParida;

  /// Ração do mercado: a conta é da ração sozinha, com a proteína [pbAlvo] (%)
  /// e [kgFixo] por cabeça por dia. Sem ela, a conta sai da meta de ganho ou leite.
  final RacaoMercado? mercado;
  final double kgFixo, pbAlvo;

  /// Sal branco para segurar o consumo, em % da ração.
  final double salPct;
  final Volumoso? volumoso;
  final double precoVolumosoTon, nucleoPct;
  final List<Oferta> ofertas;
}

class RacaoSugerida {
  RacaoSugerida(this.itens, {this.kgVolumoso = 0, this.custoVolumoso = 0, this.faltas = const [], this.minerais = const []});
  final List<ItemRacao> itens;

  /// Volumoso por cabeça por dia, como se pesa (estimado no pasto), e o custo dele.
  final double kgVolumoso, custoVolumoso;

  /// O que a mistura não alcança com estes ingredientes: energia ou proteína.
  final List<String> faltas;

  /// Cálcio ou fósforo que a mistura não cobre (o sal mineral no cocho completa).
  final List<String> minerais;

  double get kgDia => itens.fold(0, (s, i) => s + i.kg);
  double get custoRacao => itens.fold(0, (s, i) => s + i.kg * i.oferta.precoKg);
  double get custoDia => custoRacao + custoVolumoso;
  double? get precoKg => kgDia <= 0 ? null : custoRacao / kgDia;

  /// O pasto ou volumoso já dá conta: a ração sairia em quantidade que nem se pesa.
  bool get dispensa => kgDia < 0.1;

  /// Proteína bruta, como vem no rótulo (% da ração pronta).
  double get pb => kgDia <= 0 ? 0 : itens.fold(0.0, (s, i) => s + i.kg * i.oferta.ing.ms * i.oferta.ing.pb / 100) / kgDia;

  /// NDT, em % da matéria seca.
  double get ndt {
    final seca = itens.fold(0.0, (s, i) => s + i.kg * i.oferta.ing.ms);
    return seca <= 0 ? 0 : itens.fold(0.0, (s, i) => s + i.kg * i.oferta.ing.ms * i.oferta.ing.ndt) / seca;
  }

  bool get temUreia => itens.any((i) => identical(i.oferta.ing, ureia));

  /// Quilos de cada ingrediente para bater [total] kg de ração.
  List<(Oferta, double)> batida(double total) => [
        for (final i in itens) (i.oferta, double.parse((i.kg / kgDia * total).toStringAsFixed(total < 200 ? 2 : 1))),
      ];
}

/// Quanto falta (em kg ou g) para uma exigência pesa muito mais que o preço:
/// a mistura só fica devendo quando não há como alcançar.
const _multa = 1000.0;

RacaoSugerida formularRacao(PedidoRacao p) {
  final m = p.mercado;
  final ofertas = [
    for (final o in p.ofertas)
      if ((o.ing.bezerro || !(m?.jovem ?? false)) &&
          !(identical(o.ing, ureia) && m != null && m.ureiaMax <= 0) &&
          !(identical(o.ing, salBranco) && p.salPct <= 0) &&
          !((m?.preParto ?? false) && o.ing.ca > 20))
        o,
  ];
  final n = ofertas.length;
  if (n == 0) return RacaoSugerida(const [], faltas: const ['ingredientes']);
  final v = m != null ? null : p.volumoso;
  final pasto = v?.pasto ?? false;

  // Ração do mercado: conta a ração sozinha; pela meta, a dieta toda.
  final kg = p.kgFixo;
  final minerais = m == null || m.preParto ? 0.0 : kg;
  final ex = m != null
      ? Exigencia(kg, 0, kg * p.pbAlvo / 100, minerais * 6, minerais * 3.5)
      : switch (p.tipo) {
          TipoRacao.corte || TipoRacao.recria => exigenciaCorte(categoria: p.categoria, peso: p.peso, ganho: p.ganho, pasto: pasto),
          TipoRacao.leite => exigenciaLeite(peso: p.peso, litros: p.litros, gordura: p.gordura, mesesParida: p.mesesParida),
          TipoRacao.creep => throw ArgumentError('creep é sempre uma ração do mercado'),
        };

  // Variáveis: ração (kg de matéria seca de cada um), volumoso e o que faltar.
  final iv = n, fNdt = n + 1, fPb = n + 2, fCa = n + 3, fP = n + 4, sobra = n + 5, total = n + 6;
  List<double> linha(double Function(Ingrediente) f, {double vol = 0, int? falta}) {
    final l = List<double>.filled(total, 0);
    for (var i = 0; i < n; i++) {
      l[i] = f(ofertas[i].ing);
    }
    l[iv] = vol;
    if (falta != null) l[falta] = 1;
    return l;
  }

  final custo = List<double>.filled(total, _multa);
  for (var i = 0; i < n; i++) {
    custo[i] = ofertas[i].precoKg / (ofertas[i].ing.ms / 100);
  }
  custo[iv] = v == null || pasto ? 0 : p.precoVolumosoTon / 1000 / (v.ms / 100);
  // Cálcio e fósforo (em g): paga calcário e fosfato, mas sem mineral na lista
  // não vale trocar o milho por farelo só para catar cálcio.
  custo[fCa] = custo[fP] = 0.08;
  // Energia sobrando: não vale encher o cocho de milho só para tirar proteína dele.
  custo[sobra] = 150;

  final regras = <Regra>[];
  final ms = ex.ms;
  final racaoMs = linha((_) => 1);
  if (m != null) {
    // Quilos como se pesa, e o NDT na matéria seca.
    regras.add(Regra(linha((i) => 100 / i.ms), '=', ms));
    regras.add(Regra(linha((i) => (i.ndt - m.ndt) / 100, falta: fNdt), '>', 0));
    regras.add(Regra(linha((_) => 0, vol: 1), '<', 0));
  } else {
    // A pasto, cada kg de ração tira 0,23 kg de capim (BR-CORTE, eq. 2.6).
    if (p.tipo.porGanho) {
      regras.add(Regra(linha((_) => pasto ? 1 - 0.7732 : 1, vol: 1), '=', ms));
    } else {
      regras.add(Regra(linha((_) => 1, vol: 1), '<', ms));
      // A vaca come de 2,0 a 2,3% do peso em pasto; volumoso no cocho, um pouco mais.
      regras.add(Regra(linha((_) => 0, vol: 1), '<', p.peso * (pasto ? 0.022 : 0.025)));
    }
    regras.add(Regra(linha((i) => i.ndt / 100, vol: v!.ndt / 100, falta: fNdt), '>', ex.ndt));
    regras.add(Regra(linha((i) => i.ndt / 100, vol: v.ndt / 100)..[sobra] = -1, '<', ex.ndt * 1.08));
    // Volumoso mínimo, para o rúmen não azedar.
    final maxRacao = p.tipo == TipoRacao.leite || pasto ? 0.6 : 0.8;
    regras.add(Regra(linha((_) => 1 - maxRacao, vol: -maxRacao), '<', 0));
  }
  regras.add(Regra(linha((i) => i.pb / 100, vol: (v?.pb ?? 0) / 100, falta: fPb), '>', ex.pb));
  regras.add(Regra(linha((i) => i.ca * 10, vol: (v?.ca ?? 0) * 10, falta: fCa), '>', ex.ca));
  regras.add(Regra(linha((i) => i.p * 10, vol: (v?.p ?? 0) * 10, falta: fP), '>', ex.p));
  // Pelo menos 1,2 de cálcio para 1 de fósforo (no pré-parto, cálcio baixo é de propósito).
  if (!(m?.preParto ?? false)) regras.add(Regra(linha((i) => (i.ca - 1.2 * i.p) * 10, vol: ((v?.ca ?? 0) - 1.2 * (v?.p ?? 0)) * 10, falta: fCa), '>', 0));
  // Gordura até 6% da dieta.
  regras.add(Regra(linha((i) => i.ee - 6, vol: v == null ? 0 : 2.5 - 6), '<', 0));

  // Tetos por alimento: somam os insumos que são o mesmo alimento.
  for (final ing in {for (final o in ofertas) o.ing}) {
    final este = linha((i) => identical(i, ing) ? 1 : 0);
    if (m != null && ing.maxDieta < 1 && !identical(ing, ureia)) {
      // A dieta toda é uns 2,3% do peso em matéria seca.
      regras.add(Regra(este, '<', p.peso * 0.023 * ing.maxDieta));
    } else if (m == null && ing.maxDieta < 1) {
      regras.add(Regra([for (var i = 0; i < total; i++) este[i] - ing.maxDieta * (i == iv ? 1 : racaoMs[i])], '<', 0));
    }
    // Calcário é barato e a conta o usaria de enchimento.
    if (m != null && ing.ca > 30) regras.add(Regra(este, '<', kg * (kg > p.peso * 0.004 ? 0.02 : 0.03)));
    if (ing.maxRacao < 1) regras.add(Regra([for (var i = 0; i < total; i++) este[i] - ing.maxRacao * racaoMs[i]], '<', 0));
    if (identical(ing, ureia)) {
      // 40 g por 100 kg de peso, um terço da proteína e, no leite, 2% da ração.
      regras.add(Regra(este, '<', p.peso * 0.0004));
      if (m == null) regras.add(Regra(linha((i) => identical(i, ing) ? i.pb / 100 : 0), '<', ex.pb / 3));
      if (m != null) regras.add(Regra(este, '<', kg * m.ureiaMax / 100));
      if (p.tipo == TipoRacao.leite) regras.add(Regra([for (var i = 0; i < total; i++) este[i] - 0.02 * racaoMs[i]], '<', 0));
    }
    if (identical(ing, nucleo) || identical(ing, salBranco)) {
      // Núcleo na dose do rótulo e sal na de segurar o consumo, em % da ração pronta.
      final f = (identical(ing, nucleo) ? p.nucleoPct : p.salPct) / 100;
      regras.add(Regra(linha((i) => ((identical(i, ing) ? 1 : 0) - f) * 100 / i.ms), '=', 0));
    }
  }

  final x = _simplex(custo, regras);
  if (x == null) return RacaoSugerida(const [], faltas: const ['uma mistura possível']);
  final itens = <ItemRacao>[
    for (var i = 0; i < n; i++)
      if (x[i] > 1e-5) ItemRacao(ofertas[i], x[i] / (ofertas[i].ing.ms / 100)),
  ]..sort((a, b) => b.kg.compareTo(a.kg));
  final kgVol = v == null ? 0.0 : x[iv] / (v.ms / 100);
  return RacaoSugerida(
    itens,
    kgVolumoso: kgVol,
    custoVolumoso: pasto ? 0 : kgVol * p.precoVolumosoTon / 1000,
    faltas: [
      if (x[fNdt] > (m != null ? ms : ex.ndt) * 0.01) 'energia (NDT)',
      if (x[fPb] > ex.pb * 0.01) 'proteína',
    ],
    minerais: [
      if (ex.ca > 0 && x[fCa] > ex.ca * 0.03) 'cálcio',
      if (ex.p > 0 && x[fP] > ex.p * 0.03) 'fósforo',
    ],
  );
}

class Regra {
  const Regra(this.coef, this.sinal, this.valor);
  final List<double> coef;

  /// '<' (até), '>' (pelo menos) ou '='.
  final String sinal;
  final double valor;
}

/// Simplex (M grande, regra de Bland): x >= 0 que cumpre as regras com o menor custo.
List<double>? _simplex(List<double> custo, List<Regra> regras) {
  const m = 1e7, eps = 1e-9;
  final n = custo.length, linhas = regras.length;
  // Lado direito sempre positivo.
  final rs = [
    for (final r in regras)
      r.valor < 0
          ? Regra([for (final c in r.coef) -c], r.sinal == '<' ? '>' : (r.sinal == '>' ? '<' : '='), -r.valor)
          : r,
  ];
  final folgas = rs.where((r) => r.sinal != '=').length;
  final artificiais = rs.where((r) => r.sinal != '<').length;
  final colunas = n + folgas + artificiais;
  final t = [for (var i = 0; i < linhas; i++) List<double>.filled(colunas + 1, 0)];
  final c = [...custo, ...List<double>.filled(folgas, 0), ...List<double>.filled(artificiais, m)];
  final base = List<int>.filled(linhas, 0);
  var f = n, a = n + folgas;
  for (final (i, r) in rs.indexed) {
    t[i].setRange(0, n, r.coef);
    t[i][colunas] = r.valor;
    if (r.sinal == '<') {
      t[i][f] = 1;
      base[i] = f++;
    } else {
      if (r.sinal == '>') t[i][f++] = -1;
      t[i][a] = 1;
      base[i] = a++;
    }
  }
  for (var volta = 0; volta < 5000; volta++) {
    var entra = -1;
    for (var j = 0; j < colunas && entra < 0; j++) {
      var z = c[j];
      for (var i = 0; i < linhas; i++) {
        z -= c[base[i]] * t[i][j];
      }
      if (z < -1e-6) entra = j;
    }
    if (entra < 0) {
      final x = List<double>.filled(colunas, 0);
      for (var i = 0; i < linhas; i++) {
        x[base[i]] = t[i][colunas];
      }
      for (var j = n + folgas; j < colunas; j++) {
        if (x[j] > 1e-6) return null;
      }
      return x.sublist(0, n);
    }
    var sai = -1;
    var menor = double.infinity;
    for (var i = 0; i < linhas; i++) {
      if (t[i][entra] <= eps) continue;
      final q = t[i][colunas] / t[i][entra];
      if (q < menor - eps || (q < menor + eps && (sai < 0 || base[i] < base[sai]))) {
        menor = q;
        sai = i;
      }
    }
    if (sai < 0) return null;
    final pivo = t[sai][entra];
    for (var j = 0; j <= colunas; j++) {
      t[sai][j] /= pivo;
    }
    for (var i = 0; i < linhas; i++) {
      if (i == sai) continue;
      final k = t[i][entra];
      if (k == 0) continue;
      for (var j = 0; j <= colunas; j++) {
        t[i][j] -= k * t[sai][j];
      }
    }
    base[sai] = entra;
  }
  return null;
}

// ---------- Guardar em Fórmulas ----------

/// Tipo da fórmula no app (o de corte sai do consumo, como na planilha).
String tipoDaRacao(TipoRacao tipo, double kgDia) => switch (tipo) {
      TipoRacao.leite => 'Ração leite',
      TipoRacao.creep => 'Ração creep',
      _ => kgDia < 0.6 ? 'Baixo consumo' : (kgDia < 1 ? 'Médio consumo' : 'Alto consumo'),
    };

/// Guarda a mistura em Fórmulas. Ingrediente que não estava no cadastro entra
/// nos insumos com o preço digitado. Devolve a fórmula guardada.
Future<Reg> salvarRacao(RacaoSugerida r,
    {required TipoRacao tipo, required String nome, required double kgBatida, required int cabecas, required double meses, required String data, String? racao,
    double sacos = 0, double precoSaco = 0, double maoObra = 0, double peso = 0}) async {
  final itens = <Map<String, Object?>>[];
  for (final (o, kg) in r.batida(kgBatida)) {
    var id = o.insumoId;
    if (id == null) {
      id = await Db.inserir('insumos', {
        'propriedade_id': Db.pid,
        'nome': o.nome,
        'categoria': 'Ração e ingredientes',
        'unidade': 'kg',
        'preco_saco': double.parse((o.precoKg * o.ing.kgSaco).toStringAsFixed(2)),
        'kg_saco': o.ing.kgSaco,
      });
    } else if (((precoKgInsumo(Db.registro('insumos', id)) ?? 0) - o.precoKg).abs() > 0.0001) {
      // Preço mudado na tela vira o preço de hoje do insumo.
      final kgSaco = (Db.registro('insumos', id)?['kg_saco'] as num?)?.toDouble() ?? 0;
      final emb = kgSaco > 0 ? kgSaco : o.ing.kgSaco;
      await lancarPrecoInsumo(id, data: data, precoEmbalagem: double.parse((o.precoKg * emb).toStringAsFixed(2)), kgEmbalagem: emb);
    }
    itens.add({'insumo_id': id, 'kg': kg});
  }
  final f = <String, Object?>{
    'propriedade_id': Db.pid,
    'nome': nome,
    'tipo': tipoDaRacao(tipo, r.kgDia),
    'itens': itens,
    'saco_qtd': sacos,
    'saco_preco': precoSaco,
    'mao_obra': maoObra,
    'consumo_g': (r.kgDia * 1000).roundToDouble(),
    'cabecas': cabecas,
    'meses': meses,
    if (peso > 0) 'peso': peso,
    if (racao != null) 'racao': racao,
  };
  return {...f, 'id': await Db.inserir('formulas', f)};
}
