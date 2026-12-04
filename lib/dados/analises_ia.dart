// Mais apoio ao módulo de inseminação: doses para o lote, lembrete das
// etapas, touro de repasse, custo por prenhe, comparação entre estações,
// partos e bezerros previstos, lotes de parição, ranking de touros e o
// simulador IATF × monta natural.
import 'andrologico.dart' show situacaoTouros;
import 'custos_iatf.dart' show custosDoProtocolo;
import 'db.dart';
import 'iatf.dart';
import 'modo_ia.dart' show pendenciasLote;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _n(Object? v) => v is num ? v.toDouble() : 0;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
int _dias(String de, String ate) => DateTime.parse(ate).difference(DateTime.parse(de)).inDays;
String _br(Object? iso) {
  final s = _dia(iso);
  return s.length == 10 ? '${s.substring(8)}/${s.substring(5, 7)}/${s.substring(0, 4)}' : s;
}

String _maisMeses(String iso, int meses) {
  final d = DateTime.parse(iso);
  final r = DateTime(d.year, d.month + meses, d.day);
  return '${r.year}-${r.month.toString().padLeft(2, '0')}-${r.day.toString().padLeft(2, '0')}';
}

List<String> _ordenar(Iterable<String> b) => b.toList()
  ..sort((x, y) {
    final a = int.tryParse(x), c = int.tryParse(y);
    return a != null && c != null ? a.compareTo(c) : x.compareTo(y);
  });

List<Reg> _protocolos() => [
      for (final p in Db.registros('protocolos'))
        if (_int(p['propriedade_id']) == Db.pid) p,
    ];

// ---------- 1. Doses para o lote ----------

class DosesLote {
  DosesLote(this.estoque, this.faltam, this.porTouro);
  final int estoque, faltam;
  final Map<String, int> porTouro;
  int get falta => faltam > estoque ? faltam - estoque : 0;
}

/// Doses de sêmen em estoque nesta fazenda × vacas que ainda faltam inseminar no lote.
DosesLote dosesParaLote(Reg p, String data) {
  final porTouro = <String, int>{};
  for (final s in Db.registros('semens')) {
    if (_int(s['propriedade_id']) != Db.pid) continue;
    final d = _int(s['doses']) ?? 0;
    if (d <= 0) continue;
    final t = _t(s['touro']).isEmpty ? 'Sem nome' : _t(s['touro']);
    porTouro[t] = (porTouro[t] ?? 0) + d;
  }
  final faltam = pendenciasLote(p, data, diagnostico: false).faltam.length;
  return DosesLote(porTouro.values.fold(0, (a, b) => a + b), faltam, porTouro);
}

// ---------- 2. Lembrete das etapas ----------

class LembreteEtapa {
  LembreteEtapa(this.protocolo, this.etapa, this.data, this.vacas);
  final Reg protocolo;
  final String etapa, data;
  final List<Reg> vacas;
}

/// Etapas (D0, D8, IATF...) e DG dos protocolos que caem de [hoje] até [dias] depois.
List<LembreteEtapa> proximasEtapas(String hoje, {int dias = 2}) {
  final ate = Db.dataEtapa(hoje, dias);
  bool dentro(String d) => d.compareTo(hoje) >= 0 && d.compareTo(ate) <= 0;
  final r = <LembreteEtapa>[];
  for (final p in _protocolos()) {
    if (p['inicio'] == null) continue;
    final res = resultadoProtocolo(p);
    final noLote = [for (final v in res.vacas) if (v.situacao != SituacaoIatf.descartada) v];
    final etapas = etapasDe(p);
    for (var i = 0; i < etapas.length; i++) {
      final e = etapas[i];
      final data = Db.dataEtapa(p['inicio'], e['dia']);
      if (!dentro(data)) continue;
      final ultima = i == etapas.length - 1;
      final vacas = [
        for (final v in noLote)
          if (!ultima || v.situacao == SituacaoIatf.semIa) v.animal,
      ];
      if (vacas.isEmpty) continue;
      final nome = _t(e['nome']);
      r.add(LembreteEtapa(p, 'D${e['dia']}${nome.isEmpty || nome == 'D${e['dia']}' ? '' : ' · $nome'}', data, vacas));
    }
    final dg = res.dgPrevisto;
    if (dg != null && dentro(dg)) {
      final vacas = [for (final v in res.vacas) if (v.situacao == SituacaoIatf.aguardando) v.animal];
      if (vacas.isNotEmpty) r.add(LembreteEtapa(p, 'Diagnóstico (DG)', dg, vacas));
    }
  }
  return r..sort((a, b) => a.data.compareTo(b.data));
}

