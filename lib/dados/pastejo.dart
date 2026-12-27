// Mapa de pastejo da temporada: para cada piquete, quantos dias de cada mês
// ele ficou ocupado (pelas entradas e saídas de animais lançadas em
// Pastagem) e a sugestão do próximo piquete para o lote que precisa sair.
import 'db.dart';
import 'mapa.dart' show Rodizio, SituacaoPasto, lotacaoPiquetes, rodizio;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _dois(int n) => n.toString().padLeft(2, '0');

/// Os [quantos] meses até o de [hoje] (yyyy-mm), do mais antigo ao atual.
List<String> mesesAte(String hoje, {int quantos = 12}) {
  final h = DateTime.parse(hoje);
  return [
    for (var i = quantos - 1; i >= 0; i--) '${DateTime(h.year, h.month - i).year}-${_dois(DateTime(h.year, h.month - i).month)}',
  ];
}

/// Períodos de ocupação (início, fim) de um piquete pelas entradas e saídas.
List<(String, String)> ocupacoes(int piqueteId, String hoje) {
  final (fechados, aberto) = _periodos(piqueteId);
  return [...fechados, if (aberto != null) (aberto, hoje)];
}

/// Desde quando o piquete está ocupado sem ter ficado vazio, ou null.
String? ocupadoDesde(int piqueteId) => _periodos(piqueteId).$2;

(List<(String, String)>, String?) _periodos(int piqueteId) {
  // Saída de parte do gado não libera o piquete: o período só fecha quando o
  // saldo de cabeças chega a zero, na vedação ou numa saída sem quantidade.
  int? cab(Object? q) => int.tryParse(RegExp(r'\d+').firstMatch('${q ?? ''}')?.group(0) ?? '');
  final ev = [
    for (final p in Db.registros('pastagens'))
      if (_int(p['piquete_id']) == piqueteId && _dia(p['data']).length == 10)
        (_dia(p['data']), p['tipo'], cab(p['quantidade'])),
  ].where((e) => e.$2 == 'Entrada de animais' || e.$2 == 'Saída de animais' || e.$2 == 'Vedação (descanso)').toList()
    ..sort((a, b) => a.$1.compareTo(b.$1));
  final r = <(String, String)>[];
  String? aberto;
  var saldo = 0;
  var semConta = false; // alguma entrada sem quantidade: não dá para contar
  for (final (d, tipo, q) in ev) {
    if (tipo == 'Entrada de animais') {
      aberto ??= d;
      if (q == null) semConta = true;
      saldo += q ?? 0;
      continue;
    }
    if (aberto == null) continue;
    if (tipo == 'Saída de animais' && q != null && !semConta) {
      saldo -= q;
      if (saldo > 0) continue;
    }
    r.add((aberto, d));
    aberto = null;
    saldo = 0;
    semConta = false;
  }
  return (r, aberto);
}

/// Dias ocupados de cada mês (yyyy-mm → dias) do piquete.
Map<String, int> diasOcupadosPorMes(int piqueteId, String hoje, List<String> meses) {
  final r = {for (final m in meses) m: 0};
  for (final (ini, fim) in ocupacoes(piqueteId, hoje)) {
    // Conta da entrada até a véspera da saída (o dia da saída já é livre);
    // entrou e saiu no mesmo dia conta 1.
    var d = DateTime.parse(ini);
    final f = DateTime.parse(fim);
    var n = 0;
    do {
      final m = '${d.year}-${_dois(d.month)}';
      if (r.containsKey(m)) r[m] = r[m]! + 1;
      d = DateTime(d.year, d.month, d.day + 1);
      n++;
    } while (d.isBefore(f) && n < 4000);
  }
  return r;
}

int diasNoMes(String mes) {
  final a = int.parse(mes.substring(0, 4)), m = int.parse(mes.substring(5, 7));
  return DateTime(a, m + 1, 0).day;
}

class LinhaPastejo {
  LinhaPastejo(this.piquete, this.dias, this.ocupacaoPct);
  final Reg piquete;
  final Map<String, int> dias;

  /// Percentual dos dias da temporada em que ficou ocupado.
  final double ocupacaoPct;
}

List<LinhaPastejo> mapaPastejo(String hoje, {int meses = 12}) {
  final ms = mesesAte(hoje, quantos: meses);
  final total = ms.fold(0, (s, m) => s + diasNoMes(m));
  return [
    for (final q in Db.registros('piquetes'))
      if (_int(q['propriedade_id']) == Db.pid)
        () {
          final d = diasOcupadosPorMes(_int(q['id'])!, hoje, ms);
          return LinhaPastejo(q, d, total == 0 ? 0 : d.values.fold(0, (s, v) => s + v) / total);
        }(),
  ]..sort((a, b) => _t(a.piquete['nome']).compareTo(_t(b.piquete['nome'])));
}

/// Para cada piquete que precisa trocar, os piquetes prontos que cabem o lote
/// (pela capacidade, quando cadastrada), do mais descansado para o menos.
List<(Rodizio sair, List<Rodizio> opcoes)> sugestoesTroca(String hoje) {
  final rs = rodizio(hoje);
  final lot = lotacaoPiquetes();
  final prontos = rs.where((r) => r.situacao == SituacaoPasto.pronto || r.situacao == SituacaoPasto.semHistorico).toList()
    ..sort((a, b) => (b.dias ?? 0).compareTo(a.dias ?? 0));
  return [
    for (final r in rs.where((r) => r.situacao == SituacaoPasto.trocar))
      (
        r,
        [
          for (final p in prontos)
            if (() {
              final l = lot[_int(p.piquete['id'])];
              final ua = lot[_int(r.piquete['id'])]?.ua ?? 0;
              final cap = l?.capacidade, area = l?.area;
              return cap == null || area == null || cap * area >= ua;
            }())
              p,
        ].take(3).toList(),
      ),
  ];
}
