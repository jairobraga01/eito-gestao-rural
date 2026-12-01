// Pegada de carbono do rebanho (estimativa simplificada do metano entérico,
// que responde pela maior parte das emissões da pecuária de corte).
// Método IPCC de nível 2 simplificado, animal por animal:
//   consumo de matéria seca = peso × consumo (% do peso vivo)
//   energia bruta (MJ/dia)   = matéria seca × 18,45 MJ/kg
//   metano (kg/ano)          = energia bruta × Ym × 365 ÷ 55,65 MJ/kg de CH4
//   CO2 equivalente          = metano × GWP do metano
// Ym (6,5%), consumo (2,5% do PV) e GWP (28, AR5) ficam ajustáveis em
// config/carbono. É uma estimativa para acompanhar a evolução da fazenda,
// não um inventário certificado.
import 'db.dart';
import 'mapa.dart' show pesoPorCategoria;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

const energiaBrutaMjPorKgMs = 18.45;
const energiaMjPorKgCh4 = 55.65;

({double ym, double consumoPv, double gwp}) ajustesCarbono() {
  final c = Db.registro('config', 'carbono') ?? const {};
  return (ym: _num(c['ym']) ?? 6.5, consumoPv: _num(c['consumo_pv']) ?? 2.5, gwp: _num(c['gwp']) ?? 28);
}

Future<void> salvarAjustesCarbono(double ym, double consumoPv, double gwp) =>
    Db.salvarConfig('carbono', {'ym': ym, 'consumo_pv': consumoPv, 'gwp': gwp});

/// Metano entérico por ano (kg) de um animal com [peso] kg.
double metanoAno(double peso, {double ym = 6.5, double consumoPv = 2.5}) =>
    peso * consumoPv / 100 * energiaBrutaMjPorKgMs * ym / 100 * 365 / energiaMjPorKgCh4;

class PegadaCarbono {
  PegadaCarbono({
    required this.cabecas,
    required this.metanoT,
    required this.co2eT,
    required this.ganhoKg,
    required this.areaHa,
    required this.porCategoria,
  });
  final int cabecas;
  final double metanoT, co2eT;

  /// Peso vivo ganho nos últimos 12 meses (soma das pesagens).
  final double ganhoKg;
  final double areaHa;
  final Map<String, double> porCategoria; // t CO2e

  /// kg de CO2e por kg de peso vivo produzido.
  double? get intensidade => ganhoKg <= 0 ? null : co2eT * 1000 / ganhoKg;
  double? get porHectare => areaHa <= 0 ? null : co2eT / areaHa;
}

PegadaCarbono pegadaCarbono(String hoje) {
  final aj = ajustesCarbono();
  final ultimo = <int, (String, double)>{};
  final pesagens = <int, List<Reg>>{};
  for (final p in Db.registros('pesagens')) {
    final id = _int(p['animal_id']);
    if (id == null || p['peso'] is! num) continue;
    pesagens.putIfAbsent(id, () => []).add(p);
    final d = _dia(p['data']);
    if (ultimo[id] == null || ultimo[id]!.$1.compareTo(d) < 0) ultimo[id] = (d, (p['peso'] as num).toDouble());
  }
  final desde = DateTime.parse(hoje).subtract(const Duration(days: 365));
  final de = desde.toIso8601String().substring(0, 10);
  var ch4 = 0.0, ganho = 0.0;
  var n = 0;
  final cat = <String, double>{};
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid || a['status'] != 'Ativo') continue;
    final id = _int(a['id'])!;
    final peso = ultimo[id]?.$2 ?? pesoPorCategoria[a['categoria']] ?? 350;
    final m = metanoAno(peso, ym: aj.ym, consumoPv: aj.consumoPv);
    ch4 += m;
    n++;
    final c = _t(a['categoria']).isEmpty ? 'Sem categoria' : _t(a['categoria']);
    cat[c] = (cat[c] ?? 0) + m * aj.gwp / 1000;
  }
  // Ganho de peso vivo no período: diferença entre pesagens dentro dos 12 meses (todos os animais da propriedade).
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid) continue;
    final l = [...?pesagens[_int(a['id'])]]
      ..removeWhere((p) => _dia(p['data']).compareTo(de) < 0 || _dia(p['data']).compareTo(hoje) > 0)
      ..sort((x, y) => _dia(x['data']).compareTo(_dia(y['data'])));
    if (l.length >= 2) {
      final g = (l.last['peso'] as num) - (l.first['peso'] as num);
      if (g > 0) ganho += g;
    }
  }
  var area = 0.0;
  final p = Db.registro('propriedades', Db.pid);
  area = _num(p?['area_pastagem']) ?? 0;
  return PegadaCarbono(
    cabecas: n,
    metanoT: ch4 / 1000,
    co2eT: ch4 * aj.gwp / 1000,
    ganhoKg: ganho,
    areaHa: area,
    porCategoria: cat,
  );
}
