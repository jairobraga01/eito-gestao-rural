// Qual pasto engorda mais: divide o ganho entre duas pesagens pelos pastos em
// que o animal ficou (histórico 'movimentos' do animal), pelos dias em cada um.
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';
int _dias(String a, String b) => DateTime.parse('${b}T00:00:00Z').difference(DateTime.parse('${a}T00:00:00Z')).inDays;
String _maior(String a, String b) => a.compareTo(b) >= 0 ? a : b;
String _menor(String a, String b) => a.compareTo(b) <= 0 ? a : b;

class GanhoNoPasto {
  GanhoNoPasto(this.piquete);
  final Reg piquete;
  final animais = <int>{};
  double kg = 0;

  /// Dias somados de todos os animais.
  int dias = 0;

  double get gmd => dias == 0 ? 0 : kg / dias;

  /// Com menos que isso, um animal só muda a conta.
  bool get poucos => animais.length < 5 || dias < 150;

  /// Quilos ganhos por hectare no período.
  double? get kgHa {
    final a = _num(piquete['area']);
    return a == null || a <= 0 ? null : kg / a;
  }
}

/// Onde o animal ficou: (piquete, de, até), o último até [hoje].
List<(int?, String, String)> _estadias(Reg a, String hoje) {
  final m = [for (final x in (a['movimentos'] as List?) ?? const []) if (x is Map && _dia(x['data']).isNotEmpty) x]
    ..sort((x, y) => _dia(x['data']).compareTo(_dia(y['data'])));
  if (m.isEmpty) {
    // Nunca mudou: está no mesmo pasto desde que entrou.
    final desde = _dia(a['data_entrada'] ?? a['nascimento'] ?? a['criado_em']);
    return a['piquete_id'] == null || desde.isEmpty ? const [] : [(_int(a['piquete_id']), desde, hoje)];
  }
  return [for (var i = 0; i < m.length; i++) (_int(m[i]['piquete_id']), _dia(m[i]['data']), i + 1 < m.length ? _dia(m[i + 1]['data']) : hoje)];
}

/// Ganho em cada pasto entre [desde] e [hoje], do melhor para o pior (poucos dados no fim).
List<GanhoNoPasto> ganhoPorPasto(String desde, String hoje) {
  final pesos = <int?, List<(String, double)>>{};
  for (final p in Db.registros('pesagens')) {
    final kg = _num(p['peso']);
    if (kg != null && _dia(p['data']).isNotEmpty) pesos.putIfAbsent(_int(p['animal_id']), () => []).add((_dia(p['data']), kg));
  }
  final r = <int, GanhoNoPasto>{};
  for (final a in Db.registros('animais')) {
    final id = _int(a['id'])!, l = pesos[id];
    if (_int(a['propriedade_id']) != Db.pid || l == null || l.length < 2) continue;
    l.sort((x, y) => x.$1.compareTo(y.$1));
    final onde = _estadias(a, hoje);
    for (var i = 1; i < l.length; i++) {
      final (d0, p0) = l[i - 1];
      final (d1, p1) = l[i];
      final n = _dias(d0, d1);
      // Menos de duas semanas: o bucho cheio ou vazio pesa mais que o ganho.
      if (n < 14 || d0.compareTo(desde) < 0) continue;
      final porDia = (p1 - p0) / n;
      for (final (piq, de, ate) in onde) {
        final q = Db.registro('piquetes', piq);
        if (q == null || _int(q['propriedade_id']) != Db.pid) continue;
        final ini = _maior(d0, de), fim = _menor(d1, ate);
        if (ini.compareTo(fim) >= 0) continue;
        final g = r.putIfAbsent(piq!, () => GanhoNoPasto(q)), k = _dias(ini, fim);
        g.animais.add(id);
        g.kg += porDia * k;
        g.dias += k;
      }
    }
  }
  return r.values.toList()
    ..sort((a, b) => a.poucos != b.poucos ? (a.poucos ? 1 : -1) : b.gmd.compareTo(a.gmd));
}
