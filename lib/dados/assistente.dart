// "Pergunte ao Eito": responde perguntas sobre a fazenda com os dados que
// já estão no aparelho, sem internet e sem mandar nada para fora.
// Entende frases do dia a dia ("quantas vacas vazias?", "quanto gastei
// esse mês?", "partos dos próximos 30 dias", "pior GMD do lote recria",
// "brinco 123") e devolve um texto curto e, quando faz sentido, a lista
// dos animais para abrir a ficha.
import 'db.dart';
import 'dividas.dart' show parcelasAVencer;
import 'financeiro.dart' show gastosDaProducao;
import 'iatf.dart' show SituacaoIatf, situacaoServico;
import 'indicadores.dart' show emCarencia;
import 'patrimonio.dart' show calcularPatrimonio;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _n(Object? v) => v is num ? v.toDouble() : 0;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _dois(int n) => n.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year}-${_dois(d.month)}-${_dois(d.day)}';

int _dias(String de, String ate) {
  final a = DateTime.parse(de.substring(0, 10)), b = DateTime.parse(ate.substring(0, 10));
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

String _somaDias(String iso, int dias) {
  final d = DateTime.parse(iso);
  return _iso(DateTime(d.year, d.month, d.day + dias));
}

String _br(String iso) => iso.length < 10 ? '-' : '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';

String _num(double v, [int casas = 1]) {
  final s = v.toStringAsFixed(casas).split('.');
  final inteiro = s[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return casas == 0 ? inteiro : '$inteiro,${s[1]}';
}

String _reais(double v) => 'R\$ ${_num(v, 2)}';
String _cab(int n) => '$n ${n == 1 ? 'cabeça' : 'cabeças'}';

/// Tira acentos e deixa minúsculo, para comparar o que a pessoa falou.
String normalizar(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const para = 'aaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = de.indexOf(ch);
    b.write(i < 0 ? ch : para[i]);
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

class Resposta {
  Resposta(this.texto,
      {this.animais = const [], this.detalhes = const [], this.ficha = false, this.entendeu = true, this.daIa = false});
  final String texto;

  /// false quando o app não reconheceu a pergunta (aí a tela pode perguntar à IA).
  final bool entendeu;

  /// Resposta escrita pela IA (Gemini), não pelas contas do app.
  final bool daIa;

  /// Resumo de um animal só (os detalhes são dele, não uma linha por animal).
  final bool ficha;

  /// Animais citados na resposta (a tela mostra a lista para abrir a ficha).
  final List<Reg> animais;

  /// Linhas extras (sem animal), por exemplo custos por categoria.
  final List<String> detalhes;
}

/// Perguntas de exemplo mostradas na tela.
const exemplosPergunta = [
  'Quantos animais eu tenho?',
  'Quantas vacas estão vazias?',
  'Partos dos próximos 30 dias',
  'Animais em carência',
  'Pior GMD do rebanho',
  'Peso médio do lote recria',
  'Animais sem pesar há 90 dias',
  'Quanto gastei este mês?',
  'Quanto vendi este ano?',
  'Quanto choveu este ano?',
  'Parcelas que vencem nos próximos 60 dias',
  'Quanto vale o rebanho?',
  'Brinco 123',
];

// ---------- Período falado ----------

class _Periodo {
  _Periodo(this.de, this.ate, this.nome);
  final String de, ate, nome;
  bool contem(String d) => d.compareTo(de) >= 0 && d.compareTo(ate) <= 0;
}

_Periodo _periodo(String q, String hoje, {String padrao = 'mes'}) {
  final h = DateTime.parse(hoje);
  final ano = RegExp(r'\b(20\d\d)\b').firstMatch(q);
  if (ano != null) return _Periodo('${ano[1]}-01-01', '${ano[1]}-12-31', 'em ${ano[1]}');
  final ndias = RegExp(r'(\d+) dias').firstMatch(q);
  if (ndias != null && RegExp(r'ultimos|passad').hasMatch(q)) {
    return _Periodo(_somaDias(hoje, -int.parse(ndias[1]!)), hoje, 'nos últimos ${ndias[1]} dias');
  }
  if (q.contains('hoje')) return _Periodo(hoje, hoje, 'hoje');
  if (q.contains('semana')) return _Periodo(_somaDias(hoje, -(h.weekday - 1)), hoje, 'nesta semana');
  if (RegExp(r'\bmes passado\b|\bultimo mes\b').hasMatch(q)) {
    final i = DateTime(h.year, h.month - 1, 1), f = DateTime(h.year, h.month, 0);
    return _Periodo(_iso(i), _iso(f), 'no mês passado');
  }
  if (RegExp(r'\bano passado\b').hasMatch(q)) return _Periodo('${h.year - 1}-01-01', '${h.year - 1}-12-31', 'em ${h.year - 1}');
  if (RegExp(r'\bano\b').hasMatch(q) || (padrao == 'ano' && !RegExp(r'\bmes\b').hasMatch(q))) return _Periodo('${h.year}-01-01', hoje, 'neste ano');
  return _Periodo(_iso(DateTime(h.year, h.month, 1)), hoje, 'neste mês');
}

int? _numeroDias(String q) {
  final m = RegExp(r'(\d+) dias').firstMatch(q);
  return m == null ? null : int.parse(m[1]!);
}

// ---------- Dados ----------

Iterable<Reg> _ativos() =>
    Db.registros('animais').where((a) => _int(a['propriedade_id']) == Db.pid && a['status'] == 'Ativo');

Map<int, List<Reg>> _pesagensPorAnimal() {
  final r = <int, List<Reg>>{};
  for (final p in Db.registros('pesagens')) {
    final id = _int(p['animal_id']);
    if (id == null || p['peso'] is! num || _dia(p['data']).length != 10) continue;
    r.putIfAbsent(id, () => []).add(p);
  }
  for (final l in r.values) {
    l.sort((a, b) => _dia(a['data']).compareTo(_dia(b['data'])));
  }
  return r;
}

/// GMD entre as duas últimas pesagens com pelo menos 1 dia entre elas.
double? _gmd(List<Reg>? ps) {
  if (ps == null || ps.length < 2) return null;
  final u = ps.last;
  for (var i = ps.length - 2; i >= 0; i--) {
    final d = _dias(_dia(ps[i]['data']), _dia(u['data']));
    if (d >= 1) return (_n(u['peso']) - _n(ps[i]['peso'])) / d;
  }
  return null;
}

Reg? _ultimoServico(int femeaId) {
  Reg? r;
  for (final s in Db.servicosDaFemea(femeaId)) {
    if (_int(s['femea_id']) != femeaId) continue;
    if (r == null || _dia(s['data']).compareTo(_dia(r['data'])) > 0) r = s;
  }
  return r;
}

/// Lote ou piquete citado na pergunta (pelo nome).
(String tipo, Reg reg)? _localCitado(String q) {
  (String, Reg)? achado;
  var maior = 0;
  for (final (tipo, tabela) in const [('lote', 'lotes'), ('piquete', 'piquetes')]) {
    for (final r in Db.registros(tabela)) {
      if (_int(r['propriedade_id']) != Db.pid) continue;
      final nome = normalizar(_t(r['nome']));
      if (nome.length < 2) continue;
      if (RegExp('(^|[^a-z0-9])${RegExp.escape(nome)}(\$|[^a-z0-9])').hasMatch(q) && nome.length > maior) {
        maior = nome.length;
        achado = (tipo, r);
      }
    }
  }
  return achado;
}

Iterable<Reg> _filtrarLocal(Iterable<Reg> animais, (String, Reg)? local) {
  if (local == null) return animais;
  final id = _int(local.$2['id']);
  final campo = local.$1 == 'lote' ? 'lote_id' : 'piquete_id';
  return animais.where((a) => _int(a[campo]) == id);
}

String _onde((String, Reg)? local) => local == null ? '' : ' no ${local.$1} ${_t(local.$2['nome'])}';

/// Filtro por tipo de animal falado (vacas, bezerros, machos...).
(String, bool Function(Reg))? _tipoAnimal(String q) {
  bool cat(Reg a, List<String> c) => c.contains(_t(a['categoria']).toLowerCase());
  if (RegExp(r'\bvacas?\b|\bmatriz|\bmatrizes\b').hasMatch(q)) return ('vacas', (a) => ehVaca(a['categoria']));
  if (RegExp(r'\bnovilhas?\b').hasMatch(q)) return ('novilhas', (a) => cat(a, ['novilha']));
  if (RegExp(r'\bbezerras\b').hasMatch(q)) return ('bezerras', (a) => cat(a, ['bezerra']));
  if (RegExp(r'\bbezerros?\b').hasMatch(q)) return ('bezerros', (a) => cat(a, ['bezerro', 'bezerra']));
  if (RegExp(r'\bgarrotes?\b').hasMatch(q)) return ('garrotes', (a) => cat(a, ['garrote']));
  if (RegExp(r'\bbois\b|\bboi\b').hasMatch(q)) return ('bois', (a) => cat(a, ['boi']));
  if (RegExp(r'\btouros?\b').hasMatch(q)) return ('touros', (a) => cat(a, ['touro']));
  if (RegExp(r'\bfemeas?\b').hasMatch(q)) return ('fêmeas', (a) => a['sexo'] == 'F');
  if (RegExp(r'\bmachos?\b').hasMatch(q)) return ('machos', (a) => a['sexo'] == 'M');
  return null;
}

String _rot(Reg a) {
  final n = _t(a['nome']).trim();
  return n.isEmpty ? 'Brinco ${a['brinco']}' : '${a['brinco']} · $n';
}

// ---------- Respostas ----------

/// Responde a [pergunta] com os dados da propriedade aberta. [hoje] em yyyy-mm-dd.
Resposta responder(String pergunta, String hoje) {
  final q = normalizar(pergunta);
  if (q.isEmpty) return Resposta('Faça uma pergunta sobre a fazenda.');
  final local = _localCitado(q);

  // Um animal: "brinco 123", "vaca 45", "animal 7".
  final brinco = RegExp(r'\b(?:brinco|animal|vaca|boi|bezerr[oa]|novilha|touro|numero|n)\s*(?:n[ºo°]?\s*)?([a-z]?\d[\w-]*)').firstMatch(q);
  if (brinco != null && !RegExp(r'quant|quais|lista').hasMatch(q)) {
    return _animal(brinco[1]!, hoje);
  }

  if (RegExp(r'carencia').hasMatch(q)) return _carencia(hoje);
  if (RegExp(r'vazia|vazias|nao prenhe|falhada').hasMatch(q)) return _vazias(q, hoje, local);
  if (RegExp(r'part[oa]|parir|pari[cç]|nascer|vao parir').hasMatch(q) && !RegExp(r'nasceram|nascimentos').hasMatch(q)) {
    return _partos(q, hoje);
  }
  if (RegExp(r'prenhe|prenha|gestante|cheia').hasMatch(q)) return _prenhes(q, local);
  if (RegExp(r'sem pes|nao pesad|sem pesagem|faz tempo que nao pes').hasMatch(q)) return _semPesar(q, hoje, local);
  if (RegExp(r'\bgmd\b|ganho|engord').hasMatch(q)) return _gmdResposta(q, local);
  if (RegExp(r'peso medio|pesam em media|media de peso|peso do lote|quanto pesa').hasMatch(q)) return _pesoMedio(q, local);
  // Peão, veterinário e zootecnista não veem o financeiro.
  final financeiro = RegExp(r'gast|custo|despesa|paguei|vend|receita|fatur|parcela|divida|financiamento|emprestimo|quanto vale|\bvale\b|patrimonio|valor do rebanho')
      .hasMatch(q);
  if (financeiro && Db.ehCampo) return Resposta('O seu acesso na equipe não inclui o financeiro.');
  if (RegExp(r'gast|custo|despesa|paguei').hasMatch(q)) return _custos(q, hoje);
  if (RegExp(r'vend|receita|faturei|faturamento').hasMatch(q)) return _vendas(q, hoje);
  if (RegExp(r'chuv|chove|milimetro').hasMatch(q)) return _chuva(q, hoje);
  if (RegExp(r'morr|morte|obito|perdi').hasMatch(q)) return _mortes(q, hoje);
  if (RegExp(r'nasceram|nascimentos|quantos nasc').hasMatch(q)) return _nascimentos(q, hoje);
  if (RegExp(r'parcela|divida|vence|financiamento|emprestimo').hasMatch(q)) return _parcelas(q, hoje);
  if (RegExp(r'vale|valor do rebanho|patrimonio|quanto vale').hasMatch(q)) return _valor();
  if (RegExp(r'quant|total|tenho|cabecas|rebanho|animais').hasMatch(q)) return _contagem(q, local);

  return Resposta('Ainda não sei responder isso. Tente uma destas perguntas:',
      detalhes: exemplosPergunta, entendeu: false);
}

Resposta _animal(String codigo, String hoje) {
  final c = codigo.toLowerCase();
  Reg? a;
  for (final x in Db.registros('animais')) {
    if (_int(x['propriedade_id']) != Db.pid) continue;
    // Brinco como na busca do app ("1" acha "01", "A-12" acha "A12").
    if (Db.codigoBrinco(_t(x['brinco'])) == Db.codigoBrinco(codigo) ||
        [x['rfid'], x['sisbov']].any((v) => _t(v).toLowerCase() == c)) {
      if (a == null || (x['status'] == 'Ativo' && a['status'] != 'Ativo')) a = x;
    }
  }
  if (a == null) return Resposta('Não achei o brinco $codigo nesta propriedade.');
  final id = _int(a['id'])!;
  final ps = _pesagensPorAnimal()[id];
  final linhas = <String>[
    [_t(a['categoria']), a['sexo'] == 'F' ? 'fêmea' : 'macho', _t(a['raca'])].where((s) => s.isNotEmpty).join(', '),
    if (_dia(a['nascimento']).length == 10) 'Nasceu em ${_br(_dia(a['nascimento']))}',
    if (Db.registro('lotes', a['lote_id']) case final l?) 'Lote ${l['nome']}',
    if (Db.registro('piquetes', a['piquete_id']) case final p?) 'Piquete ${p['nome']}',
    if (ps != null && ps.isNotEmpty) 'Último peso ${_num(_n(ps.last['peso']))} kg em ${_br(_dia(ps.last['data']))}',
    if (_gmd(ps) case final g?) 'GMD ${_num(g, 3)} kg/dia',
    if (a['sexo'] == 'F')
      (switch (situacaoServico(_ultimoServico(id))) {
        SituacaoIatf.prenhe => 'Prenhe${_ultimoServico(id)?['parto_previsto'] != null ? ', parto previsto ${_br(_t(_ultimoServico(id)!['parto_previsto']))}' : ''}',
        SituacaoIatf.vazia || SituacaoIatf.perda => 'Vazia no último diagnóstico',
        SituacaoIatf.aguardando => 'Aguardando diagnóstico',
        _ => 'Sem serviço lançado',
      }),
    if (emCarencia([id], hoje).firstOrNull case final c?) 'Em carência (${c.produto}) até ${_br(c.libera)}',
    if (a['status'] != 'Ativo') 'Situação: ${a['status']}',
  ];
  return Resposta(_rot(a), animais: [a], detalhes: linhas, ficha: true);
}

Resposta _carencia(String hoje) {
  final l = emCarencia(_ativos().map((a) => _int(a['id'])!), hoje);
  if (l.isEmpty) return Resposta('Nenhum animal em carência hoje.');
  return Resposta('${_cab(l.length)} em carência:',
      animais: [for (final c in l) c.animal],
      detalhes: [for (final c in l) '${_rot(c.animal)}: ${c.produto}, libera em ${_br(c.libera)}']);
}

Resposta _vazias(String q, String hoje, (String, Reg)? local) {
  final minimo = _numeroDias(q);
  final r = <(Reg, int?)>[];
  for (final a in _filtrarLocal(_ativos(), local)) {
    if (a['sexo'] != 'F') continue;
    final s = _ultimoServico(_int(a['id'])!);
    final sit = situacaoServico(s);
    if (sit != SituacaoIatf.vazia && sit != SituacaoIatf.perda) continue;
    final desde = _dia(s?['data_diagnostico'] ?? s?['data_confirmacao'] ?? s?['data']);
    final dias = desde.length == 10 ? _dias(desde, hoje) : null;
    if (minimo != null && (dias == null || dias < minimo)) continue;
    r.add((a, dias));
  }
  r.sort((x, y) => (y.$2 ?? 0).compareTo(x.$2 ?? 0));
  if (r.isEmpty) return Resposta('Nenhuma fêmea vazia${_onde(local)}${minimo == null ? '' : ' há mais de $minimo dias'}.');
  return Resposta(
      '${r.length} ${r.length == 1 ? 'fêmea vazia' : 'fêmeas vazias'}${_onde(local)}${minimo == null ? '' : ' há mais de $minimo dias'}:',
      animais: [for (final x in r) x.$1],
      detalhes: [for (final x in r) '${_rot(x.$1)}${x.$2 == null ? '' : ': vazia há ${x.$2} dias'}']);
}

Resposta _prenhes(String q, (String, Reg)? local) {
  final r = <(Reg, String)>[];
  for (final a in _filtrarLocal(_ativos(), local)) {
    if (a['sexo'] != 'F') continue;
    final s = _ultimoServico(_int(a['id'])!);
    if (situacaoServico(s) != SituacaoIatf.prenhe || s?['parto_data'] != null) continue;
    r.add((a, _t(s?['parto_previsto'])));
  }
  r.sort((x, y) => x.$2.compareTo(y.$2));
  if (r.isEmpty) return Resposta('Nenhuma fêmea prenhe${_onde(local)}.');
  return Resposta('${r.length} ${r.length == 1 ? 'fêmea prenhe' : 'fêmeas prenhes'}${_onde(local)}:',
      animais: [for (final x in r) x.$1],
      detalhes: [for (final x in r) '${_rot(x.$1)}${x.$2.isEmpty ? '' : ': parto previsto ${_br(x.$2)}'}']);
}

Resposta _partos(String q, String hoje) {
  var dias = _numeroDias(q) ?? 30;
  var ate = _somaDias(hoje, dias);
  var nome = 'nos próximos $dias dias';
  if (RegExp(r'\bmes\b').hasMatch(q) && _numeroDias(q) == null) {
    final h = DateTime.parse(hoje);
    final fim = q.contains('proximo mes') ? DateTime(h.year, h.month + 2, 0) : DateTime(h.year, h.month + 1, 0);
    ate = _iso(fim);
    dias = _dias(hoje, ate);
    nome = q.contains('proximo mes') ? 'até o fim do próximo mês' : 'até o fim do mês';
  }
  final r = <(Reg, String)>[];
  for (final a in _ativos()) {
    if (a['sexo'] != 'F') continue;
    final s = _ultimoServico(_int(a['id'])!);
    if (situacaoServico(s) != SituacaoIatf.prenhe || s?['parto_data'] != null) continue;
    final p = _t(s?['parto_previsto']);
    if (p.length == 10 && p.compareTo(ate) <= 0) r.add((a, p));
  }
  r.sort((x, y) => x.$2.compareTo(y.$2));
  if (r.isEmpty) return Resposta('Nenhum parto previsto $nome.');
  final atrasados = r.where((x) => x.$2.compareTo(hoje) < 0).length;
  return Resposta(
      '${r.length} ${r.length == 1 ? 'parto previsto' : 'partos previstos'} $nome'
      '${atrasados > 0 ? ' ($atrasados já passaram da data)' : ''}:',
      animais: [for (final x in r) x.$1],
      detalhes: [for (final x in r) '${_rot(x.$1)}: ${_br(x.$2)}']);
}

Resposta _semPesar(String q, String hoje, (String, Reg)? local) {
  final dias = _numeroDias(q) ?? 90;
  final ps = _pesagensPorAnimal();
  final r = <(Reg, int?)>[];
  for (final a in _filtrarLocal(_ativos(), local)) {
    final l = ps[_int(a['id'])];
    final d = l == null || l.isEmpty ? null : _dias(_dia(l.last['data']), hoje);
    if (d == null || d > dias) r.add((a, d));
  }
  r.sort((x, y) => (y.$2 ?? 99999).compareTo(x.$2 ?? 99999));
  if (r.isEmpty) return Resposta('Todos os animais${_onde(local)} foram pesados nos últimos $dias dias.');
  return Resposta('${_cab(r.length)}${_onde(local)} sem pesar há mais de $dias dias:',
      animais: [for (final x in r) x.$1],
      detalhes: [for (final x in r) '${_rot(x.$1)}: ${x.$2 == null ? 'nunca pesado' : 'há ${x.$2} dias'}']);
}

Resposta _gmdResposta(String q, (String, Reg)? local) {
  final ps = _pesagensPorAnimal();
  final tipo = _tipoAnimal(q);
  final l = <(Reg, double)>[];
  for (final a in _filtrarLocal(_ativos(), local)) {
    if (tipo != null && !tipo.$2(a)) continue;
    final g = _gmd(ps[_int(a['id'])]);
    if (g != null) l.add((a, g));
  }
  if (l.isEmpty) return Resposta('Não há animais${_onde(local)} com duas pesagens para calcular o GMD.');
  final media = l.fold(0.0, (s, x) => s + x.$2) / l.length;
  final piores = RegExp(r'pior|menor|baixo|ruim|fraco').hasMatch(q);
  final melhores = RegExp(r'melhor|maior|alto|bom').hasMatch(q);
  final titulo = 'GMD médio${_onde(local)}${tipo == null ? '' : ' (${tipo.$1})'}: ${_num(media, 3)} kg/dia em ${_cab(l.length)}.';
  if (!piores && !melhores) return Resposta(titulo);
  l.sort((x, y) => piores ? x.$2.compareTo(y.$2) : y.$2.compareTo(x.$2));
  final top = l.take(10).toList();
  return Resposta('$titulo ${piores ? 'Os piores' : 'Os melhores'}:',
      animais: [for (final x in top) x.$1], detalhes: [for (final x in top) '${_rot(x.$1)}: ${_num(x.$2, 3)} kg/dia']);
}

Resposta _pesoMedio(String q, (String, Reg)? local) {
  final ps = _pesagensPorAnimal();
  final tipo = _tipoAnimal(q);
  var soma = 0.0, n = 0, sem = 0;
  for (final a in _filtrarLocal(_ativos(), local)) {
    if (tipo != null && !tipo.$2(a)) continue;
    final l = ps[_int(a['id'])];
    if (l == null || l.isEmpty) {
      sem++;
      continue;
    }
    soma += _n(l.last['peso']);
    n++;
  }
  if (n == 0) return Resposta('Nenhum animal${_onde(local)} com pesagem.');
  final m = soma / n;
  return Resposta('Peso médio${_onde(local)}${tipo == null ? '' : ' (${tipo.$1})'}: ${_num(m)} kg '
      '(${_num(m / 30, 1)} @ vivas) pela última pesagem de ${_cab(n)}'
      '${sem > 0 ? '. $sem sem pesagem ficaram fora' : ''}.');
}

Resposta _custos(String q, String hoje) {
  final p = _periodo(q, hoje);
  final porCat = <String, double>{};
  for (final g in gastosDaProducao(p.de, p.ate)) {
    porCat[g.categoria] = (porCat[g.categoria] ?? 0) + g.valor;
  }
  final total = porCat.values.fold(0.0, (s, v) => s + v);
  if (total == 0) return Resposta('Nenhum custo lançado ${p.nome}.');
  final l = porCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return Resposta('Custos ${p.nome}: ${_reais(total)}.', detalhes: [
    for (final e in l) '${e.key}: ${_reais(e.value)}',
    'Não entram compra de gado, investimentos e parcelas de financiamento.',
  ]);
}

Resposta _vendas(String q, String hoje) {
  final p = _periodo(q, hoje, padrao: 'ano');
  var valor = 0.0, cab = 0, n = 0;
  for (final s in Db.registros('saidas')) {
    if (_int(s['propriedade_id']) != Db.pid || s['tipo'] != 'Venda' || !p.contem(_dia(s['data']))) continue;
    valor += _n(s['valor_total']);
    cab += _int(s['quantidade']) ?? 0;
    n++;
  }
  if (n == 0) return Resposta('Nenhuma venda de gado ${p.nome}.');
  return Resposta('Vendas de gado ${p.nome}: ${_reais(valor)} em ${_cab(cab)} ($n ${n == 1 ? 'venda' : 'vendas'})'
      '${cab > 0 ? ', média de ${_reais(valor / cab)} por cabeça' : ''}.');
}

Resposta _chuva(String q, String hoje) {
  final p = _periodo(q, hoje, padrao: 'ano');
  var mm = 0.0, dias = 0;
  for (final c in Db.registros('chuvas')) {
    if (_int(c['propriedade_id']) != Db.pid || c['mm'] is! num || !p.contem(_dia(c['data']))) continue;
    mm += _n(c['mm']);
    if (_n(c['mm']) > 0) dias++;
  }
  if (dias == 0) return Resposta('Nenhuma chuva lançada ${p.nome}.');
  return Resposta('Choveu ${_num(mm)} mm ${p.nome}, em $dias ${dias == 1 ? 'dia' : 'dias'} com chuva.');
}

Resposta _mortes(String q, String hoje) {
  final p = _periodo(q, hoje, padrao: 'ano');
  final porCausa = <String, int>{};
  var total = 0;
  for (final s in Db.registros('saidas')) {
    if (_int(s['propriedade_id']) != Db.pid || s['tipo'] != 'Morte' || !p.contem(_dia(s['data']))) continue;
    final n = _int(s['quantidade']) ?? 1;
    total += n;
    final c = _t(s['causa']).trim().isEmpty ? 'Sem causa informada' : _t(s['causa']).trim();
    porCausa[c] = (porCausa[c] ?? 0) + n;
  }
  if (total == 0) return Resposta('Nenhuma morte lançada ${p.nome}.');
  return Resposta('${_cab(total)} ${total == 1 ? 'morreu' : 'morreram'} ${p.nome}.',
      detalhes: [for (final e in porCausa.entries) '${e.key}: ${e.value}']);
}

Resposta _nascimentos(String q, String hoje) {
  final p = _periodo(q, hoje, padrao: 'ano');
  final l = [
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == Db.pid && nascidoNaFazenda(a) && p.contem(_dia(a['nascimento']))) a,
  ];
  if (l.isEmpty) return Resposta('Nenhum nascimento lançado ${p.nome}.');
  final machos = l.where((a) => a['sexo'] == 'M').length;
  return Resposta('${l.length} ${l.length == 1 ? 'nascimento' : 'nascimentos'} ${p.nome}: $machos machos e ${l.length - machos} fêmeas.',
      animais: l, detalhes: [for (final a in l) '${_rot(a)}: ${_br(_dia(a['nascimento']))}']);
}

Resposta _parcelas(String q, String hoje) {
  final dias = _numeroDias(q) ?? 90;
  final l = parcelasAVencer(hoje, dias: dias);
  if (l.isEmpty) return Resposta('Nenhuma parcela em aberto vencendo nos próximos $dias dias.');
  final total = l.fold(0.0, (s, x) => s + x.valor);
  final vencidas = l.where((x) => x.vencimento.compareTo(hoje) < 0).length;
  return Resposta(
      '${l.length} ${l.length == 1 ? 'parcela' : 'parcelas'} até ${_br(_somaDias(hoje, dias))}: ${_reais(total)}'
      '${vencidas > 0 ? ' ($vencidas já vencida${vencidas == 1 ? '' : 's'})' : ''}.',
      detalhes: [
        for (final x in l)
          '${_br(x.vencimento)}: ${_reais(x.valor)} · ${_t(x.divida['credor']).isEmpty ? _t(x.divida['tipo']) : _t(x.divida['credor'])}',
      ]);
}

Resposta _valor() {
  final p = calcularPatrimonio();
  if (p.rebanho.isEmpty) return Resposta('Não há animais ativos.');
  if (p.totalRebanho == 0) {
    return Resposta('Para calcular, informe o valor de cada categoria em Financeiro › Patrimônio.');
  }
  return Resposta('O rebanho vale ${_reais(p.totalRebanho)} (${_cab(p.cabecas)}, todas as propriedades), '
      'pelos valores de referência do Patrimônio.${p.semPreco.isEmpty ? '' : ' Sem valor: ${p.semPreco.join(', ')}.'}',
      detalhes: [
        for (final l in p.rebanho) '${l.categoria}: ${l.cabecas} × ${l.preco == null ? 'sem valor' : _reais(l.preco!)}',
      ]);
}

Resposta _contagem(String q, (String, Reg)? local) {
  final tipo = _tipoAnimal(q);
  final l = _filtrarLocal(_ativos(), local).where((a) => tipo == null || tipo.$2(a)).toList();
  if (l.isEmpty) return Resposta('Nenhum animal ativo${tipo == null ? '' : ' (${tipo.$1})'}${_onde(local)}.');
  final porCat = <String, int>{};
  for (final a in l) {
    final c = _t(a['categoria']).isEmpty ? 'Sem categoria' : _t(a['categoria']);
    porCat[c] = (porCat[c] ?? 0) + 1;
  }
  final machos = l.where((a) => a['sexo'] == 'M').length;
  return Resposta(
      '${_cab(l.length)}${tipo == null ? '' : ' (${tipo.$1})'}${_onde(local)}: ${l.length - machos} fêmeas e $machos machos.',
      detalhes: [for (final e in porCat.entries) '${e.key}: ${e.value}']);
}
