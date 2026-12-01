// Romaneio de abate: o resultado que o frigorífico devolve (peso de carcaça,
// acabamento, preço e descontos) lançado sobre uma venda. Dá o rendimento de
// carcaça real da fazenda, que pode substituir o rendimento padrão da
// projeção de abate e do "vender ou esperar".
//
// Tabela abates: {saida_id, data, frigorifico, preco_arroba, descontos,
//   bonus, itens: [{animal_id, peso_vivo, carcaca, acabamento}]}
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

const acabamentos = ['1 - Magra', '2 - Escassa', '3 - Mediana', '4 - Uniforme', '5 - Excessiva'];

/// Último peso do animal até a data (inclusive).
double? pesoVivoAte(int animalId, String data) {
  Reg? u;
  for (final p in Db.registros('pesagens')) {
    if (_int(p['animal_id']) != animalId || p['peso'] is! num) continue;
    final d = _dia(p['data']);
    if (d.compareTo(data) > 0) continue;
    if (u == null || d.compareTo(_dia(u['data'])) > 0) u = p;
  }
  return _num(u?['peso']);
}

/// Vendas da propriedade aberta que ainda podem receber romaneio.
List<Reg> vendasParaRomaneio() => [
      for (final s in Db.registros('saidas'))
        if (_int(s['propriedade_id']) == Db.pid && s['tipo'] == 'Venda') s,
    ]..sort((a, b) => _dia(b['data']).compareTo(_dia(a['data'])));

Reg? romaneioDaVenda(int saidaId) =>
    Db.registros('abates').where((r) => _int(r['saida_id']) == saidaId).firstOrNull;

/// Itens iniciais para lançar o romaneio de uma venda (peso vivo pela última pesagem).
List<Reg> itensDaVenda(Reg saida) {
  final data = _dia(saida['data']);
  return [
    for (final a in Db.registros('animais'))
      if (_int(a['saida_id']) == _int(saida['id']))
        {'animal_id': _int(a['id']), 'brinco': a['brinco'], 'peso_vivo': pesoVivoAte(_int(a['id'])!, data)},
  ]..sort((x, y) => _t(x['brinco']).compareTo(_t(y['brinco'])));
}

class ResultadoAbate {
  ResultadoAbate(this.romaneio);
  final Reg romaneio;

  List<Reg> get itens => [
        for (final i in (romaneio['itens'] as List?) ?? const [])
          if (i is Map) Map<String, Object?>.from(i),
      ];

  int get cabecas => itens.isNotEmpty ? itens.length : (_int(romaneio['cabecas']) ?? 0);

  /// Peso de carcaça total: soma dos itens ou o total informado.
  double get carcaca {
    final s = itens.fold(0.0, (t, i) => t + (_num(i['carcaca']) ?? 0));
    return s > 0 ? s : (_num(romaneio['carcaca_total']) ?? 0);
  }

  /// Peso vivo dos animais com carcaça e peso vivo.
  double get pesoVivo {
    final s = itens.where((i) => _num(i['carcaca']) != null).fold(0.0, (t, i) => t + (_num(i['peso_vivo']) ?? 0));
    return s > 0 ? s : (_num(romaneio['peso_vivo_total']) ?? 0);
  }

  /// Rendimento de carcaça (0 a 1), só com os animais que têm os dois pesos.
  double? get rendimento {
    var c = 0.0, v = 0.0;
    for (final i in itens) {
      final ci = _num(i['carcaca']), vi = _num(i['peso_vivo']);
      if (ci == null || vi == null || vi <= 0) continue;
      c += ci;
      v += vi;
    }
    if (v > 0) return c / v;
    final ct = _num(romaneio['carcaca_total']), vt = _num(romaneio['peso_vivo_total']);
    return ct != null && vt != null && vt > 0 ? ct / vt : null;
  }

  double get arrobas => carcaca / 15;

  /// Valor bruto pelo preço da arroba, mais bônus, menos descontos.
  double? get valor {
    final p = _num(romaneio['preco_arroba']);
    if (p == null) return null;
    return arrobas * p + (_num(romaneio['bonus']) ?? 0) - (_num(romaneio['descontos']) ?? 0);
  }

  Map<String, int> get porAcabamento {
    final r = <String, int>{};
    for (final i in itens) {
      final a = _t(i['acabamento']);
      if (a.isNotEmpty) r[a] = (r[a] ?? 0) + 1;
    }
    return r;
  }
}

/// Rendimento médio de todos os romaneios da propriedade (ponderado pelo peso vivo).
(double rendimento, int abates)? rendimentoMedio() {
  var c = 0.0, v = 0.0, n = 0;
  for (final r in Db.registros('abates')) {
    if (_int(r['propriedade_id']) != Db.pid) continue;
    final res = ResultadoAbate(r);
    final rd = res.rendimento;
    if (rd == null || res.pesoVivo <= 0) continue;
    c += rd * res.pesoVivo;
    v += res.pesoVivo;
    n++;
  }
  return v <= 0 ? null : (c / v, n);
}

Future<int> salvarRomaneio(Reg valores, {int? id}) async {
  final v = {...valores, 'propriedade_id': Db.pid};
  if (id == null) return Db.inserir('abates', v);
  await Db.atualizar('abates', id, v);
  return id;
}

/// Passa o rendimento real para a projeção de abate (config/abate).
Future<void> usarRendimentoNaProjecao(double rendimento) async {
  final c = Db.registro('config', 'abate') ?? const {};
  await Db.salvarConfig('abate', {
    for (final e in c.entries)
      if (e.key != 'id') e.key: e.value,
    'rendimento': double.parse((rendimento * 100).toStringAsFixed(1)),
  });
}
