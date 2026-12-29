// Cadernos simples da lida, todos no diario (um tipo para cada):
//   cidade     {data, item, qtd, comprado_em, comprado_por}
//   ferramenta {data, item, com, devolvida_em, obs}
//   geladeira  {data, hora, temp}
//   embalagem  {data (compra), produto, qtd, devolver_ate, devolvida_em, onde, tem_foto}
//   aceiro     {data, servico, piquete_id, prazo, feito_em, tem_foto}
//   luz        {data (dia 1 do mês), medidor, kwh, valor}
import 'db.dart';
import 'dia_a_dia.dart' show doDiario, salvarNoDiario;
import 'estoque.dart' show alertasEstoque;

double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';

// ---------- Lista da cidade ----------

List<Reg> listaCidade({bool comprados = false}) => [
      for (final r in doDiario('cidade'))
        if (_dia(r['comprado_em']).isNotEmpty == comprados) r,
    ];

/// O que o estoque diz que está acabando e ainda não está na lista.
List<String> sugestoesCidade(String hoje) {
  final ja = {for (final r in listaCidade()) _t(r['item']).trim().toLowerCase()};
  return {
    for (final a in alertasEstoque(hoje))
      if (!a.texto.startsWith('Venc') && !ja.contains(_t(a.insumo['nome']).trim().toLowerCase())) _t(a.insumo['nome']).trim(),
  }.where((x) => x.isNotEmpty).toList();
}

String textoCidade() => [
      '*Lista da cidade*',
      for (final r in listaCidade()) '• ${r['item']}${_t(r['qtd']).isEmpty ? '' : ': ${r['qtd']}'}',
    ].join('\n');

// ---------- Ferramentas ----------

List<Reg> ferramentas({bool devolvidas = false}) => [
      for (final r in doDiario('ferramenta'))
        if (_dia(r['devolvida_em']).isNotEmpty == devolvidas) r,
    ];

// ---------- Geladeira das vacinas ----------

const geladeiraMin = 2.0, geladeiraMax = 8.0;
bool foraDaFaixa(Reg r) => (_num(r['temp']) ?? 5) < geladeiraMin || (_num(r['temp']) ?? 5) > geladeiraMax;

/// A última medida, se estiver fora de 2 a 8 °C e for de até 3 dias.
Reg? geladeiraFora(String hoje) {
  final r = doDiario('geladeira').firstOrNull;
  return r != null && foraDaFaixa(r) && Db.dataEtapa(_dia(r['data']), 3).compareTo(hoje) >= 0 ? r : null;
}

// ---------- Embalagens de veneno ----------

/// Até 1 ano da compra ou do vencimento do produto (Lei 14.785/2023, artigo 41, § 2º; lido em 29/12/2026).
String prazoEmbalagem(String compra) {
  final d = DateTime.parse('${compra}T00:00:00Z');
  final ultimo = DateTime.utc(d.year + 1, d.month + 1, 0).day;
  return DateTime.utc(d.year + 1, d.month, d.day > ultimo ? ultimo : d.day).toIso8601String().substring(0, 10);
}

List<Reg> embalagens({bool devolvidas = false}) => [
      for (final r in doDiario('embalagem'))
        if (_dia(r['devolvida_em']).isNotEmpty == devolvidas) r,
    ]..sort((a, b) => devolvidas ? _dia(b['devolvida_em']).compareTo(_dia(a['devolvida_em'])) : _dia(a['devolver_ate']).compareTo(_dia(b['devolver_ate'])));

List<Reg> embalagensVencendo(String hoje) =>
    [for (final r in embalagens()) if (_dia(r['devolver_ate']).isNotEmpty && _dia(r['devolver_ate']).compareTo(Db.dataEtapa(hoje, 45)) <= 0) r];

// ---------- Aceiro e fogo ----------

const servicosFogo = [
  'Fazer o aceiro da divisa',
  'Limpar o aceiro da cerca',
  'Limpar em volta da sede e do curral',
  'Abafador, bomba costal e enxada prontos',
  'Tanque de água cheio e com mangueira',
  'Combinar com os vizinhos',
  'Telefone dos bombeiros e da brigada na parede',
];

List<Reg> aceiros() => doDiario('aceiro')
  ..sort((a, b) {
    final fa = _dia(a['feito_em']).isNotEmpty, fb = _dia(b['feito_em']).isNotEmpty;
    return fa != fb ? (fa ? 1 : -1) : _dia(a['prazo']).compareTo(_dia(b['prazo']));
  });

/// Fim de maio, começo da seca no Brasil Central. A pessoa muda.
String prazoAceiro(String hoje) {
  final ano = int.parse(hoje.substring(0, 4));
  return hoje.substring(5).compareTo('05-31') > 0 ? '${ano + 1}-05-31' : '$ano-05-31';
}

/// Põe na lista os serviços que ainda não estão abertos para o [prazo].
Future<void> montarListaFogo(String prazo, String hoje) async {
  final ja = {for (final r in aceiros()) if (_dia(r['prazo']) == prazo) _t(r['servico'])};
  for (final s in servicosFogo) {
    if (!ja.contains(s)) await salvarNoDiario('aceiro', {'data': hoje, 'servico': s, 'prazo': prazo});
  }
}

List<Reg> aceirosVencendo(String hoje) =>
    [for (final r in aceiros()) if (_dia(r['feito_em']).isEmpty && _dia(r['prazo']).isNotEmpty && _dia(r['prazo']).compareTo(Db.dataEtapa(hoje, 30)) <= 0) r];

// ---------- Conta de luz ----------

List<Reg> contasLuz() => doDiario('luz');

/// Quanto o consumo passou da média dos 6 meses anteriores do mesmo medidor (%).
/// null: menos de 3 meses para comparar.
double? acimaDaMedia(Reg r) {
  final antes = [
    for (final x in contasLuz())
      if (_t(x['medidor']) == _t(r['medidor']) && _dia(x['data']).compareTo(_dia(r['data'])) < 0) _num(x['kwh']) ?? 0,
  ].take(6).toList();
  if (antes.length < 3) return null;
  final media = antes.fold(0.0, (s, v) => s + v) / antes.length;
  return media <= 0 ? null : ((_num(r['kwh']) ?? 0) / media - 1) * 100;
}

const disparouLuz = 30.0;

/// A última conta de cada medidor que disparou, se for dos últimos 60 dias.
List<(Reg, double)> luzDisparou(String hoje) {
  final vistos = <String>{};
  return [
    for (final r in contasLuz())
      if (vistos.add(_t(r['medidor'])) && Db.dataEtapa(_dia(r['data']), 60).compareTo(hoje) >= 0)
        if (acimaDaMedia(r) case final p? when p >= disparouLuz) (r, p),
  ];
}
