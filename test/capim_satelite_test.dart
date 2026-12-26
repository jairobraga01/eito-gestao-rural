import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:eito_gestao_rural/dados/capim.dart';
import 'package:eito_gestao_rural/dados/db.dart';
import 'package:eito_gestao_rural/dados/satelite.dart';
import 'package:eito_gestao_rural/telas/capim.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// GeoTIFF de um pedaço só (256 x 256, 20 m), comprimido como o do satélite.
Uint8List _tiff(double e0, double n0, int bits, int Function(int x, int y) valor) {
  const lado = 256;
  final b = bits ~/ 8, cru = Uint8List(lado * lado * b);
  for (var y = 0; y < lado; y++) {
    var antes = 0;
    for (var x = 0; x < lado; x++) {
      final v = valor(x, y), dif = (v - antes) & (bits == 16 ? 0xFFFF : 0xFF);
      antes = v;
      cru[(y * lado + x) * b] = dif & 0xFF;
      if (b == 2) cru[(y * lado + x) * 2 + 1] = dif >> 8;
    }
  }
  final z = const ZLibEncoder().encode(cru);
  final d = ByteData(400 + z.length);
  d.setUint16(0, 0x4949);
  d.setUint16(2, 42, Endian.little);
  d.setUint32(4, 8, Endian.little);
  final curtos = {256: lado, 257: lado, 258: bits, 259: 8, 317: 2, 322: lado, 323: lado, 324: 400, 325: z.length};
  d.setUint16(8, curtos.length + 2, Endian.little);
  var p = 10;
  for (final MapEntry(key: tag, value: v) in curtos.entries) {
    d.setUint16(p, tag, Endian.little);
    d.setUint16(p + 2, 4, Endian.little);
    d.setUint32(p + 4, 1, Endian.little);
    d.setUint32(p + 8, v, Endian.little);
    p += 12;
  }
  for (final (tag, onde, vs) in [(33550, 200, [20.0, 20.0, 0.0]), (33922, 240, [0.0, 0.0, 0.0, e0, n0, 0.0])]) {
    d.setUint16(p, tag, Endian.little);
    d.setUint16(p + 2, 12, Endian.little);
    d.setUint32(p + 4, vs.length, Endian.little);
    d.setUint32(p + 8, onde, Endian.little);
    for (final (i, v) in vs.indexed) {
      d.setFloat64(onde + i * 8, v, Endian.little);
    }
    p += 12;
  }
  return d.buffer.asUint8List()..setRange(400, 400 + z.length, z);
}

const _pasto = [(lat: -15.30, lng: -49.10), (lat: -15.30, lng: -49.096), (lat: -15.304, lng: -49.096), (lat: -15.304, lng: -49.10)];

/// Três passagens: 22/12 com nuvem, 17/12 limpa e 12/11 limpa e mais verde.
Future<Uint8List> _satelite(String url, {int? de, int? ate}) async {
  if (url.contains('list-type')) {
    final mes = RegExp(r'2026%2F(\d+)').firstMatch(url)?[1];
    final dias = switch (mes) { '12' => ['20261217', '20261222'], '11' => ['20261112'], _ => <String>[] };
    return Uint8List.fromList(
        [for (final d in dias) '<Prefix>sentinel-s2-l2a-cogs/22/L/GJ/2026/$mes/S2B_22LGJ_${d}_0_L2A/</Prefix>'].join().codeUnits);
  }
  final u = utm(_pasto.first), e0 = u.e - 2000, n0 = u.n + 2000;
  final b = url.endsWith('SCL.tif')
      ? _tiff(e0, n0, 8, (x, y) => url.contains('20261222') ? 9 : 4)
      : _tiff(e0, n0, 16, (x, y) => url.endsWith('B04.tif') ? 1000 : (url.contains('20261112') ? 5000 : 3000));
  return Uint8List.sublistView(b, de!, min(ate! + 1, b.length));
}

void main() {
  test('quadro e metros do ponto', () {
    expect(quadroDe((lat: -15.30, lng: -49.10)), '22/L/GJ');
    final u = utm((lat: -15.30, lng: -49.10));
    expect((u.zona, u.e.round(), u.n.round()), (22, 704009, 8307599)); // conferido com o PROJ
  });

  group('com fazenda', () {
    setUp(() async {
      Db.bancoTeste = FakeFirebaseFirestore();
      await Db.iniciar('teste');
      await Db.inserir('piquetes', {
        'nome': 'Pasto da Grota', 'propriedade_id': Db.pid, //
        'contorno': [for (final p in _pasto) {'lat': p.lat, 'lng': p.lng}],
      });
      await Db.inserir('piquetes', {'nome': 'Sem desenho', 'propriedade_id': Db.pid});
    });
    tearDown(Db.encerrar);

    test('pula o dia com nuvem, compara com um mês antes e guarda no piquete', () async {
      expect(await buscarCapim('2026-12-26', baixar: _satelite), 1);
      final p = Db.registros('piquetes').firstWhere((p) => p['nome'] == 'Pasto da Grota');
      final c = capimDe(p)!;
      expect((c.atual.data, c.atual.indice, c.anterior!.data, c.anterior!.indice), ('2026-12-17', 0.5, '2026-11-12', 0.667));
      expect((c.nivel, c.tendencia), (NivelCapim.verde, 'piorando'));
      // De novo: não repete a data.
      await buscarCapim('2026-12-26', baixar: _satelite);
      expect((Db.registro('piquetes', p['id'])!['capim'] as List).length, 2);
      expect(capimDe(Db.registros('piquetes').firstWhere((p) => p['nome'] == 'Sem desenho')), isNull);
    });

    testWidgets('a tela mostra o nível e a tendência', (t) async {
      final p = Db.registros('piquetes').firstWhere((p) => p['nome'] == 'Pasto da Grota');
      await Db.atualizar('piquetes', p['id'] as int, {
        'capim': [{'data': '2026-12-17', 'ndvi': 0.7}, {'data': '2026-11-12', 'ndvi': 0.5}], //
      });
      await t.pumpWidget(const MaterialApp(home: CapimPage()));
      await t.pumpAndSettle();
      expect(find.text('Bem verde'), findsOneWidget);
      expect(find.text('melhorando'), findsOneWidget);
      expect(find.text('Sem desenho'), findsNothing);
    });
  });
}
