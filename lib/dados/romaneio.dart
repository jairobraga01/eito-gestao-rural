// Romaneio do frigorífico: o resultado que o frigorífico devolve (peso de carcaça,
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

/// Pesagem mais antiga que vale como peso vivo do abate (dias antes da venda).
const diasPesagemAbate = 45;

/// Pesagem usada como peso vivo: a última até a data (inclusive) e no máximo
/// [diasPesagemAbate] dias antes. Pesagem antiga daria rendimento de carcaça irreal.
Reg? pesagemAte(int animalId, String data) {
  final limite = DateTime.parse(data).subtract(const Duration(days: diasPesagemAbate)).toIso8601String().substring(0, 10);
  Reg? u;
  for (final p in Db.registros('pesagens')) {
    if (_int(p['animal_id']) != animalId || p['peso'] is! num) continue;
    final d = _dia(p['data']);
    if (d.compareTo(data) > 0 || d.compareTo(limite) < 0) continue;
    if (u == null || d.compareTo(_dia(u['data'])) > 0) u = p;
  }
  return u;
}

/// Último peso do animal até a data (inclusive), sem pesagem antiga.
double? pesoVivoAte(int animalId, String data) => _num(pesagemAte(animalId, data)?['peso']);

/// Rendimento de carcaça aceitável para levar à projeção.
bool rendimentoPlausivel(double r) => r >= 0.45 && r <= 0.65;

/// Vendas da propriedade aberta que ainda podem receber romaneio.
List<Reg> vendasParaRomaneio() => [
      for (final s in Db.registros('saidas'))
        if (_int(s['propriedade_id']) == Db.pid && s['tipo'] == 'Venda') s,
    ]..sort((a, b) => _dia(b['data']).compareTo(_dia(a['data'])));

Reg? romaneioDaVenda(int saidaId) =>
    Db.registros('abates').where((r) => _int(r['saida_id']) == saidaId).firstOrNull;

/// Itens iniciais para lançar o romaneio de uma venda. Peso vivo: o peso
/// médio da venda, quando lançado; senão a pesagem recente (com a data dela).
List<Reg> itensDaVenda(Reg saida) {
  final data = _dia(saida['data']);
  final qtd = _int(saida['quantidade']) ?? 0;
  final total = _num(saida['peso_total']);
  final medio = total != null && total > 0 && qtd > 0 ? double.parse((total / qtd).toStringAsFixed(1)) : null;
  return [
    for (final a in Db.registros('animais'))
      if (_int(a['saida_id']) == _int(saida['id']))
        () {
          final p = medio == null ? pesagemAte(_int(a['id'])!, data) : null;
          return <String, Object?>{
            'animal_id': _int(a['id']),
            'brinco': a['brinco'],
            'peso_vivo': medio ?? _num(p?['peso']),
            'peso_de': medio != null ? 'venda' : (p == null ? null : _dia(p['data'])),
          };
        }(),
  ]..sort((x, y) => Db.compararBrinco(x['brinco'], y['brinco']));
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
/// Recusa rendimento fora de 45 a 65% (peso vivo ou carcaça errados).
Future<void> usarRendimentoNaProjecao(double rendimento) async {
  if (!rendimentoPlausivel(rendimento)) {
    throw ArgumentError('Rendimento de ${(rendimento * 100).toStringAsFixed(1)}% fora do normal (45 a 65%): confira o peso vivo e a carcaça.');
  }
  final c = Db.registro('config', 'abate') ?? const {};
  await Db.salvarConfig('abate', {
    for (final e in c.entries)
      if (e.key != 'id') e.key: e.value,
    'rendimento': double.parse((rendimento * 100).toStringAsFixed(1)),
  });
}
