// Ficha completa do animal: resumo (idade, peso, situação reprodutiva, valor e
// custo), alertas (carência, vacina, DG, quarentena, descarte sugerido pela
// Embrapa, cadastro incompleto, categoria), dentição, avaliação visual
// (EPMURAS/CPMU), medidas, histórico de brincos, movimentações, linha do tempo,
// desempenho (idades padrão, nota da matriz, touro) e ficha para PDF/WhatsApp.
import 'analises_ia.dart' show iatfDaVaca, estacaoDe;
import 'cria.dart' show configCria, motivosMaternidade;
import 'andrologico.dart' show situacaoTouros;
import 'db.dart';
import 'estacao.dart' show VacaProblema, vacasProblema;
import 'genetica.dart' show AvaliacaoAnimal, avaliarRebanho, mediaPorTouro;
import 'gestao.dart' show ajustesArroba, rankingMatrizes, NotaMatriz;
import 'iatf.dart';
import 'importar_iatf.dart' show mesesGestacao;
import 'indicadores.dart' show emCarencia, escoresDoAnimal;
import 'manejo.dart' show intervaloEntrePartos, partosDaVaca, valorArroba;
import 'negocio.dart' show custoPorAnimal;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.replaceAll(',', '.'));
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
int _dias(String de, String ate) => DateTime.parse(ate).difference(DateTime.parse(de)).inDays;
String _br(Object? iso) {
  final s = _dia(iso);
  return s.length == 10 ? '${s.substring(8)}/${s.substring(5, 7)}/${s.substring(0, 4)}' : s;
}

String _somaDias(String iso, int dias) {
  final d = DateTime.parse(iso);
  final e = DateTime(d.year, d.month, d.day + dias);
  return '${e.year.toString().padLeft(4, '0')}-${e.month.toString().padLeft(2, '0')}-${e.day.toString().padLeft(2, '0')}';
}

String _n(num v, [int casas = 1]) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(casas).replaceAll('.', ',');

int? mesesEntre(Object? de, String ate) {
  final n = DateTime.tryParse(_dia(de));
  final h = DateTime.tryParse(ate);
  if (n == null || h == null) return null;
  var m = (h.year - n.year) * 12 + h.month - n.month;
  if (h.day < n.day) m--;
  return m < 0 ? 0 : m;
}

// ---------- Opções do cadastro ----------

const pelagens = ['Branca', 'Cinza', 'Vermelha', 'Preta', 'Amarela', 'Chitada', 'Malhada', 'Moura', 'Baia', 'Outra'];
const grausSangue = ['PO (puro de origem)', 'PC (puro por cruza)', 'LA (livro aberto)', 'F1 (½ sangue)', '¾', '⅝', '⅞', '15/16', 'Mestiço'];
/// Dias de quarentena do animal comprado.
const diasQuarentena = 30;

const motivosDescarte = ['Vazia', 'Idade', 'Úbere', 'Aprumos ou casco', 'Dentes', 'Temperamento', 'Baixo desempenho', 'Doença', 'Outro'];
const tiposOcorrenciaAnimal = ['Aborto', 'Mastite', 'Casco ou manqueira', 'Bicheira', 'Doença', 'Machucado', 'Parto difícil', 'Retenção de placenta',
    'Rejeição da cria', 'Bezerro fraco', 'Não mamou', 'Bicheira no umbigo', 'Ataque de urubu', 'Diarreia', 'Morte do bezerro', 'Outro'];

/// Dentição (cronologia dentária) e a idade aproximada em meses, para zebuínos
/// e cruzados criados a pasto (Embrapa): (nome, de, até).
const denticoes = <(String, int, int)>[
  ('Dentes de leite', 0, 24),
  ('2 dentes', 24, 30),
  ('4 dentes', 30, 36),
  ('6 dentes', 36, 42),
  ('Boca cheia', 42, 72),
  ('Boca cheia gasta', 72, 120),
  ('Boca quebrada', 120, 180),
];

/// Faixa de idade pela dentição, em texto: "30 a 36 meses".
String? idadePelosDentes(String? dentes) {
  final d = denticoes.where((x) => x.$1 == dentes).firstOrNull;
  if (d == null) return null;
  if (d.$1 == 'Dentes de leite') return 'menos de 24 meses';
  if (d.$2 >= 120) return 'mais de ${d.$2 ~/ 12} anos';
  return d.$2 >= 72 ? '${d.$2 ~/ 12} a ${d.$3 ~/ 12} anos' : '${d.$2} a ${d.$3} meses';
}

/// Nascimento estimado pela dentição (meio da faixa), contado de [data].
String? nascimentoPelosDentes(String? dentes, String data) {
  final d = denticoes.where((x) => x.$1 == dentes).firstOrNull;
  if (d == null) return null;
  final meio = ((d.$2 + d.$3) / 2).round();
  final h = DateTime.parse(data);
  final n = DateTime(h.year, h.month - meio, h.day);
  return '${n.year.toString().padLeft(4, '0')}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
}

/// Avaliação visual EPMURAS (Embrapa/ABCZ): notas de 1 a 6 (umbigo e
/// temperamento de 1 a 5 no app) e, para matrizes, úbere e aprumos de 1 a 5.
const notasAvaliacao = <String, (String, int)>{
  'estrutura': ('Estrutura (E)', 6),
  'precocidade': ('Precocidade (P)', 6),
  'musculatura': ('Musculatura (M)', 6),
  'umbigo': ('Umbigo (U)', 5),
  'aprumos': ('Aprumos (A)', 5),
  'temperamento': ('Temperamento (reatividade no tronco)', 5),
  'ubere': ('Úbere e tetos', 5),
};

/// O que quer dizer cada nota de temperamento.
const rotulosTemperamento = {1: 'Muito calmo', 2: 'Calmo', 3: 'Inquieto', 4: 'Agitado', 5: 'Muito agitado / bravo'};

List<Reg> avaliacoesDo(Reg a) => [
      for (final x in (a['avaliacoes'] as List?) ?? const []) Map<String, Object?>.from(x as Map),
    ]..sort((x, y) => _dia(y['data']).compareTo(_dia(x['data'])));

Reg? ultimaAvaliacao(Reg a) => avaliacoesDo(a).firstOrNull;