String textoLembrete(LembreteEtapa l) {
  final f = Db.registro('propriedades', Db.pid);
  return [
    '*${l.etapa} · ${_br(l.data)}*',
    'Lote ${l.protocolo['nome']}${_t(f?['nome']).isEmpty ? '' : ' · ${f!['nome']}'}',
    '${l.vacas.length} vacas: ${_ordenar(l.vacas.map((a) => _t(a['brinco']))).join(', ')}',
  ].join('\n');
}

// ---------- 3. Touro de repasse ----------

/// Touro de repasse do lote: {repasse_touro, repasse_touro_id, repasse_inicio}.
Future<void> salvarRepasse(int protocoloId, {required String touro, int? touroId, required String inicio}) =>
    Db.atualizar('protocolos', protocoloId, {
      'repasse_touro': touro,
      'repasse_touro_id': touroId,
      'repasse_inicio': inicio,
    });

String? repasseDo(Reg p) => _t(p['repasse_touro']).isEmpty ? null : _t(p['repasse_touro']);

/// Aviso quando o touro de repasse não tem exame andrológico válido no início do repasse.
String? avisoAndrologicoRepasse(Reg p) {
  final id = _int(p['repasse_touro_id']);
  if (id == null) return null;
  final inicio = _dia(p['repasse_inicio']).isEmpty ? _dia(p['inicio']) : _dia(p['repasse_inicio']);
  for (final s in situacaoTouros()) {
    if (_int(s.touro['id']) != id) continue;
    if (s.aptoEm(inicio)) return null;
    return s.ultimo == null
        ? 'O touro ${repasseDo(p)} não tem exame andrológico.'
        : 'O exame andrológico do touro ${repasseDo(p)} (${s.ultimo!['resultado']}) não vale para ${_br(inicio)}.';
  }
  return 'O touro ${repasseDo(p)} não tem exame andrológico.';
}

/// No DG, a vaca está prenhe do touro de repasse (não da IATF): o serviço da
/// IATF fica vazio e entra uma monta natural com o touro do lote, com data
/// estimada (início do repasse, ou [diasGestacao] antes do DG quando informado).
Future<int> prenheDoRepasse(Reg servicoIatf, Reg p, String dataDg, {String? sexoFeto, int? diasGestacao}) async {
  await Db.atualizar('reproducoes', _int(servicoIatf['id'])!, {
    'diagnostico': 'Vazia',
    'data_diagnostico': dataDg,
    'parto_previsto': null,
    'vazia_por': 'repasse',
  });
  final inicio = _dia(p['repasse_inicio']).isEmpty ? Db.dataEtapa(dataIaProtocolo(p) ?? dataDg, 10) : _dia(p['repasse_inicio']);
  final data = diasGestacao != null ? Db.dataEtapa(dataDg, -diasGestacao) : inicio;
  return Db.inserir('reproducoes', {
    'femea_id': servicoIatf['femea_id'],
    'tipo': 'Monta natural',
    'touro': repasseDo(p),
    'data': data,
    'data_estimada': true,
    'diagnostico': 'Prenhe',
    'data_diagnostico': dataDg,
    'parto_previsto': Db.partoPrevisto(data),
    'repasse_de': p['id'],
    if (sexoFeto != null) 'sexo_feto': sexoFeto,
  });
}

/// Prenhes do repasse que vieram deste lote.
int prenhesDoRepasse(Reg p) => Db.registros('reproducoes')
    .where((r) => _int(r['repasse_de']) == _int(p['id']) && situacaoServico(r) == SituacaoIatf.prenhe)
    .length;

// ---------- 4. Custo por prenhe ao vivo ----------

/// (custo total, prenhes da IATF, custo por prenhe) do lote até agora.
(double, int, double?) custoPorPrenhe(Reg p) {
  final total = custosDoProtocolo(p).total;
  final prenhes = resultadoProtocolo(p).prenhes;
  return (total, prenhes, prenhes == 0 || total == 0 ? null : total / prenhes);
}

