// Simulador "e se…": parte dos números da fazenda (área de pasto, lotação,
// ganho de peso, preço da arroba e custo por cabeça) e mostra o efeito de
// mudar um ou mais deles na produção de arrobas, no faturamento e na margem
// do ano. Conta simples, para comparar cenários — não é um orçamento.
import 'db.dart';
import 'forragem.dart' show orcamentoForrageiro;
import 'gestao.dart' show ajustesArroba;
import 'mapa.dart' show kgPorUa;
import 'metas.dart' show gmdRecente;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

class Cenario {
  const Cenario({
    required this.areaHa,
    required this.lotacao,
    required this.gmd,
    required this.precoArroba,
    required this.custoCabMes,
    required this.rendimento,
    required this.pesoMedio,
  });
  final double areaHa, lotacao, gmd, precoArroba, custoCabMes, rendimento, pesoMedio;

  Cenario copia({double? areaHa, double? lotacao, double? gmd, double? precoArroba, double? custoCabMes, double? rendimento}) => Cenario(
        areaHa: areaHa ?? this.areaHa,
        lotacao: lotacao ?? this.lotacao,
        gmd: gmd ?? this.gmd,
        precoArroba: precoArroba ?? this.precoArroba,
        custoCabMes: custoCabMes ?? this.custoCabMes,
        rendimento: rendimento ?? this.rendimento,
        pesoMedio: pesoMedio,
      );

  /// Cabeças que cabem: área × lotação (UA/ha) × 450 kg ÷ peso médio.
  double get cabecas => pesoMedio <= 0 ? 0 : areaHa * lotacao * kgPorUa / pesoMedio;
  double get kgGanhosAno => cabecas * gmd * 365;

  /// Arrobas produzidas (carcaça) no ano.
  double get arrobas => kgGanhosAno * rendimento / 15;
  double get arrobasPorHa => areaHa <= 0 ? 0 : arrobas / areaHa;
  double get faturamento => arrobas * precoArroba;
  double get custo => cabecas * custoCabMes * 12;
  double get margem => faturamento - custo;
  double get margemPorHa => areaHa <= 0 ? 0 : margem / areaHa;
  double? get custoPorArroba => arrobas <= 0 ? null : custo / arrobas;
}

/// Cenário de hoje, pelos lançamentos (com valores típicos onde faltar dado).
Cenario cenarioAtual(String hoje) {
  final o = orcamentoForrageiro();
  final prop = Db.registro('propriedades', Db.pid);
  final area = _num(prop?['area_pastagem']) ?? (o.areaComCapacidade > 0 ? o.areaComCapacidade : 100);
  final (rend, arroba) = ajustesArroba();
  // Peso médio e cabeças ativas.
  final ultimo = <int, double>{};
  final datas = <int, String>{};
  for (final p in Db.registros('pesagens')) {
    final id = _int(p['animal_id']);
    if (id == null || p['peso'] is! num) continue;
    final d = _dia(p['data']);
    if ((datas[id] ?? '').compareTo(d) <= 0) {
      datas[id] = d;
      ultimo[id] = (p['peso'] as num).toDouble();
    }
  }
  var n = 0, soma = 0.0, pesados = 0;
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid || a['status'] != 'Ativo') continue;
    n++;
    final p = ultimo[_int(a['id'])];
    if (p != null) {
      soma += p;
      pesados++;
    }
  }
  final pesoMedio = pesados == 0 ? 350.0 : soma / pesados;
  final lot = area > 0 && o.uaAtual > 0 ? o.uaAtual / area : 1.0;
  // Custo por cabeça por mês: custos dos últimos 12 meses ÷ cabeças ÷ 12.
  final de = DateTime.parse(hoje).subtract(const Duration(days: 365)).toIso8601String().substring(0, 10);
  var custos = 0.0;
  for (final c in Db.registros('custos')) {
    if (_int(c['propriedade_id']) != Db.pid) continue;
    final d = _dia(c['data']);
    if (d.compareTo(de) >= 0 && d.compareTo(hoje) <= 0) custos += _num(c['valor']) ?? 0;
  }
  return Cenario(
    areaHa: area,
    lotacao: double.parse(lot.toStringAsFixed(2)),
    gmd: double.parse((gmdRecente(hoje) ?? 0.45).toStringAsFixed(3)),
    precoArroba: arroba ?? 300,
    custoCabMes: n == 0 || custos == 0 ? 60 : double.parse((custos / n / 12).toStringAsFixed(2)),
    rendimento: rend,
    pesoMedio: pesoMedio,
  );
}
