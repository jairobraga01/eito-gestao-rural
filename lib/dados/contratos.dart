// Contratos da fazenda: pastoreio (gado de terceiros no seu pasto, ou o seu
// em pasto alheio, cobrado por cabeça por mês), arrendamento (valor mensal
// com reajuste anual) e parceria (divisão das arrobas ganhas ou dos
// bezerros). As cobranças do mês viram contas a receber ou a pagar, sem
// repetir (origem "contrato:<id>:<aaaa-mm>").
//
// contratos: {tipo, papel ('recebo'|'pago'), parte, inicio, fim, valor_mensal,
//   preco_cab_mes, cabecas, movimentos: [{data, cabecas}], reajuste_pct,
//   percentual, base_parceria ('arrobas'|'bezerros'), dia_vencimento, obs}
import 'db.dart';
import 'financeiro.dart' show salvarConta;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _dois(int n) => n.toString().padLeft(2, '0');

const tiposContrato = ['Pastoreio', 'Arrendamento', 'Parceria'];

List<Reg> contratos({bool soVigentes = false, String? hoje}) => [
      for (final c in Db.registros('contratos'))
        if (_int(c['propriedade_id']) == Db.pid && (!soVigentes || vigente(c, hoje!))) c,
    ]..sort((a, b) => _t(b['inicio']).compareTo(_t(a['inicio'])));

bool vigente(Reg c, String data) {
  final ini = _dia(c['inicio']), fim = _dia(c['fim']);
  if (ini.length == 10 && ini.compareTo(data) > 0) return false;
  if (fim.length == 10 && fim.compareTo(data) < 0) return false;
  return true;
}

bool recebo(Reg c) => c['papel'] != 'pago';

/// Cabeças no pastoreio no dia [data] (o último movimento até a data, ou as iniciais).
int cabecasEm(Reg c, String data) {
  var n = _int(c['cabecas']) ?? 0;
  var ultima = '';
  for (final m in (c['movimentos'] as List?) ?? const []) {
    if (m is! Map) continue;
    final d = _dia(m['data']);
    if (d.compareTo(data) <= 0 && d.compareTo(ultima) >= 0) {
      ultima = d;
      n = _int(m['cabecas']) ?? n;
    }
  }
  return n;
}

/// Anos completos desde o início (para o reajuste do arrendamento).
int _anosDesde(String inicio, String data) {
  final a = DateTime.parse(inicio), b = DateTime.parse(data);
  var anos = b.year - a.year;
  if (b.month < a.month || (b.month == a.month && b.day < a.day)) anos--;
  return anos < 0 ? 0 : anos;
}

/// Valor do mês [mes] (yyyy-mm). Pastoreio: cabeças no dia 1º × preço por cabeça.
/// O primeiro e o último mês valem só os dias do contrato.
/// Arrendamento: valor mensal com o reajuste de cada ano completo. Parceria: 0 (acerto no fim).
double valorDoMes(Reg c, String mes) {
  final parte = _parteDoMes(c, mes), cheio = _valorCheio(c, mes);
  return parte == 1 ? cheio : double.parse((cheio * parte).toStringAsFixed(2));
}

/// Quanto do mês está dentro do contrato (de 0 a 1).
double _parteDoMes(Reg c, String mes) {
  final ano = int.parse(mes.substring(0, 4)), m = int.parse(mes.substring(5, 7));
  final dias = DateTime(ano, m + 1, 0).day;
  final ini = _dia(c['inicio']), fim = _dia(c['fim']);
  final de = ini.length == 10 && ini.startsWith(mes) ? int.parse(ini.substring(8)) : 1;
  final ate = fim.length == 10 && fim.startsWith(mes) ? int.parse(fim.substring(8)) : dias;
  return ate < de ? 0 : (ate - de + 1) / dias;
}

