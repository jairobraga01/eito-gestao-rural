// Verde do pasto (NDVI) pelas imagens abertas do satélite Sentinel-2, da
// Agência Espacial Europeia: passa a cada poucos dias, com pontos de 10 m.
// As imagens ficam públicas na Amazon (sentinel-cogs), sem chave nem custo.
// O app baixa só os pedaços que cobrem a fazenda, não a imagem inteira.
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZLibDecoder;

typedef PontoSat = ({double lat, double lng});

/// Baixa os bytes [de]..[ate] de um endereço (tudo, sem eles).
typedef Baixar = Future<Uint8List> Function(String url, {int? de, int? ate});

const _base = 'https://sentinel-cogs.s3.us-west-2.amazonaws.com';

// ---------- Onde a fazenda cai na grade do satélite ----------

/// Coordenada em metros (UTM), a mesma das imagens. [zona]: para um pasto na
/// divisa de duas zonas ficar todo na mesma.
({int zona, double e, double n}) utm(PontoSat p, {int? zona}) {
  final z = zona ?? ((p.lng + 180) / 6).floor() + 1;
  const a = 6378137.0, f = 1 / 298.257223563, k0 = 0.9996;
  const e2 = f * (2 - f), ep2 = e2 / (1 - e2);
  final lat = p.lat * pi / 180, dl = (p.lng - (z * 6 - 183)) * pi / 180;
  final s = sin(lat), c = cos(lat), t = tan(lat) * tan(lat), cc = ep2 * c * c, al = dl * c;
  final nn = a / sqrt(1 - e2 * s * s);
  final m = a *
      ((1 - e2 / 4 - 3 * e2 * e2 / 64 - 5 * e2 * e2 * e2 / 256) * lat -
          (3 * e2 / 8 + 3 * e2 * e2 / 32 + 45 * e2 * e2 * e2 / 1024) * sin(2 * lat) +
          (15 * e2 * e2 / 256 + 45 * e2 * e2 * e2 / 1024) * sin(4 * lat) -
          (35 * e2 * e2 * e2 / 3072) * sin(6 * lat));
  final x = k0 * nn * (al + (1 - t + cc) * pow(al, 3) / 6 + (5 - 18 * t + t * t + 72 * cc - 58 * ep2) * pow(al, 5) / 120) + 500000;
  final y = k0 *
      (m +
          nn *
              tan(lat) *
              (al * al / 2 +
                  (5 - t + 9 * cc + 4 * cc * cc) * pow(al, 4) / 24 +
                  (61 - 58 * t + t * t + 600 * cc - 330 * ep2) * pow(al, 6) / 720));
  return (zona: z, e: x, n: p.lat < 0 ? y + 10000000 : y);
}

/// Quadro do satélite que cobre o ponto, como pasta: "22/L/HK".
String quadroDe(PontoSat p) {
  final u = utm(p);
  const colunas = 'ABCDEFGHJKLMNPQRSTUVWXYZ', linhas = 'ABCDEFGHJKLMNPQRSTUV', faixas = 'CDEFGHJKLMNPQRSTUVWX';
  final col = colunas[(((u.zona - 1) % 3) * 8 + (u.e / 100000).floor() - 1) % 24];
  final lin = linhas[((u.n / 100000).floor() + (u.zona.isEven ? 5 : 0)) % 20];
  return '${u.zona}/${faixas[((p.lat + 80) / 8).floor().clamp(0, 19)]}/$col$lin';
}

// ---------- Imagens disponíveis ----------

class CenaSat {
  const CenaSat(this.pasta, this.data);

  /// Endereço da pasta, com a barra no fim.
  final String pasta;

  /// aaaa-mm-dd
  final String data;
}

/// Lê a lista de pastas de um mês ("S2A_22LHK_20261216_0_L2A/").
List<CenaSat> cenasDaLista(String xml) => [
      for (final m in RegExp(r'<Prefix>([^<]*/S2\w_\w+_(\d{4})(\d\d)(\d\d)_\d+_L2A/)</Prefix>').allMatches(xml))
        CenaSat('$_base/${m[1]}', '${m[2]}-${m[3]}-${m[4]}'),
    ];

