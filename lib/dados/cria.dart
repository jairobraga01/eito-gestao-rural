// Área de nascimentos (cria): parto completo, cuidados do recém-nascido,
// maternidade, ocorrências, agenda do bezerro e o Painel Cria (indicadores
// da estação comparados com a anterior, previsão de desmama, eficiência
// vaca × bezerro, intervalo entre partos acima do limite e facilidade de
// parto por touro).
//
// O que é do parto fica na própria cria (animais): parto_dificuldade (1 a 5),
// vigor (1 a 3), gemeo, natimorto, umbigo_data, colostro_data e as notas da
// mãe naquele parto (mae_habilidade e mae_ubere, de 1 a 5). O ECC e o peso
// da vaca no parto vão para escores e pesagens (evento 'Parto').
import 'db.dart';
import 'estacao.dart' show previsaoPartos, MesPartos;
import 'genetica.dart' show avaliarRebanho;
import 'gestao.dart' show calendarioLigado;
import 'indicadores.dart' show indicadoresCria, IndicadoresCria;
import 'iatf.dart' show categoriaReprodutiva, situacaoServico, SituacaoIatf;
import 'manejo.dart' show intervaloEntrePartos, partosDaVaca;
import 'sanidade_oficial.dart' show ehVacinaBrucelose;
import 'sem_brinco.dart' show brincoProvisorio;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.replaceAll(',', '.'));
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

