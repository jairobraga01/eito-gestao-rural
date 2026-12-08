// Exame andrológico dos touros: resultado lançado pelo veterinário (apto,
// apto com restrição, inapto), circunferência escrotal e sêmen. Avisa os
// touros sem exame válido antes da estação de monta e mostra quantas fêmeas
// há para cada touro apto. Validade padrão de 12 meses (ajustável).
//
// exames_androl: {animal_id, data, resultado, ce_cm, motilidade, vigor, defeitos_pct, veterinario, obs}
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _dois(int n) => n.toString().padLeft(2, '0');

const resultadosAndrologico = ['Apto', 'Apto com restrição', 'Inapto', 'Questionável (repetir)'];

int validadeMesesAndrologico() => _int(Db.registro('config', 'andrologico')?['validade_meses']) ?? 12;

String _maisMeses(String iso, int meses) {
  final d = DateTime.parse(iso);
  // Sem transbordar no fim do mês (30/06 + 8 meses = 28/02, não 02/03).
  final ultimo = DateTime(d.year, d.month + meses + 1, 0).day;
  final r = DateTime(d.year, d.month + meses, d.day > ultimo ? ultimo : d.day);
  return '${r.year}-${_dois(r.month)}-${_dois(r.day)}';
}

/// Touros da propriedade: categoria Touro, ou machos com exame lançado.
List<Reg> touros() {
  final comExame = {for (final e in Db.registros('exames_androl')) _int(e['animal_id'])};
  return [
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == Db.pid && a['status'] == 'Ativo' && a['sexo'] == 'M' &&
          (a['categoria'] == 'Touro' || comExame.contains(_int(a['id']))))
        a,
  ]..sort((x, y) => Db.compararBrinco(x['brinco'], y['brinco']));
}

List<Reg> examesDo(int animalId) => [
      for (final e in Db.registros('exames_androl'))
        if (_int(e['animal_id']) == animalId) e,
    ]..sort((a, b) => _dia(b['data']).compareTo(_dia(a['data'])));

class SituacaoTouro {
  SituacaoTouro(this.touro, this.ultimo, this.validoAte);
  final Reg touro;
  final Reg? ultimo;
  final String? validoAte;

  bool aptoEm(String data) =>
      ultimo != null &&
      (ultimo!['resultado'] == 'Apto' || ultimo!['resultado'] == 'Apto com restrição') &&
      validoAte != null &&
      validoAte!.compareTo(data) >= 0;
}

List<SituacaoTouro> situacaoTouros() {
  final meses = validadeMesesAndrologico();
  return [
    for (final t in touros())
      () {
        final e = examesDo(_int(t['id'])!).firstOrNull;
        return SituacaoTouro(t, e, e == null || _dia(e['data']).length != 10 ? null : _maisMeses(_dia(e['data']), meses));
      }(),
  ];
}

/// Próxima estação de monta (em andamento ou que começa nos próximos 90 dias).
Reg? proximaEstacao(String hoje) {
  Reg? r;
  for (final e in Db.registros('estacoes')) {
    if (_int(e['propriedade_id']) != Db.pid) continue;
    final ini = _dia(e['inicio']), fim = _dia(e['fim']);
    if (ini.length != 10) continue;
    if (fim.length == 10 && fim.compareTo(hoje) < 0) continue;
    final d = DateTime.parse(ini).difference(DateTime.parse(hoje)).inDays;
    if (d > 90) continue;
    if (r == null || ini.compareTo(_dia(r['inicio'])) < 0) r = e;
  }
  return r;
}

/// Fêmeas em idade de reprodução (vacas e novilhas com 18 meses ou mais).
int femeasParaMonta(String data) {
  var n = 0;
  final h = DateTime.parse(data);
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid || a['status'] != 'Ativo' || a['sexo'] != 'F') continue;
    if (a['categoria'] == 'Vaca') {
      n++;
      continue;
    }
    final nasc = DateTime.tryParse(_dia(a['nascimento']));
    if (nasc != null && (h.year - nasc.year) * 12 + h.month - nasc.month >= 18) n++;
  }
  return n;
}

Future<int> lancarAndrologico(int animalId, Reg v) => Db.inserir('exames_androl', {...v, 'animal_id': animalId});
