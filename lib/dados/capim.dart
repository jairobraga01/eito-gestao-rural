// Capim visto por satélite: guarda em cada piquete o verde (NDVI) de cada
// imagem e diz se o pasto está melhorando ou piorando. O índice mostra o quanto
// o pasto está verde, não os quilos de capim.
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:http/http.dart' as http;

import 'db.dart';
import 'mapa.dart' show contorno;
import 'satelite.dart';

enum NivelCapim {
  bemVerde('Bem verde', Color(0xFF1B5E20)),
  verde('Verde', Color(0xFF7CB342)),
  fraco('Fraco', Color(0xFFF9A825)),
  seco('Seco ou ralo', Color(0xFFC62828));

  const NivelCapim(this.nome, this.cor);
  final String nome;
  final Color cor;
}

NivelCapim nivelCapim(double indice) => indice >= 0.6
    ? NivelCapim.bemVerde
    : indice >= 0.45
        ? NivelCapim.verde
        : indice >= 0.3
            ? NivelCapim.fraco
            : NivelCapim.seco;

/// Mudança menor que isso é variação normal entre duas imagens.
const _mudou = 0.05;

class CapimPiquete {
  CapimPiquete(this.medidas);

  /// Da mais nova para a mais velha.
  final List<VerdeDoPasto> medidas;

  VerdeDoPasto get atual => medidas.first;

  /// A imagem de cerca de um mês antes (25 dias ou mais).
  late final VerdeDoPasto? anterior = () {
    final d = DateTime.parse(atual.data);
    return medidas.skip(1).where((m) => d.difference(DateTime.parse(m.data)).inDays >= 25).firstOrNull;
  }();

  NivelCapim get nivel => nivelCapim(atual.indice);
  double get mudanca => anterior == null ? 0 : atual.indice - anterior!.indice;
  bool get piorou => mudanca <= -_mudou;
  bool get melhorou => mudanca >= _mudou;

  String get tendencia => anterior == null
      ? ''
      : melhorou
          ? 'melhorando'
          : piorou
              ? 'piorando'
              : 'igual';
}

/// O que já foi medido no piquete, ou null se nunca foi.
CapimPiquete? capimDe(Reg piquete) {
  final l = [
    for (final m in (piquete['capim'] as List?) ?? const [])
      if (m is Map && m['ndvi'] is num && DateTime.tryParse('${m['data']}') != null)
        VerdeDoPasto('${m['data']}', (m['ndvi'] as num).toDouble()),
  ]..sort((a, b) => b.data.compareTo(a.data));
  return l.isEmpty ? null : CapimPiquete(l);
}

/// Piquetes desta fazenda com o contorno desenhado no mapa.
List<Reg> piquetesDesenhados() => [
      for (final p in Db.registros('piquetes'))
        if (p['propriedade_id'] == Db.pid && contorno(p).length >= 3) p,
    ];

Future<Uint8List> _baixar(String url, {int? de, int? ate}) async {
  final r = await http
      .get(Uri.parse(url), headers: {if (de != null) 'Range': 'bytes=$de-$ate'})
      .timeout(const Duration(seconds: 30));
  if (r.statusCode != 200 && r.statusCode != 206) throw 'O satélite não respondeu (${r.statusCode}).';
  // Sem o pedaço pedido (200), o arquivo inteiro veio: corta aqui.
  if (de != null && r.statusCode == 200) {
    final b = r.bodyBytes;
    return Uint8List.sublistView(b, de.clamp(0, b.length), (ate! + 1).clamp(0, b.length));
  }
  return r.bodyBytes;
}

/// Busca as imagens e guarda o verde de cada piquete. Devolve quantos mediu.
Future<int> buscarCapim(String hoje, {void Function(String)? aviso, Baixar? baixar}) async {
  final medidas = await verdeDosPastos(
      {for (final p in piquetesDesenhados()) p['id'] as int: contorno(p)}, hoje, baixar ?? _baixar,
      aviso: aviso);
  for (final MapEntry(key: id, value: novas) in medidas.entries) {
    final p = Db.registro('piquetes', id);
    if (p == null) continue;
    final porDia = {
      for (final m in capimDe(p)?.medidas ?? const <VerdeDoPasto>[]) m.data: m.indice,
      for (final m in novas) m.data: m.indice,
    };
    final dias = porDia.keys.toList()..sort((a, b) => b.compareTo(a));
    await Db.atualizar('piquetes', id, {
      'capim': [for (final d in dias.take(24)) {'data': d, 'ndvi': porDia[d]}],
    });
  }
  return medidas.length;
}