/// Grava uma avaliação (notas, dentição e medidas) no animal; a mais nova
/// também atualiza os campos dentes, altura e perímetro escrotal.
Future<void> salvarAvaliacao(int animalId, Reg avaliacao) async {
  final a = Db.registro('animais', animalId);
  if (a == null) return;
  final lista = [
    for (final x in avaliacoesDo(a))
      if (_dia(x['data']) != _dia(avaliacao['data'])) x,
    avaliacao,
  ]..sort((x, y) => _dia(x['data']).compareTo(_dia(y['data'])));
  final ultima = lista.last;
  await Db.atualizar('animais', animalId, {
    'avaliacoes': lista,
    if (ultima['dentes'] != null) 'dentes': ultima['dentes'],
    if (ultima['altura_garupa'] != null) 'altura_garupa': ultima['altura_garupa'],
    if (ultima['perimetro_escrotal'] != null) 'perimetro_escrotal': ultima['perimetro_escrotal'],
    if (ultima['frame'] != null) 'frame': ultima['frame'],
  });
}

/// EPMURAS em texto curto: "E4 P5 M4 U3 A4".
String epmuras(Reg av) => [
      for (final (k, l) in const [('estrutura', 'E'), ('precocidade', 'P'), ('musculatura', 'M'), ('umbigo', 'U'), ('aprumos', 'A')])
        if (_int(av[k]) != null) '$l${av[k]}',
    ].join(' ');

// ---------- Histórico de brincos ----------

/// Brincos antigos do animal (o brinco caiu e ganhou outro número).
List<Reg> brincosAntigos(Reg a) => [
      for (final x in (a['brincos_antigos'] as List?) ?? const [])
        x is Map ? Map<String, Object?>.from(x) : {'brinco': '$x'},
    ];

/// Limite de animais no "Cadastrar vários de uma vez".
const maxBrincosDeUmaVez = 500;

/// Brincos do "Cadastrar vários": "101-120", "101 a 120", "101, 105, 110"
/// ou um por linha. Mantém os zeros da faixa ("001-010" → 001…010).
/// null se a lista é inválida ou passa de [maxBrincosDeUmaVez].
List<String>? brincosDaLista(String texto) {
  final t = texto.replaceAllMapped(RegExp(r'(\d)\s*(?:-|–|\ba\b|\bat[eé]\b)\s*(\d)', caseSensitive: false), (m) => '${m[1]}-${m[2]}');
  final saida = <String>[];
  for (final p in t.split(RegExp(r'[,;\n\s]+'))) {
    final x = p.trim();
    if (x.isEmpty) continue;
    final f = RegExp(r'^([A-Za-z]*)(\d+)-(\d+)$').firstMatch(x);
    if (f == null) {
      saida.add(x);
    } else {
      final ini = int.parse(f[2]!), fim = int.parse(f[3]!);
      if (fim < ini || fim - ini + 1 > maxBrincosDeUmaVez) return null;
      final largura = f[2]!.startsWith('0') ? f[2]!.length : 0;
      for (var n = ini; n <= fim; n++) {
        saida.add('${f[1]}${n.toString().padLeft(largura, '0')}');
      }
    }
    if (saida.length > maxBrincosDeUmaVez) return null;
  }
  return saida;
}

/// Motivos para trocar o brinco.
const motivosTrocaBrinco = ['Perdido', 'Quebrado', 'Ilegível', 'Outro'];

/// Lista nova de brincos antigos ao trocar o brinco de [a] para [novo].
/// Guarda o antigo com a data, o número novo que ficou no lugar e o motivo.
List<Reg>? trocaDeBrinco(Reg a, String novo, String data, {String? motivo}) {
  final velho = _t(a['brinco']).trim();
  if (velho.isEmpty || Db.codigoBrinco(velho) == Db.codigoBrinco(novo)) return null;
  return [
    for (final x in brincosAntigos(a))
      if (x['tipo'] == 'chip' || Db.codigoBrinco(_t(x['brinco'])) != Db.codigoBrinco(novo)) x,
    {'brinco': velho, 'ate': data, 'novo': novo.trim(), if (motivo != null) 'motivo': motivo},
  ];
}

/// O mesmo para o brinco eletrônico (chip/RFID): o antigo fica guardado com
/// tipo 'chip' e continua achando o animal quando lido no bastão.
List<Reg>? trocaDeChip(Reg a, String? novo, String data, {String? motivo}) {
  final velho = _t(a['rfid']).trim();
  final n = (novo ?? '').trim();
  if (velho.isEmpty || velho.toLowerCase() == n.toLowerCase()) return null;
  return [
    for (final x in brincosAntigos(a))
      if (x['tipo'] != 'chip' || _t(x['brinco']).toLowerCase() != n.toLowerCase()) x,
    {'brinco': velho, 'ate': data, 'tipo': 'chip', if (n.isNotEmpty) 'novo': n, if (motivo != null) 'motivo': motivo},
  ];
}

/// "07 → 120 (perdido em 07/12/2026)" ou "Chip 076… → 076… (quebrado em …)".
String textoBrincoAntigo(Reg b) {
  final quando = [
    if (_t(b['motivo']).isNotEmpty) _t(b['motivo']).toLowerCase(),
    if (_dia(b['ate']).length == 10) '${_t(b['motivo']).isEmpty ? 'até' : 'em'} ${_br(_dia(b['ate']))}',
  ].join(' ');
  return '${b['tipo'] == 'chip' ? 'Chip ' : ''}${_t(b['brinco'])}'
      '${_t(b['novo']).isEmpty ? '' : ' → ${_t(b['novo'])}'}'
      '${quando.isEmpty ? '' : ' ($quando)'}';
}

// ---------- Movimentações ----------

class Movimento {
  Movimento(this.de, this.ate, this.lote, this.piquete, this.ganho);
  final String de;
  final String? ate;
  final String lote, piquete;
  final double? ganho;
  int dias(String hoje) => _dias(de, ate ?? hoje);
  double? gmd(String hoje) => ganho == null || dias(hoje) <= 0 ? null : ganho! / dias(hoje);
}

String _nomeDe(String tabela, Object? id) => _t(Db.registro(tabela, id)?['nome']);

