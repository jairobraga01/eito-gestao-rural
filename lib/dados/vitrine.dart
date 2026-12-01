// Vitrine de venda: página pública de um lote à venda (quantidade,
// categorias, raça, idade e peso médios, vacinas e se está fora da carência),
// para mandar a compradores pelo WhatsApp. Fica em vitrines/{código} e abre
// em eitogestao.com.br/vitrine.html?c=<código>. O preço e o contato só vão se
// o dono quiser.
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'db.dart';
import 'indicadores.dart' show emCarencia;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

const siteVitrine = 'https://eitogestao.com.br/vitrine.html';
String linkVitrine(String codigo) => '$siteVitrine?c=$codigo';

String _codigo() {
  const letras = 'abcdefghjkmnpqrstuvwxyz23456789';
  final r = Random.secure();
  return List.generate(24, (_) => letras[r.nextInt(letras.length)]).join();
}

/// Resumo público dos animais escolhidos.
Reg resumoVitrine(List<Reg> animais, String hoje) {
  final ids = [for (final a in animais) _int(a['id'])!];
  final cats = <String, int>{}, racas = <String, int>{};
  var idadeSoma = 0, idadeN = 0, pesoSoma = 0.0, pesoN = 0;
  String? ultimaPesagem;
  final ultimo = <int, Reg>{};
  for (final p in Db.registros('pesagens')) {
    final id = _int(p['animal_id']);
    if (id == null || !ids.contains(id) || p['peso'] is! num) continue;
    if (ultimo[id] == null || _dia(p['data']).compareTo(_dia(ultimo[id]!['data'])) > 0) ultimo[id] = p;
  }
  final h = DateTime.parse(hoje);
  for (final a in animais) {
    final c = _t(a['categoria']).isEmpty ? 'Sem categoria' : _t(a['categoria']);
    cats[c] = (cats[c] ?? 0) + 1;
    final r = _t(a['raca']).trim();
    if (r.isNotEmpty) racas[r] = (racas[r] ?? 0) + 1;
    final n = DateTime.tryParse(_dia(a['nascimento']));
    if (n != null) {
      idadeSoma += (h.year - n.year) * 12 + h.month - n.month;
      idadeN++;
    }
    final u = ultimo[_int(a['id'])];
    if (u != null) {
      pesoSoma += (u['peso'] as num).toDouble();
      pesoN++;
      final d = _dia(u['data']);
      if (ultimaPesagem == null || d.compareTo(ultimaPesagem) > 0) ultimaPesagem = d;
    }
  }
  // Vacinas e tratamentos dos últimos 12 meses: produto, data mais recente e quantos animais.
  final de = h.subtract(const Duration(days: 365)).toIso8601String().substring(0, 10);
  final san = <String, (String, Set<int>)>{};
  for (final s in Db.registros('sanidade')) {
    final id = _int(s['animal_id']);
    final d = _dia(s['data']);
    if (id == null || !ids.contains(id) || d.compareTo(de) < 0) continue;
    final p = _t(s['produto']);
    final atual = san[p];
    san[p] = ((atual == null || d.compareTo(atual.$1) > 0) ? d : atual.$1, {...?atual?.$2, id});
  }
  final carencia = emCarencia(ids, hoje);
  final racaPrincipal = racas.entries.isEmpty ? '' : (racas.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
  return {
    'cabecas': animais.length,
    'categorias': cats,
    'raca': racaPrincipal,
    'idade_media_meses': idadeN == 0 ? null : (idadeSoma / idadeN).round(),
    'peso_medio': pesoN == 0 ? null : double.parse((pesoSoma / pesoN).toStringAsFixed(1)),
    'pesados': pesoN,
    'data_pesagem': ultimaPesagem,
    'sanidade': [
      for (final e in san.entries) {'produto': e.key, 'data': e.value.$1, 'animais': e.value.$2.length},
    ]..sort((a, b) => _t(b['data']).compareTo(_t(a['data']))),
    'em_carencia': carencia.length,
    'libera_carencia': carencia.isEmpty ? null : carencia.map((c) => c.libera).reduce((a, b) => a.compareTo(b) > 0 ? a : b),
  };
}

/// Publica a vitrine e devolve o código.
Future<String> publicarVitrine({
  required String titulo,
  required List<Reg> animais,
  required String hoje,
  double? precoArroba,
  double? precoCabeca,
  String? contato,
  String? obs,
  String? codigo,
}) async {
  final c = codigo ?? _codigo();
  final prop = Db.registro('propriedades', Db.pid);
  await Db.banco.collection('vitrines').doc(c).set({
    ...resumoVitrine(animais, hoje),
    'titulo': titulo,
    'uf': _t(prop?['uf']),
    if (precoArroba != null) 'preco_arroba': precoArroba,
    if (precoCabeca != null) 'preco_cabeca': precoCabeca,
    if (_t(contato).trim().isNotEmpty) 'contato': contato!.replaceAll(RegExp(r'\D'), ''),
    if (_t(obs).trim().isNotEmpty) 'obs': obs,
    'dono': Db.dono,
    'propriedade_id': Db.pid,
    'atualizado_em': FieldValue.serverTimestamp(),
  }).timeout(const Duration(seconds: 10), onTimeout: () {});
  return c;
}

/// Vitrines desta conta (para listar e tirar do ar).
Future<List<Map<String, dynamic>>> minhasVitrines() async {
  try {
    final s = await Db.banco.collection('vitrines').where('dono', isEqualTo: Db.dono).get();
    return [for (final d in s.docs) {...d.data(), 'codigo': d.id}];
  } catch (_) {
    return [];
  }
}

Future<void> tirarVitrine(String codigo) => Db.banco.collection('vitrines').doc(codigo).delete();
