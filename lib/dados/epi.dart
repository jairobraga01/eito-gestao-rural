// EPI e treinamento da equipe (NR-31): o que cada um recebeu, com a assinatura,
// e os cursos com vencimento.
//
// diario, tipo 'epi':    {pessoa, data, itens: [..], ca, trocar_em, tem_foto (assinatura)}
// diario, tipo 'treino': {pessoa, data, curso, vence_em, obs}
import 'db.dart';
import 'dia_a_dia.dart' show doDiario;

String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';
String _br(Object? v) => _dia(v).isEmpty ? '' : '${_dia(v).substring(8)}/${_dia(v).substring(5, 7)}/${_dia(v).substring(0, 4)}';
String _esc(Object? v) => _t(v).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

const itensEpi = [
  'Botina', 'Bota de borracha', 'Perneira', 'Luva', 'Capacete', 'Chapéu ou boné', 'Óculos', 'Protetor de ouvido', //
  'Máscara', 'Avental', 'Roupa de veneno', 'Capa de chuva', 'Protetor solar',
];
const cursosEquipe = ['Trator e máquinas', 'Motosserra', 'Roçadeira', 'Aplicação de veneno', 'Primeiros socorros', 'Combate a incêndio', 'Outro'];

List<String> itensDo(Reg r) => [for (final x in (r['itens'] as List?) ?? const []) '$x'];

/// O que vence: (pessoa, o quê, data). Só o último de cada item ou curso.
List<(String, String, String)> vencimentosEquipe(String ate) {
  final vistos = <String>{}, r = <(String, String, String)>[];
  for (final x in doDiario('epi')) {
    for (final i in itensDo(x)) {
      if (vistos.add('${x['pessoa']}|$i') && _dia(x['trocar_em']).isNotEmpty) r.add((_t(x['pessoa']), 'Trocar $i', _dia(x['trocar_em'])));
    }
  }
  for (final x in doDiario('treino')) {
    if (vistos.add('${x['pessoa']}|curso ${x['curso']}') && _dia(x['vence_em']).isNotEmpty) {
      r.add((_t(x['pessoa']), 'Curso: ${x['curso']}', _dia(x['vence_em'])));
    }
  }
  return [for (final x in r) if (x.$3.compareTo(ate) <= 0) x]..sort((a, b) => a.$3.compareTo(b.$3));
}

/// Ficha de entrega para imprimir. [assinatura]: PNG em base64.
String htmlFichaEpi(Reg r, {String fazenda = '', String? assinatura}) =>
    '''<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Entrega de EPI</title><style>
body{font:16px/1.5 Arial,sans-serif;color:#222;max-width:700px;margin:30px auto;padding:0 16px}h1{font-size:20px}
.a{margin-top:50px;border-bottom:1px solid #222;height:90px;width:360px}.a img{height:88px;max-width:360px}small{color:#666}</style></head><body>
<h1>Ficha de entrega de EPI</h1>
<p>${fazenda.isEmpty ? '' : '<b>Fazenda:</b> ${_esc(fazenda)}<br>'}<b>Trabalhador:</b> ${_esc(r['pessoa'])}<br><b>Data:</b> ${_br(r['data'])}${_t(r['ca']).isEmpty ? '' : '<br><b>CA:</b> ${_esc(r['ca'])}'}</p>
<ul>${[for (final i in itensDo(r)) '<li>${_esc(i)}</li>'].join()}</ul>
<p>Recebi de graça os equipamentos acima, em bom estado, e fui orientado sobre como usar, guardar e pedir a troca.</p>
<div class="a">${assinatura == null ? '' : '<img src="data:image/png;base64,$assinatura">'}</div>${_esc(r['pessoa'])}
<p><small>Gerado pelo Eito Gestão Rural.</small></p></body></html>''';
