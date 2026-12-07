// Rastreabilidade por QR code: o dono publica a "ficha pública" de um animal
// (origem, nascimento, pesagens, vacinas e remédios, GTA) num endereço que
// qualquer pessoa abre sem login: eitogestao.com.br/rastreio.html?c=<código>.
// Serve para o comprador, o frigorífico ou a certificadora conferirem o
// histórico. Não vão valores em dinheiro nem dados do produtor.
//
// Fica em rastreio/{código} (código sorteado de 24 letras e números); o
// animal guarda o código em animais.rastreio. Publicar de novo atualiza a ficha.
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

const siteRastreio = 'https://eitogestao.com.br/rastreio.html';

String linkRastreio(String codigo) => '$siteRastreio?c=$codigo';

String novoCodigoRastreio() {
  const letras = 'abcdefghjkmnpqrstuvwxyz23456789';
  final r = Random.secure();
  return List.generate(24, (_) => letras[r.nextInt(letras.length)]).join();
}

/// Ficha pública do animal (sem valores em dinheiro).
Reg fichaPublica(Reg animal) {
  final id = _int(animal['id']);
  final prop = Db.registro('propriedades', animal['propriedade_id']);
  final mae = Db.registro('animais', animal['mae_id']);
  final entrada = Db.registro('entradas', animal['entrada_id']);
  final saida = Db.registro('saidas', animal['saida_id']);
  final pesagens = [
    for (final p in Db.registros('pesagens'))
      if (_int(p['animal_id']) == id && p['peso'] is num)
        {'data': _dia(p['data']), 'peso': p['peso'], if (p['estimado'] == true) 'estimado': true, if (_t(p['evento']).isNotEmpty) 'evento': p['evento']},
  ]..sort((a, b) => _t(a['data']).compareTo(_t(b['data'])));
  final sanidade = [
    for (final s in Db.registros('sanidade'))
      if (_int(s['animal_id']) == id)
        {
          'data': _dia(s['data']),
          'produto': _t(s['produto']),
          'tipo': _t(s['tipo']),
          if (_int(s['carencia']) != null && _int(s['carencia'])! > 0) 'carencia': _int(s['carencia']),
        },
  ]..sort((a, b) => _t(a['data']).compareTo(_t(b['data'])));
  return {
    'brinco': _t(animal['brinco']),
    'nome': _t(animal['nome']),
    'sexo': _t(animal['sexo']),
    'raca': _t(animal['raca']),
    'categoria': _t(animal['categoria']),
    'nascimento': _dia(animal['nascimento']),
    'sisbov': _t(animal['sisbov']),
    'origem': _t(animal['origem']).isEmpty ? (entrada != null ? 'Compra' : '') : _t(animal['origem']),
    'mae': mae == null ? '' : _t(mae['brinco']),
    'pai': _t(animal['pai']),
    'status': _t(animal['status']),
    'propriedade': _t(prop?['nome']),
    'uf': _t(prop?['uf']),
    'entrada': entrada == null ? null : {'data': _dia(entrada['data']), 'gta': _t(entrada['gta'])},
    'saida': saida == null ? null : {'data': _dia(saida['data']), 'tipo': _t(saida['tipo']), 'gta': _t(saida['gta'])},
    'pesagens': pesagens,
    'sanidade': sanidade,
  };
}

/// Publica (ou atualiza) a ficha pública e devolve o código.
Future<String> publicarRastreio(int animalId) async {
  final a = Db.registro('animais', animalId);
  if (a == null) throw StateError('Animal não encontrado.');
  var codigo = _t(a['rastreio']);
  if (codigo.length < 20) {
    if (!Db.podeGravar('animais')) throw StateError('Seu papel na equipe não pode criar o rastreio do animal.');
    codigo = novoCodigoRastreio();
    await Db.atualizar('animais', animalId, {'rastreio': codigo});
  }
  // Não espera a nuvem: sem sinal, o Firestore envia quando voltar.
  Db.banco.collection('rastreio').doc(codigo).set({
    ...fichaPublica(a),
    'dono': Db.dono,
    'atualizado_em': FieldValue.serverTimestamp(),
  });
  return codigo;
}

/// Tira a ficha do ar (o link para de funcionar).
Future<void> removerRastreio(int animalId) async {
  final a = Db.registro('animais', animalId);
  final codigo = _t(a?['rastreio']);
  if (codigo.length >= 20) Db.banco.collection('rastreio').doc(codigo).delete();
  if (a != null) await Db.atualizar('animais', animalId, {'rastreio': null});
}

String _esc(Object? v) =>
    '${v ?? ''}'.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// Página para imprimir etiquetas com QR code (uma por animal).
String htmlEtiquetas(List<(Reg animal, String codigo)> itens) {
  final b = StringBuffer();
  for (final (a, c) in itens) {
    b.write('<div class="et"><div class="qr" data-url="${_esc(linkRastreio(c))}"></div>'
        '<div class="tx"><b>${_esc(a['brinco'])}</b>${_t(a['nome']).isEmpty ? '' : '<span>${_esc(a['nome'])}</span>'}'
        '${_t(a['sisbov']).isEmpty ? '' : '<span>SISBOV ${_esc(a['sisbov'])}</span>'}'
        '<small>Aponte a câmera para ver o histórico</small></div></div>');
  }
  return '''<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>Etiquetas de rastreio · Eito</title>
<style>
@page{size:A4;margin:10mm}
body{font-family:-apple-system,"Segoe UI",Roboto,Arial,sans-serif;margin:0;color:#0B1F14}
.grade{display:flex;flex-wrap:wrap;gap:6mm}
.et{width:88mm;height:40mm;border:1px dashed #999;border-radius:3mm;display:flex;align-items:center;gap:4mm;padding:3mm;box-sizing:border-box;page-break-inside:avoid}
.qr{width:34mm;height:34mm}.qr img,.qr svg{width:34mm;height:34mm}
.tx{display:flex;flex-direction:column;gap:1mm}.tx b{font-size:20px}.tx span{font-size:12px}.tx small{font-size:9px;color:#555;margin-top:2mm}
</style>
<script src="https://cdn.jsdelivr.net/npm/qrcode-generator@1.4.4/qrcode.min.js"></script>
</head><body><div class="grade">$b</div>
<script>
document.querySelectorAll('.qr').forEach(function(el){
  try{var q=qrcode(0,'M');q.addData(el.dataset.url);q.make();el.innerHTML=q.createSvgTag({cellSize:4,margin:0});}
  catch(e){el.textContent=el.dataset.url;el.style.fontSize='8px';el.style.wordBreak='break-all';}
});
</script></body></html>''';
}