/// Imagens do [quadro], da mais nova para a mais antiga, do mês de [hoje] e dos [meses] anteriores.
Future<List<CenaSat>> cenas(String quadro, String hoje, Baixar baixar, {int meses = 3}) async {
  final ano = int.parse(hoje.substring(0, 4)), mes = int.parse(hoje.substring(5, 7));
  final listas = await Future.wait([
    for (var i = 0; i <= meses; i++)
      () async {
        final d = DateTime(ano, mes - i);
        final pasta = Uri.encodeQueryComponent('sentinel-s2-l2a-cogs/$quadro/${d.year}/${d.month}/');
        return cenasDaLista(String.fromCharCodes(await baixar('$_base/?list-type=2&delimiter=/&prefix=$pasta')));
      }(),
  ]);
  return [for (final l in listas) ...l]..sort((a, b) => b.data.compareTo(a.data));
}

// ---------- Leitura da imagem (GeoTIFF em pedaços) ----------

class _Nivel {
  _Nivel(this.largura, this.altura, this.lado, this.bits, this.preditor, this.onde, this.tamanho);
  final int largura, altura, lado, bits, preditor;
  final List<int> onde, tamanho;
}

/// Uma faixa da imagem, com ponto de 20 m.
class ImagemSat {
  ImagemSat._(this.url, this._nivel, this._baixar, this.e0, this.n0, this.metros);
  final String url;
  final _Nivel _nivel;
  final Baixar _baixar;

  /// Canto de cima, à esquerda, e o tamanho do ponto, em metros.
  final double e0, n0, metros;
  final _pedacos = <int, Uint16List>{};

  static const _cabecalho = 32768;

  static Future<ImagemSat> abrir(String url, Baixar baixar) async {
    var b = await baixar(url, de: 0, ate: _cabecalho - 1);
    var d = ByteData.sublistView(b);
    if (d.getUint16(0) != 0x4949 || d.getUint16(2, Endian.little) != 42) throw const FormatException('Imagem em outro formato.');
    final niveis = <_Nivel>[];
    double e0 = 0, n0 = 0, metros = 0;
    var p = d.getUint32(4, Endian.little);
    while (p != 0) {
      Future<void> garantir(int ate) async {
        if (ate <= b.length) return;
        b = await baixar(url, de: 0, ate: ate + _cabecalho);
        d = ByteData.sublistView(b);
        if (ate > b.length) throw const FormatException('Imagem incompleta.');
      }

      await garantir(p + 2);
      final n = d.getUint16(p, Endian.little);
      await garantir(p + 6 + n * 12);
      final v = <int, List<num>>{};
      for (var i = 0; i < n; i++) {
        final q = p + 2 + i * 12;
        final tag = d.getUint16(q, Endian.little), tipo = d.getUint16(q + 2, Endian.little), qtd = d.getUint32(q + 4, Endian.little);
        final bytes = switch (tipo) { 3 => 2, 4 => 4, 12 => 8, _ => 0 };
        if (bytes == 0) continue;
        final ini = bytes * qtd <= 4 ? q + 8 : d.getUint32(q + 8, Endian.little);
        await garantir(ini + bytes * qtd);
        v[tag] = [
          for (var k = 0; k < qtd; k++)
            switch (tipo) {
              3 => d.getUint16(ini + k * 2, Endian.little),
              4 => d.getUint32(ini + k * 4, Endian.little),
              _ => d.getFloat64(ini + k * 8, Endian.little),
            },
        ];
      }
      int um(int tag, int padrao) => v[tag]?.first.toInt() ?? padrao;
      if (niveis.isEmpty) {
        metros = v[33550]!.first.toDouble();
        e0 = v[33922]![3].toDouble();
        n0 = v[33922]![4].toDouble();
      }
      if (um(259, 1) != 8 || v[324] == null) throw const FormatException('Imagem em outro formato.');
      niveis.add(_Nivel(um(256, 0), um(257, 0), um(322, 0), um(258, 8), um(317, 1), v[324]!.cast<int>(), v[325]!.cast<int>()));
      p = d.getUint32(p + 2 + n * 12, Endian.little);
    }
    // Os pontos de 20 m bastam para um pasto e gastam 4 vezes menos internet que os de 10 m.
    final alvo = niveis.first.largura * metros / 20;
    final nivel = niveis.reduce((a, b) => (a.largura - alvo).abs() <= (b.largura - alvo).abs() ? a : b);
    return ImagemSat._(url, nivel, baixar, e0, n0, metros * niveis.first.largura / nivel.largura);
  }