/// Períodos em cada lote/piquete, do mais novo ao mais antigo, com os dias e o ganho de peso.
List<Movimento> movimentosDo(Reg a, String hoje) {
  final hist = [
    for (final x in (a['movimentos'] as List?) ?? const []) Map<String, Object?>.from(x as Map),
  ]..sort((x, y) => _dia(x['data']).compareTo(_dia(y['data'])));
  if (hist.isEmpty) return [];
  final pesos = [
    for (final p in Db.registros('pesagens'))
      if (_int(p['animal_id']) == _int(a['id']) && p['peso'] is num) p,
  ]..sort((x, y) => _dia(x['data']).compareTo(_dia(y['data'])));
  double? pesoEm(String d) {
    Reg? m;
    for (final p in pesos) {
      if ((_dias(_dia(p['data']), d)).abs() <= 20 && (m == null || _dias(_dia(p['data']), d).abs() < _dias(_dia(m['data']), d).abs())) m = p;
    }
    return m == null ? null : (m['peso'] as num).toDouble();
  }

  // Quem já saiu do rebanho não está no pasto "até hoje".
  final saiu = a['status'] == 'Ativo' ? '' : _dia(Db.registro('saidas', a['saida_id'])?['data']);
  final r = <Movimento>[];
  for (var i = 0; i < hist.length; i++) {
    final de = _dia(hist[i]['data']);
    final ate = i + 1 < hist.length ? _dia(hist[i + 1]['data']) : (saiu.length == 10 ? saiu : null);
    final p0 = pesoEm(de), p1 = pesoEm(ate ?? hoje);
    r.add(Movimento(de, ate, _nomeDe('lotes', hist[i]['lote_id']), _nomeDe('piquetes', hist[i]['piquete_id']),
        p0 != null && p1 != null && p1 != p0 ? p1 - p0 : null));
  }
  return r.reversed.toList();
}

// ---------- Resumo ----------

class ResumoAnimal {
  String idade = '';
  bool idadeEstimada = false;
  double? peso, gmd, valorHoje, custo;
  String? dataPeso, situacao, categoriaReprodutiva;
  double? get margem => valorHoje == null || custo == null ? null : valorHoje! - custo!;
}

String _idadeTexto(int m) {
  if (m < 12) return '$m ${m == 1 ? 'mês' : 'meses'}';
  final a = m ~/ 12, r = m % 12;
  return r == 0 ? '$a ${a == 1 ? 'ano' : 'anos'}' : '${a}a ${r}m';
}

ResumoAnimal resumoAnimal(Reg a, String hoje) {
  final r = ResumoAnimal();
  final id = _int(a['id'])!;
  final m = mesesEntre(a['nascimento'], hoje);
  if (m != null) {
    r.idade = _idadeTexto(m);
  } else if (idadePelosDentes(a['dentes'] as String?) case final t?) {
    r.idade = t;
    r.idadeEstimada = true;
  }
  final ps = [
    for (final p in Db.registros('pesagens'))
      if (_int(p['animal_id']) == id && p['peso'] is num) p,
  ]..sort((x, y) => _dia(x['data']).compareTo(_dia(y['data'])));
  if (ps.isNotEmpty) {
    r.peso = (ps.last['peso'] as num).toDouble();
    r.dataPeso = _dia(ps.last['data']);
    if (ps.length >= 2) {
      final d = _dias(_dia(ps[ps.length - 2]['data']), _dia(ps.last['data']));
      if (d > 0) r.gmd = (r.peso! - (ps[ps.length - 2]['peso'] as num)) / d;
    }
  }
  final (rend, arroba) = ajustesArroba();
  if (r.peso != null && arroba != null && arroba > 0) r.valorHoje = valorArroba(r.peso!, rend, arroba);
  final c = custoPorAnimal(hoje: hoje)[id];
  r.custo = c == null || c == 0 ? null : c;
  if (a['sexo'] == 'F') {
    r.situacao = situacaoReprodutiva(a, hoje);
    final partos = partosDaVaca(id).length;
    if (partos > 0 || (m ?? 0) >= 12) r.categoriaReprodutiva = categoriaReprodutiva(id, _somaDias(hoje, 1));
  }
  return r;
}

// ---------- Ficha da inseminação na ficha geral ----------

String _numTxt(Object? v) {
  final x = _num(v);
  if (x == null) return '';
  return x % 1 == 0 ? '${x.round()}' : x.toStringAsFixed(1).replaceAll('.', ',');
}

/// Dados da ficha da inseminação (Modo Inseminação ou planilha) que vão para a
/// ficha geral: cio, implante, bezerro ao pé, dias de parida, ciclicidade,
/// tratamentos, medidas, hora, técnico, custo da dose e observação.
List<(String, String)> linhasFichaIa(Reg s) {
  final tratamentos = s['tratamentos'] is List ? [for (final t in s['tratamentos'] as List) '$t'] : const <String>[];
  final medidas = [
    if (_numTxt(s['peso']).isNotEmpty) '${_numTxt(s['peso'])} kg',
    if (_numTxt(s['temperatura']).isNotEmpty) '${_numTxt(s['temperatura'])} °C',
    if (_numTxt(s['foliculo_d']).isNotEmpty || _numTxt(s['foliculo_e']).isNotEmpty)
      'folículos D ${_numTxt(s['foliculo_d']).isEmpty ? '–' : '${_numTxt(s['foliculo_d'])} mm'} / E ${_numTxt(s['foliculo_e']).isEmpty ? '–' : '${_numTxt(s['foliculo_e'])} mm'}',
  ];
  final custo = _num(s['custo_dose']);
  return [
    if (_t(s['escore_cio']).isNotEmpty) ('Escore de cio', _t(s['escore_cio'])),
    if (_t(s['cio']).isNotEmpty) ('Manifestou cio', _t(s['cio'])),
    if (_t(s['implante']).isNotEmpty) ('Implante', _t(s['implante'])),
    if (s['bezerro'] is bool) ('Bezerro ao pé', s['bezerro'] == true ? 'Sim' : 'Não'),
    if (_numTxt(s['dias_parida']).isNotEmpty) ('Parida há', '${_numTxt(s['dias_parida'])} dias'),
    if (_numTxt(s['ordem']).isNotEmpty) ('Serviço', '${_numTxt(s['ordem'])}º desde o último parto'),
    if (_t(s['ciclicidade']).isNotEmpty) ('Ciclicidade', _t(s['ciclicidade'])),
    if (_t(s['saida_brete']).isNotEmpty) ('Saída do brete', _t(s['saida_brete'])),
    if (tratamentos.isNotEmpty) ('Tratamentos', tratamentos.join(', ')),
    if (medidas.isNotEmpty) ('Medidas na IA', medidas.join(' · ')),
    if (_t(s['hora']).isNotEmpty || _t(s['tecnico']).isNotEmpty)
      ('Hora e técnico', [if (_t(s['hora']).isNotEmpty) _t(s['hora']), if (_t(s['tecnico']).isNotEmpty) _t(s['tecnico'])].join(' · ')),
    if (custo != null && custo > 0)
      ('Custo da dose', 'R\$ ${custo.toStringAsFixed(2).replaceAll('.', ',')}'),
    if (_t(s['obs']).isNotEmpty) ('Observação', _t(s['obs'])),
  ];
}

// ---------- DG pela ficha (meses de gestação do toque) ----------

/// Opções do DG na ficha e na planilha da IATF (DG NO D0).
const opcoesGestacao = ['Prenha 1/2', 'Prenha 3/4', 'Prenha 5/6', 'Prenha 7/8', 'Prenha 9', 'Vazia'];

