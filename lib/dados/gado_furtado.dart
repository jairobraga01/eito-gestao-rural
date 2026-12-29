// Gado furtado: junta o que a polícia pede (brinco, marca, chip, características,
// último pasto, última pesagem, foto) num relatório para imprimir ou mandar.
//
// diario, tipo 'furto': {data (deu falta), visto_em, piquete_id, animais: [ids],
//   como, bo, saida_id, achado_em}
import 'db.dart';
import 'dia_a_dia.dart' show doDiario, nomePiquete;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';
String _br(Object? v) => _dia(v).isEmpty ? '' : '${_dia(v).substring(8)}/${_dia(v).substring(5, 7)}/${_dia(v).substring(0, 4)}';
String _esc(Object? v) => _t(v).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

List<Reg> furtos() => doDiario('furto');

List<Reg> animaisDoFurto(Reg r) => [
      for (final id in (r['animais'] as List?) ?? const [])
        if (Db.registro('animais', id) case final a?) a,
    ];

(double, String)? _peso(int id) {
  (double, String)? r;
  for (final p in Db.registros('pesagens')) {
    final kg = _num(p['peso']), d = _dia(p['data']);
    if (_int(p['animal_id']) == id && kg != null && (r == null || d.compareTo(r.$2) >= 0)) r = (kg, d);
  }
  return r;
}

/// O que identifica o animal, em linhas (nome, valor).
List<(String, String)> sinaisDoAnimal(Reg a) {
  final p = _peso(_int(a['id'])!);
  return [
    ('Brinco', _t(a['brinco'])),
    ('Nome', _t(a['nome'])),
    ('Chip ou SISBOV', [_t(a['rfid']), _t(a['sisbov'])].where((x) => x.isNotEmpty).join(' · ')),
    ('Marca a fogo', _t(a['marca'])),
    ('Sexo', switch (a['sexo']) { 'M' => 'Macho', 'F' => 'Fêmea', _ => '' }),
    ('Categoria', _t(a['categoria'])),
    ('Raça', _t(a['raca'])),
    ('Pelagem', _t(a['pelagem'])),
    ('Nascimento', _br(a['nascimento'])),
    ('Último peso', p == null ? '' : '${p.$1.round()} kg em ${_br(p.$2)}'),
    ('Observação', _t(a['obs'])),
  ].where((x) => x.$2.isNotEmpty).toList();
}

String textoFurto(Reg r) {
  final f = Db.registro('propriedades', Db.pid), l = animaisDoFurto(r);
  return [
    '*GADO FURTADO*',
    '${l.length} cabeça${l.length == 1 ? '' : 's'} da fazenda ${_t(f?['nome'])}${_t(f?['uf']).isEmpty ? '' : ', ${f!['uf']}'}',
    'Deu falta em ${_br(r['data'])}${_br(r['visto_em']).isEmpty ? '' : ' (vistos em ${_br(r['visto_em'])})'}',
    if (nomePiquete(r['piquete_id']).isNotEmpty) 'Último pasto: ${nomePiquete(r['piquete_id'])}',
    if (_t(r['bo']).isNotEmpty) 'Boletim de ocorrência: ${r['bo']}',
    '',
    for (final a in l)
      '• ${[_t(a['brinco']), if (_t(a['marca']).isNotEmpty) 'marca ${a['marca']}', _t(a['categoria']), _t(a['raca']), _t(a['pelagem'])].where((x) => x.isNotEmpty).join(', ')}',
    '',
    'Se vir algum, avise.',
  ].join('\n');
}

/// Relatório para a polícia. [fotos]: id do animal → JPEG em base64.
String htmlFurto(Reg r, {String dono = '', String cpf = '', Map<int, String> fotos = const {}}) {
  final f = Db.registro('propriedades', Db.pid), l = animaisDoFurto(r);
  String linha(String n, Object? v) => _t(v).isEmpty ? '' : '<div><b>$n:</b> ${_esc(v)}</div>';
  return '''<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Gado furtado</title><style>
body{font:15px/1.45 Arial,sans-serif;color:#222;max-width:800px;margin:24px auto;padding:0 16px}h1{font-size:22px;margin:0 0 8px}
.a{border:1px solid #999;border-radius:6px;padding:10px;margin:10px 0;break-inside:avoid;display:flex;gap:14px}.a img{width:200px;height:150px;object-fit:cover;border-radius:4px}
.s{margin-top:60px;border-top:1px solid #222;width:320px;text-align:center}small{color:#666}</style></head><body>
<h1>Relação de gado furtado: ${l.length} cabeça${l.length == 1 ? '' : 's'}</h1>
${linha('Proprietário', dono)}${linha('CPF ou CNPJ', cpf)}${linha('Fazenda', _t(f?['nome']))}${linha('Estado', _t(f?['uf']))}
${linha('Deu falta em', _br(r['data']))}${linha('Vistos pela última vez em', _br(r['visto_em']))}${linha('Último pasto', nomePiquete(r['piquete_id']))}
${linha('Como foi', r['como'])}${linha('Boletim de ocorrência', r['bo'])}
${[
    for (final a in l)
      '<div class="a">${fotos[_int(a['id'])] == null ? '' : '<img src="data:image/jpeg;base64,${fotos[_int(a['id'])]}">'}<div>${[for (final (n, v) in sinaisDoAnimal(a)) linha(n, v)].join()}</div></div>',
  ].join('\n')}
<div class="s">${_esc(dono.isEmpty ? 'Proprietário' : dono)}</div><p><small>Dados lançados pelo produtor no Eito Gestão Rural.</small></p></body></html>''';
}

/// Já saiu do rebanho (se a saída for apagada, dá para lançar de novo).
bool jaBaixado(Reg r) => r['saida_id'] != null && Db.registro('saidas', r['saida_id']) != null;

/// Tira do rebanho os que não apareceram (saída "Desaparecido", em Outras Causas).
Future<void> baixarFurtados(Reg r, String data) async {
  if (jaBaixado(r)) return;
  final ids = [for (final a in animaisDoFurto(r)) if (a['status'] == 'Ativo') _int(a['id'])!];
  if (ids.isEmpty) return;
  final id = await Db.registrarSaida({'tipo': 'Desaparecido', 'data': data, 'destino': 'Furto', 'obs': _t(r['bo']).isEmpty ? null : 'BO ${r['bo']}'}, ids);
  await Db.atualizar('diario', _int(r['id'])!, {'saida_id': id});
}