  int get _porLinha => (_nivel.largura / _nivel.lado).ceil();
  int _pedacoDe(int x, int y) => (y ~/ _nivel.lado) * _porLinha + x ~/ _nivel.lado;
  (int, int)? _ponto(double e, double n) {
    final x = ((e - e0) / metros).floor(), y = ((n0 - n) / metros).floor();
    return x < 0 || y < 0 || x >= _nivel.largura || y >= _nivel.altura ? null : (x, y);
  }

  /// Baixa os pedaços que cobrem os pontos.
  Future<void> carregar(Iterable<(double, double)> pontos) async {
    final faltam = {
      for (final (e, n) in pontos)
        if (_ponto(e, n) case (final x, final y)) _pedacoDe(x, y),
    }..removeAll(_pedacos.keys);
    for (final i in faltam) {
      final tam = _nivel.tamanho[i], lado = _nivel.lado;
      final r = Uint16List(lado * lado);
      if (tam > 0) {
        final cru = await _baixar(url, de: _nivel.onde[i], ate: _nivel.onde[i] + tam - 1);
        final b = Uint8List.fromList(const ZLibDecoder().decodeBytes(cru));
        final dois = _nivel.bits == 16;
        for (var y = 0; y < lado; y++) {
          var antes = 0;
          for (var x = 0; x < lado; x++) {
            final k = y * lado + x;
            var v = dois ? b[k * 2] | b[k * 2 + 1] << 8 : b[k];
            if (_nivel.preditor == 2) antes = v = (v + antes) & (dois ? 0xFFFF : 0xFF);
            r[k] = v;
          }
        }
      }
      _pedacos[i] = r;
    }
  }

  /// Valor no ponto (0 = sem imagem). Chame [carregar] antes.
  int valor(double e, double n) {
    final p = _ponto(e, n);
    if (p == null) return 0;
    final (x, y) = p;
    return _pedacos[_pedacoDe(x, y)]?[(y % _nivel.lado) * _nivel.lado + x % _nivel.lado] ?? 0;
  }
}

// ---------- Verde de cada pasto ----------

/// O verde de um pasto em um dia: de 0 (terra nua ou capim seco) a perto de 1 (capim fechado e verde).
class VerdeDoPasto {
  const VerdeDoPasto(this.data, this.indice);
  final String data;
  final double indice;
}

/// Pontos a cada 20 m dentro do contorno, em metros na zona do primeiro canto.
List<(double, double)> pontosDentro(List<PontoSat> contorno) {
  if (contorno.length < 3) return const [];
  final zona = utm(contorno.first).zona;
  final c = [for (final p in contorno) utm(p, zona: zona)];
  double menor(Iterable<double> v) => v.reduce(min);
  double maior(Iterable<double> v) => v.reduce(max);
  final r = <(double, double)>[];
  // Fazenda muito grande: espaça os pontos para não passar de uns 10 mil.
  final larg = maior(c.map((p) => p.e)) - menor(c.map((p) => p.e)), alt = maior(c.map((p) => p.n)) - menor(c.map((p) => p.n));
  final passo = max(20.0, sqrt(larg * alt / 10000));
  for (var y = menor(c.map((p) => p.n)) + passo / 2; y < maior(c.map((p) => p.n)); y += passo) {
    for (var x = menor(c.map((p) => p.e)) + passo / 2; x < maior(c.map((p) => p.e)); x += passo) {
      var dentro = false;
      for (var i = 0, j = c.length - 1; i < c.length; j = i++) {
        final a = c[i], b = c[j];
        if ((a.n > y) != (b.n > y) && x < (b.e - a.e) * (y - a.n) / (b.n - a.n) + a.e) dentro = !dentro;
      }
      if (dentro) r.add((x, y));
    }
  }
  return r;
}