// ---------- 5. Comparar estações ----------

/// Estação pela data do D0: julho a junho ("2026/27").
String estacaoDe(String data) {
  final a = int.parse(data.substring(0, 4)), m = int.parse(data.substring(5, 7));
  final ini = m >= 7 ? a : a - 1;
  return '$ini/${((ini + 1) % 100).toString().padLeft(2, '0')}';
}

class ResumoEstacaoIa {
  ResumoEstacaoIa(this.estacao);
  final String estacao;
  int protocolos = 0, inseminacoes = 0, prenhesIatf = 0, diagnosticadas = 0, perdas = 0;
  int prenhesPrimeira = 0, diagnosticadasPrimeira = 0, prenhesRepasse = 0;
  final vacas = <int>{};
  final vacasPrenhes = <int>{};
  final vacasComDg = <int>{};
  double custo = 0;
  final touros = <String, (int, int)>{}; // touro → (prenhes, diagnosticadas)
  double? get taxaIatf => diagnosticadas == 0 ? null : prenhesIatf / diagnosticadas;
  double? get taxaPrimeira => diagnosticadasPrimeira == 0 ? null : prenhesPrimeira / diagnosticadasPrimeira;
  /// Vacas prenhes (IATF, ressinc. ou repasse) ÷ vacas que já tiveram diagnóstico.
  double? get prenhezFinal => vacasComDg.isEmpty ? null : vacasPrenhes.length / vacasComDg.length;
  double? get custoPorPrenhe => vacasPrenhes.isEmpty || custo == 0 ? null : custo / vacasPrenhes.length;
  String? get melhorTouro {
    final l = touros.entries.where((e) => e.value.$2 >= 3).toList()
      ..sort((a, b) => (b.value.$1 / b.value.$2).compareTo(a.value.$1 / a.value.$2));
    return l.isEmpty ? null : '${l.first.key} (${(l.first.value.$1 * 100 / l.first.value.$2).round()}%)';
  }
}

/// Uma linha por estação (a mais recente primeiro), somando os protocolos de IATF.
List<ResumoEstacaoIa> compararEstacoes() {
  final m = <String, ResumoEstacaoIa>{};
  for (final p in _protocolos()) {
    if (_dia(p['inicio']).length != 10) continue;
    final e = m.putIfAbsent(estacaoDe(_dia(p['inicio'])), () => ResumoEstacaoIa(estacaoDe(_dia(p['inicio']))));
    final r = resultadoProtocolo(p);
    final primeira = (_int(p['rodada']) ?? 1) == 1 && p['origem_id'] == null;
    e.protocolos++;
    e.custo += custosDoProtocolo(p).total;
    e.prenhesRepasse += prenhesDoRepasse(p);
    for (final v in r.vacas) {
      if (v.situacao == SituacaoIatf.descartada) continue;
      final id = _int(v.animal['id'])!;
      e.vacas.add(id);
      if (v.servico == null) continue;
      e.inseminacoes++;
      final diag = v.situacao == SituacaoIatf.prenhe || v.situacao == SituacaoIatf.vazia || v.situacao == SituacaoIatf.perda;
      if (!diag) continue;
      final prenhe = v.situacao == SituacaoIatf.prenhe;
      e.diagnosticadas++;
      e.vacasComDg.add(id);
      if (prenhe) {
        e.prenhesIatf++;
        e.vacasPrenhes.add(id);
      }
      if (v.situacao == SituacaoIatf.perda) e.perdas++;
      if (primeira) {
        e.diagnosticadasPrimeira++;
        if (prenhe) e.prenhesPrimeira++;
      }
      final t = _t(v.servico!['touro']).isEmpty ? 'Não informado' : _t(v.servico!['touro']);
      final x = e.touros[t] ?? (0, 0);
      e.touros[t] = (x.$1 + (prenhe ? 1 : 0), x.$2 + 1);
    }
    for (final r2 in Db.registros('reproducoes')) {
      if (_int(r2['repasse_de']) == _int(p['id']) && situacaoServico(r2) == SituacaoIatf.prenhe) {
        e.vacasPrenhes.add(_int(r2['femea_id'])!);
      }
    }
  }
  return m.values.toList()..sort((a, b) => b.estacao.compareTo(a.estacao));
}

