// Contas extras da venda: quebra de peso da viagem, arroba comparada com a
// cotação do dia e resumo das vendas por finalidade (abate ou recria).

import 'db.dart';
import 'proteinado.dart' show cotacoes;

/// Quebra de peso: o peso da fazenda (soma das últimas pesagens dos animais)
/// contra o peso da balança na venda. null se faltar pesagem em algum animal.
({double fazenda, double pct})? quebraDePeso(List<Reg> animais, num? balanca) {
  if (animais.isEmpty || balanca == null || balanca <= 0) return null;
  var soma = 0.0;
  for (final a in animais) {
    final p = a['ultimo_peso'];
    if (p is! num || p <= 0) return null;
    soma += p;
  }
  return (fazenda: soma, pct: (soma - balanca) / soma * 100);
}

/// Cotação da arroba lançada para a data (a mais recente até 10 dias antes).
Reg? cotacaoDaData(String? data) {
  final d = DateTime.tryParse('${data ?? ''}');
  if (d == null) return null;
  for (final c in cotacoes()) {
    final cd = DateTime.tryParse('${c['data'] ?? ''}');
    final v = c['valor'];
    if (cd == null || v is! num || v <= 0 || cd.isAfter(d)) continue;
    return d.difference(cd).inDays <= 10 ? c : null;
  }
  return null;
}

/// Quanto a arroba vendida ficou acima (+) ou abaixo (−) da cotação, em %.
double? difCotacaoPct(num? precoArroba, Reg? cotacao) {
  final c = cotacao?['valor'];
  if (precoArroba == null || precoArroba <= 0 || c is! num || c <= 0) return null;
  return (precoArroba - c) / c * 100;
}

class ResumoFinalidade {
  ResumoFinalidade(this.finalidade);

  /// 'Abate', 'Recria' ou '' (venda sem finalidade marcada).
  final String finalidade;
  int vendas = 0, cabecas = 0;
  double valor = 0, peso = 0, cabecasComPeso = 0;
  double _arrobas = 0, _valorArroba = 0;

  double? get pesoMedio => cabecasComPeso <= 0 ? null : peso / cabecasComPeso;

  /// Preço médio da arroba (ponderado pelas arrobas), só das vendas por arroba.
  double? get precoArroba => _arrobas <= 0 ? null : _valorArroba / _arrobas;

  String get nome => switch (finalidade) { 'Abate' => 'Para abate', 'Recria' => 'Para recria', _ => 'Sem finalidade' };
}

/// Vendas do ano por finalidade (abate, recria e sem finalidade), nessa ordem.
List<ResumoFinalidade> resumoPorFinalidade(Iterable<Reg> vendas, int ano) {
  final r = <String, ResumoFinalidade>{};
  for (final v in vendas) {
    if (v['tipo'] != 'Venda' || !'${v['data'] ?? ''}'.startsWith('$ano')) continue;
    final f = '${v['finalidade'] ?? ''}';
    final x = r.putIfAbsent(f == 'Abate' || f == 'Recria' ? f : '', () => ResumoFinalidade(f == 'Abate' || f == 'Recria' ? f : ''));
    final n = (v['quantidade'] as num?)?.toInt() ?? 0;
    x.vendas++;
    x.cabecas += n;
    x.valor += (v['valor_total'] as num?)?.toDouble() ?? 0;
    final p = v['peso_total'];
    if (p is num && p > 0 && n > 0) {
      x.peso += p;
      x.cabecasComPeso += n;
    }
    final a = v['arrobas'], preco = v['preco'];
    if (v['por_arroba'] == true && a is num && a > 0 && preco is num) {
      x._arrobas += a;
      x._valorArroba += a * preco;
    }
  }
  return [for (final k in ['Abate', 'Recria', '']) ?r[k]];
}
