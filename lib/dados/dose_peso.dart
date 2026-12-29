// Dose pelo peso: da bula ("1 ml para cada 50 kg") para os ml de cada animal e
// os frascos a comprar. A última bula de cada produto fica em config 'dose_bula'.
import 'db.dart';
import 'mapa.dart' show pesoPorCategoria;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';

class DoseAnimal {
  DoseAnimal(this.animal, this.peso, this.pesadoEm, this.ml);
  final Reg animal;
  final double peso, ml;

  /// null: nunca pesado, o peso é o típico da categoria.
  final String? pesadoEm;
}

/// Sempre para cima, de meio em meio ml: dose de menos cria resistência.
double arredondarDose(double ml) => (ml * 2 - 1e-9).ceilToDouble() / 2;

/// Dose de cada animal, do mais pesado para o mais leve.
List<DoseAnimal> dosesPorPeso(List<Reg> animais, {required double ml, required double porKg}) {
  if (ml <= 0 || porKg <= 0) return const [];
  final ids = {for (final a in animais) _int(a['id'])}, ultima = <int?, (String, double)>{};
  for (final p in Db.registros('pesagens')) {
    final id = _int(p['animal_id']), peso = _num(p['peso']), d = _dia(p['data']);
    if (peso == null || peso <= 0 || !ids.contains(id)) continue;
    if (ultima[id] == null || d.compareTo(ultima[id]!.$1) >= 0) ultima[id] = (d, peso);
  }
  return [
    for (final a in animais)
      () {
        final u = ultima[_int(a['id'])];
        final peso = u?.$2 ?? pesoPorCategoria[a['categoria']] ?? 350;
        return DoseAnimal(a, peso, u?.$1, arredondarDose(peso / porKg * ml));
      }(),
  ]..sort((a, b) => b.peso.compareTo(a.peso));
}

double totalMl(List<DoseAnimal> l) => l.fold(0, (s, d) => s + d.ml);

/// Frascos para o total, com a sobra de [perda] (seringa e agulha perdem um pouco).
int frascos(double total, double frasco, {double perda = 0.05}) => frasco <= 0 ? 0 : (total * (1 + perda) / frasco - 1e-9).ceil();

/// (ml, porKg, frasco) da última vez que usou o produto.
(double, double, double?)? bulaGuardada(String produto) {
  final b = Db.registro('config', 'dose_bula')?[produto.trim().toLowerCase()];
  if (b is! Map) return null;
  final ml = _num(b['ml']), kg = _num(b['kg']);
  return ml == null || kg == null ? null : (ml, kg, _num(b['frasco']));
}

/// Lança na Sanidade a dose de cada um. Tudo num grupo só: apaga junto.
Future<void> lancarDoses(List<DoseAnimal> l,
    {required String produto, required String tipo, required String data, required double ml, required double porKg, double? frasco, int? carencia}) async {
  final porMl = <double, List<int>>{};
  for (final d in l) {
    porMl.putIfAbsent(d.ml, () => []).add(_int(d.animal['id'])!);
  }
  String? grupo;
  for (final MapEntry(key: q, value: ids) in porMl.entries) {
    grupo = await Db.lancarSanidade(ids, {
      'data': data,
      'tipo': tipo,
      'produto': produto.trim(),
      'dose': '${q == q.roundToDouble() ? q.round() : '$q'.replaceAll('.', ',')} ml',
      'carencia': carencia,
      'obs': 'Dose pelo peso',
    }, grupo: grupo);
  }
  await Db.salvarConfig('dose_bula', {
    ...?Db.registro('config', 'dose_bula'),
    produto.trim().toLowerCase(): {'ml': ml, 'kg': porKg, 'frasco': frasco},
  });
}
