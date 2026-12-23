// Contas extras da compra de gado: preço por cabeça, lote, kg ou arroba,
// leitura da nota fiscal, tarefas de chegada, resumo do ano e o resultado
// do lote comprado depois de vendido.

import 'db.dart';
import 'nota_compra.dart' show lerNotaXml, lerNotaTexto;

double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';

/// Nome do campo de preço em cada modo.
const rotuloPrecoCompra = {
  'cabeca': 'Valor por cabeça',
  'lote': 'Valor do lote',
  'kg': 'Preço do kg vivo',
  'arroba': 'Preço da arroba (peso vivo ÷ 30)',
};

/// Subtotal da compra pelo modo do preço. null se falta o peso (kg ou arroba).
double? subtotalCompra(String modo, num preco, {required int cabecas, num? pesoTotal}) => switch (modo) {
      'lote' => preco.toDouble(),
      'kg' => pesoTotal == null || pesoTotal <= 0 ? null : (preco * pesoTotal).toDouble(),
      'arroba' => pesoTotal == null || pesoTotal <= 0 ? null : (preco * pesoTotal / 30).toDouble(),
      _ => (preco * cabecas).toDouble(),
    };

/// Tarefas de chegada do gado comprado (vacina, vermífugo, GTA e fim da quarentena).
List<Reg> tarefasDeChegada(int cabecas, String data, String? origem) {
  final de = origem == null ? '' : ' (de $origem)';
  String dia(int n) {
    final d = DateTime.parse(data).add(Duration(days: n));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  return [
    {'titulo': 'Gado comprado$de: vermifugar os $cabecas animais', 'prazo': dia(1)},
    {'titulo': 'Gado comprado$de: vacinar (aftosa/clostridiose/raiva conforme o calendário)', 'prazo': dia(3)},
    {'titulo': 'Gado comprado$de: conferir a GTA e o brinco de cada animal', 'prazo': dia(1)},
    {'titulo': 'Fim da quarentena do gado comprado$de: soltar com o rebanho', 'prazo': dia(30)},
  ];
}

class NotaGado {
  String? data, emitente, destinatario, numero, gta;
  double? total, pesoTotal, precoUnitario;
  int? cabecas;
  bool get vazia => data == null && emitente == null && total == null;
}

/// Lê a nota fiscal da compra do gado (XML da NF-e ou texto do PDF/foto).
NotaGado lerNotaGado(String texto) {
  final r = NotaGado();
  final n = lerNotaXml(texto) ?? lerNotaTexto(texto);
  r.data = n.data;
  if (n.fornecedor.trim().isNotEmpty) r.emitente = n.fornecedor.trim();
  final soma = n.itens.fold(0.0, (s, i) => s + i.qtd * i.valorUnit);
  if (soma > 0) r.total = soma;
  final xml = texto.contains('<infNFe') || texto.contains('<nfeProc');
  if (xml) {
    String? tag(String t) => RegExp('<$t>([^<]+)</$t>').firstMatch(texto)?.group(1);
    r.numero = tag('nNF');
    r.total = double.tryParse(tag('vNF') ?? '') ?? r.total;
    final peso = double.tryParse(tag('pesoL') ?? tag('pesoB') ?? '');
    if (peso != null && peso > 0) r.pesoTotal = peso;
    var cab = 0.0;
    for (final m in RegExp(r'<uCom>([^<]+)</uCom>\s*<qCom>([^<]+)</qCom>').allMatches(texto)) {
      if (RegExp(r'^(CB|CAB|CABE|UN|UND|UNID)', caseSensitive: false).hasMatch(m[1]!.trim())) cab += double.tryParse(m[2]!) ?? 0;
    }
    if (cab > 0) r.cabecas = cab.round();
  } else {
    double? real(String? v) => v == null ? null : double.tryParse(v.replaceAll('.', '').replaceAll(',', '.'));
    r.numero = RegExp(r'N[º°o.]?\s*[:.]?\s*(\d{3}\.?\d{3}\.?\d{0,3})').firstMatch(texto)?.group(1)?.replaceAll('.', '');
    // DANFE: o canhoto diz quem emitiu ("RECEBEMOS DE ... OS PRODUTOS") e o
    // total ("VALOR TOTAL: R$ ..."); os rótulos do quadro vêm longe dos números.
    final de = RegExp(r'RECEBEMOS\s+DE\s+(.+?)\s+OS\s+PRODUTOS', caseSensitive: false).firstMatch(texto)?.group(1);
    if (de != null && de.trim().isNotEmpty) r.emitente = de.trim();
    final para = RegExp(r'DESTINAT[ÁA]RIO:\s*(.+?)\s+-\s', caseSensitive: false).firstMatch(texto)?.group(1);
    if (para != null && para.trim().isNotEmpty) r.destinatario = para.trim();
    var t = real(RegExp(r'TOTAL:\s*R\$\s*([\d.]+,\d{2})', caseSensitive: false).firstMatch(texto)?.group(1));
    t ??= real(RegExp(r'VALOR\s+TOTAL\s+DA\s+NOTA[^\d]{0,20}([\d.]+,\d{2})', caseSensitive: false).firstMatch(texto)?.group(1));
    if (t == null) {
      // "V. TOTAL DA NOTA" com os valores logo depois: o maior deles.
      final m = RegExp(r'V(?:ALOR|\.)\s*TOTAL\s+DA\s+NOTA([\s\S]{0,120})', caseSensitive: false).firstMatch(texto);
      final vs = [for (final x in RegExp(r'\d{1,3}(?:\.\d{3})*,\d{2}\b').allMatches(m?.group(1) ?? '')) real(x[0])!];
      if (vs.isNotEmpty) t = vs.reduce((a, b) => a > b ? a : b);
    }
    if (t != null && t > 0) r.total = t;
    // Cabeças: a quantidade (7,0000) depois da unidade CB; o número antes de
    // "CB" pode ser o CFOP (5101).
    final linha = RegExp(r'\b(?:CB|CAB|CABE[CÇ]A)\b\s+(\d{1,4})[,.]0{2,4}\s+([\d.]+,\d{2,4})', caseSensitive: false).firstMatch(texto);
    var c = linha?.group(1);
    c ??= RegExp(r'QUANT\D{0,12}(\d{1,4})[,.]0{2,4}\b', caseSensitive: false).firstMatch(texto)?.group(1);
    c ??= RegExp(r'(?<![\d.,])(\d{1,3})\s*(?:cab(?:e[cç]as)?|CB)\b', caseSensitive: false).firstMatch(texto)?.group(1);
    if (c != null) r.cabecas = int.tryParse(c);
    var pu = real(linha?.group(2));
    if (pu == null && r.cabecas != null) {
      pu = real(RegExp(r'VALOR\s+UNIT\D{0,40}?([\d.]+,\d{2,4})', caseSensitive: false).firstMatch(texto)?.group(1));
    }
    if (pu != null && pu > 0) r.precoUnitario = pu;
    if (r.total == null && r.precoUnitario != null && r.cabecas != null) r.total = r.precoUnitario! * r.cabecas!;
  }
  r.gta = RegExp(r'(?:N[úu]mero\s+)?GTA:?\s*(\d{4,})', caseSensitive: false).firstMatch(texto)?.group(1);
  return r;
}

// ---------- Leitura da GTA (SIDAGO e outros estados) ----------

class GtaLida {
  String? numero, serie, emissao, validade, finalidade, origem, destino, fazendaOrigem, fazendaDestino;
  int? total;

  /// Cabeças por faixa, na ordem do SIDAGO: 0-12M, 0-12F, 13-24M, 13-24F, 25-36M, 25-36F, >36M, >36F.
  List<int>? faixas;
  bool get vazia => numero == null && total == null;
  String get numeroCompleto => [if (serie != null) serie!, if (numero != null) numero!].join(' ');
}

String? _isoBr(String? br) {
  final m = br == null ? null : RegExp(r'(\d{2})/(\d{2})/(\d{4})').firstMatch(br);
  return m == null ? null : '${m[3]}-${m[2]}-${m[1]}';
}

/// Lê o texto da GTA (PDF do SIDAGO ou foto).
GtaLida lerGta(String texto) {
  final g = GtaLida();
  final n = RegExp(r'N[úu]mero:?\s*(\d{3,})\s*(?:\|\s*|S[ée]rie:?\s*)([A-Z]{1,3})\b', caseSensitive: false).firstMatch(texto);
  g.numero = n?.group(1) ?? RegExp(r'N[úu]mero:?\s*(\d{3,})', caseSensitive: false).firstMatch(texto)?.group(1);
  g.serie = n?.group(2)?.toUpperCase();
  g.emissao = _isoBr(RegExp(r'Emiss[ãa]o:?\s*(\d{2}/\d{2}/\d{4})', caseSensitive: false).firstMatch(texto)?.group(1));
  g.validade = _isoBr(RegExp(r'Validade:?\s*(\d{2}/\d{2}/\d{4})', caseSensitive: false).firstMatch(texto)?.group(1));
  final f = RegExp(r'Finalidade:?[ \t]*([A-Za-zÀ-ú]+)', caseSensitive: false).firstMatch(texto)?.group(1);
  if (f != null) g.finalidade = f.trim();
  final nomes = [for (final m in RegExp(r'\bNome:\s*(.+?)(?=\s{2,}|\s+Nome:|\n|$)').allMatches(texto)) m[1]!.trim()];
  if (nomes.isNotEmpty) g.origem = nomes[0];
  if (nomes.length > 1) g.destino = nomes[1];
  final est = [for (final m in RegExp(r'Estabelecimento:\s*(.+?)(?=\s{2,}|\s+Marca|\s+Estabelecimento:|\n|$)').allMatches(texto)) m[1]!.trim()];
  if (est.isNotEmpty) g.fazendaOrigem = est[0];
  if (est.length > 1) g.fazendaDestino = est[1];
  final q = RegExp(r'0\s*-\s*12\s*M[\s\S]{0,200}?Total\s+((?:\d+\s+){8}\d+)').firstMatch(texto);
  if (q != null) {
    final v = [for (final x in q[1]!.trim().split(RegExp(r'\s+'))) int.parse(x)];
    g.faixas = v.sublist(0, 8);
    g.total = v[8];
  } else {
    final t = RegExp(r'Total:?\s*(\d{1,4})\b').firstMatch(texto)?.group(1);
    if (t != null) g.total = int.tryParse(t);
  }
  return g;
}

/// O texto é de uma GTA (e não de nota ou romaneio)?
bool pareceGta(String texto) => RegExp(r'GUIA\s+DE\s+TR[ÂA]NSITO\s+ANIMAL|\bGTA\b.{0,40}N[úu]mero', caseSensitive: false).hasMatch(texto) &&
    !RegExp(r'DANFE|NF-e', caseSensitive: false).hasMatch(texto.substring(0, texto.length.clamp(0, 400)));

class ResumoCompras {
  int compras = 0, cabecas = 0, cabecasComPeso = 0, cabecasComValor = 0;
  double valor = 0, peso = 0, valorComPeso = 0;
  double? get porCabeca => cabecasComValor <= 0 ? null : valor / cabecasComValor;
  double? get pesoMedio => cabecasComPeso <= 0 ? null : peso / cabecasComPeso;
  double? get porKg => peso <= 0 || valorComPeso <= 0 ? null : valorComPeso / peso;
}

/// Compras do ano (só tipo Compra). null se não houve compra.
ResumoCompras? resumoCompras(Iterable<Reg> entradas, int ano) {
  final r = ResumoCompras();
  for (final e in entradas) {
    if (e['tipo'] != 'Compra' || !_t(e['data']).startsWith('$ano')) continue;
    final n = (_num(e['quantidade']) ?? 0).toInt();
    r.compras++;
    r.cabecas += n;
    final v = _num(e['valor_total']);
    if (v != null) {
      r.valor += v;
      r.cabecasComValor += n;
    }
    final p = _num(e['peso_total']);
    if (p != null && p > 0 && n > 0) {
      r.peso += p;
      r.cabecasComPeso += n;
      if (v != null) r.valorComPeso += v;
    }
  }
  return r.compras == 0 ? null : r;
}

class ResultadoCompra {
  int animais = 0, vendidos = 0, mortos = 0, ativos = 0;
  double custo = 0, receita = 0;
  double? ganhoMedio, diasMedios, gmd;

  /// Receita das vendas menos o custo de compra dos vendidos.
  double get resultado => receita - custo;
}

/// O que aconteceu com os animais de uma compra: vendidos, mortos, ganho
/// de peso, dias na fazenda e resultado (venda − compra, sem os custos de
/// manter, que ficam no custo por animal).
ResultadoCompra resultadoDaCompra(Reg entrada) {
  final r = ResultadoCompra();
  final id = entrada['id'];
  final n = (_num(entrada['quantidade']) ?? 0).toInt();
  final custoCab = n > 0 && _num(entrada['valor_total']) != null ? _num(entrada['valor_total'])! / n : null;
  final pesosEntrada = <Object?, double>{}, ultimos = <Object?, (String, double)>{};
  for (final p in Db.registros('pesagens')) {
    final peso = _num(p['peso']);
    if (peso == null) continue;
    if (p['evento'] == 'Entrada') pesosEntrada[p['animal_id']] = peso;
    final d = _t(p['data']);
    final u = ultimos[p['animal_id']];
    if (u == null || d.compareTo(u.$1) > 0) ultimos[p['animal_id']] = (d, peso);
  }
  var ganhos = 0.0, nGanho = 0, dias = 0.0, nDias = 0;
  final hoje = DateTime.now();
  for (final a in Db.registros('animais')) {
    if (a['entrada_id'] != id) continue;
    r.animais++;
    final saida = a['saida_id'] == null ? null : Db.registro('saidas', (a['saida_id'] as num).toInt());
    final fim = saida == null ? hoje : (DateTime.tryParse(_t(saida['data'])) ?? hoje);
    final ini = DateTime.tryParse(_t(entrada['data']));
    if (ini != null) {
      dias += fim.difference(ini).inDays;
      nDias++;
    }
    final pe = pesosEntrada[a['id']], pu = ultimos[a['id']];
    if (pe != null && pu != null && pu.$2 != pe) {
      ganhos += pu.$2 - pe;
      nGanho++;
    }
    if (a['status'] == 'Ativo') {
      r.ativos++;
    } else if (saida?['tipo'] == 'Venda') {
      r.vendidos++;
      final q = _num(saida!['quantidade']) ?? 0;
      final v = _num(saida['valor_total']);
      if (v != null && q > 0) r.receita += v / q;
      if (custoCab != null) r.custo += custoCab;
    } else if (a['status'] == 'Morto') {
      r.mortos++;
    }
  }
  if (nGanho > 0) r.ganhoMedio = ganhos / nGanho;
  if (nDias > 0) r.diasMedios = dias / nDias;
  if (r.ganhoMedio != null && (r.diasMedios ?? 0) > 0) r.gmd = r.ganhoMedio! / r.diasMedios!;
  return r;
}