// ---------- 6 e 10. Partos, bezerros e lotes de parição ----------

class PartoPrevisto {
  PartoPrevisto(this.vaca, this.servico, this.parto);
  final Reg vaca, servico;
  final String parto;
  String get sexo => _t(servico['sexo_feto']);
}

class MesParicao {
  MesParicao(this.mes);
  final String mes; // yyyy-mm
  final partos = <PartoPrevisto>[];
  int get femeas => partos.where((p) => p.sexo == 'Fêmea').length;
  int get machos => partos.where((p) => p.sexo == 'Macho').length;
  String get primeiro => partos.map((p) => p.parto).reduce((a, b) => a.compareTo(b) < 0 ? a : b);
  /// Cuidados antes do 1º parto do mês.
  String get vacinaPreParto => Db.dataEtapa(primeiro, -30);
  String get secagem => Db.dataEtapa(primeiro, -60);
  String get maternidade => Db.dataEtapa(primeiro, -15);
  /// Desmama prevista (7 meses depois do parto).
  String get desmama => _maisMeses('$mes-15', 7).substring(0, 7);
}

/// Vacas prenhes (ainda sem parto) desta fazenda por mês de parto previsto.
List<MesParicao> partosPorMes() {
  final m = <String, MesParicao>{};
  for (final r in Db.registros('reproducoes')) {
    if (r['parto_data'] != null || situacaoServico(r) != SituacaoIatf.prenhe) continue;
    final a = Db.registro('animais', r['femea_id']);
    if (a == null || _int(a['propriedade_id']) != Db.pid || a['status'] != 'Ativo') continue;
    final parto = _dia(r['parto_previsto']).isEmpty ? _dia(Db.partoPrevisto(r['data'])) : _dia(r['parto_previsto']);
    if (parto.length != 10) continue;
    m.putIfAbsent(parto.substring(0, 7), () => MesParicao(parto.substring(0, 7))).partos.add(PartoPrevisto(a, r, parto));
  }
  for (final x in m.values) {
    x.partos.sort((a, b) => a.parto.compareTo(b.parto));
  }
  return m.values.toList()..sort((a, b) => a.mes.compareTo(b.mes));
}

const _mesesNome = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
String nomeMes(String ym) => '${_mesesNome[int.parse(ym.substring(5, 7)) - 1]}/${ym.substring(0, 4)}';

/// Valor médio do bezerro na desmama (R$), guardado nos ajustes da fazenda.
double? valorBezerro() {
  final v = Db.registro('config', 'bezerro_${Db.pid}')?['valor'];
  return v is num && v > 0 ? v.toDouble() : null;
}

Future<void> salvarValorBezerro(double v) => Db.salvarConfig('bezerro_${Db.pid}', {'valor': v});

/// Cria (ou completa) o lote "Parição mmm/aaaa" com as vacas do mês. Devolve o id do lote.
Future<int> criarLoteParicao(MesParicao m) async {
  final nome = 'Parição ${nomeMes(m.mes)}';
  final existente = Db.registros('lotes')
      .where((l) => _int(l['propriedade_id']) == Db.pid && _t(l['nome']) == nome)
      .firstOrNull;
  final ids = {for (final p in m.partos) _int(p.vaca['id'])!};
  if (existente != null) {
    final ja = [
      for (final a in Db.registros('animais'))
        if (_int(a['lote_id']) == _int(existente['id']) && a['status'] == 'Ativo') _int(a['id'])!,
    ];
    return Db.salvarLote({}, id: _int(existente['id']), animais: {...ja, ...ids}.toList());
  }
  return Db.salvarLote({
    'nome': nome,
    'data_inicial': m.maternidade,
    'obs': 'Vacas com parto previsto em ${nomeMes(m.mes)} (criado pelo Modo Inseminação).',
  }, animais: ids.toList());
}

// ---------- 12. Ranking de touros ----------

class RankingTouro {
  RankingTouro(this.touro);
  final String touro;
  int prenhes = 0, total = 0;
  final estacoes = <String>{};
  double custoDoses = 0;
  double get taxa => total == 0 ? 0 : prenhes / total;
  double? get custoPorPrenhe => prenhes == 0 || custoDoses == 0 ? null : custoDoses / prenhes;
}