/// Lança o DG da fêmea pelos meses de gestação ("Prenha 5/6" = 5,5 meses) na
/// data [data]: o parto previsto sai dos meses. Usa o serviço em aberto quando a
/// data dele bate com os meses (até 45 dias de diferença); senão fecha esse
/// serviço como vazio e cria uma cobertura estimada. "Vazia" fecha o serviço em
/// aberto. Devolve o texto do que foi feito.
Future<String> lancarGestacao(int femeaId, String opcao, String data) async {
  final aberto = await Db.reproducaoAberta(femeaId);
  if (opcao == 'Vazia') {
    if (aberto == null) return 'Sem serviço em aberto: nada a mudar.';
    await Db.lancarDiagnostico(aberto['id'] as int, 'Vazia', data);
    return 'DG vazia lançado (${_t(aberto['tipo'])} de ${_br(aberto['data'])}).';
  }
  final meses = mesesGestacao(opcao);
  if (meses == null) throw ArgumentError('Opção de DG desconhecida: $opcao');
  final servico = _somaDias(data, -(meses * 30.4).round());
  if (aberto != null && (_dias(_dia(aberto['data']), servico)).abs() <= 45) {
    await Db.lancarDiagnostico(aberto['id'] as int, 'Prenhe', data);
    return 'Prenhe de ${_t(aberto['tipo'])} de ${_br(aberto['data'])} · parto ${_br(Db.partoPrevisto(aberto['data']))}.';
  }
  if (aberto != null) await Db.lancarDiagnostico(aberto['id'] as int, 'Vazia', data);
  final mesesTxt = meses % 1 == 0 ? '${meses.round()}' : meses.toStringAsFixed(1).replaceAll('.', ',');
  await Db.inserir('reproducoes', {
    'femea_id': femeaId,
    'tipo': 'Monta natural',
    'data': servico,
    'data_estimada': true,
    'diagnostico': 'Prenhe',
    'data_diagnostico': data,
    'parto_previsto': Db.partoPrevisto(servico),
    'obs': 'Prenhe de $mesesTxt meses no DG de ${_br(data)} (serviço estimado)',
  });
  return 'Prenhe de $mesesTxt meses · parto ${_br(Db.partoPrevisto(servico))}.';
}

/// "Prenhe de 5 meses · parto 10/03/2027", "Vazia", "No protocolo D0-D8-D10"...
String? situacaoReprodutiva(Reg a, String hoje) {
  final id = _int(a['id'])!;
  final servicos = [
    for (final s in Db.servicosDaFemea(id))
      if (_int(s['femea_id']) == id) s,
  ]..sort((x, y) => _dia(x['data']).compareTo(_dia(y['data'])));
  final aberto = servicos.where((s) => s['parto_data'] == null && s['diagnostico'] != 'Vazia').lastOrNull;
  if (aberto != null) {
    if (aberto['diagnostico'] == 'Prenhe') {
      final meses = (_dias(_dia(aberto['data']), hoje) / 30.4).floor();
      final parto = _t(aberto['parto_previsto']).isEmpty ? Db.partoPrevisto(aberto['data']) : _dia(aberto['parto_previsto']);
      final faltam = parto == null ? null : _dias(hoje, parto);
      final quando = faltam == null || faltam < 0 ? '' : (faltam == 0 ? ' (hoje)' : ' (faltam $faltam dias)');
      return 'Prenhe${meses > 0 ? ' de $meses ${meses == 1 ? 'mês' : 'meses'}' : ''}${parto == null ? '' : ' · parto ${_br(parto)}$quando'}';
    }
    return 'Aguardando DG (${_t(aberto['tipo'])} em ${_br(aberto['data'])})';
  }
  final iatf = iatfDaVaca(id, hoje).firstOrNull;
  if (iatf != null && iatf.situacao == SituacaoIatf.semIa && (iatf.dataIa ?? '').compareTo(_somaDias(hoje, -5)) >= 0) {
    return 'No protocolo ${_t(iatf.protocolo['nome'])} (IATF ${_br(iatf.dataIa)})';
  }
  final partos = partosDaVaca(id);
  if (servicos.isNotEmpty && servicos.last['diagnostico'] == 'Vazia' &&
      (partos.isEmpty || _dia(servicos.last['data']).compareTo(partos.last) > 0)) {
    return 'Vazia (DG ${_br(servicos.last['data_diagnostico'] ?? servicos.last['data_confirmacao'])})';
  }
  if (partos.isNotEmpty) {
    final d = _dias(partos.last, hoje);
    return 'Parida há $d dias${d <= 210 ? ' (com cria ao pé)' : ''}';
  }
  return null;
}

// ---------- Categoria sugerida ----------

/// Categoria que o animal deveria ter pela idade, pelos partos e pelos
/// serviços (vaca que já pariu não é novilha), ou null se a atual está certa.
String? categoriaSugerida(Reg a, String hoje) {
  final atual = _t(a['categoria']);
  final m = mesesEntre(a['nascimento'], hoje);
  final dentes = a['dentes'] as String?;
  final adultoPelosDentes = dentes != null && dentes != 'Dentes de leite';
  String? s;
  if (a['sexo'] == 'F') {
    final partos = partosDaVaca(_int(a['id'])!).length;
    if (partos >= 2) {
      s = 'Vaca';
    } else if (partos == 1) {
      // Primeira cria: primípara (ou vaca, se o produtor já marcou assim).
      s = ehVaca(atual) ? null : 'Primípara';
    } else if (m != null) {
      s = m < 12 ? 'Bezerra' : (ehVaca(atual) ? null : 'Novilha');
    } else if (atual == 'Bezerra' && adultoPelosDentes) {
      s = 'Novilha';
    }
  } else {
    if (atual == 'Touro' || atual == 'Boi') return null;
    if (m != null) {
      s = m < 12 ? 'Bezerro' : (m < 24 ? 'Garrote' : 'Boi');
    } else if (adultoPelosDentes && atual == 'Bezerro') {
      s = 'Garrote';
    }
  }
  return s == null || s == atual ? null : s;
}

// ---------- Alertas ----------

enum NivelAlerta { grave, atencao, info }

class AlertaAnimal {
  AlertaAnimal(this.nivel, this.texto, {this.acao});
  final NivelAlerta nivel;
  final String texto;

  /// O que o botão do alerta faz: 'categoria', 'descarte', 'editar', 'avaliar', 'dg', 'andrologico'.
  final String? acao;
}

