// Aviso de preço alto: compara o preço de agora com o da última compra do mesmo
// produto. No estoque vale o preço do insumo; na despesa, a quantidade escrita
// na descrição ("Diesel 200 litros").
import '../util/util.dart' show br, moeda, semAcento;
import 'db.dart';
import 'estoque.dart' show unidadeInsumo;
import 'financeiro.dart' show contas;
import 'nota_compra.dart' show insumoParecido;
import 'proteinado.dart' show historicoPrecos, precoKgInsumo, variacaoPct;

class AvisoPreco {
  const AvisoPreco(this.unidade, this.antes, this.agora, this.data);
  final String unidade;
  final double antes, agora;

  /// Data da última compra.
  final String data;

  double get pct => variacaoPct(antes, agora)!;
  bool get subiu => pct >= 1;

  String get texto {
    final quando = 'na última compra, em ${br(data)}: ${moeda(antes)} por $unidade';
    if (pct.abs() < 1) return 'Mesmo preço de antes ($quando).';
    return '${subiu ? 'Subiu' : 'Baixou'} ${pct.abs().round()}%. Agora ${moeda(agora)} por $unidade; $quando.';
  }
}

const _unidades = {
  'l': 'litro', 'lt': 'litro', 'lts': 'litro', 'litro': 'litro', 'litros': 'litro', //
  'kg': 'kg', 'kgs': 'kg', 'quilo': 'kg', 'quilos': 'kg',
  't': 'tonelada', 'ton': 'tonelada', 'tonelada': 'tonelada', 'toneladas': 'tonelada',
  'sc': 'saco', 'saco': 'saco', 'sacos': 'saco', 'saca': 'saco', 'sacas': 'saco',
  'dose': 'dose', 'doses': 'dose', 'frasco': 'frasco', 'frascos': 'frasco',
  'un': 'unidade', 'unidade': 'unidade', 'unidades': 'unidade',
};
final _qtd = RegExp('(?<![\\d.,/])(\\d{1,3}(?:\\.\\d{3})+|\\d+)(?:,(\\d+))?\\s*(${_unidades.keys.join('|')})\\b');
const _vazias = {'de', 'do', 'da', 'com', 'para', 'por', 'em', 'compra', 'comprei', 'nota', 'pix', 'pago', 'cada', 'valor', 'despesa'};

/// "Diesel S10 200 litros" → 200, litro e as palavras do produto.
({double qtd, String unidade, Set<String> produto})? quantidadeNaDescricao(String descricao) {
  final t = semAcento(descricao).toLowerCase();
  final achados = _qtd.allMatches(t).toList();
  // "10 sacos de 25 kg": a compra é em sacos.
  final m = achados.where((x) => _unidades[x[3]] == 'saco').firstOrNull ?? achados.firstOrNull;
  if (m == null) return null;
  final qtd = double.parse('${m[1]!.replaceAll('.', '')}.${m[2] ?? '0'}');
  final produto = {
    for (final w in t.replaceAll(_qtd, ' ').split(RegExp('[^a-z0-9]+')))
      if (w.length >= 3 && !_vazias.contains(w) && !RegExp(r'^\d+$').hasMatch(w)) w,
  };
  return qtd <= 0 || produto.isEmpty ? null : (qtd: qtd, unidade: _unidades[m[3]]!, produto: produto);
}

/// Compara com a última despesa do mesmo produto e unidade. Null sem quantidade
/// na descrição ou sem compra anterior.
AvisoPreco? precoDaDespesa(String descricao, double? valor, String data, {int? ignorarId}) {
  final q = quantidadeNaDescricao(descricao);
  if (q == null || valor == null || valor <= 0) return null;
  AvisoPreco? ultimo;
  for (final c in contas()) {
    final v = c['valor'], dia = '${c['data_compra'] ?? c['vencimento'] ?? ''}';
    // Parcela não é o preço da compra.
    if (c['tipo'] == 'Receita' || c['id'] == ignorarId || c['serie'] != null || v is! num || v <= 0) continue;
    if (dia.length < 10 || dia.compareTo(data) > 0 || ultimo != null && dia.compareTo(ultimo.data) < 0) continue;
    final x = quantidadeNaDescricao('${c['descricao'] ?? ''}');
    if (x == null || x.unidade != q.unidade) continue;
    if (!x.produto.containsAll(q.produto) && !q.produto.containsAll(x.produto)) continue;
    ultimo = AvisoPreco(q.unidade, v / x.qtd, valor / q.qtd, dia.substring(0, 10));
  }
  return ultimo;
}

/// Compara o preço por [insumo] (kg, dose, ml) com o último lançado antes de [data].
AvisoPreco? precoDoInsumo(Reg? insumo, double? precoUnidade, String data) {
  if (insumo == null || precoUnidade == null || precoUnidade <= 0) return null;
  final p = historicoPrecos(insumo['id'] as int).where((p) => '${p['data']}'.compareTo(data) <= 0).firstOrNull;
  final antes = precoKgInsumo(p);
  if (antes == null || antes <= 0) return null;
  return AvisoPreco(unidadeInsumo(insumo), antes, precoUnidade, '${p!['data']}');
}

/// O item da nota, comparado com o insumo em que ele vai entrar.
AvisoPreco? precoDoItem(String descricao, String unidade, double valorUnit, double embalagem, String data) =>
    embalagem <= 0 ? null : precoDoInsumo(insumoParecido(descricao, unidade: unidade), valorUnit / embalagem, data);

/// Compara o litro deste abastecimento com o do último, de qualquer máquina da fazenda.
AvisoPreco? precoDoAbastecimento(double? litros, double? valor, String data) {
  if (litros == null || litros <= 0 || valor == null || valor <= 0) return null;
  final antes = [
    for (final m in Db.registros('manutencoes'))
      if (m['propriedade_id'] == Db.pid &&
          m['tipo'] == 'Abastecimento' &&
          m['litros'] is num && (m['litros'] as num) > 0 &&
          m['valor'] is num && (m['valor'] as num) > 0 &&
          '${m['data']}'.compareTo(data) <= 0)
        m,
  ]..sort((a, b) => '${b['data']}'.compareTo('${a['data']}'));
  if (antes.isEmpty) return null;
  final u = antes.first;
  return AvisoPreco('litro', (u['valor'] as num) / (u['litros'] as num), valor / litros, '${u['data']}');
}