/// Concepção por touro em todas as estações (IA, IATF e TE já diagnosticadas).
List<RankingTouro> rankingTouros() {
  final m = <String, RankingTouro>{};
  for (final r in Db.registros('reproducoes')) {
    if (r['tipo'] == 'Monta natural') continue;
    final a = Db.registro('animais', r['femea_id']);
    if (a == null || _int(a['propriedade_id']) != Db.pid) continue;
    final s = situacaoServico(r);
    if (s == SituacaoIatf.aguardando || s == SituacaoIatf.semIa) continue;
    final t = _t(r['touro']).isEmpty ? 'Não informado' : _t(r['touro']);
    final x = m.putIfAbsent(t, () => RankingTouro(t));
    x.total++;
    if (s == SituacaoIatf.prenhe) x.prenhes++;
    x.custoDoses += _n(r['custo_dose']);
    if (_dia(r['data']).length == 10) x.estacoes.add(estacaoDe(_dia(r['data'])));
  }
  return m.values.toList()
    ..sort((a, b) {
      final c = b.taxa.compareTo(a.taxa);
      return c != 0 ? c : b.total.compareTo(a.total);
    });
}

// ---------- 11. Simulador IATF × monta natural ----------

class EntradaSimulador {
  EntradaSimulador({
    this.vacas = 100,
    this.custoIatfVaca = 130,
    this.taxaIatf = 0.5,
    this.taxaRepasse = 0.7,
    this.taxaMonta = 0.8,
    this.vacasPorTouro = 25,
    this.custoTouroAno = 4000,
    this.kgExtraIatf = 20,
    this.precoKgBezerro = 13,
    this.pesoDesmama = 200,
  });
  double vacas, custoIatfVaca, taxaIatf, taxaRepasse, taxaMonta, vacasPorTouro, custoTouroAno;
  double kgExtraIatf, precoKgBezerro, pesoDesmama;
}

class LadoSimulador {
  LadoSimulador(this.bezerros, this.custo, this.receita, this.touros);
  final double bezerros, custo, receita, touros;
  double? get custoPorBezerro => bezerros == 0 ? null : custo / bezerros;
  double get resultado => receita - custo;
}

/// Compara a estação com IATF + repasse e a estação só com monta natural.
/// Monta: touros para todas as vacas. IATF: touros só para as que repetem
/// (repasse), e os bezerros da IATF desmamam [kgExtraIatf] mais pesados
/// (genética do sêmen e nascimento no início da estação).
(LadoSimulador, LadoSimulador) simularIatfMonta(EntradaSimulador e) {
  final tourosMonta = (e.vacas / e.vacasPorTouro).ceilToDouble();
  final bezMonta = e.vacas * e.taxaMonta;
  final monta = LadoSimulador(bezMonta, tourosMonta * e.custoTouroAno, bezMonta * e.pesoDesmama * e.precoKgBezerro, tourosMonta);

  final prenhesIatf = e.vacas * e.taxaIatf;
  final repasse = e.vacas - prenhesIatf;
  final tourosRep = repasse <= 0 ? 0.0 : (repasse / e.vacasPorTouro).ceilToDouble();
  final prenhesRep = repasse * e.taxaRepasse;
  final iatf = LadoSimulador(
    prenhesIatf + prenhesRep,
    e.vacas * e.custoIatfVaca + tourosRep * e.custoTouroAno,
    (prenhesIatf * (e.pesoDesmama + e.kgExtraIatf) + prenhesRep * e.pesoDesmama) * e.precoKgBezerro,
    tourosRep,
  );
  return (iatf, monta);
}

/// Valores da fazenda para começar o simulador: custo por vaca e taxa da última estação com DG.
EntradaSimulador entradaDaFazenda() {
  final e = EntradaSimulador();
  final ultima = compararEstacoes().where((x) => x.diagnosticadas > 0).firstOrNull;
  if (ultima != null) {
    if (ultima.taxaPrimeira != null) e.taxaIatf = double.parse(ultima.taxaPrimeira!.toStringAsFixed(2));
    if (ultima.custo > 0 && ultima.inseminacoes > 0) e.custoIatfVaca = (ultima.custo / ultima.inseminacoes).roundToDouble();
    e.vacas = ultima.vacas.length.toDouble();
  }
  return e;
}

/// Dias entre duas datas (usado nas telas).
int diasAte(String de, String ate) => _dias(de, ate);
