// Contas extras da venda: quebra de peso da viagem, arroba comparada com a
// cotação do dia e resumo das vendas por finalidade (abate ou recria).

import 'db.dart';
import 'cadastro_animal.dart' show brincosDaLista;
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

/// Aviso da GTA na venda: falta o número ou as cabeças não batem. null se está certo.
String? conferirGta(int animais, String numero, num? cabecasGta) {
  if (numero.trim().isEmpty) return 'Sem o número da GTA. Animal só sai da fazenda com GTA.';
  if (cabecasGta != null && cabecasGta.toInt() != animais) {
    return 'A GTA tem ${cabecasGta.toInt()} cabeças e a venda tem $animais.';
  }
  return null;
}

/// Animais ativos da propriedade com os brincos do texto colado.
({List<Reg> achados, List<String> faltando}) animaisDosBrincos(String texto) {
  final porBrinco = <String, Reg>{};
  for (final a in Db.registros('animais')) {
    if (a['propriedade_id'] == Db.pid && a['status'] == 'Ativo') porBrinco[Db.codigoBrinco('${a['brinco'] ?? ''}')] = a;
  }
  final achados = <Reg>[], faltando = <String>[];
  final vistos = <String>{};
  for (final b in brincosDaLista(texto) ?? const <String>[]) {
    final k = Db.codigoBrinco(b);
    if (!vistos.add(k)) continue;
    final a = porBrinco[k];
    if (a == null) {
      faltando.add(b);
    } else {
      achados.add(a);
    }
  }
  return (achados: achados, faltando: faltando);
}

// ---------- Previsão de vendas ----------

/// Quantos animais chegam ao peso de venda até 30, 60 e 90 dias (acumulado),
/// pelos dias que a projeção calculou para cada um ([dias]: 0 = já no peso).
({int ja, int d30, int d60, int d90, int semGmd}) prontosAte(Iterable<int?> dias) {
  var ja = 0, d30 = 0, d60 = 0, d90 = 0, sem = 0;
  for (final d in dias) {
    if (d == null) {
      sem++;
      continue;
    }
    if (d == 0) ja++;
    if (d <= 30) d30++;
    if (d <= 60) d60++;
    if (d <= 90) d90++;
  }
  return (ja: ja, d30: d30, d60: d60, d90: d90, semGmd: sem);
}

// ---------- Perdas ----------

/// Taxa de mortalidade do ano: mortos ÷ (ativos hoje + mortos no ano), em %.
double? taxaMortalidade(int mortosNoAno, int ativos) =>
    mortosNoAno + ativos <= 0 ? null : mortosNoAno * 100 / (mortosNoAno + ativos);

// ---------- Planilha de entradas e saídas ----------

String _d(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)}' : s;
}

/// Linhas da planilha: entradas e saídas da propriedade no ano, por data.
List<List<Object?>> linhasEntradasSaidas(Iterable<Reg> entradas, Iterable<Reg> saidas, int ano) {
  final l = <(String, List<Object?>)>[];
  for (final e in entradas) {
    if (!'${e['data'] ?? ''}'.startsWith('$ano')) continue;
    l.add(('${e['data']}', [
      _d(e['data']), 'Entrada', e['tipo'], e['quantidade'], e['peso_total'], e['valor_total'], e['origem'], e['gta'], null, e['obs'],
    ]));
  }
  for (final s in saidas) {
    if (!'${s['data'] ?? ''}'.startsWith('$ano')) continue;
    l.add(('${s['data']}', [
      _d(s['data']), 'Saída', s['tipo'], s['quantidade'], s['peso_total'], s['valor_total'], s['destino'], s['gta'],
      s['tipo'] == 'Morte' ? s['causa'] : s['finalidade'], s['obs'],
    ]));
  }
  l.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final x in l) x.$2];
}

const cabecalhoEntradasSaidas = [
  'Data', 'Movimento', 'Tipo', 'Cabeças', 'Peso total (kg)', 'Valor (R\$)', 'Origem / destino', 'GTA', 'Finalidade / causa', 'Observações',
];

// ---------- Parcelas da venda e da compra ----------

/// Parcelas em aberto de vendas e compras de gado, vencidas ou vencendo até
/// [dias] dias depois de [hoje] (aviso no painel).
List<Reg> parcelasDeGadoVencendo(String hoje, {int dias = 3}) {
  final limite = DateTime.parse(hoje).add(Duration(days: dias)).toIso8601String().substring(0, 10);
  return [
    for (final c in Db.registros('contas'))
      if (c['propriedade_id'] == Db.pid &&
          c['pago'] != true &&
          RegExp(r'^(saida|entrada):\d+$').hasMatch('${c['origem'] ?? ''}') &&
          '${c['vencimento'] ?? ''}'.length >= 10 &&
          '${c['vencimento']}'.compareTo(limite) <= 0)
        c,
  ]..sort((a, b) => '${a['vencimento']}'.compareTo('${b['vencimento']}'));
}
