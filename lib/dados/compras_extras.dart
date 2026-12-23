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
  String? data, emitente, numero;
  double? total, pesoTotal;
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
    r.numero = RegExp(r'N[º°o.]?\s*[:.]?\s*(\d{3}\.?\d{3}\.?\d{0,3})').firstMatch(texto)?.group(1)?.replaceAll('.', '');
    final t = RegExp(r'VALOR\s+TOTAL\s+DA\s+NOTA[^\d]{0,20}([\d.]+,\d{2})', caseSensitive: false).firstMatch(texto)?.group(1);
    if (t != null) r.total = double.tryParse(t.replaceAll('.', '').replaceAll(',', '.')) ?? r.total;
    final c = RegExp(r'(\d{1,4})\s*(?:cab(?:e[cç]as)?|CB)\b', caseSensitive: false).firstMatch(texto)?.group(1);
    if (c != null) r.cabecas = int.tryParse(c);
  }
  return r;
}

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
