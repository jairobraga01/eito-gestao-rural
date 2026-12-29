// Horas extras pelo Ponto: o que passou da jornada de cada dia. É uma conta para
// conferir com o contador: não vê feriado, compensação nem acordo.
//
// config 'jornada_{fazenda}': {semana, sabado, almoco} em minutos
import 'db.dart';
import 'dia_a_dia.dart' show doDiario, horasEMinutos, minutosDoPonto;

int? _int(Object? v) => v is num ? v.toInt() : null;
String _t(Object? v) => v == null ? '' : '$v';

class Jornada {
  const Jornada({this.semana = 480, this.sabado = 240, this.almoco = 0});

  /// Minutos de segunda a sexta e no sábado (8 h e 4 h: 44 por semana).
  final int semana, sabado;

  /// Descontado quando só há uma marcação no dia, com mais de 6 horas.
  final int almoco;
}

Jornada jornada() {
  final c = Db.registro('config', 'jornada_${Db.pid}');
  return Jornada(semana: _int(c?['semana']) ?? 480, sabado: _int(c?['sabado']) ?? 240, almoco: _int(c?['almoco']) ?? 0);
}

Future<void> salvarJornada(Jornada j) => Db.salvarConfig('jornada_${Db.pid}', {'semana': j.semana, 'sabado': j.sabado, 'almoco': j.almoco});

/// Até 10 minutos por dia não contam (CLT, artigo 58).
const toleranciaPonto = 10;

class HorasDaPessoa {
  HorasDaPessoa(this.pessoa);
  final String pessoa;
  int extras = 0, domingo = 0;

  /// Dia → minutos a mais (ou todos, no domingo).
  final dias = <String, int>{};
}

/// Horas a mais de cada pessoa no mês (aaaa-mm). Marcação sem saída fica de fora.
Map<String, HorasDaPessoa> horasExtras(String mes, {Jornada? j}) {
  final jor = j ?? jornada();
  final por = <(String, String), List<int>>{};
  for (final x in doDiario('ponto')) {
    final d = _t(x['data']);
    if (!d.startsWith(mes) || d.length < 10 || _t(x['saida']).isEmpty) continue;
    por.putIfAbsent((_t(x['pessoa']), d.substring(0, 10)), () => []).add(minutosDoPonto(x));
  }
  final r = <String, HorasDaPessoa>{};
  for (final MapEntry(key: (pessoa, dia), value: l) in por.entries) {
    var total = l.fold(0, (s, m) => s + m);
    if (l.length == 1 && total > 6 * 60) total -= jor.almoco;
    final h = r.putIfAbsent(pessoa, () => HorasDaPessoa(pessoa));
    final semana = DateTime.parse('${dia}T00:00:00Z').weekday;
    if (semana == DateTime.sunday) {
      h.domingo += total;
      if (total > 0) h.dias[dia] = total;
      continue;
    }
    final passou = total - (semana == DateTime.saturday ? jor.sabado : jor.semana);
    if (passou <= toleranciaPonto) continue;
    h.extras += passou;
    h.dias[dia] = passou;
  }
  return r;
}

/// "8h30 a mais · 5h00 no domingo", ou vazio.
String textoExtras(HorasDaPessoa? h) => h == null
    ? ''
    : [if (h.extras > 0) '${horasEMinutos(h.extras)} a mais', if (h.domingo > 0) '${horasEMinutos(h.domingo)} no domingo'].join(' · ');

/// Parte das horas a mais no texto do ponto.
String resumoExtras(String mes) {
  final h = horasExtras(mes), l = [for (final n in h.keys.toList()..sort()) if (textoExtras(h[n]).isNotEmpty) '$n: ${textoExtras(h[n])}'];
  return l.isEmpty ? '' : '\n\n*Horas a mais (conferir feriado e folga)*\n${l.join('\n')}';
}