/// A lista de vacas problema é do rebanho todo: calcula uma vez e reaproveita
/// enquanto os dados e o dia não mudam (antes era refeita para cada vaca).
(int, String, List<VacaProblema>)? _cacheProblema;
List<VacaProblema> _vacasProblema(String hoje) {
  final c = _cacheProblema;
  if (c != null && c.$1 == Db.versao && c.$2 == hoje) return c.$3;
  final l = vacasProblema(hoje);
  _cacheProblema = (Db.versao, hoje, l);
  return l;
}

/// Motivos de descarte pelos critérios da Embrapa (vaca vazia em duas
/// estações, intervalo entre partos longo, idade, úbere, aprumos, dentes,
/// temperamento) somados aos da tela Vacas problema.
List<String> motivosDescarteSugerido(Reg a, String hoje) {
  if (a['sexo'] != 'F' || a['status'] != 'Ativo') return const [];
  final id = _int(a['id'])!;
  final m = <String>[];
  for (final v in _vacasProblema(hoje)) {
    if (_int(v.vaca['id']) == id) m.addAll(v.motivos.where((x) => x != 'já marcada para descarte'));
  }
  // Vazia em duas estações seguidas.
  final vaziasPorEstacao = <String, bool>{};
  for (final s in Db.servicosDaFemea(id)) {
    if (_int(s['femea_id']) != id || _dia(s['data']).length < 10) continue;
    final e = estacaoDe(_dia(s['data']));
    final prenhe = situacaoServico(s) == SituacaoIatf.prenhe;
    vaziasPorEstacao[e] = (vaziasPorEstacao[e] ?? true) && !prenhe && situacaoServico(s) != SituacaoIatf.aguardando;
  }
  final estacoes = vaziasPorEstacao.keys.toList()..sort();
  // As duas estações precisam ser seguidas (2024/25 e 2025/26).
  bool seguidas(String a, String b) => int.parse(b.substring(0, 4)) - int.parse(a.substring(0, 4)) == 1;
  if (estacoes.length >= 2 &&
      seguidas(estacoes[estacoes.length - 2], estacoes.last) &&
      vaziasPorEstacao[estacoes.last]! &&
      vaziasPorEstacao[estacoes[estacoes.length - 2]]!) {
    m.add('vazia em duas estações seguidas');
  }
  final iep = intervaloEntrePartos(id);
  final limiteIep = configCria().iepLimiteMeses;
  if (iep != null && iep > limiteIep * 30.4) {
    m.add('intervalo entre partos de ${(iep / 30.4).toStringAsFixed(0)} meses (limite: $limiteIep)');
  }
  final idade = mesesEntre(a['nascimento'], hoje);
  if (idade != null && idade >= 120) m.add('${idade ~/ 12} anos de idade');
  if (a['dentes'] == 'Boca quebrada') m.add('boca quebrada');
  final av = ultimaAvaliacao(a);
  if (av != null) {
    if ((_int(av['ubere']) ?? 5) <= 2) m.add('úbere ou tetos ruins (nota ${av['ubere']})');
    if ((_int(av['aprumos']) ?? 5) <= 2) m.add('aprumos ruins (nota ${av['aprumos']})');
    if ((_int(av['temperamento']) ?? 1) >= 5) m.add('temperamento muito agitado');
  }
  final ocorr = ocorrenciasDoAnimal(id).where((o) => o['tipo'] == 'Aborto' || o['tipo'] == 'Mastite').length;
  if (ocorr >= 2) m.add('$ocorr ocorrências de aborto ou mastite');
  if (a['sexo'] == 'F') m.addAll(motivosMaternidade(id));
  return {...m}.toList();
}

/// Campos importantes em branco no cadastro.
List<String> camposEmBranco(Reg a) => [
      if (_t(a['nascimento']).isEmpty && _t(a['dentes']).isEmpty) 'nascimento (ou dentição)',
      if (_t(a['raca']).trim().isEmpty) 'raça',
      if (_t(a['categoria']).trim().isEmpty) 'categoria',
      if (a['status'] == 'Ativo' && a['lote_id'] == null && a['piquete_id'] == null) 'lote ou pasto',
      if (a['origem'] == 'Nascimento' && a['mae_id'] == null) 'mãe',
    ];

List<AlertaAnimal> alertasAnimal(Reg a, String hoje) {
  final id = _int(a['id'])!;
  final r = <AlertaAnimal>[];
  if (a['status'] != 'Ativo') return r;
  for (final c in emCarencia([id], hoje)) {
    r.add(AlertaAnimal(NivelAlerta.grave, 'Em carência de ${c.produto}: não vender para abate antes de ${_br(c.libera)}.'));
  }
  // Manejos sanitários com próxima dose vencida ou perto (sem dose depois).
  final san = [
    for (final s in Db.registros('sanidade'))
      if (_int(s['animal_id']) == id) s,
  ];
  for (final s in san) {
    final prox = _dia(s['proxima']);
    if (prox.length < 10) continue;
    final feita = san.any((x) =>
        _t(x['produto']).toLowerCase() == _t(s['produto']).toLowerCase() && _dia(x['data']).compareTo(_dia(s['data'])) > 0);
    if (feita) continue;
    final d = _dias(hoje, prox);
    if (d < 0) {
      r.add(AlertaAnimal(NivelAlerta.grave, '${s['produto']} venceu em ${_br(prox)} (há ${-d} dias).'));
    } else if (d <= 15) {
      r.add(AlertaAnimal(NivelAlerta.atencao, '${s['produto']}: próxima dose em ${_br(prox)} (${d == 0 ? 'hoje' : 'em $d dias'}).'));
    }
  }
  if (_dia(a['quarentena_ate']).length == 10 && _dia(a['quarentena_ate']).compareTo(hoje) >= 0) {
    r.add(AlertaAnimal(NivelAlerta.atencao,
        'Em quarentena até ${_br(a['quarentena_ate'])}: manter separado, vacinar, vermifugar e observar.'));
  }
  if (a['sexo'] == 'F') {
    for (final s in Db.servicosDaFemea(id)) {
      if (_int(s['femea_id']) != id || s['diagnostico'] != 'Pendente' || _dia(s['data']).length < 10) continue;
      final dg = _int(Db.registro('protocolos', s['protocolo_id'])?['dg_dias']) ?? 30;
      final atraso = _dias(_somaDias(_dia(s['data']), dg), hoje);
      if (atraso > 7) r.add(AlertaAnimal(NivelAlerta.atencao, 'DG atrasado: ${s['tipo']} de ${_br(s['data'])} sem diagnóstico há $atraso dias.'));
    }
    final partos = partosDaVaca(id);
    final prenhe = Db.servicosDaFemea(id)
        .any((s) => _int(s['femea_id']) == id && s['parto_data'] == null && s['diagnostico'] == 'Prenhe');
    if (!prenhe && partos.isNotEmpty && _dias(partos.last, hoje) > 548) {
      r.add(AlertaAnimal(NivelAlerta.atencao, 'Sem parir há ${(_dias(partos.last, hoje) / 30.4).round()} meses e não está prenhe.'));
    }
    final motivos = motivosDescarteSugerido(a, hoje);
    if (motivos.isNotEmpty && a['descarte'] != true) {
      r.add(AlertaAnimal(NivelAlerta.atencao, 'Descarte sugerido: ${motivos.join('; ')}.', acao: 'descarte'));
    }
  }
  if (a['sexo'] == 'M' && a['categoria'] == 'Touro') {
    final s = situacaoTouros().where((x) => _int(x.touro['id']) == id).firstOrNull;
    if (s != null && !s.aptoEm(hoje)) {
      r.add(AlertaAnimal(NivelAlerta.atencao,
          s.ultimo == null ? 'Touro sem exame andrológico.' : 'Exame andrológico vencido ou não apto (${s.ultimo!['resultado']}).',
          acao: 'andrologico'));
    }
  }
  if (a['descarte'] == true) {
    r.add(AlertaAnimal(NivelAlerta.info, 'Marcado para descarte${_t(a['descarte_motivo']).isEmpty ? '' : ': ${a['descarte_motivo']}'}.',
        acao: 'descarte'));
  }
  if (categoriaSugerida(a, hoje) case final c?) {
    r.add(AlertaAnimal(NivelAlerta.info, 'Categoria: está como ${_t(a['categoria']).isEmpty ? 'sem categoria' : a['categoria']}, deveria ser $c.',
        acao: 'categoria'));
  }
  final branco = camposEmBranco(a);
  if (branco.isNotEmpty) r.add(AlertaAnimal(NivelAlerta.info, 'Cadastro incompleto: falta ${branco.join(', ')}.', acao: 'editar'));
  return r;
}