int _dias(String de, String ate) {
  final a = DateTime.parse(de.substring(0, 10)), b = DateTime.parse(ate.substring(0, 10));
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

String _soma(String iso, int dias) => Db.dataEtapa(iso, dias);

// ---------- Escalas ----------

/// Escore de dificuldade de parto (escala de 1 a 5 usada no melhoramento).
const escoresParto = <int, String>{
  1: 'Sem ajuda',
  2: 'Ajuda leve',
  3: 'Puxado (ajuda forte)',
  4: 'Cesárea',
  5: 'Posição anormal',
};

/// Parto difícil: puxado, cesárea ou posição anormal.
bool partoDificil(Object? escore) => (_int(escore) ?? 0) >= 3;

const escoresVigor = <int, String>{
  1: 'Forte',
  2: 'Médio',
  3: 'Fraco',
};

const detalheVigor = <int, String>{
  1: 'Levantou e mamou sozinho',
  2: 'Demorou a levantar ou mamar',
  3: 'Precisou de ajuda para mamar',
};

const notasHabilidade = <int, String>{
  1: 'Rejeitou a cria',
  2: 'Pouco cuidado',
  3: 'Normal',
  4: 'Boa mãe',
  5: 'Ótima mãe',
};

const notasUbere = <int, String>{
  1: 'Ruim (tetas grossas ou caídas)',
  2: 'Fraco',
  3: 'Regular',
  4: 'Bom',
  5: 'Ótimo',
};

/// Ocorrências da maternidade (vaca ou bezerro).
const tiposOcorrenciaMaternidade = [
  'Rejeição da cria',
  'Bezerro fraco',
  'Não mamou',
  'Bicheira no umbigo',
  'Ataque de urubu',
  'Diarreia',
  'Parto difícil',
  'Retenção de placenta',
  'Aborto',
  'Morte do bezerro',
  'Outro',
];

// ---------- Ajustes da cria ----------

class ConfigCria {
  ConfigCria({
    this.iepLimiteMeses = 15,
    this.desmamaDias = 210,
    this.maternidadeDias = 30,
    this.mochacao = false,
    this.castracao = false,
    this.castracaoMeses = 8,
    this.pesagem = true,
    Set<int>? pesagemMeses,
  }) : pesagemMeses = pesagemMeses ?? {4, 12, 18};

  /// Idades (meses) que dá para escolher no lembrete de pesagem. A da desmama já tem o seu.
  static const idadesPesagem = [4, 12, 15, 18, 24];

  /// Acima disso a vaca vai para a lista de descarte.
  int iepLimiteMeses;

  /// Idade da desmama (dias).
  int desmamaDias;

  /// Dias antes do parto para levar ao pasto maternidade.
  int maternidadeDias;

  bool mochacao, castracao;

  /// Avisar para pesar quando o animal faz estas idades (meses).
  bool pesagem;
  Set<int> pesagemMeses;
  int castracaoMeses;

  int get iepLimiteDias => (iepLimiteMeses * 30.4).round();

  factory ConfigCria.de(Reg? c) => ConfigCria(
        iepLimiteMeses: _int(c?['iep_limite_meses']) ?? 15,
        desmamaDias: _int(c?['desmama_dias']) ?? 210,
        maternidadeDias: _int(c?['maternidade_dias']) ?? 30,
        mochacao: c?['mochacao'] == true,
        castracao: c?['castracao'] == true,
        castracaoMeses: _int(c?['castracao_meses']) ?? 8,
        pesagem: c?['pesagem'] != false,
        pesagemMeses: c?['pesagem_meses'] is List ? {for (final x in c!['pesagem_meses'] as List) ?_int(x)} : null,
      );

  Reg get mapa => {
        'iep_limite_meses': iepLimiteMeses,
        'desmama_dias': desmamaDias,
        'maternidade_dias': maternidadeDias,
        'mochacao': mochacao,
        'castracao': castracao,
        'castracao_meses': castracaoMeses,
        'pesagem': pesagem,
        'pesagem_meses': pesagemMeses.toList()..sort(),
      };
}

/// Ajustes da cria desta fazenda (config/cria_<propriedade>).
ConfigCria configCria() => ConfigCria.de(Db.registro('config', 'cria_${Db.pid}'));

Future<void> salvarConfigCria(ConfigCria c) => Db.salvarConfig('cria_${Db.pid}', c.mapa);

// ---------- Animais da fazenda ----------

Iterable<Reg> _daProp() => Db.registros('animais').where((a) => _int(a['propriedade_id']) == Db.pid);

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

bool _ehCria(Reg a) => a['mae_id'] != null || a['origem'] == 'Nascimento';

// ---------- Parto completo ----------

/// Registra o parto com tudo o que a maternidade anota. Devolve o id da cria.
/// Nascido morto: a cria entra no rebanho e sai na hora como morte (Natimorto).
Future<int> registrarParto({
  required int maeId,
  required String data,
  required String brinco,
  required String sexo,
  String? nome,
  String? raca,
  String? pai,
  double? peso,
  int? loteId,
  String? obs,
  int? reproducaoId,
  int? dificuldade,
  int? vigor,
  bool gemeo = false,
  bool natimorto = false,
  bool umbigo = false,
  bool colostro = false,
  int? habilidade,
  int? ubere,
  double? eccMae,
  double? pesoMae,
}) async {
  final id = await Db.registrarNascimento(
    maeId: maeId,
    data: data,
    brinco: brinco,
    sexo: sexo,
    nome: nome,
    raca: raca,
    pai: pai,
    peso: peso,
    loteId: loteId,
    obs: obs,
    reproducaoId: reproducaoId,
    extras: {
      if (dificuldade != null) 'parto_dificuldade': dificuldade,
      if (vigor != null && !natimorto) 'vigor': vigor,
      if (gemeo) 'gemeo': true,
      if (natimorto) 'natimorto': true,
      if (umbigo && !natimorto) 'umbigo_data': data,
      if (colostro && !natimorto) 'colostro_data': data,
      if (habilidade != null) 'mae_habilidade': habilidade,
      if (ubere != null) 'mae_ubere': ubere,
      if (eccMae != null) 'mae_ecc': eccMae,
      if (pesoMae != null) 'mae_peso': pesoMae,
    },
  );
  if (eccMae != null) await Db.inserir('escores', {'animal_id': maeId, 'data': data, 'ecc': eccMae});
  if (pesoMae != null && pesoMae > 0) {
    await Db.inserir('pesagens', {'animal_id': maeId, 'data': data, 'peso': pesoMae, 'evento': 'Parto'});
  }
  if (natimorto) {
    await Db.registrarSaida({'tipo': 'Morte', 'data': data, 'causa': 'Natimorto', 'destino': 'Natimorto'}, [id]);
  }
  return id;
}

/// Aborto: fecha a prenhez como perda (sai dos partos previstos) e anota a ocorrência na vaca.
Future<void> registrarAborto(int vacaId, String data, {String? obs}) async {
  final vaca = Db.registro('animais', vacaId);
  final rep = await Db.reproducaoAberta(vacaId);
  if (rep != null) {
    await Db.atualizar('reproducoes', _int(rep['id'])!,
        {'perda': true, 'aborto_data': data, 'diagnostico': 'Vazia', 'parto_previsto': null});
  }
  await Db.inserir('ocorrencias', {
    'animal_id': vacaId,
    'brinco': vaca?['brinco'],
    'propriedade_id': Db.pid,
    'tipo': 'Aborto',
    'data': data,
    'descricao': obs,
    'maternidade': true,
    'resolvida': true,
  });
}

/// Ocorrência da maternidade na vaca ou no bezerro.
Future<int> salvarOcorrenciaMaternidade(Reg animal, String tipo, String data,
    {String? providencia, bool veterinario = false}) =>
    Db.inserir('ocorrencias', {
      'animal_id': animal['id'],
      'brinco': animal['brinco'],
      'propriedade_id': Db.pid,
      'tipo': tipo,
      'data': data,
      'descricao': providencia,
      'veterinario': veterinario,
      'maternidade': true,
      'resolvida': true,
    });

/// Ocorrências da maternidade desta fazenda dos últimos [dias] dias (mais novas primeiro).
List<Reg> ocorrenciasMaternidade(String hoje, {int dias = 30}) {
  final desde = _soma(hoje, -dias);
  return [
    for (final o in Db.registros('ocorrencias'))
      if (_int(o['propriedade_id']) == Db.pid &&
          (o['maternidade'] == true || tiposOcorrenciaMaternidade.contains(o['tipo'])) &&
          _dia(o['data']).compareTo(desde) >= 0)
        o,
  ]..sort((a, b) => _dia(b['data']).compareTo(_dia(a['data'])));
}

// ---------- Checklist do recém-nascido ----------

const cuidadosRecemNascido = ['Cura do umbigo', 'Colostro', 'Brinco', 'Peso ao nascer'];

bool _temPesoAoNascer(Reg cria, List<Reg> pesagens) {
  final n = _dia(cria['nascimento']);
  return pesagens.any((p) => p['evento'] == 'Nascimento' || (n.length == 10 && _dias(n, _dia(p['data'])) <= 3));
}

/// Itens do checklist já feitos na cria.
Set<String> cuidadosFeitos(Reg cria, [List<Reg>? pesagens]) {
  final ps = pesagens ?? (_pesagensPorAnimal()[_int(cria['id'])] ?? const <Reg>[]);
  return {
    if (_dia(cria['umbigo_data']).isNotEmpty) 'Cura do umbigo',
    if (_dia(cria['colostro_data']).isNotEmpty) 'Colostro',
    if (_t(cria['brinco']).trim().isNotEmpty && !brincoProvisorio(cria['brinco'])) 'Brinco',
    if (_temPesoAoNascer(cria, ps)) 'Peso ao nascer',
  };
}

List<String> cuidadosPendentes(Reg cria, [List<Reg>? pesagens]) {
  final f = cuidadosFeitos(cria, pesagens);
  return [for (final c in cuidadosRecemNascido) if (!f.contains(c)) c];
}

/// Marca (ou desmarca) a cura do umbigo ou o colostro.
Future<void> marcarCuidado(int criaId, String cuidado, String? data) => Db.atualizar(
    'animais', criaId, {cuidado == 'Colostro' ? 'colostro_data' : 'umbigo_data': data});

/// Crias vivas desta fazenda nascidas nos últimos [dias] dias (mais novas primeiro).
List<Reg> recemNascidos(String hoje, {int dias = 7}) {
  final desde = _soma(hoje, -dias);
  return [
    for (final a in _daProp())
      if (a['status'] == 'Ativo' && _ehCria(a) && _dia(a['nascimento']).compareTo(desde) >= 0 && _dia(a['nascimento']).compareTo(hoje) <= 0) a,
  ]..sort((a, b) => _dia(b['nascimento']).compareTo(_dia(a['nascimento'])));
}

// ---------- Vacas para parir ----------

class VacaParir {
  VacaParir(this.vaca, this.servico, this.previsto, this.falta, this.novilha);
  final Reg vaca, servico;
  final String previsto;

  /// Dias até o parto previsto (negativo = atrasado).
  final int falta;

  /// Primeira cria (novilha): vai para o pasto separado das vacas.
  final bool novilha;
  String? get sexoFeto => _t(servico['sexo_feto']).isEmpty ? null : _t(servico['sexo_feto']);
}

/// Prenhes desta fazenda com parto previsto até [ate] dias (e as atrasadas até 30 dias).
List<VacaParir> vacasParaParir(String hoje, {int ate = 60}) {
  final r = <VacaParir>[];
  final vistas = <int>{};
  for (final s in Db.registros('reproducoes')) {
    if (s['parto_data'] != null || situacaoServico(s) != SituacaoIatf.prenhe) continue;
    final v = Db.registro('animais', s['femea_id']);
    if (v == null || _int(v['propriedade_id']) != Db.pid || v['status'] != 'Ativo') continue;
    final prev = _dia(s['parto_previsto']).isEmpty ? _t(Db.partoPrevisto(s['data'])) : _dia(s['parto_previsto']);
    if (prev.length != 10) continue;
    final falta = _dias(hoje, prev);
    if (falta > ate || falta < -30) continue;
    if (!vistas.add(_int(v['id'])!)) continue;
    final novilha = v['categoria'] == 'Novilha' || v['categoria'] == 'Bezerra' || categoriaReprodutiva(_int(v['id'])!, hoje) == 'Novilha';
    r.add(VacaParir(v, s, prev, falta, novilha));
  }
  r.sort((a, b) => a.falta.compareTo(b.falta));
  return r;
}

// ---------- Agenda do bezerro ----------

class EventoBezerro {
  EventoBezerro(this.nome, this.data, this.feito, {this.chave = ''});
  final String nome, data, chave;
  final bool feito;
}

bool _temProduto(List<Reg> doses, bool Function(String p) teste) =>
    doses.any((s) => teste(_t(s['produto']).toLowerCase()) || teste(_t(s['tipo']).toLowerCase()));

bool _mochado(List<Reg> d) => _temProduto(d, (p) => p.contains('mocha') || p.contains('descorn'));
bool _castrado(List<Reg> d) => _temProduto(d, (p) => p.contains('castra'));

/// Datas da cria: cuidados do nascimento, vacinas do calendário, mochação,
/// castração e desmama, com o que já foi feito.
List<EventoBezerro> agendaBezerro(Reg cria, {ConfigCria? config, List<Reg>? doses, List<Reg>? pesagens}) {
  final n = _dia(cria['nascimento']);
  if (n.length != 10) return const [];
  final c = config ?? configCria();
  final id = _int(cria['id']);
  final ds = doses ?? [for (final s in Db.registros('sanidade')) if (_int(s['animal_id']) == id) s];
  final ps = pesagens ?? (_pesagensPorAnimal()[id] ?? const <Reg>[]);
  final feitos = cuidadosFeitos(cria, ps);
  final cal = calendarioLigado();
  final femea = cria['sexo'] == 'F';
  final r = <EventoBezerro>[
    for (final x in cuidadosRecemNascido) EventoBezerro(x, n, feitos.contains(x), chave: x),
    if (c.mochacao) EventoBezerro('Mochação', _soma(n, 30), _mochado(ds), chave: 'mochacao'),
    if (cal.contains('brucelose') && femea)
      EventoBezerro('Vacina de brucelose (3 a 8 meses)', _soma(n, 91), ds.any((s) => ehVacinaBrucelose(s['produto'])),
          chave: 'brucelose'),
    if (cal.contains('raiva')) EventoBezerro('Vacina de raiva', _soma(n, 91), _temProduto(ds, (p) => p.contains('raiva')), chave: 'raiva'),
    if (cal.contains('clostridiose')) ...[
      EventoBezerro('Clostridiose 1ª dose', _soma(n, 122), _temProduto(ds, (p) => p.contains('clostrid')), chave: 'clostridiose1'),
      EventoBezerro('Clostridiose reforço', _soma(n, 152),
          ds.where((s) => _t(s['produto']).toLowerCase().contains('clostrid')).length >= 2,
          chave: 'clostridiose2'),
    ],
    if (c.castracao && !femea)
      EventoBezerro('Castração', _soma(n, (c.castracaoMeses * 30.4).round()), _castrado(ds), chave: 'castracao'),
    EventoBezerro('Desmama', _soma(n, c.desmamaDias), ps.any((p) => p['evento'] == 'Desmama'), chave: 'desmama'),
  ];
  r.sort((a, b) => a.data.compareTo(b.data));
  return r;
}

// ---------- Previsão de desmama ----------

class PrevisaoDesmama {
  PrevisaoDesmama(this.cria, this.data, this.pesoAtual, this.dataPeso, this.gmd, this.pesoProjetado);
  final Reg cria;
  final String data;
  final double? pesoAtual, gmd, pesoProjetado;
  final String? dataPeso;
  String get mes => data.substring(0, 7);
}

/// Bezerros vivos ainda sem desmama: data prevista e peso projetado pelo ganho diário.
List<PrevisaoDesmama> previsaoDesmama(String hoje, {ConfigCria? config}) {
  final c = config ?? configCria();
  final pesos = _pesagensPorAnimal();
  final r = <PrevisaoDesmama>[];
  for (final a in _daProp()) {
    if (a['status'] != 'Ativo' || !_ehCria(a)) continue;
    final n = _dia(a['nascimento']);
    if (n.length != 10) continue;
    final ps = pesos[_int(a['id'])] ?? const <Reg>[];
    if (ps.any((p) => p['evento'] == 'Desmama')) continue;
    final idade = _dias(n, hoje);
    if (idade < 0 || idade > c.desmamaDias + 90) continue;
    final data = _soma(n, c.desmamaDias);
    double? atual, g, proj;
    String? dataPeso;
    if (ps.isNotEmpty) {
      atual = (ps.last['peso'] as num).toDouble();
      dataPeso = _dia(ps.last['data']);
      final dias = _dias(_dia(ps.first['data']), dataPeso);
      if (ps.length >= 2 && dias >= 14) g = (atual - (ps.first['peso'] as num)) / dias;
      if (g != null && g > 0) {
        final resta = _dias(dataPeso, data);
        proj = atual + g * (resta < 0 ? 0 : resta);
      }
    }
    r.add(PrevisaoDesmama(a, data, atual, dataPeso, g, proj));
  }
  r.sort((a, b) => a.data.compareTo(b.data));
  return r;
}

// ---------- Eficiência vaca × bezerro ----------

/// Meta da Embrapa: bezerro desmamado com 45% ou mais do peso da vaca.
const metaEficiencia = 0.45;

String classeEficiencia(double razao) => razao >= metaEficiencia ? 'Eficiente' : (razao >= 0.40 ? 'Média' : 'Baixa');

class EficienciaVaca {
  EficienciaVaca(this.vaca, this.cria, this.p205, this.pesoVaca, this.dataPesoVaca);
  final Reg vaca, cria;
  final double p205, pesoVaca;
  final String dataPesoVaca;
  double get razao => p205 / pesoVaca;
  String get classe => classeEficiencia(razao);
}

/// Peso de desmama ajustado (205 dias) da cria ÷ peso da vaca pesada perto da desmama
/// (até 120 dias antes ou depois; sem isso, o peso dela no parto).
List<EficienciaVaca> eficienciaVacaBezerro({int? ano}) {
  final pesos = _pesagensPorAnimal();
  final r = <EficienciaVaca>[];
  for (final av in avaliarRebanho(soAtivos: false)) {
    final cria = av.animal;
    if (av.p205 == null || cria['mae_id'] == null) continue;
    final n = _dia(cria['nascimento']);
    if (ano != null && !n.startsWith('$ano')) continue;
    final vaca = Db.registro('animais', cria['mae_id']);
    if (vaca == null || _int(vaca['propriedade_id']) != Db.pid) continue;
    final alvo = _soma(n, 205);
    Reg? melhor;
    var dist = 1 << 30;
    for (final p in pesos[_int(vaca['id'])] ?? const <Reg>[]) {
      final d = _dias(alvo, _dia(p['data'])).abs();
      if (d <= 120 && d < dist) {
        dist = d;
        melhor = p;
      }
    }
    double? pv = melhor == null ? null : (melhor['peso'] as num).toDouble();
    var dataPv = melhor == null ? '' : _dia(melhor['data']);
    if (pv == null && _num(cria['mae_peso']) != null) {
      pv = _num(cria['mae_peso']);
      dataPv = n;
    }
    if (pv == null || pv < 150) continue;
    r.add(EficienciaVaca(vaca, cria, av.p205!, pv, dataPv));
  }
  r.sort((a, b) => a.razao.compareTo(b.razao));
  return r;
}

// ---------- Intervalo entre partos acima do limite ----------

/// Vacas ativas com intervalo médio entre partos acima do limite: (vaca, dias).
List<(Reg, double)> iepAcimaDoLimite({ConfigCria? config}) {
  final limite = (config ?? configCria()).iepLimiteDias;
  final r = <(Reg, double)>[];
  for (final a in _daProp()) {
    if (a['status'] != 'Ativo' || a['sexo'] != 'F') continue;
    final iep = intervaloEntrePartos(_int(a['id'])!);
    if (iep != null && iep > limite) r.add((a, iep));
  }
  r.sort((a, b) => b.$2.compareTo(a.$2));
  return r;
}

// ---------- Notas da mãe ----------

class NotaMae {
  NotaMae(this.vaca);
  final Reg vaca;
  final habilidades = <int>[], uberes = <int>[];
  int rejeicoes = 0;
  double? get habilidade => habilidades.isEmpty ? null : habilidades.reduce((a, b) => a + b) / habilidades.length;
  double? get ubere => uberes.isEmpty ? null : uberes.reduce((a, b) => a + b) / uberes.length;

  /// Nota baixa (2 ou menos) ou rejeitou cria.
  bool get fraca => (habilidade ?? 5) <= 2 || (ubere ?? 5) <= 2 || rejeicoes > 0;
}

/// Notas de mãe das vacas ativas (média dos partos) e rejeições anotadas.
List<NotaMae> notasDasMaes() {
  final r = <int, NotaMae>{};
  for (final c in _daProp()) {
    final m = Db.registro('animais', c['mae_id']);
    if (m == null || m['status'] != 'Ativo') continue;
    final n = r.putIfAbsent(_int(m['id'])!, () => NotaMae(m));
    if (_int(c['mae_habilidade']) != null) n.habilidades.add(_int(c['mae_habilidade'])!);
    if (_int(c['mae_ubere']) != null) n.uberes.add(_int(c['mae_ubere'])!);
  }
  for (final o in Db.registros('ocorrencias')) {
    if (o['tipo'] != 'Rejeição da cria') continue;
    final a = Db.registro('animais', o['animal_id']);
    if (a == null || _int(a['propriedade_id']) != Db.pid || a['status'] != 'Ativo') continue;
    // Rejeição anotada no bezerro conta para a mãe dele.
    final vaca = a['sexo'] == 'F' && !_ehCriaNova(a) ? a : Db.registro('animais', a['mae_id']);
    if (vaca == null || vaca['status'] != 'Ativo') continue;
    r.putIfAbsent(_int(vaca['id'])!, () => NotaMae(vaca)).rejeicoes++;
  }
  return r.values.toList()
    ..sort((a, b) => ((a.habilidade ?? 5) + (a.ubere ?? 5)).compareTo((b.habilidade ?? 5) + (b.ubere ?? 5)));
}

bool _ehCriaNova(Reg a) {
  final n = _dia(a['nascimento']);
  return n.length == 10 && _dias(n, DateTime.now().toIso8601String().substring(0, 10)) < 365;
}

/// Motivos de descarte que vêm da maternidade (para a lista de descarte sugerido).
List<String> motivosMaternidade(int vacaId) {
  final crias = [
    for (final c in Db.registros('animais'))
      if (_int(c['mae_id']) == vacaId && _dia(c['nascimento']).length == 10) c,
  ]..sort((a, b) => _dia(a['nascimento']).compareTo(_dia(b['nascimento'])));
  final m = <String>[];
  if (crias.isNotEmpty) {
    final u = crias.last;
    if ((_int(u['mae_habilidade']) ?? 5) <= 2) m.add('pouca habilidade materna no último parto');
    if ((_int(u['mae_ubere']) ?? 5) <= 2) m.add('úbere ruim no último parto');
  }
  final rej = Db.registros('ocorrencias').where((o) =>
      o['tipo'] == 'Rejeição da cria' &&
      (_int(o['animal_id']) == vacaId || crias.any((c) => _int(c['id']) == _int(o['animal_id'])))).length;
  if (rej > 0) m.add(rej == 1 ? 'rejeitou cria' : 'rejeitou cria $rej vezes');
  return m;
}

// ---------- Facilidade de parto por touro ----------

class PartosTouro {
  PartosTouro(this.touro);
  final String touro;
  int partos = 0, dificeis = 0, novilhas = 0, dificeisNovilhas = 0;
  final _pesos = <double>[];
  double? get pesoNascer => _pesos.isEmpty ? null : _pesos.reduce((a, b) => a + b) / _pesos.length;
  double get taxaDificil => partos == 0 ? 0 : dificeis / partos;

  /// Evitar em novilhas: 20% ou mais de partos difíceis (com ao menos 3 partos),
  /// ou algum parto difícil em novilha.
  bool get evitarEmNovilhas => (partos >= 3 && taxaDificil >= 0.2) || dificeisNovilhas > 0;
}

/// A vaca já tinha parido antes de [data]? Sem parto lançado, a vaca que veio
/// de fora adulta (ou sem a idade) conta como já parida.
bool _jaTinhaParido(Reg vaca, String data) {
  if (partosDaVaca(_int(vaca['id'])!).any((d) => d.compareTo(data) < 0)) return true;
  if (vaca['categoria'] != 'Vaca' || nascidoNaFazenda(vaca)) return false;
  final n = _dia(vaca['nascimento']);
  return n.length != 10 || _dias(n, data) >= 42 * 30.4;
}

/// Escore de parto das crias por pai (todas as estações).
List<PartosTouro> facilidadePorTouro() {
  final pesos = _pesagensPorAnimal();
  final r = <String, PartosTouro>{};
  for (final c in _daProp()) {
    final pai = _t(c['pai']).trim();
    final esc = _int(c['parto_dificuldade']);
    if (pai.isEmpty || esc == null) continue;
    final t = r.putIfAbsent(pai.toUpperCase(), () => PartosTouro(pai));
    t.partos++;
    final dif = partoDificil(esc);
    if (dif) t.dificeis++;
    final mae = Db.registro('animais', c['mae_id']);
    final n = _dia(c['nascimento']);
    final primeira = mae != null &&
        n.length == 10 &&
        !_jaTinhaParido(mae, n);
    if (primeira) {
      t.novilhas++;
      if (dif) t.dificeisNovilhas++;
    }
    for (final p in pesos[_int(c['id'])] ?? const <Reg>[]) {
      if (p['evento'] == 'Nascimento') t._pesos.add((p['peso'] as num).toDouble());
    }
  }
  return r.values.toList()..sort((a, b) => b.taxaDificil.compareTo(a.taxaDificil));
}

// ---------- Painel Cria (indicadores da estação) ----------

class PainelCria {
  PainelCria(this.ano, this.base);
  final int ano;
  final IndicadoresCria base;

  int partos = 0, comEscore = 0, dificeis = 0, natimortos = 0, gemeos = 0, abortos = 0;
  final porDificuldade = <int, int>{for (final k in escoresParto.keys) k: 0};
  final porVigor = <int, int>{for (final k in escoresVigor.keys) k: 0};
  int mortes0a7 = 0, mortesAteDesmama = 0;

  /// Partos nos primeiros 60 dias da parição (fração).
  double? concentracao60;
  double? iepMedio, p205Medio, pesoNascerMedio;
  int iepVacas = 0;

  /// Recém-nascidos com o checklist completo (umbigo, colostro, brinco, peso).
  int checklistCompleto = 0, vivos = 0;

  double? get taxaDificil => comEscore == 0 ? null : dificeis / comEscore;
  double? get mortalidade0a7 => partos == 0 ? null : mortes0a7 / partos;
  double? get mortalidadeAteDesmama => partos == 0 ? null : (mortes0a7 + mortesAteDesmama) / partos;
  double? get taxaChecklist => vivos == 0 ? null : checklistCompleto / vivos;
}

PainelCria painelCria(int ano, {ConfigCria? config}) {
  final c = config ?? configCria();
  final r = PainelCria(ano, indicadoresCria(ano));
  final inicio = '$ano-01-01', fim = '$ano-12-31';
  bool dentro(String d) => d.compareTo(inicio) >= 0 && d.compareTo(fim) <= 0;
  final pesos = _pesagensPorAnimal();
  final nascimentos = <String>[];
  final pn = <double>[];
  for (final a in _daProp()) {
    final n = _dia(a['nascimento']);
    if (a['mae_id'] == null || n.length != 10 || !dentro(n)) continue;
    r.partos++;
    nascimentos.add(n);
    final esc = _int(a['parto_dificuldade']);
    if (esc != null && escoresParto.containsKey(esc)) {
      r.comEscore++;
      r.porDificuldade[esc] = r.porDificuldade[esc]! + 1;
      if (partoDificil(esc)) r.dificeis++;
    }
    final vig = _int(a['vigor']);
    if (vig != null && escoresVigor.containsKey(vig)) r.porVigor[vig] = r.porVigor[vig]! + 1;
    if (a['gemeo'] == true) r.gemeos++;
    final ps = pesos[_int(a['id'])] ?? const <Reg>[];
    for (final p in ps) {
      if (p['evento'] == 'Nascimento') pn.add((p['peso'] as num).toDouble());
    }
    if (a['natimorto'] == true) {
      r.natimortos++;
      r.mortes0a7++;
      continue;
    }
    r.vivos++;
    if (cuidadosPendentes(a, ps).isEmpty) r.checklistCompleto++;
    if (a['status'] == 'Morto' && a['saida_id'] != null) {
      final s = _dia(Db.registro('saidas', a['saida_id'])?['data']);
      if (s.length == 10) {
        final d = _dias(n, s);
        if (d <= 7) {
          r.mortes0a7++;
        } else if (d <= c.desmamaDias) {
          r.mortesAteDesmama++;
        }
      }
    }
  }
  if (pn.isNotEmpty) r.pesoNascerMedio = pn.reduce((a, b) => a + b) / pn.length;
  if (nascimentos.isNotEmpty) {
    nascimentos.sort();
    final limite = _soma(nascimentos.first, 60);
    r.concentracao60 = nascimentos.where((d) => d.compareTo(limite) <= 0).length / nascimentos.length;
  }
  for (final o in Db.registros('ocorrencias')) {
    if (o['tipo'] == 'Aborto' && _int(o['propriedade_id']) == Db.pid && dentro(_dia(o['data']))) r.abortos++;
  }
  // Intervalo entre partos dos partos desta estação (intervalo que termina no ano).
  final ieps = <double>[];
  for (final v in _daProp()) {
    if (v['sexo'] != 'F') continue;
    final ps = partosDaVaca(_int(v['id'])!);
    for (var i = 1; i < ps.length; i++) {
      if (dentro(ps[i])) ieps.add(_dias(ps[i - 1], ps[i]).toDouble());
    }
  }
  r.iepVacas = ieps.length;
  if (ieps.isNotEmpty) r.iepMedio = ieps.reduce((a, b) => a + b) / ieps.length;
  final p205 = [
    for (final av in avaliarRebanho(soAtivos: false))
      if (av.p205 != null && av.animal['mae_id'] != null && _dia(av.animal['nascimento']).startsWith('$ano')) av.p205!,
  ];
  if (p205.isNotEmpty) r.p205Medio = p205.reduce((a, b) => a + b) / p205.length;
  return r;
}

/// Partos previstos por mês (prenhes ainda sem parto).
List<MesPartos> partosPrevistosPorMes() => previsaoPartos();

// ---------- Fila do dia ----------

/// Itens da maternidade para a Fila do dia: (chave, título, detalhe, atrasado).
List<(String, String, String, bool)> avisosCria(String hoje) {
  final c = configCria();
  final r = <(String, String, String, bool)>[];
  final pesos = _pesagensPorAnimal();

  // Levar ao pasto maternidade: parto previsto daqui a ~[maternidadeDias] dias.
  final irMaternidade = vacasParaParir(hoje, ate: c.maternidadeDias)
      .where((v) => v.falta > c.maternidadeDias - 7 && v.falta <= c.maternidadeDias)
      .toList();
  if (irMaternidade.isNotEmpty) {
    final nov = irMaternidade.where((v) => v.novilha).length;
    r.add((
      'mat_${hoje.substring(0, 10)}',
      'Levar para o pasto maternidade · ${irMaternidade.length} ${irMaternidade.length == 1 ? 'vaca' : 'vacas'}',
      'Parto em cerca de ${c.maternidadeDias} dias${nov == 0 ? '' : ' · $nov novilha(s): pasto separado'}: '
          '${irMaternidade.map((v) => _t(v.vaca['brinco'])).join(', ')}',
      false,
    ));
  }

  // Checklist do recém-nascido incompleto.
  for (final cria in recemNascidos(hoje)) {
    final falta = cuidadosPendentes(cria, pesos[_int(cria['id'])]);
    if (falta.isEmpty) continue;
    final idade = _dias(_dia(cria['nascimento']), hoje);
    r.add((
      'rn_${cria['id']}',
      'Recém-nascido · ${_t(cria['brinco'])}',
      'Falta: ${falta.join(', ')}${idade == 0 ? ' · nasceu hoje' : ' · $idade dia(s)'}',
      idade >= 1,
    ));
  }

  // Mochação, castração e desmama das próximas 2 semanas (e as atrasadas).
  final mochar = <String>[], castrar = <String>[], desmamar = <String>[];
  final pesar = <int, List<String>>{};
  final doses = <int, List<Reg>>{};
  for (final s in Db.registros('sanidade')) {
    final id = _int(s['animal_id']);
    if (id != null) doses.putIfAbsent(id, () => []).add(s);
  }
  for (final a in _daProp()) {
    if (a['status'] != 'Ativo') continue;
    final n = _dia(a['nascimento']);
    if (n.length != 10) continue;
    final idade = _dias(n, hoje);
    // Da semana em que faz a idade até 45 dias depois, se não pesou nesse tempo.
    for (final m in c.pesagem ? c.pesagemMeses : const <int>{}) {
      final alvo = (m * 30.4).round();
      if (idade < alvo - 7 || idade > alvo + 45) continue;
      final pesou = (pesos[_int(a['id'])] ?? const <Reg>[]).any((p) => _dia(p['data']).length == 10 && _dias(n, _dia(p['data'])) >= alvo - 15);
      if (!pesou) pesar.putIfAbsent(m, () => []).add(_t(a['brinco']));
    }
    if (!_ehCria(a)) continue;
    final ds = doses[_int(a['id'])] ?? const <Reg>[];
    if (c.mochacao && idade >= 30 && idade <= 90 && !_mochado(ds)) mochar.add(_t(a['brinco']));
    final castra = (c.castracaoMeses * 30.4).round();
    if (c.castracao && a['sexo'] == 'M' && idade >= castra - 14 && idade <= castra + 60 && !_castrado(ds)) {
      castrar.add(_t(a['brinco']));
    }
    final ps = pesos[_int(a['id'])] ?? const <Reg>[];
    if (idade >= c.desmamaDias - 14 && idade <= c.desmamaDias + 90 && !ps.any((p) => p['evento'] == 'Desmama')) {
      desmamar.add(_t(a['brinco']));
    }
  }
  final mes = hoje.substring(0, 7);
  void grupo(List<String> b, String chave, String titulo, String detalhe, {String um = 'bezerro', String mais = 'bezerros'}) {
    if (b.isEmpty) return;
    b.sort(Db.compararBrinco);
    r.add(('${chave}_$mes', '$titulo · ${b.length} ${b.length == 1 ? um : mais}', '$detalhe: ${b.join(', ')}', false));
  }

  grupo(mochar, 'mochar', 'Mochação', 'Bezerros com 1 a 3 meses ainda sem mochar');
  grupo(castrar, 'castrar', 'Castração', 'Machos na idade de castrar (${c.castracaoMeses} meses)');
  grupo(desmamar, 'desmamar', 'Desmama e apartação', 'Pesar com o evento Desmama');
  for (final m in pesar.keys.toList()..sort()) {
    grupo(pesar[m]!, 'pesar_$m', 'Pesar aos $m meses', 'Ainda sem o peso desta idade', um: 'animal', mais: 'animais');
  }
  return r;
}