double _valorCheio(Reg c, String mes) {
  final dia1 = '$mes-01';
  switch (c['tipo']) {
    case 'Pastoreio':
      return cabecasEm(c, dia1) * (_num(c['preco_cab_mes']) ?? 0);
    case 'Arrendamento':
      final v = _num(c['valor_mensal']) ?? 0;
      final ini = _dia(c['inicio']);
      if (ini.length != 10) return v;
      final r = (_num(c['reajuste_pct']) ?? 0) / 100;
      var total = v;
      for (var i = 0; i < _anosDesde(ini, dia1); i++) {
        total *= 1 + r;
      }
      return double.parse(total.toStringAsFixed(2));
  }
  return 0;
}

String _origem(Reg c, String mes) => 'contrato:${c['id']}:$mes';

bool cobrancaLancada(Reg c, String mes) =>
    Db.registros('contas').any((x) => _t(x['origem']) == _origem(c, mes));

/// Lança a cobrança do mês como conta a receber/pagar (se ainda não lançada).
Future<bool> lancarCobranca(Reg c, String mes) async {
  if (cobrancaLancada(c, mes)) return false;
  final v = valorDoMes(c, mes);
  if (v <= 0) return false;
  final dia = (_int(c['dia_vencimento']) ?? 10).clamp(1, 28).toInt();
  final receb = recebo(c);
  // Contrato que começou depois do dia do vencimento: o primeiro vence no mês seguinte.
  final ini = _dia(c['inicio']);
  var vence = '$mes-${_dois(dia)}';
  if (ini.length == 10 && vence.compareTo(ini) < 0) {
    final d = DateTime(int.parse(mes.substring(0, 4)), int.parse(mes.substring(5, 7)) + 1, dia);
    vence = '${d.year}-${_dois(d.month)}-${_dois(d.day)}';
  }
  await salvarConta({
    'tipo': receb ? 'Receita' : 'Despesa',
    'categoria': receb ? (c['tipo'] == 'Arrendamento' ? 'Arrendamento recebido' : 'Outra receita') : 'Arrendamento pago',
    'descricao': '${c['tipo']} · ${c['parte'] ?? ''} · ${mes.substring(5)}/${mes.substring(0, 4)}',
    'participante': c['parte'],
    'valor': v,
    'vencimento': vence,
    'tipo_doc': 4,
    'origem': _origem(c, mes),
  });
  return true;
}

/// Meses do contrato até [hoje] ainda sem cobrança lançada.
List<String> mesesPendentes(Reg c, String hoje) {
  if (c['tipo'] == 'Parceria') return const [];
  final ini = _dia(c['inicio']);
  if (ini.length != 10) return const [];
  final r = <String>[];
  var d = DateTime(int.parse(ini.substring(0, 4)), int.parse(ini.substring(5, 7)));
  final h = DateTime.parse(hoje);
  final fim = _dia(c['fim']);
  while (!DateTime(d.year, d.month).isAfter(DateTime(h.year, h.month))) {
    final mes = '${d.year}-${_dois(d.month)}';
    if (fim.length == 10 && '$mes-01'.compareTo(fim) > 0) break;
    if (!cobrancaLancada(c, mes) && valorDoMes(c, mes) > 0) r.add(mes);
    d = DateTime(d.year, d.month + 1);
  }
  return r;
}

/// Acerto da parceria: [percentual] é a minha parte (%) do resultado
/// (arrobas ganhas ou bezerros nascidos); o resto é do parceiro.
({double minha, double dele}) acertoParceria(Reg c, double resultado) {
  final p = (_num(c['percentual']) ?? 50) / 100;
  return (minha: resultado * p, dele: resultado * (1 - p));
}

Future<int> salvarContrato(Reg v, {int? id}) async {
  final dados = {...v, 'propriedade_id': Db.pid};
  if (id == null) return Db.inserir('contratos', dados);
  await Db.atualizar('contratos', id, dados);
  return id;
}

Future<void> moverCabecas(Reg c, String data, int cabecas) => Db.atualizar('contratos', _int(c['id'])!, {
      'movimentos': [
        for (final m in (c['movimentos'] as List?) ?? const [])
          if (m is Map) Map<String, Object?>.from(m),
        {'data': data, 'cabecas': cabecas},
      ],
    });
