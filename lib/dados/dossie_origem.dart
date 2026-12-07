// Dossiê de origem para frigorífico e exportação (EUDR e protocolos de
// fornecedores): a fazenda (CAR, área, coordenadas pelo contorno dos
// piquetes), as compras de gado dos últimos 24 meses com vendedor, GTA,
// município e CAR da origem, e as vendas com GTA. Página para imprimir ou
// salvar em PDF. Aponta o que falta (CAR da origem, GTA).
import 'db.dart';
import 'patrimonio.dart' show areaPropriedade;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _esc(Object? v) =>
    '${v ?? ''}'.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
String _br(String iso) => iso.length < 10 ? iso : '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';

/// Centro aproximado da propriedade: média dos pontos dos contornos dos piquetes.
(double lat, double lng)? centroPropriedade() {
  var la = 0.0, lo = 0.0, n = 0;
  for (final q in Db.registros('piquetes')) {
    if (_int(q['propriedade_id']) != Db.pid) continue;
    for (final p in (q['contorno'] as List?) ?? const []) {
      if (p is! Map || _num(p['lat']) == null || _num(p['lng']) == null) continue;
      la += _num(p['lat'])!;
      lo += _num(p['lng'])!;
      n++;
    }
  }
  return n == 0 ? null : (la / n, lo / n);
}

class OrigemCompra {
  OrigemCompra(this.entrada, this.cabecas);
  final Reg entrada;
  final int cabecas;
  bool get semGta => _t(entrada['gta']).trim().isEmpty;
  bool get semCar => _t(entrada['car_origem']).trim().isEmpty;
}

class DossieOrigem {
  DossieOrigem(this.compras, this.vendas, this.centro);
  final List<OrigemCompra> compras;
  final List<Reg> vendas;
  final (double, double)? centro;
  List<String> get pendencias => [
        if (_t(Db.registro('propriedades', Db.pid)?['car']).trim().isEmpty) 'CAR desta propriedade (Propriedades)',
        if (centro == null) 'contorno de ao menos um piquete no Mapa (para as coordenadas)',
        if (compras.any((c) => c.semCar)) '${compras.where((c) => c.semCar).length} compra(s) sem o CAR da fazenda de origem',
        if (compras.any((c) => c.semGta)) '${compras.where((c) => c.semGta).length} compra(s) sem GTA',
      ];
}

DossieOrigem dossieOrigem(String hoje, {int meses = 24}) {
  final h = DateTime.parse(hoje);
  final de = DateTime(h.year, h.month - meses, h.day).toIso8601String().substring(0, 10);
  final cab = <int?, int>{};
  for (final a in Db.registros('animais')) {
    final e = _int(a['entrada_id']);
    if (e != null) cab[e] = (cab[e] ?? 0) + 1;
  }
  final compras = [
    for (final e in Db.registros('entradas'))
      if (_int(e['propriedade_id']) == Db.pid && e['tipo'] == 'Compra' && _dia(e['data']).compareTo(de) >= 0) OrigemCompra(e, cab[_int(e['id'])] ?? 0),
  ]..sort((a, b) => _dia(b.entrada['data']).compareTo(_dia(a.entrada['data'])));
  final vendas = [
    for (final s in Db.registros('saidas'))
      if (_int(s['propriedade_id']) == Db.pid && s['tipo'] == 'Venda' && _dia(s['data']).compareTo(de) >= 0) s,
  ]..sort((a, b) => _dia(b['data']).compareTo(_dia(a['data'])));
  return DossieOrigem(compras, vendas, centroPropriedade());
}

