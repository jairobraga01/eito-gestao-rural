// Orçamento forrageiro da seca: compara a lotação atual (UA, pelos pesos)
// com o que os pastos suportam nas águas (capacidade cadastrada em cada
// piquete, UA/ha × área) e na seca (a mesma capacidade × o percentual que o
// dono informa). Se faltar pasto na seca, mostra quantas UA vender ou tirar
// e quanto volumoso (matéria seca) seria preciso para segurar todo mundo.
// Ajustes em config/forragem.
import 'db.dart';
import 'mapa.dart' show kgPorUa, lotacaoPiquetes, pesoPorCategoria;
import 'volumoso.dart' show estoqueMsToneladas;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;

Reg configForragem() => Db.registro('config', 'forragem') ?? const {};

/// Ajustes: % da capacidade das águas que sobra na seca, meses de seca e consumo de MS (% do peso vivo).
({double pctSeca, int mesesSeca, double consumoPv}) ajustesForragem() {
  final c = configForragem();
  return (
    pctSeca: _num(c['pct_seca']) ?? 50,
    mesesSeca: _int(c['meses_seca']) ?? 5,
    consumoPv: _num(c['consumo_pv']) ?? 2.5,
  );
}

Future<void> salvarAjustesForragem(double pctSeca, int mesesSeca, double consumoPv) =>
    Db.salvarConfig('forragem', {'pct_seca': pctSeca, 'meses_seca': mesesSeca, 'consumo_pv': consumoPv});

class OrcamentoForrageiro {
  OrcamentoForrageiro({
    required this.uaAtual,
    required this.areaComCapacidade,
    required this.capacidadeAguas,
    required this.capacidadeSeca,
    required this.uaForaDePiquete,
    required this.piquetesSemCapacidade,
    required this.mesesSeca,
    required this.consumoPv,
  });

  /// UA de todos os animais ativos da propriedade (pesados ou pelo peso típico).
  final double uaAtual;
  final double areaComCapacidade;
  final double capacidadeAguas, capacidadeSeca;

  /// UA de animais sem piquete (entram na conta do total).
  final double uaForaDePiquete;
  final List<String> piquetesSemCapacidade;
  final int mesesSeca;
  final double consumoPv;

  /// Volumoso em estoque (toneladas de matéria seca), de Volumoso.
  double msEstoque = 0;

  /// O que falta comprar ou produzir depois de usar o estoque.
  double get faltaMs => toneladasMsSeca - msEstoque > 0 ? toneladasMsSeca - msEstoque : 0;

  double get sobraAguas => capacidadeAguas - uaAtual;
  double get sobraSeca => capacidadeSeca - uaAtual;

  /// Matéria seca (toneladas) para manter as UA que passam da capacidade na seca.
  double get toneladasMsSeca {
    if (sobraSeca >= 0) return 0;
    final kgDia = -sobraSeca * kgPorUa * consumoPv / 100;
    return kgDia * mesesSeca * 30 / 1000;
  }
}

OrcamentoForrageiro orcamentoForrageiro() {
  final aj = ajustesForragem();
  final lot = lotacaoPiquetes();
  var cap = 0.0, area = 0.0, uaPiquetes = 0.0;
  final semCap = <String>[];
  for (final l in lot.values) {
    uaPiquetes += l.ua;
    final c = l.capacidade, a = l.area;
    if (c == null || c <= 0 || a == null) {
      semCap.add('${l.piquete['nome'] ?? ''}');
      continue;
    }
    cap += c * a;
    area += a;
  }
  // Animais da propriedade fora de piquete também comem.
  final idsPiquete = lot.keys.toSet();
  var uaFora = 0.0;
  final pesos = <int, double>{};
  final ultima = <int, String>{};
  for (final p in Db.registros('pesagens')) {
    final id = _int(p['animal_id']);
    if (id == null || p['peso'] is! num) continue;
    final d = '${p['data'] ?? ''}';
    if ((ultima[id] ?? '').compareTo(d) <= 0) {
      ultima[id] = d;
      pesos[id] = (p['peso'] as num).toDouble();
    }
  }
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid || a['status'] != 'Ativo') continue;
    if (idsPiquete.contains(_int(a['piquete_id']))) continue;
    uaFora += (pesos[_int(a['id'])] ?? pesoPorCategoria[a['categoria']] ?? 350) / kgPorUa;
  }
  final o = OrcamentoForrageiro(
    uaAtual: uaPiquetes + uaFora,
    areaComCapacidade: area,
    capacidadeAguas: cap,
    capacidadeSeca: cap * aj.pctSeca / 100,
    uaForaDePiquete: uaFora,
    piquetesSemCapacidade: semCap,
    mesesSeca: aj.mesesSeca,
    consumoPv: aj.consumoPv,
  );
  o.msEstoque = estoqueMsToneladas();
  return o;
}