// ---------- Descarte ----------

Future<void> marcarDescarte(int animalId, String? motivo, String data) => Db.atualizar('animais', animalId,
    {'descarte': motivo != null, 'descarte_motivo': motivo, 'descarte_data': motivo == null ? null : data});

/// Animais ativos marcados para descarte.
List<Reg> paraDescarte() => [
      for (final a in Db.registros('animais'))
        if (_int(a['propriedade_id']) == Db.pid && a['status'] == 'Ativo' && a['descarte'] == true) a,
    ]..sort((x, y) => Db.compararBrinco(x['brinco'], y['brinco']));

// ---------- Ocorrências do animal ----------

List<Reg> ocorrenciasDoAnimal(int animalId) => [
      for (final o in Db.registros('ocorrencias'))
        if (_int(o['animal_id']) == animalId) o,
    ]..sort((x, y) => _dia(y['data']).compareTo(_dia(x['data'])));

Future<int> salvarOcorrenciaAnimal(Reg animal, Reg v, {int? id}) async {
  final dados = {
    ...v,
    'animal_id': animal['id'],
    'brinco': animal['brinco'],
    'propriedade_id': Db.pid,
    'resolvida': v['resolvida'] ?? true,
  };
  if (id != null) {
    await Db.atualizar('ocorrencias', id, dados);
    return id;
  }
  return Db.inserir('ocorrencias', dados);
}

// ---------- Editar vários ----------

/// Aplica os campos preenchidos de [v] em todos os [ids]. Devolve quantos mudaram.
Future<int> editarVarios(List<int> ids, Reg v) async {
  final mud = {for (final e in v.entries) if (e.value != null && _t(e.value).trim().isNotEmpty) e.key: e.value};
  if (mud.isEmpty) return 0;
  var n = 0;
  for (final id in ids) {
    final a = Db.registro('animais', id);
    if (a == null) continue;
    final m = <String, Object?>{
      for (final e in mud.entries)
        if (!(e.key == 'categoria' && !_categoriaServe(a['sexo'], _t(e.value)))) e.key: e.value,
    };
    if (m.isEmpty) continue;
    await Db.atualizar('animais', id, m);
    n++;
  }
  return n;
}

bool _categoriaServe(Object? sexo, String c) =>
    sexo == 'F' ? const ['Bezerra', 'Novilha', 'Primípara', 'Vaca'].contains(c) : const ['Bezerro', 'Garrote', 'Boi', 'Touro'].contains(c);

// ---------- Desempenho ----------

class DesempenhoAnimal {
  AvaliacaoAnimal? genetica;
  NotaMatriz? matriz;
  int? posicaoMatriz, totalMatrizes;
  double? mediaPai;
  int? filhosPai;
  int? idadePrimeiroParto;
  // Touro: serviços com ele (monta ou sêmen com o nome dele) e prenhes.
  int servicosTouro = 0, prenhesTouro = 0;
  List<(String, double)> pesos = [];
  List<(String, double)> eccs = [];
  List<String> partos = [];
}

DesempenhoAnimal desempenhoAnimal(Reg a) {
  final d = DesempenhoAnimal();
  final id = _int(a['id'])!;
  d.genetica = avaliarRebanho(soAtivos: false).where((x) => _int(x.animal['id']) == id).firstOrNull;
  final pai = _t(a['pai']).trim().toLowerCase();
  if (pai.isNotEmpty) {
    final mt = mediaPorTouro().where((x) => x.touro.toLowerCase() == pai).firstOrNull;
    d.mediaPai = mt?.media;
    d.filhosPai = mt?.filhos;
  }
  if (a['sexo'] == 'F') {
    final rk = rankingMatrizes();
    final i = rk.indexWhere((x) => _int(x.vaca['id']) == id);
    if (i >= 0) {
      d.matriz = rk[i];
      d.posicaoMatriz = i + 1;
      d.totalMatrizes = rk.length;
    }
    d.partos = partosDaVaca(id);
    if (d.partos.isNotEmpty) d.idadePrimeiroParto = mesesEntre(a['nascimento'], d.partos.first);
  } else {
    final nomes = {
      for (final x in [a['nome'], a['brinco']])
        if (_t(x).trim().isNotEmpty) _t(x).trim().toLowerCase(),
    };
    for (final s in Db.registros('reproducoes')) {
      if (_int(s['touro_id']) != id && !nomes.contains(_t(s['touro']).trim().toLowerCase())) continue;
      final sit = situacaoServico(s);
      if (sit == SituacaoIatf.aguardando || sit == SituacaoIatf.semIa) continue;
      d.servicosTouro++;
      if (sit == SituacaoIatf.prenhe) d.prenhesTouro++;
    }
  }
  d.pesos = [
    for (final p in Db.registros('pesagens'))
      if (_int(p['animal_id']) == id && p['peso'] is num) (_dia(p['data']), (p['peso'] as num).toDouble()),
  ]..sort((x, y) => x.$1.compareTo(y.$1));
  d.eccs = [
    for (final e in escoresDoAnimal(id))
      if (_num(e['ecc']) != null) (_dia(e['data']), _num(e['ecc'])!),
  ]..sort((x, y) => x.$1.compareTo(y.$1));
  return d;
}