String htmlDossieOrigem(String hoje, {String produtor = '', String cpf = ''}) {
  final d = dossieOrigem(hoje);
  final p = Db.registro('propriedades', Db.pid) ?? const {};
  final c = d.centro;
  final compras = StringBuffer();
  for (final o in d.compras) {
    final e = o.entrada;
    compras.write('<tr><td>${_br(_dia(e['data']))}</td><td>${_esc(e['origem'])}</td><td>${_esc(e['municipio_origem'])}</td>'
        '<td>${o.semCar ? '<span class="falta">falta</span>' : _esc(e['car_origem'])}</td>'
        '<td>${o.semGta ? '<span class="falta">falta</span>' : _esc(e['gta'])}</td><td class="n">${o.cabecas}</td></tr>');
  }
  final vendas = StringBuffer();
  for (final s in d.vendas) {
    vendas.write('<tr><td>${_br(_dia(s['data']))}</td><td>${_esc(s['destino'])}</td><td>${_esc(s['gta'])}</td>'
        '<td class="n">${_esc(s['quantidade'])}</td></tr>');
  }
  return '''<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>Dossiê de origem · ${_esc(p['nome'])}</title>
<style>
@page{size:A4;margin:14mm}body{font-family:-apple-system,"Segoe UI",Roboto,Arial,sans-serif;color:#18201B;font-size:11.5px;margin:0}
h1{font-size:20px;margin:0 0 2px}h2{font-size:13px;margin:16px 0 6px;text-transform:uppercase;color:#00602A;border-bottom:2px solid #00602A;padding-bottom:2px}
.sub{color:#5A675F;margin-bottom:10px}table{width:100%;border-collapse:collapse}td,th{padding:3px 6px;border-bottom:1px solid #E3E8DE;text-align:left}
th{background:#EEF1EA;font-size:10.5px;color:#5A675F}.n{text-align:right}.falta{color:#AE3A2C;font-weight:700}
.grade{display:grid;grid-template-columns:repeat(3,1fr);gap:6px 16px}.grade span{display:block;color:#5A675F;font-size:10.5px}
.nota{margin-top:14px;color:#5A675F;font-size:10px}.ass{margin-top:36px;display:flex;gap:40px}.ass div{flex:1;border-top:1px solid #18201B;padding-top:4px;text-align:center}
</style></head><body>
<h1>Dossiê de origem do gado</h1>
<div class="sub">${_esc(p['nome'])} · posição em ${_br(hoje)} · compras e vendas dos últimos 24 meses · gerado pelo Eito Gestão Rural</div>
<h2>Propriedade</h2>
<div class="grade">
<div><span>Produtor</span><b>${_esc(produtor)}</b>${cpf.isEmpty ? '' : ' · CPF ${_esc(cpf)}'}</div>
<div><span>Imóvel</span><b>${_esc(p['nome'])}</b> ${_esc(p['uf'])}</div>
<div><span>CAR</span><b>${_t(p['car']).isEmpty ? '<span class="falta">falta</span>' : _esc(p['car'])}</b></div>
<div><span>Matrícula</span><b>${_t(p['matricula']).isEmpty ? '-' : _esc(p['matricula'])}</b></div>
<div><span>NIRF / CIB</span><b>${_t(p['lcdpr_cod_itr']).isEmpty ? '-' : _esc(p['lcdpr_cod_itr'])}</b></div>
<div><span>CCIR / Código INCRA</span><b>${_t(p['ccir']).isEmpty ? '-' : _esc(p['ccir'])} / ${_t(p['codigo_incra']).isEmpty ? '-' : _esc(p['codigo_incra'])}</b></div>
<div><span>Área total</span><b>${areaPropriedade(p).toStringAsFixed(1).replaceAll('.', ',')} ha</b></div>
<div><span>Coordenadas (centro aproximado)</span><b>${c == null ? '<span class="falta">sem contorno no mapa</span>' : '${c.$1.toStringAsFixed(5)}, ${c.$2.toStringAsFixed(5)}'}</b></div>
</div>
<h2>Compras de gado (fornecedores diretos)</h2>
<table><tr><th>Data</th><th>Vendedor</th><th>Município/UF</th><th>CAR da origem</th><th>GTA</th><th class="n">Cab.</th></tr>
${compras.isEmpty ? '<tr><td colspan="6">Nenhuma compra no período</td></tr>' : '$compras'}</table>
<h2>Vendas de gado</h2>
<table><tr><th>Data</th><th>Comprador/destino</th><th>GTA</th><th class="n">Cab.</th></tr>
${vendas.isEmpty ? '<tr><td colspan="4">Nenhuma venda no período</td></tr>' : '$vendas'}</table>
${d.pendencias.isEmpty ? '' : '<h2>Falta completar</h2><ul>${d.pendencias.map((x) => '<li>${_esc(x)}</li>').join()}</ul>'}
<div class="nota">Informações lançadas pelo produtor no aplicativo. A análise socioambiental (desmatamento, embargos, terras protegidas)
é feita pelo frigorífico ou pela certificadora com o CAR e as coordenadas acima.</div>
<div class="ass"><div>${produtor.isEmpty ? 'Produtor' : _esc(produtor)}</div><div>Data</div></div>
</body></html>''';
}
