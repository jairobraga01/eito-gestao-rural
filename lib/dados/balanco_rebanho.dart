// Balanço do rebanho num período: quantos havia no início, quantos entraram
// (nascimentos e compras), quantos saíram (vendas, mortes e outras) e quantos
// ficaram, por sexo e faixa de idade (as colunas da declaração de rebanho).
// A mudança de faixa por idade fecha a conta. No fim, compara com o saldo
// do órgão de defesa digitado e com as últimas contagens dos piquetes.
import 'db.dart';
import 'indicadores.dart' show colunasSidago, faixaSidago, saldoSidago;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

class LinhaBalanco {
  LinhaBalanco(this.coluna);
  final String coluna;
  int inicial = 0, nascimentos = 0, compras = 0, outrasEntradas = 0, vendas = 0, mortes = 0, outras = 0, finalCalc = 0;

  /// Diferença explicada pela idade (o animal passou para a faixa seguinte).
  int get mudancaFaixa => finalCalc - inicial - nascimentos - compras - outrasEntradas + vendas + mortes + outras;
}

class BalancoRebanho {
  BalancoRebanho(this.de, this.ate);
  final String de, ate;
  final linhas = {for (final c in colunasSidago) c: LinhaBalanco(c)};
  int semData = 0;

  int soma(int Function(LinhaBalanco) f) => linhas.values.fold(0, (s, l) => s + f(l));
}

/// Data em que o animal entrou no rebanho desta propriedade (nascimento ou compra).
String? entradaDoAnimal(Reg a) {
  final e = Db.registro('entradas', a['entrada_id']);
  if (e != null && _dia(e['data']).length == 10) return _dia(e['data']);
  final n = _dia(a['nascimento']);
  if (n.length == 10) return n;
  final c = _dia(a['criado_em']);
  return c.length == 10 ? c : null;
}

String? _saidaDoAnimal(Reg a) {
  final s = Db.registro('saidas', a['saida_id']);
  if (s != null && _dia(s['data']).length == 10) return _dia(s['data']);
  return null;
}

/// Mudança de um animal entre fazendas da mesma conta.
typedef MudancaFazenda = ({String data, int? de, int? para});

/// Transferências internas de cada animal, da mais antiga para a mais nova.
Map<int, List<MudancaFazenda>> mudancasDeFazenda() {
  final internas = [for (final s in Db.registros('saidas')) if (s['interna_para'] != null) s]
    ..sort((a, b) => _dia(a['data']).compareTo(_dia(b['data'])) != 0
        ? _dia(a['data']).compareTo(_dia(b['data']))
        : (_int(a['id']) ?? 0).compareTo(_int(b['id']) ?? 0));
  final r = <int, List<MudancaFazenda>>{};
  for (final s in internas) {
    final para = _int(s['interna_para']);
    var ids = [for (final x in (s['animal_ids'] as List?) ?? const []) ?_int(x)];
    if (ids.isEmpty) {
      // Transferências antigas só guardavam os brincos.
      final brincos = {for (final b in '${s['brincos'] ?? ''}'.split(',')) if (b.trim().isNotEmpty) Db.codigoBrinco(b)};
      ids = [
        for (final a in Db.registros('animais'))
          if (_int(a['propriedade_id']) == para && brincos.contains(Db.codigoBrinco('${a['brinco'] ?? ''}'))) _int(a['id'])!,
      ];
    }
    for (final id in ids) {
      r.putIfAbsent(id, () => []).add((data: _dia(s['data']), de: _int(s['propriedade_id']), para: para));
    }
  }
  return r;
}

/// Fazenda em que o animal estava no fim do dia [dia].
int? fazendaNoDia(Reg a, List<MudancaFazenda>? mudancas, String dia) {
  if (mudancas == null || mudancas.isEmpty) return _int(a['propriedade_id']);
  var f = mudancas.first.de;
  for (final m in mudancas) {
    if (m.data.compareTo(dia) <= 0) f = m.para;
  }
  return f;
}

/// Média de cabeças do ano na fazenda aberta, do jeito do ITR: soma do gado no
/// fim de cada mês dividida por 12, de qualquer idade (IN SRF 256/2002, art. 25).
/// Nos meses que ainda não chegaram vale o rebanho de [hoje].
double mediaCabecasAno(int ano, String hoje) {
  final fins = [
    for (var m = 1; m <= 12; m++) DateTime(ano, m + 1, 0).toIso8601String().substring(0, 10),
  ].map((d) => d.compareTo(hoje) > 0 ? hoje : d).toList();
  var soma = 0;
  final mudancas = mudancasDeFazenda();
  for (final a in Db.registros('animais')) {
    final dele = mudancas[_int(a['id'])];
    if (dele == null && _int(a['propriedade_id']) != Db.pid) continue;
    final ent = entradaDoAnimal(a), saida = _saidaDoAnimal(a);
    if (a['status'] != 'Ativo' && saida == null) continue;
    soma += fins.where((d) => fazendaNoDia(a, dele, d) == Db.pid && (ent == null || ent.compareTo(d) <= 0) && (saida == null || saida.compareTo(d) > 0)).length;
  }
  return soma / 12;
}

