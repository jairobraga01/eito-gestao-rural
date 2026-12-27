// Recibo da venda de gado: texto para o WhatsApp e página para imprimir ou
// salvar em PDF, com produtor, comprador, animais, valores e GTA/nota.

import 'db.dart';

String _t(Object? v) => v == null ? '' : '$v';
String escaparHtml(Object? v) =>
    _t(v).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

String _reais(num v) {
  final c = (v * 100).round().abs();
  final inteiro = (c ~/ 100).toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${v < 0 ? '-' : ''}R\$ $inteiro,${(c % 100).toString().padLeft(2, '0')}';
}

String _br(Object? iso) {
  final s = _t(iso);
  return s.length >= 10 ? '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)}' : s;
}

String _n(num v) {
  final s = v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(1).replaceAll('.', ',');
  return s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
}

/// Linhas do recibo (rótulo, valor), na ordem.
List<(String, String)> linhasRecibo(Reg s) {
  num? z(String k) => s[k] is num ? s[k] as num : null;
  final qtd = (z('quantidade') ?? 0).toInt();
  return [
    ('Data', _br(s['data'])),
    ('Comprador', _t(s['destino']).isEmpty ? '-' : _t(s['destino'])),
    if (_t(s['finalidade']).isNotEmpty) ('Finalidade', 'Para ${_t(s['finalidade']).toLowerCase()}'),
    ('Cabeças', '$qtd'),
    if (z('peso_total') != null) ('Peso total', '${_n(z('peso_total')!)} kg'),
    if (s['por_arroba'] == true && z('arrobas') != null) ('Arrobas', '${_n(z('arrobas')!)} @'),
    if (z('preco') != null) (s['por_arroba'] == true ? 'Preço da arroba' : 'Preço por cabeça', _reais(z('preco')!)),
    if (z('bruto') != null) ('Valor bruto', _reais(z('bruto')!)),
    if ((z('funrural') ?? 0) > 0) ('Funrural', '− ${_reais(z('funrural')!)}'),
    for (final (k, r) in [('fundepec', 'Fundepec'), ('nota', 'Nota'), ('frete', 'Frete'), ('outros', 'Outros'), ('comissao_leilao', 'Comissão do leiloeiro')])
      if ((z(k) ?? 0) > 0) (r, '− ${_reais(z(k)!)}'),
    if (z('valor_total') != null) (z('bruto') != null ? 'Valor líquido' : 'Valor total', _reais(z('valor_total')!)),
    if (_t(s['gta']).isNotEmpty) ('GTA', _t(s['gta'])),
    if (_t(s['nota_fiscal']).isNotEmpty) ('Nota fiscal', _t(s['nota_fiscal'])),
    if (_t(s['brincos']).isNotEmpty) ('Brincos', _t(s['brincos'])),
  ];
}

/// Recibo em texto (WhatsApp).
String textoRecibo(Reg s, {String produtor = '', String fazenda = ''}) => [
      '*Recibo de venda de gado*',
      if (produtor.isNotEmpty) 'Vendedor: $produtor',
      if (fazenda.isNotEmpty) 'Fazenda: $fazenda',
      for (final (r, v) in linhasRecibo(s)) '$r: $v',
    ].join('\n');

/// Recibo para imprimir ou salvar em PDF.
/// [assinaturas]: PNG em base64 de quem assinou no celular ('Vendedor', 'Comprador').
String htmlRecibo(Reg s, {String produtor = '', String cpf = '', String fazenda = '', Map<String, String> assinaturas = const {}}) {
  String ass(String quem) {
    final b = assinaturas[quem];
    final img = b == null || b.isEmpty ? '' : '<img src="data:image/png;base64,$b" style="max-height:90px;max-width:100%;display:block;margin:0 auto -4px">';
    return '<div style="border-top:none;padding-top:0">$img<div style="border-top:1px solid #333;padding-top:6px">$quem</div></div>';
  }

  final linhas = [for (final (r, v) in linhasRecibo(s)) '<tr><th>${escaparHtml(r)}</th><td>${escaparHtml(v)}</td></tr>'].join();
  final valor = s['valor_total'] is num ? _reais(s['valor_total'] as num) : '';
  return '''<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Recibo de venda</title>
<style>body{font-family:Arial,sans-serif;max-width:720px;margin:24px auto;color:#222}h1{font-size:22px;color:#2e5d34}
table{width:100%;border-collapse:collapse;margin:16px 0}th,td{text-align:left;padding:6px 8px;border-bottom:1px solid #ddd}
th{width:38%;color:#555;font-weight:600}.ass{margin-top:64px;display:flex;gap:40px}.ass>div{flex:1;text-align:center;font-size:13px}</style>
</head><body><h1>Recibo de venda de gado</h1>
<p>${escaparHtml(produtor.isEmpty ? 'O vendedor' : produtor)}${cpf.isEmpty ? '' : ', CPF ${escaparHtml(cpf)}'}${fazenda.isEmpty ? '' : ', da ${escaparHtml(fazenda)}'}, recebeu${valor.isEmpty ? '' : ' $valor'} de ${escaparHtml(_t(s['destino']).isEmpty ? 'o comprador' : s['destino'])} pela venda dos animais abaixo.</p>
<table>$linhas</table>
<div class="ass">${ass('Vendedor')}${ass('Comprador')}</div>
<p style="font-size:11px;color:#888;margin-top:32px">Gerado pelo Eito Gestão Rural</p>
<script>window.onload=function(){window.print()}</script></body></html>''';
}