/// Só chão e capim: fora nuvem, sombra, água e falha da imagem.
bool _limpo(int classe) => classe == 4 || classe == 5 || classe == 7;

/// O verde atual e o de cerca de um mês antes de cada contorno (pela chave).
/// Pula os dias com nuvem em cima do pasto.
Future<Map<int, List<VerdeDoPasto>>> verdeDosPastos(Map<int, List<PontoSat>> contornos, String hoje, Baixar baixar,
    {void Function(String)? aviso, int maximo = 24}) async {
  final r = <int, List<VerdeDoPasto>>{};
  final pontos = {for (final MapEntry(:key, :value) in contornos.entries) key: pontosDentro(value)}..removeWhere((_, p) => p.isEmpty);
  final grupos = <String, List<int>>{};
  for (final k in pontos.keys) {
    final c = contornos[k]!;
    final meio = (
      lat: c.map((p) => p.lat).reduce((a, b) => a + b) / c.length,
      lng: c.map((p) => p.lng).reduce((a, b) => a + b) / c.length,
    );
    (grupos[quadroDe(meio)] ??= []).add(k);
  }
  for (final MapEntry(key: quadro, value: chaves) in grupos.entries) {
    aviso?.call('Procurando as imagens mais novas…');
    var olhadas = 0;
    for (final cena in await cenas(quadro, hoje, baixar)) {
      // O primeiro dia limpo; depois, um dia pelo menos 25 dias mais velho.
      final esperam = [
        for (final k in chaves)
          if (r[k] == null || r[k]!.length == 1 && _dias(cena.data, r[k]!.first.data) >= 25) k,
      ];
      if (chaves.every((k) => (r[k]?.length ?? 0) >= 2) || olhadas >= maximo) break;
      if (esperam.isEmpty) continue;
      olhadas++;
      aviso?.call('Vendo a imagem de ${cena.data.substring(8)}/${cena.data.substring(5, 7)}…');
      final classe = await ImagemSat.abrir('${cena.pasta}SCL.tif', baixar);
      await classe.carregar([for (final k in esperam) ...pontos[k]!]);
      final bons = <int, List<(double, double)>>{};
      for (final k in esperam) {
        final limpos = [for (final (e, n) in pontos[k]!) if (_limpo(classe.valor(e, n))) (e, n)];
        if (limpos.length >= pontos[k]!.length * 0.7) bons[k] = limpos;
      }
      if (bons.isEmpty) continue;
      final faixas = await Future.wait([for (final f in ['B04', 'B08']) ImagemSat.abrir('${cena.pasta}$f.tif', baixar)]);
      for (final f in faixas) {
        await f.carregar(bons.values.expand((x) => x));
      }
      for (final MapEntry(key: k, value: ps) in bons.entries) {
        var soma = 0.0, n = 0;
        for (final (e, y) in ps) {
          final v = faixas[0].valor(e, y), iv = faixas[1].valor(e, y);
          if (v == 0 || iv == 0) continue;
          soma += (iv - v) / (iv + v);
          n++;
        }
        if (n > 0) (r[k] ??= []).add(VerdeDoPasto(cena.data, double.parse((soma / n).toStringAsFixed(3))));
      }
    }
  }
  return r;
}

int _dias(String de, String ate) => DateTime.parse('${ate}T00:00:00Z').difference(DateTime.parse('${de}T00:00:00Z')).inDays;