/// Períodos do animal na fazenda aberta: chegou nascendo, comprado ou
/// transferido; saiu vendido, morto ou transferido.
List<({String de, String? ate, bool transferidoPara, bool transferidoDe})> _estadias(
    String entrada, String? saida, List<MudancaFazenda>? mudancas) {
  final r = <({String de, String? ate, bool transferidoPara, bool transferidoDe})>[];
  void fecha(String de, String? ate, bool para, bool saiu) {
    if (ate == null || de.compareTo(ate) <= 0) r.add((de: de, ate: ate, transferidoPara: para, transferidoDe: saiu));
  }

  final l = mudancas ?? const <MudancaFazenda>[];
  var desde = l.isEmpty || l.first.de == Db.pid ? entrada : null;
  var veio = false;
  for (final m in l) {
    if (m.de == Db.pid && desde != null) {
      fecha(desde, m.data, veio, true);
      desde = null;
    }
    if (m.para == Db.pid) {
      desde = m.data;
      veio = true;
    }
  }
  if (desde != null) fecha(desde, saida, veio, false);
  return r;
}

BalancoRebanho balancoRebanho(String de, String ate) {
  final b = BalancoRebanho(de, ate);
  final mudancas = mudancasDeFazenda();
  for (final a in Db.registros('animais')) {
    final dele = mudancas[_int(a['id'])];
    if (dele == null && _int(a['propriedade_id']) != Db.pid) continue;
    final ent = entradaDoAnimal(a);
    if (ent == null) {
      b.semData++;
      continue;
    }
    final saida = _saidaDoAnimal(a);
    final saiu = a['status'] != 'Ativo';
    // Saiu sem data de saída: não dá para pôr no tempo.
    if (saiu && saida == null) {
      b.semData++;
      continue;
    }
    for (final t in _estadias(ent, saida, dele)) {
      if (t.de.compareTo(de) < 0 && (t.ate == null || t.ate!.compareTo(de) >= 0)) b.linhas[faixaSidago(a, de)]!.inicial++;
      if (t.de.compareTo(de) >= 0 && t.de.compareTo(ate) <= 0) {
        final l = b.linhas[faixaSidago(a, t.de)]!;
        final tipo = Db.registro('entradas', a['entrada_id'])?['tipo'];
        if (t.transferidoPara || (a['entrada_id'] != null && tipo != 'Compra')) {
          l.outrasEntradas++;
        } else {
          a['entrada_id'] != null ? l.compras++ : l.nascimentos++;
        }
      }
      if (t.ate != null && t.ate!.compareTo(de) >= 0 && t.ate!.compareTo(ate) <= 0) {
        final l = b.linhas[faixaSidago(a, t.ate!)]!;
        final tipo = t.transferidoDe ? 'Transferência' : Db.registro('saidas', a['saida_id'])?['tipo'];
        if (tipo == 'Venda') {
          l.vendas++;
        } else if (tipo == 'Morte') {
          l.mortes++;
        } else {
          l.outras++;
        }
      }
      if (t.de.compareTo(ate) <= 0 && (t.ate == null || t.ate!.compareTo(ate) > 0)) b.linhas[faixaSidago(a, ate)]!.finalCalc++;
    }
  }
  return b;
}

/// Conferência: saldo do órgão de defesa digitado (null se não houver) e contagens dos piquetes.
class Conferencia {
  Conferencia(this.saldoOrgao, this.contadoPiquetes, this.esperadoPiquetes, this.piquetesContados);
  final Map<String, int>? saldoOrgao;
  final int contadoPiquetes, esperadoPiquetes, piquetesContados;
}

/// Última contagem de cada piquete nos últimos [dias] dias, comparada com o que o app espera.
Conferencia conferenciaRebanho(String hoje, {int dias = 30}) {
  final limite = DateTime.parse(hoje).subtract(Duration(days: dias));
  final ultimas = <int?, Reg>{};
  for (final c in Db.registros('contagens')) {
    if (_int(c['propriedade_id']) != Db.pid || c['piquete_id'] == null) continue;
    final d = DateTime.tryParse(_dia(c['data']));
    if (d == null || d.isBefore(limite)) continue;
    final atual = ultimas[_int(c['piquete_id'])];
    if (atual == null || _dia(c['data']).compareTo(_dia(atual['data'])) > 0) ultimas[_int(c['piquete_id'])] = c;
  }
  var contado = 0, esperado = 0;
  for (final c in ultimas.values) {
    contado += _int(c['contado']) ?? 0;
    esperado += _int(c['esperado']) ?? 0;
  }
  return Conferencia(saldoSidago(), contado, esperado, ultimas.length);
}