// ---------- Linha do tempo ----------

class EventoAnimal {
  EventoAnimal(this.data, this.tipo, this.titulo, [this.detalhe = '']);
  final String data, tipo, titulo, detalhe;
}

List<EventoAnimal> linhaDoTempo(Reg a, String hoje) {
  final id = _int(a['id'])!;
  final ev = <EventoAnimal>[];
  if (_dia(a['nascimento']).length == 10) ev.add(EventoAnimal(_dia(a['nascimento']), 'nascimento', 'Nascimento'));
  final entrada = Db.registro('entradas', a['entrada_id']);
  final dataEntrada = _dia(entrada?['data'] ?? a['data_entrada']);
  if (dataEntrada.length == 10) {
    ev.add(EventoAnimal(dataEntrada, 'entrada', 'Entrada na fazenda',
        [_t(entrada?['tipo'] ?? a['origem']), if (_num(a['peso_entrada']) != null) '${_n(_num(a['peso_entrada'])!)} kg'].where((x) => x.isNotEmpty).join(' · ')));
  }
  for (final p in Db.registros('pesagens')) {
    if (_int(p['animal_id']) == id && p['peso'] is num) {
      ev.add(EventoAnimal(_dia(p['data']), 'pesagem', 'Pesagem: ${_n(p['peso'] as num)} kg', _t(p['evento'])));
    }
  }
  for (final s in Db.registros('sanidade')) {
    if (_int(s['animal_id']) == id) {
      ev.add(EventoAnimal(_dia(s['data']), 'sanidade', '${s['produto']}', [_t(s['tipo']), if (_t(s['dose']).isNotEmpty) 'dose ${s['dose']}'].where((x) => x.isNotEmpty).join(' · ')));
    }
  }
  for (final e in escoresDoAnimal(id)) {
    if (_num(e['ecc']) != null) ev.add(EventoAnimal(_dia(e['data']), 'ecc', 'ECC ${_n(_num(e['ecc'])!, 2)}'));
  }
  for (final r in Db.servicosDaFemea(id)) {
    if (_int(r['femea_id']) != id) continue;
    ev.add(EventoAnimal(_dia(r['data']), 'servico', '${r['tipo']}${_t(r['touro']).isEmpty ? '' : ' · ${r['touro']}'}',
        _t(r['protocolo'])));
    if (_dia(r['data_diagnostico']).length == 10) {
      ev.add(EventoAnimal(_dia(r['data_diagnostico']), 'dg', 'DG: ${r['diagnostico']}', _t(r['sexo_feto'])));
    }
    if (_dia(r['parto_data']).length == 10) ev.add(EventoAnimal(_dia(r['parto_data']), 'parto', 'Parto', _t(r['cria_brinco'])));
  }
  for (final c in Db.registros('animais')) {
    if (_int(c['mae_id']) == id && _dia(c['nascimento']).length == 10 &&
        !ev.any((e) => e.tipo == 'parto' && _dias(e.data, _dia(c['nascimento'])).abs() < 3)) {
      ev.add(EventoAnimal(_dia(c['nascimento']), 'parto', 'Pariu ${c['sexo'] == 'F' ? 'uma fêmea' : 'um macho'}', _t(c['brinco'])));
    }
  }
  for (final p in Db.registros('protocolos')) {
    if (((p['femeas'] as List?) ?? const []).map(_int).contains(id) && _dia(p['inicio']).length == 10) {
      ev.add(EventoAnimal(_dia(p['inicio']), 'protocolo', 'Entrou na IATF: ${p['nome']}', 'D0'));
    }
  }
  for (final o in ocorrenciasDoAnimal(id)) {
    ev.add(EventoAnimal(_dia(o['data']), 'ocorrencia', 'Ocorrência: ${o['tipo']}', _t(o['descricao'])));
  }
  for (final av in avaliacoesDo(a)) {
    ev.add(EventoAnimal(_dia(av['data']), 'avaliacao', 'Avaliação ${epmuras(av)}'.trim(),
        [if (av['dentes'] != null) '${av['dentes']}', if (_int(av['temperamento']) != null) 'temperamento ${av['temperamento']}'].join(' · ')));
  }
  for (final b in brincosAntigos(a)) {
    if (_dia(b['ate']).length == 10) {
      ev.add(EventoAnimal(_dia(b['ate']), 'brinco',
          '${b['tipo'] == 'chip' ? 'Chip' : 'Brinco'} ${b['brinco']} trocado${_t(b['novo']).isEmpty ? '' : ' por ${b['novo']}'}',
          _t(b['motivo'])));
    }
  }
  for (final m in movimentosDo(a, hoje)) {
    ev.add(EventoAnimal(m.de, 'movimento', 'Foi para ${[if (m.lote.isNotEmpty) 'lote ${m.lote}', if (m.piquete.isNotEmpty) 'pasto ${m.piquete}'].join(', ')}'));
  }
  if (_dia(a['descarte_data']).length == 10) {
    ev.add(EventoAnimal(_dia(a['descarte_data']), 'descarte', 'Marcado para descarte', _t(a['descarte_motivo'])));
  }
  final saida = Db.registro('saidas', a['saida_id']);
  if (saida != null) ev.add(EventoAnimal(_dia(saida['data']), 'saida', 'Saída: ${saida['tipo']}', _t(saida['destino'])));
  ev.removeWhere((e) => e.data.length < 10);
  ev.sort((x, y) => y.data.compareTo(x.data));
  return ev;
}

// ---------- Ficha para PDF e WhatsApp ----------

String _esc(Object? v) => _t(v)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

/// Só aceita foto em base64 puro (letras, números, + / =). Qualquer outra coisa
/// poderia fechar o atributo src e pôr código na ficha impressa.
bool fotoBase64Valida(String? foto) =>
    foto != null && foto.isNotEmpty && RegExp(r'^[A-Za-z0-9+/=\s]+$').hasMatch(foto);

