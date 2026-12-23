// Metas × realizado: o dono põe as metas da fazenda e o app compara com o
// que os lançamentos mostram, com farol verde (bateu), amarelo (perto, até
// 10% fora) e vermelho. Metas em config/metas.
import 'db.dart';
import 'gestao.dart' show contasPorLote;
import 'indicadores.dart' show indicadoresCria;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

int _dias(String de, String ate) {
  final a = DateTime.parse(de.substring(0, 10)), b = DateTime.parse(ate.substring(0, 10));
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// Indicador: chave, nome, unidade, se menor é melhor e casas decimais.
class IndicadorMeta {
  const IndicadorMeta(this.chave, this.nome, this.unidade, {this.menorMelhor = false, this.casas = 1, this.percentual = false});
  final String chave, nome, unidade;
  final bool menorMelhor, percentual;
  final int casas;
}

const indicadoresMeta = [
  IndicadorMeta('gmd', 'GMD do rebanho (últimos 120 dias)', 'kg/dia', casas: 3),
  IndicadorMeta('prenhez', 'Taxa de prenhez (diagnósticos do ano)', '%', percentual: true),
  IndicadorMeta('natalidade', 'Natalidade (ano passado)', '%', percentual: true),
  IndicadorMeta('desmame', 'Taxa de desmame (ano passado)', '%', percentual: true),
  IndicadorMeta('peso_desmama', 'Peso médio à desmama (ano passado)', 'kg'),
  IndicadorMeta('mortalidade', 'Mortalidade de bezerros (ano passado)', '%', menorMelhor: true, percentual: true),
  IndicadorMeta('custo_arroba', 'Custo por arroba produzida', 'R\$/@', menorMelhor: true, casas: 2),
  IndicadorMeta('vendas_cabecas', 'Cabeças vendidas no ano (até hoje)', 'cab.', casas: 0),
  IndicadorMeta('vendas_valor', 'Valor vendido no ano (até hoje)', 'R\$', casas: 0),
];

Reg metasSalvas() => Db.registro('config', 'metas') ?? const {};

Future<void> salvarMetas(Map<String, double?> metas) => Db.salvarConfig('metas', {
      for (final e in metas.entries)
        if (e.value != null) e.key: e.value,
    });

/// GMD médio dos animais ativos com duas pesagens nos últimos 120 dias.
double? gmdRecente(String hoje) {
  final desde = DateTime.parse(hoje).subtract(const Duration(days: 120));
  final de = '${desde.year}-${desde.month.toString().padLeft(2, '0')}-${desde.day.toString().padLeft(2, '0')}';
  final ativos = {
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == Db.pid && a['status'] == 'Ativo') _int(a['id']),
  };
  final por = <int, List<Reg>>{};
  for (final p in Db.registros('pesagens')) {
    final id = _int(p['animal_id']);
    final d = _dia(p['data']);
    if (!ativos.contains(id) || p['peso'] is! num || d.length != 10 || d.compareTo(de) < 0 || d.compareTo(hoje) > 0) continue;
    por.putIfAbsent(id!, () => []).add(p);
  }
  final g = <double>[];
  for (final l in por.values) {
    if (l.length < 2) continue;
    l.sort((a, b) => _dia(a['data']).compareTo(_dia(b['data'])));
    final dias = _dias(_dia(l.first['data']), _dia(l.last['data']));
    if (dias >= 14) g.add(((l.last['peso'] as num) - (l.first['peso'] as num)) / dias);
  }
  return g.isEmpty ? null : g.reduce((a, b) => a + b) / g.length;
}

/// Prenhez dos diagnósticos lançados no ano.
double? prenhezDoAno(int ano) {
  final ids = {
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == Db.pid) _int(a['id']),
  };
  var p = 0, v = 0;
  for (final r in Db.registros('reproducoes')) {
    if (!ids.contains(_int(r['femea_id']))) continue;
    final d = _dia(r['data_diagnostico'] ?? r['data']);
    if (!d.startsWith('$ano-')) continue;
    if (r['diagnostico'] == 'Prenhe') p++;
    if (r['diagnostico'] == 'Vazia') v++;
  }
  return p + v == 0 ? null : p / (p + v);
}

double? custoPorArroba() {
  var custo = 0.0, arrobas = 0.0;
  for (final c in contasPorLote()) {
    custo += c.custos + c.semen;
    arrobas += c.arrobasProduzidas;
  }
  return arrobas <= 0 ? null : custo / arrobas;
}

/// Valor realizado de cada indicador (null = sem dados).
Map<String, double?> realizado(String hoje) {
  final ano = int.parse(hoje.substring(0, 4));
  final cria = indicadoresCria(ano - 1);
  return {
    'gmd': gmdRecente(hoje),
    'prenhez': prenhezDoAno(ano),
    'natalidade': cria.natalidade,
    'desmame': cria.taxaDesmame,
    'peso_desmama': cria.pesoMedioDesmama,
    'mortalidade': cria.mortalidadeBezerros,
    'custo_arroba': custoPorArroba(),
    ..._vendasDoAno(ano),
  };
}

enum Farol { verde, amarelo, vermelho, semMeta, semDado }

/// Compara com a meta. Amarelo: até 10% pior que a meta.
Farol farol(IndicadorMeta i, double? meta, double? valor) {
  if (meta == null) return Farol.semMeta;
  if (valor == null) return Farol.semDado;
  final bateu = i.menorMelhor ? valor <= meta : valor >= meta;
  if (bateu) return Farol.verde;
  final perto = i.menorMelhor ? valor <= meta * 1.1 : valor >= meta * 0.9;
  return perto ? Farol.amarelo : Farol.vermelho;
}

double? metaDe(String chave) => _num(metasSalvas()[chave]);

/// Vendas do ano na propriedade: cabeças e valor (para a meta de vendas).
Map<String, double?> _vendasDoAno(int ano) {
  var cab = 0.0, valor = 0.0, n = 0;
  for (final s in Db.registros('saidas')) {
    if (_int(s['propriedade_id']) != Db.pid || s['tipo'] != 'Venda' || !_t(s['data']).startsWith('$ano')) continue;
    n++;
    cab += _num(s['quantidade']) ?? 0;
    valor += _num(s['valor_total']) ?? 0;
  }
  return {'vendas_cabecas': n == 0 ? null : cab, 'vendas_valor': n == 0 ? null : valor};
}
