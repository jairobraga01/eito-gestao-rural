// Peso estimado pela fita (barimetria), para fazenda sem balança ou para
// conferir no pasto. Com o perímetro do tórax (atrás da paleta) e o
// comprimento do corpo (da ponta da paleta à ponta do ísquio), em cm:
//   peso (kg) ≈ perímetro² × comprimento ÷ 10.840   (fórmula de Schaeffer)
// O app se ajusta à fazenda: quando um animal tem medida de fita e pesagem
// na balança com até 7 dias de diferença, ele compara e corrige as próximas
// estimativas. Com 5 comparações ou mais, passa a estimar só pelo perímetro.
import 'dart:math';

import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

int _dias(String de, String ate) {
  final a = DateTime.parse(de.substring(0, 10)), b = DateTime.parse(ate.substring(0, 10));
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays.abs();
}

const divisorSchaeffer = 10840.0;

/// Fórmula pura (sem ajuste da fazenda).
double pesoSchaeffer(double perimetroCm, double comprimentoCm) => perimetroCm * perimetroCm * comprimentoCm / divisorSchaeffer;

/// Medida de fita comparada com o peso da balança.
class ParFita {
  ParFita(this.perimetro, this.comprimento, this.real);
  final double perimetro;
  final double? comprimento;
  final double real;
}

/// Pares fita × balança do rebanho (todas as propriedades): pesagem da balança
/// até 7 dias antes ou depois da medida de fita do mesmo animal.
List<ParFita> paresCalibracao() {
  final porAnimal = <int, List<Reg>>{};
  for (final p in Db.registros('pesagens')) {
    final id = _int(p['animal_id']);
    if (id == null || p['peso'] is! num || _dia(p['data']).length != 10) continue;
    porAnimal.putIfAbsent(id, () => []).add(p);
  }
  final r = <ParFita>[];
  for (final l in porAnimal.values) {
    for (final f in l) {
      final pt = f['perimetro'];
      if (f['estimado'] != true || pt is! num) continue;
      Reg? melhor;
      var dist = 8;
      for (final b in l) {
        if (b['estimado'] == true) continue;
        final d = _dias(_dia(f['data']), _dia(b['data']));
        if (d < dist) {
          dist = d;
          melhor = b;
        }
      }
      if (melhor != null) {
        final cc = f['comprimento'];
        r.add(ParFita(pt.toDouble(), cc is num ? cc.toDouble() : null, (melhor['peso'] as num).toDouble()));
      }
    }
  }
  return r;
}

class AjusteFita {
  AjusteFita({required this.fator, required this.pares, this.a, this.b});

  /// Multiplica a fórmula de Schaeffer (1 = sem ajuste).
  final double fator;
  final int pares;

  /// Modelo só pelo perímetro: peso = a × perímetro^b (com 5 pares ou mais).
  final double? a, b;
  bool get soPerimetro => a != null && b != null;
}

double _mediana(List<double> v) {
  final l = [...v]..sort();
  final m = l.length ~/ 2;
  return l.length.isOdd ? l[m] : (l[m - 1] + l[m]) / 2;
}

AjusteFita ajusteFita([List<ParFita>? pares]) {
  final p = pares ?? paresCalibracao();
  final comCc = [
    for (final x in p)
      if (x.comprimento != null && x.comprimento! > 0) x.real / pesoSchaeffer(x.perimetro, x.comprimento!),
  ];
  final fator = comCc.length >= 3 ? _mediana(comCc).clamp(0.7, 1.3).toDouble() : 1.0;
  double? a, b;
  if (p.length >= 5) {
    // Regressão em log: ln(peso) = ln(a) + b·ln(perímetro).
    final xs = [for (final x in p) log(x.perimetro)], ys = [for (final x in p) log(x.real)];
    final mx = xs.reduce((s, v) => s + v) / xs.length, my = ys.reduce((s, v) => s + v) / ys.length;
    var sxy = 0.0, sxx = 0.0;
    for (var i = 0; i < xs.length; i++) {
      sxy += (xs[i] - mx) * (ys[i] - my);
      sxx += (xs[i] - mx) * (xs[i] - mx);
    }
    if (sxx > 0) {
      b = sxy / sxx;
      a = exp(my - b * mx);
      if (b < 1 || b > 4) a = b = null; // fora do razoável: não usa
    }
  }
  return AjusteFita(fator: fator, pares: p.length, a: a, b: b);
}

/// Peso estimado. Sem comprimento, só dá para estimar quando a fazenda já
/// tem 5 comparações com a balança (devolve null antes disso).
double? pesoPorFita(double perimetroCm, double? comprimentoCm, [AjusteFita? ajuste]) {
  final aj = ajuste ?? ajusteFita();
  if (perimetroCm <= 0) return null;
  if (comprimentoCm != null && comprimentoCm > 0) return pesoSchaeffer(perimetroCm, comprimentoCm) * aj.fator;
  if (aj.soPerimetro) return aj.a! * pow(perimetroCm, aj.b!);
  return null;
}

/// Grava a estimativa como pesagem (marcada como estimada, com as medidas).
Future<int> lancarPesoFita(int animalId, String data, double peso, double perimetro, double? comprimento) =>
    Db.inserir('pesagens', {
      'animal_id': animalId,
      'data': data,
      'peso': double.parse(peso.toStringAsFixed(1)),
      'evento': 'Fita',
      'estimado': true,
      'perimetro': perimetro,
      if (comprimento != null) 'comprimento': comprimento,
    });