/// Texto curto da ficha para o WhatsApp.
String textoFichaAnimal(Reg a, String hoje) {
  final r = resumoAnimal(a, hoje);
  final av = ultimaAvaliacao(a);
  final mae = Db.registro('animais', a['mae_id']);
  return [
    '*${_t(a['nome']).isEmpty ? 'Animal ${a['brinco']}' : '${a['nome']} (${a['brinco']})'}*',
    [_t(a['categoria']), _t(a['raca']), _t(a['grau_sangue']), _t(a['pelagem'])].where((x) => x.isNotEmpty).join(' · '),
    if (r.idade.isNotEmpty) 'Idade: ${r.idade}${r.idadeEstimada ? ' (pelos dentes)' : ''}',
    if (r.peso != null) 'Peso: ${_n(r.peso!)} kg em ${_br(r.dataPeso)}${r.gmd == null ? '' : ' · GMD ${_n(r.gmd!, 3)} kg/dia'}',
    if (_t(a['pai']).isNotEmpty || mae != null) 'Pai: ${_t(a['pai']).isEmpty ? '-' : a['pai']} · Mãe: ${mae == null ? '-' : mae['brinco']}',
    if (_t(a['rgn']).isNotEmpty || _t(a['rgd']).isNotEmpty) 'Registro: ${[if (_t(a['rgn']).isNotEmpty) 'RGN ${a['rgn']}', if (_t(a['rgd']).isNotEmpty) 'RGD ${a['rgd']}'].join(' · ')}',
    if (r.situacao != null) 'Reprodução: ${r.situacao}',
    if (a['sexo'] == 'F' && partosDaVaca(_int(a['id'])!).isNotEmpty) 'Partos: ${partosDaVaca(_int(a['id'])!).length}',
    if (av != null && epmuras(av).isNotEmpty) 'Avaliação: ${epmuras(av)}',
    if (_num(a['perimetro_escrotal']) != null) 'Perímetro escrotal: ${_n(_num(a['perimetro_escrotal'])!)} cm',
    '',
    'Enviado pelo Eito Gestão Rural',
  ].join('\n');
}

/// Página da ficha para imprimir ou salvar em PDF.
String fichaAnimalHtml(Reg a, String hoje, {String? foto}) {
  final r = resumoAnimal(a, hoje);
  final d = desempenhoAnimal(a);
  final av = ultimaAvaliacao(a);
  final mae = Db.registro('animais', a['mae_id']);
  final linhas = <(String, String)>[
    ('Brinco', _t(a['brinco'])),
    if (_t(a['nome']).isNotEmpty) ('Nome', _t(a['nome'])),
    ('Sexo', a['sexo'] == 'F' ? 'Fêmea' : 'Macho'),
    ('Categoria', _t(a['categoria'])),
    ('Raça', [_t(a['raca']), _t(a['grau_sangue'])].where((x) => x.isNotEmpty).join(' · ')),
    if (_t(a['pelagem']).isNotEmpty) ('Pelagem', _t(a['pelagem'])),
    ('Nascimento', _dia(a['nascimento']).isEmpty ? (r.idade.isEmpty ? '' : '${r.idade} (pelos dentes)') : '${_br(a['nascimento'])} (${r.idade})'),
    if (_t(a['dentes']).isNotEmpty) ('Dentição', _t(a['dentes'])),
    ('Pai', _t(a['pai'])),
    ('Mãe', mae == null ? '' : _t(mae['brinco'])),
    if (_t(a['rgn']).isNotEmpty) ('RGN', _t(a['rgn'])),
    if (_t(a['rgd']).isNotEmpty) ('RGD', _t(a['rgd'])),
    if (_t(a['sisbov']).isNotEmpty) ('Número oficial', _t(a['sisbov'])),
    if (r.peso != null) ('Último peso', '${_n(r.peso!)} kg em ${_br(r.dataPeso)}'),
    if (d.genetica?.p205 != null) ('Peso aos 205 dias', '${_n(d.genetica!.p205!)} kg'),
    if (d.genetica?.p365 != null) ('Peso aos 365 dias', '${_n(d.genetica!.p365!)} kg'),
    if (d.genetica?.p550 != null) ('Peso aos 550 dias', '${_n(d.genetica!.p550!)} kg'),
    if (d.genetica?.indice != null) ('Índice (100 = média)', _n(d.genetica!.indice!, 0)),
    if (r.situacao != null) ('Reprodução', r.situacao!),
    if (d.partos.isNotEmpty) ('Partos', '${d.partos.length}${intervaloEntrePartos(_int(a['id'])!) == null ? '' : ' · intervalo médio ${intervaloEntrePartos(_int(a['id'])!)!.round()} dias'}'),
    if (d.matriz != null) ('Nota da matriz', '${d.matriz!.nota.round()} de 100 (${d.posicaoMatriz}ª de ${d.totalMatrizes})'),
    if (av != null && epmuras(av).isNotEmpty) ('Avaliação visual', '${epmuras(av)} (${_br(av['data'])})'),
    if (_num(a['perimetro_escrotal']) != null) ('Perímetro escrotal', '${_n(_num(a['perimetro_escrotal'])!)} cm'),
    if (_num(a['altura_garupa']) != null) ('Altura da garupa', '${_n(_num(a['altura_garupa'])!)} cm'),
  ].where((x) => x.$2.trim().isNotEmpty);
  final ev = linhaDoTempo(a, hoje).take(25);
  return '''<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>Ficha ${_esc(a['brinco'])}</title>
<style>body{font-family:Arial,sans-serif;color:#0B1F14;margin:24px}h1{color:#00602A;margin:0 0 4px}small{color:#555}
table{border-collapse:collapse;width:100%;margin-top:12px}td{border-bottom:1px solid #ddd;padding:6px 4px;font-size:13px;vertical-align:top}
td:first-child{color:#555;width:38%}.foto{float:right;max-width:220px;max-height:180px;border-radius:8px;margin-left:16px}
h2{color:#00602A;font-size:16px;margin-top:22px}</style></head><body>
${fotoBase64Valida(foto) ? '<img class="foto" src="data:image/jpeg;base64,$foto">' : ''}
<h1>${_esc(_t(a['nome']).isEmpty ? 'Animal ${a['brinco']}' : '${a['nome']} · ${a['brinco']}')}</h1>
<small>Ficha emitida em ${_esc(_br(hoje))} · Eito Gestão Rural</small>
<table>${linhas.map((l) => '<tr><td>${_esc(l.$1)}</td><td>${_esc(l.$2)}</td></tr>').join()}</table>
${ev.isEmpty ? '' : '<h2>Histórico</h2><table>${ev.map((e) => '<tr><td>${_esc(_br(e.data))}</td><td>${_esc(e.titulo)}${e.detalhe.isEmpty ? '' : ' <small>${_esc(e.detalhe)}</small>'}</td></tr>').join()}</table>'}
</body></html>''';
}
