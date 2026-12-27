// IATF: ficha da vaca na inseminação, resultado por protocolo, ressincronização,
// taxa de concepção por fator e relatórios do protocolo (WhatsApp e planilha).
import 'db.dart';
import 'cadastro_animal.dart' show lancarGestacao, opcoesGestacao;
import 'sem_brinco.dart' show brincoProvisorio;
import 'financeiro.dart' show csv;
import 'indicadores.dart' show eccEm, faixasEcc, lancarEcc;
import 'manejo.dart' show partosDaVaca;
import 'proteinado.dart' show precoKgInsumo;
import '../util/planilha_escrita.dart' show TabelaPlanilha;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

int _dias(String de, String ate) {
  final a = DateTime.parse(_dia(de)), b = DateTime.parse(_dia(ate));
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

String _br(Object? iso) {
  final d = _dia(iso);
  return d.length < 10 ? '-' : '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
}

String _num(num v, [int casas = 1]) => v.toStringAsFixed(casas).replaceAll('.', ',');

// ---------- Opções da ficha ----------

const categoriasIa = ['Novilha', 'Primípara', 'Multípara'];
const escoresCio = ['1 · Sem manifestação', '1,5 · Quase sem manifestação', '2 · Pouca manifestação',
  '2,5 · Manifestação média', '3 · Boa manifestação'];

/// Se a vaca manifestou cio (coluna CIO da planilha).
const opcoesCio = ['Sim', 'Não'];
const statusImplante = ['Retirado normal', 'Perda antecipada', 'Não retirado', 'Desconhecido'];
const opcoesCiclicidade = ['Sim', 'Não', 'Não avaliado'];
const saidasBrete = ['Andando', 'Trotando', 'Correndo'];
const tratamentosIa = ['Suplemento P4', 'Vacina reprodutiva', 'Suplemento vitamínico', 'Suplemento de gordura',
  'Descongelador de sêmen'];

/// Tipo de diagnóstico de gestação e com quantos dias após a IA ele é feito.
const tiposDg = {'Ultrassom': 30, 'Palpação': 50};

/// Dias após a IA para o 2º diagnóstico (confirmação da prenhez).
const diasConfirmacao = 60;

/// Partos da vaca antes de [data].
List<String> _partosAntes(int vacaId, String data) =>
    [for (final p in partosDaVaca(vacaId)) if (p.compareTo(_dia(data)) < 0) p];

/// Novilha (nunca pariu), primípara (1 parto) ou multípara. Sem parto
/// lançado no app (vaca importada), vale a categoria do cadastro: Primípara
/// fica primípara e Vaca fica multípara.
String categoriaReprodutiva(int vacaId, String data) {
  final n = _partosAntes(vacaId, data).length;
  if (n == 0) {
    final c = Db.registro('animais', vacaId)?['categoria'];
    return c == 'Primípara' ? 'Primípara' : (c == 'Vaca' ? 'Multípara' : 'Novilha');
  }
  return n == 1 ? 'Primípara' : 'Multípara';
}

/// Dias desde o último parto até [data], ou null se nunca pariu.
int? diasDeParida(int vacaId, String data) {
  final p = _partosAntes(vacaId, data);
  return p.isEmpty ? null : _dias(p.last, data);
}

/// Ordem do serviço desde o último parto: 1 = primeira IA da estação.
int ordemServico(int vacaId, String data) {
  final p = _partosAntes(vacaId, data);
  final desde = p.isEmpty ? '' : p.last;
  return 1 +
      Db.servicosDaFemea(vacaId).where((r) {
        final d = _dia(r['data']);
        return _int(r['femea_id']) == vacaId && d.compareTo(desde) > 0 && d.compareTo(_dia(data)) < 0;
      }).length;
}

/// Dados que o app preenche sozinho na ficha (categoria, dias de parida, ordem e ECC recente).
Reg fichaAutomatica(int vacaId, String data) => {
      'categoria_ia': categoriaReprodutiva(vacaId, data),
      'dias_parida': diasDeParida(vacaId, data),
      'ordem': ordemServico(vacaId, data),
      'ecc': eccEm(vacaId, data),
      if (implanteDaRetirada(vacaId, data) case final i?) 'implante': i,
    };

// ---------- D0: colocar o implante ----------

/// Situações do D0 de cada vaca no curral.
const situacoesD0 = ['Implantada', 'Não implantada'];

/// D0 lançado de cada vaca do lote: {vacaId: {status, ecc, data}} (o último).
Map<int, Reg> implantesDo(Reg p) {
  final m = <int, Reg>{};
  for (final x in (p['implantes'] as List?) ?? const []) {
    if (x is! Map) continue;
    final id = _int(x['animal_id']);
    if (id != null) m[id] = Map<String, Object?>.from(x);
  }
  return m;
}

/// Vacas do lote no D0 (implantadas e não implantadas) e as que ainda faltam
/// passar no tronco.
(List<Reg> todas, List<Reg> faltam) vacasDoD0(Reg p) {
  final feitas = implantesDo(p);
  final ids = {
    for (final x in [...((p['femeas'] as List?) ?? const []), ...((p['nao_implantadas'] as List?) ?? const [])]) ?_int(x),
  };
  final todas = [
    for (final id in Db.ordenarPorBrinco(ids))
      if (Db.registro('animais', id) case final a?) a,
  ];
  return (todas, [for (final a in todas) if (!feitas.containsKey(_int(a['id']))) a]);
}

/// Lotes com D0 perto de [data] (2 dias antes até 3 depois), o mais perto primeiro.
List<Reg> lotesDoD0(String data) {
  final l = <(int, Reg)>[];
  for (final p in Db.registros('protocolos')) {
    if (_int(p['propriedade_id']) != Db.pid) continue;
    final d0 = _dia(p['inicio']);
    if (d0.length != 10) continue;
    final dif = _dias(d0, data);
    if (dif < -2 || dif > 3) continue;
    l.add((dif.abs(), Map.of(p)));
  }
  l.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final x in l) x.$2];
}

/// Lança o D0 da vaca: Implantada entra no lote (e nas taxas); Não implantada
/// fica fora da IATF. O ECC, se vier, vai para o histórico de escores.
/// Devolve o motivo quando não dá.
Future<String?> lancarD0(int protocoloId, int vacaId, String status, String data, {double? ecc}) async {
  if (status == 'Implantada') {
    await passarParaImplantada(protocoloId, vacaId);
  } else {
    final erro = await passarParaNaoImplantada(protocoloId, vacaId);
    if (erro != null) return erro;
  }
  final p = Db.registro('protocolos', protocoloId);
  if (p == null) return 'Protocolo não encontrado.';
  for (final x in [...((p['implantes'] as List?) ?? const [])]) {
    if (x is Map && _int(x['animal_id']) == vacaId) {
      await Db.lista('protocolos', protocoloId, 'implantes', Map<String, Object?>.from(x), tirar: true);
    }
  }
  await Db.lista('protocolos', protocoloId, 'implantes', {
    'animal_id': vacaId,
    'status': status,
    'data': data,
    if (ecc != null) 'ecc': ecc,
    'marca': DateTime.now().microsecondsSinceEpoch,
  });
  if (ecc != null) await lancarEcc(vacaId, data, ecc);
  return null;
}

/// Tira o D0 lançado da vaca (desfazer). A vaca continua no lote.
Future<void> desfazerD0(int protocoloId, int vacaId) async {
  final p = Db.registro('protocolos', protocoloId);
  for (final x in [...((p?['implantes'] as List?) ?? const [])]) {
    if (x is Map && _int(x['animal_id']) == vacaId) {
      await Db.lista('protocolos', protocoloId, 'implantes', Map<String, Object?>.from(x), tirar: true);
    }
  }
}

// ---------- Ultrassom antes do implante (cheia ou vazia) ----------

/// Resultados do ultrassom antes do D0: Vazia ou Prenha com os meses.
const opcoesUsD0 = opcoesGestacao;

/// Ultrassom lançado de cada vaca do lote: {vacaId: {resultado, data}} (o último).
Map<int, Reg> ultrassonsDo(Reg p) {
  final m = <int, Reg>{};
  for (final x in (p['ultrassons'] as List?) ?? const []) {
    if (x is! Map) continue;
    final id = _int(x['animal_id']);
    if (id != null) m[id] = Map<String, Object?>.from(x);
  }
  return m;
}

/// Vacas do lote no ultrassom antes do implante e as que ainda faltam.
(List<Reg> todas, List<Reg> faltam) vacasDoUs(Reg p) {
  final feitas = ultrassonsDo(p);
  final (todas, _) = vacasDoD0(p);
  return (todas, [for (final a in todas) if (!feitas.containsKey(_int(a['id']))) a]);
}

/// O ultrassom de [data] foi trocado: a gestação que ele pôs na ficha sai. A
/// cobertura estimada some; o serviço de verdade fica vazio ou, se ela segue
/// prenhe com outros meses, volta a esperar o diagnóstico.
Future<void> _desfazerGestacaoDoUs(int vacaId, String data, {bool vazia = false}) async {
  for (final r in [...Db.servicosDaFemea(vacaId)]) {
    if (_int(r['femea_id']) != vacaId || r['diagnostico'] != 'Prenhe' || r['parto_data'] != null || _dia(r['data_diagnostico']) != data) continue;
    if (r['data_estimada'] == true && _t(r['obs']).endsWith('(serviço estimado)')) {
      await Db.excluir('reproducoes', _int(r['id'])!, lixeira: false);
    } else {
      await Db.lancarDiagnostico(_int(r['id'])!, vazia ? 'Vazia' : 'Pendente', data);
    }
  }
}

/// Lança o ultrassom antes do implante. Prenha: a vaca fica Não implantada e
/// a gestação vai para a ficha (serviço estimado pelos meses). Vazia: segue
/// no lote para o implante. Devolve o motivo quando não dá.
Future<String?> lancarUsD0(int protocoloId, int vacaId, String resultado, String data) async {
  final p = Db.registro('protocolos', protocoloId);
  if (p == null) return 'Protocolo não encontrado.';
  final anterior = ultrassonsDo(p)[vacaId];
  if (_t(anterior?['resultado']) == resultado) return null;
  final prenhe = resultado != 'Vazia', eraPrenhe = anterior != null && _t(anterior['resultado']) != 'Vazia';
  if (prenhe) {
    final erro = await passarParaNaoImplantada(protocoloId, vacaId);
    if (erro != null) return erro;
    if (eraPrenhe) await _desfazerGestacaoDoUs(vacaId, _dia(anterior['data']));
    await lancarGestacao(vacaId, resultado, data);
  } else {
    if (eraPrenhe) await _desfazerGestacaoDoUs(vacaId, _dia(anterior['data']), vazia: true);
    await passarParaImplantada(protocoloId, vacaId);
    // Estava prenhe por engano: tira o "Não implantada" do D0.
    if (_t(implantesDo(p)[vacaId]?['status']) == 'Não implantada') await desfazerD0(protocoloId, vacaId);
  }
  for (final x in [...((p['ultrassons'] as List?) ?? const [])]) {
    if (x is Map && _int(x['animal_id']) == vacaId) {
      await Db.lista('protocolos', protocoloId, 'ultrassons', Map<String, Object?>.from(x), tirar: true);
    }
  }
  await Db.lista('protocolos', protocoloId, 'ultrassons', {
    'animal_id': vacaId,
    'resultado': resultado,
    'data': data,
    'marca': DateTime.now().microsecondsSinceEpoch,
  });
  if (prenhe) {
    final q = Db.registro('protocolos', protocoloId) ?? p;
    for (final x in [...((q['implantes'] as List?) ?? const [])]) {
      if (x is Map && _int(x['animal_id']) == vacaId) {
        await Db.lista('protocolos', protocoloId, 'implantes', Map<String, Object?>.from(x), tirar: true);
      }
    }
    await Db.lista('protocolos', protocoloId, 'implantes', {
      'animal_id': vacaId,
      'status': 'Não implantada',
      'data': data,
      'marca': DateTime.now().microsecondsSinceEpoch,
    });
  }
  return null;
}

// ---------- Retirada do implante ----------

/// Data (ISO) da retirada do implante: a etapa com "retirada" no nome ou,
/// sem ela, a penúltima etapa (a anterior à IATF).
String? dataRetirada(Reg p) {
  final e = etapasDe(p);
  if (e.length < 2 || p['inicio'] == null) return null;
  final r = e.where((x) => _t(x['nome']).toLowerCase().contains('retirada')).firstOrNull ?? e[e.length - 2];
  return Db.dataEtapa(p['inicio'], r['dia']);
}

/// Retirada lançada de cada vaca do lote: {vacaId: {status, data}} (a última).
Map<int, Reg> retiradasDo(Reg p) {
  final m = <int, Reg>{};
  for (final x in (p['retiradas'] as List?) ?? const []) {
    if (x is! Map) continue;
    final id = _int(x['animal_id']);
    if (id != null) m[id] = Map<String, Object?>.from(x);
  }
  return m;
}

/// Vacas do lote que fazem a retirada (implantadas, sem descarte e sem IA),
/// e as que ainda faltam.
(List<Reg> todas, List<Reg> faltam) vacasDaRetirada(Reg p) {
  final feitas = retiradasDo(p);
  final todas = [
    for (final v in resultadoProtocolo(p).implantadas)
      if ((v.animal['status'] ?? 'Ativo') == 'Ativo') v.animal,
  ];
  return (todas, [for (final a in todas) if (!feitas.containsKey(_int(a['id']))) a]);
}

/// Lotes com retirada perto de [data] (2 dias antes até 3 depois), o mais
/// perto primeiro.
List<Reg> lotesDaRetirada(String data) {
  final l = <(int, Reg)>[];
  for (final p in Db.registros('protocolos')) {
    if (_int(p['propriedade_id']) != Db.pid) continue;
    final d = dataRetirada(p);
    if (d == null) continue;
    final dif = _dias(d, data);
    if (dif < -2 || dif > 3) continue;
    l.add((dif.abs(), Map.of(p)));
  }
  l.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final x in l) x.$2];
}

/// Lança a retirada do implante da vaca no lote (troca a que já havia). Se a
/// vaca já tem a inseminação do lote, completa o campo Implante dela.
Future<void> lancarRetirada(int protocoloId, int vacaId, String status, String data) async {
  final p = Db.registro('protocolos', protocoloId);
  if (p == null) return;
  for (final x in [...((p['retiradas'] as List?) ?? const [])]) {
    if (x is Map && _int(x['animal_id']) == vacaId) {
      await Db.lista('protocolos', protocoloId, 'retiradas', Map<String, Object?>.from(x), tirar: true);
    }
  }
  await Db.lista('protocolos', protocoloId, 'retiradas', {
    'animal_id': vacaId,
    'status': status,
    'data': data,
    'marca': DateTime.now().microsecondsSinceEpoch,
  });
  final s = servicoNoProtocolo(Db.registro('protocolos', protocoloId) ?? p, vacaId);
  if (s != null) await Db.atualizar('reproducoes', _int(s['id'])!, {'implante': status});
}

/// Tira a retirada lançada da vaca (desfazer).
Future<void> desfazerRetirada(int protocoloId, int vacaId) async {
  final p = Db.registro('protocolos', protocoloId);
  for (final x in [...((p?['retiradas'] as List?) ?? const [])]) {
    if (x is Map && _int(x['animal_id']) == vacaId) {
      await Db.lista('protocolos', protocoloId, 'retiradas', Map<String, Object?>.from(x), tirar: true);
    }
  }
}

/// Situação do implante lançada na retirada do lote da vaca (o lote com D0
/// até 20 dias antes de [data]), para a ficha da IA.
String? implanteDaRetirada(int vacaId, String data) {
  for (final p in Db.registros('protocolos')) {
    final d0 = _dia(p['inicio']);
    if (d0.length != 10 || d0.compareTo(data) > 0 || _dias(d0, data) > 20) continue;
    final r = retiradasDo(p)[vacaId];
    if (r != null) return _t(r['status']);
  }
  return null;
}

/// Registra a inseminação com a ficha da vaca. O ECC informado também vai
/// para o histórico de escores do animal.
Future<int> inseminarComFicha({
  required int femeaId,
  required String data,
  required String tipo,
  int? semenId,
  String? inseminador,
  String? protocolo,
  Reg ficha = const {},
}) async {
  final auto = fichaAutomatica(femeaId, data);
  final f = <String, Object?>{
    ...auto,
    for (final e in ficha.entries)
      if (e.value != null && e.value != '' && !(e.value is List && (e.value as List).isEmpty)) e.key: e.value,
  };
  final id = await Db.registrarInseminacao(
    femeaId: femeaId,
    data: data,
    tipo: tipo,
    semenId: semenId,
    inseminador: inseminador,
    protocolo: protocolo,
    obs: f.remove('obs') as String?,
    ficha: f,
  );
  final ecc = ficha['ecc'];
  if (ecc is num && ecc != auto['ecc']) await lancarEcc(femeaId, data, ecc.toDouble());
  return id;
}

// ---------- Resultado do protocolo ----------

/// Situação da vaca no protocolo.
enum SituacaoIatf { semIa, aguardando, prenhe, vazia, perda, descartada }

const rotuloSituacao = {
  SituacaoIatf.semIa: 'Sem IA',
  SituacaoIatf.aguardando: 'Aguardando DG',
  SituacaoIatf.prenhe: 'P+',
  SituacaoIatf.vazia: 'V−',
  SituacaoIatf.perda: 'Perda',
  SituacaoIatf.descartada: 'Descarte',
};

class VacaIatf {
  VacaIatf(this.animal, this.servico, this.situacao);
  final Reg animal;
  final Reg? servico;
  final SituacaoIatf situacao;
  bool get confirmada => servico?['confirmado'] == true;
}

/// Vaca do D0 que não foi implantada (já prenhe ou vazia sem implante): fica
/// fora da IATF e das taxas, mas aparece nos relatórios do lote.
class VacaNaoImplantada {
  VacaNaoImplantada(this.animal, this.servico, this.meses);
  final Reg animal;

  /// Serviço anterior que a deixou prenhe no D0 (null: vazia).
  final Reg? servico;

  /// Meses de gestação no D0 (null: prenhe sem os meses, ou vazia).
  final double? meses;
  bool get prenhe => servico != null;
  String? get partoPrevisto => servico == null ? null : _dia(servico!['parto_previsto']).nullSeVazio;

  /// Como no DG NO D0 da planilha modelo: PRENHA 1/2 … PRENHA 9 ou VAZIA.
  String get dgNoD0 {
    if (!prenhe) return 'VAZIA';
    final m = meses;
    if (m == null) return 'PRENHA';
    return 'PRENHA ${m < 2.5 ? '1/2' : m < 4.5 ? '3/4' : m < 6.5 ? '5/6' : m < 8.5 ? '7/8' : '9'}';
  }

  String get rotulo => !prenhe
      ? 'Vazia no D0 (sem implante)'
      : 'Prenhe no D0${meses == null ? '' : ' · ${_num(meses!)} meses'}';
}

extension on String {
  String? get nullSeVazio => isEmpty ? null : this;
}

/// Vacas não implantadas do D0 do protocolo: as marcadas na importação
/// ('nao_implantadas') e as prenhes que a planilha lançou com diagnóstico no D0.
List<VacaNaoImplantada> naoImplantadasDo(Reg p) {
  final d0 = _dia(p['inicio']);
  if (d0.length != 10) return const [];
  final noLote = {for (final f in (p['femeas'] as List?) ?? const []) _int(f)};
  Reg? prenheNoD0(int id) {
    Reg? achado;
    for (final r in Db.servicosDaFemea(id)) {
      if (_int(r['femea_id']) != id || _dia(r['data']).length != 10) continue;
      final prenhe = r['diagnostico'] == 'Prenhe' || r['parto_data'] != null;
      final parto = _dia(r['parto_data']);
      if (!prenhe || r['perda'] == true || _dia(r['data']).compareTo(d0) > 0) continue;
      if (parto.length == 10 && parto.compareTo(d0) <= 0) continue;
      if (_dia(r['data']) == d0 && r['data_estimada'] != true) continue; // serviço do próprio D0
      if (achado == null || _dia(r['data']).compareTo(_dia(achado['data'])) > 0) achado = r;
    }
    return achado;
  }

  final ids = <int>{
    for (final x in (p['nao_implantadas'] as List?) ?? const []) ?_int(x),
    for (final r in Db.registros('reproducoes'))
      if (r['data_estimada'] == true && _dia(r['data_diagnostico']) == d0 && r['diagnostico'] == 'Prenhe') ?_int(r['femea_id']),
  }..removeWhere(noLote.contains);
  final lista = <VacaNaoImplantada>[];
  for (final id in ids) {
    final a = Db.registro('animais', id);
    if (a == null || (p['propriedade_id'] != null && _int(a['propriedade_id']) != _int(p['propriedade_id']))) continue;
    final s = prenheNoD0(id);
    // Sem os meses: serviço lançado no próprio D0 (data desconhecida).
    final meses = s == null || _dia(s['data']) == d0 ? null : (_dias(_dia(s['data']), d0) / 30.4 * 2).round() / 2;
    lista.add(VacaNaoImplantada(a, s, meses));
  }
  return lista..sort((a, b) => Db.compararBrinco(a.animal['brinco'], b.animal['brinco']));
}

class ResultadoIatf {
  ResultadoIatf(this.protocolo, this.vacas, [this.naoImplantadas = const []]);
  final Reg protocolo;
  final List<VacaIatf> vacas;

  /// Vacas do D0 que não entraram na IATF (fora das taxas).
  final List<VacaNaoImplantada> naoImplantadas;
  int get prenhesNoD0 => naoImplantadas.where((v) => v.prenhe).length;
  int get vaziasNoD0 => naoImplantadas.length - prenhesNoD0;

  /// Todas as vacas do D0: implantadas e não implantadas.
  int get vacasNoD0 => vacas.length + naoImplantadas.length;

  /// Implantadas que seguem na IATF (sem as descartadas antes da IA).
  List<VacaIatf> get implantadas => [for (final v in vacas) if (v.situacao != SituacaoIatf.descartada) v];

  /// Descartadas do lote antes da IA: entram na relação das não implantadas.
  List<VacaIatf> get descartadasDoLote => [for (final v in vacas) if (v.situacao == SituacaoIatf.descartada) v];

  /// Não implantadas no total: as do D0 (prenhes e vazias) e as descartadas.
  int get naoImplantadasTotal => naoImplantadas.length + descartadas;

  /// Vacas de descarte no lote: tiradas do protocolo ou marcadas na ficha.
  int get descarteTotal =>
      descartadas + naoImplantadas.where((v) => v.animal['descarte'] == true).length;

  int _n(SituacaoIatf s) => vacas.where((v) => v.situacao == s).length;
  int get prenhes => _n(SituacaoIatf.prenhe);
  int get vazias => _n(SituacaoIatf.vazia);
  int get perdas => _n(SituacaoIatf.perda);
  int get aguardando => _n(SituacaoIatf.aguardando);
  int get semIa => _n(SituacaoIatf.semIa);
  int get descartadas => _n(SituacaoIatf.descartada);
  int get inseminadas => prenhes + vazias + perdas + aguardando;
  int get diagnosticadas => prenhes + vazias + perdas;

  /// Prenhes ÷ diagnosticadas (perda conta como vazia), ou null sem diagnóstico.
  double? get taxaPrenhez => diagnosticadas == 0 ? null : prenhes / diagnosticadas;

  /// Perdas ÷ prenhes no 1º diagnóstico.
  double? get taxaPerda => prenhes + perdas == 0 ? null : perdas / (prenhes + perdas);

  /// Data (ISO) da IA: a última etapa do protocolo.
  String? get dataIa => dataIaProtocolo(protocolo);
  int get dgDias => _int(protocolo['dg_dias']) ?? 30;
  String? get dgPrevisto => dataIa == null ? null : Db.dataEtapa(dataIa, dgDias);
  String? get confirmacaoPrevista => dataIa == null ? null : Db.dataEtapa(dataIa, diasConfirmacao);
  String? get partoPrevisto => dataIa == null ? null : Db.partoPrevisto(dataIa);
}

List<Map<String, Object?>> etapasDe(Reg p) =>
    [for (final e in (p['etapas'] as List?) ?? const []) Map<String, Object?>.from(e as Map)];

String? dataIaProtocolo(Reg p) {
  final e = etapasDe(p);
  if (e.isEmpty || p['inicio'] == null) return null;
  return Db.dataEtapa(p['inicio'], e.last['dia']);
}

/// Serviço da vaca neste protocolo: o ligado a ele ou, nos antigos, a IA até 5 dias da data prevista.
Reg? servicoNoProtocolo(Reg p, int femeaId) {
  final ia = dataIaProtocolo(p);
  Reg? achado;
  for (final r in Db.servicosDaFemea(femeaId)) {
    if (_int(r['femea_id']) != femeaId || r['tipo'] == 'Monta natural') continue;
    final ligado = _int(r['protocolo_id']);
    if (ligado == _int(p['id']) ||
        (ligado == null && ia != null && _t(r['data']).isNotEmpty && _dias(ia, _t(r['data'])).abs() <= 5)) {
      if (achado == null || _dia(r['data']).compareTo(_dia(achado['data'])) > 0) achado = r;
    }
  }
  return achado;
}

SituacaoIatf situacaoServico(Reg? r) {
  if (r == null) return SituacaoIatf.semIa;
  if (r['perda'] == true) return SituacaoIatf.perda;
  if (r['parto_data'] != null || r['diagnostico'] == 'Prenhe') return SituacaoIatf.prenhe;
  if (r['diagnostico'] == 'Vazia') return SituacaoIatf.vazia;
  return SituacaoIatf.aguardando;
}

ResultadoIatf resultadoProtocolo(Reg p) {
  final descartes = {for (final d in (p['descartes'] as List?) ?? const []) _int(d)};
  final vacas = <VacaIatf>[];
  for (final f in (p['femeas'] as List?) ?? const []) {
    final a = Db.registro('animais', f);
    if (a == null) continue;
    final s = servicoNoProtocolo(p, _int(f)!);
    final sit = situacaoServico(s);
    vacas.add(VacaIatf(a, s,
        sit == SituacaoIatf.semIa && descartes.contains(_int(f)) ? SituacaoIatf.descartada : sit));
  }
  vacas.sort((a, b) => Db.compararBrinco(a.animal['brinco'], b.animal['brinco']));
  return ResultadoIatf(p, vacas, naoImplantadasDo(p));
}

/// Passa a vaca do lote para Não implantada: sai das etapas e das taxas, mas
/// continua nos relatórios do lote. Devolve o motivo quando não dá.
/// [apagarIa]: apaga a inseminação do lote que ainda não tem diagnóstico (veja
/// [iaApagavel]) antes de passar.
Future<String?> passarParaNaoImplantada(int protocoloId, int vacaId, {bool apagarIa = false}) async {
  final p = Db.registro('protocolos', protocoloId);
  if (p == null) return 'Protocolo não encontrado.';
  final ia = servicoNoProtocolo(p, vacaId);
  if (ia != null) {
    if (!apagarIa || !iaApagavel(ia)) {
      return 'Esta vaca já tem inseminação com diagnóstico neste lote. Desfaça a inseminação pela ficha antes.';
    }
    await Db.excluir('reproducoes', _int(ia['id'])!);
  }
  List<int> sem(Object? lista) => [for (final x in (lista as List?) ?? const []) ?_int(x)]..remove(vacaId);
  await Db.atualizar('protocolos', protocoloId, {
    'femeas': sem(p['femeas']),
    'descartes': sem(p['descartes']),
    'nao_implantadas': Db.ordenarPorBrinco([...sem(p['nao_implantadas']), vacaId]),
  });
  return null;
}

/// Inseminação que pode ser apagada ao passar a vaca para Não implantada:
/// sem diagnóstico e sem parto (a dose baixada volta para o estoque).
bool iaApagavel(Reg ia) =>
    (ia['diagnostico'] == null || ia['diagnostico'] == 'Pendente') &&
    ia['data_diagnostico'] == null && ia['parto_data'] == null;

/// Passa a vaca para Implantada: entra nas etapas e nas taxas do lote. Se
/// estava descartada do lote, sai do descarte (também na ficha).
Future<void> passarParaImplantada(int protocoloId, int vacaId) async {
  final p = Db.registro('protocolos', protocoloId);
  if (p == null) return;
  List<int> sem(Object? lista) => [for (final x in (lista as List?) ?? const []) ?_int(x)]..remove(vacaId);
  final estavaDescartada = sem(p['descartes']).length != ((p['descartes'] as List?) ?? const []).length;
  await Db.atualizar('protocolos', protocoloId, {
    'femeas': Db.ordenarPorBrinco([...sem(p['femeas']), vacaId]),
    'descartes': sem(p['descartes']),
    'nao_implantadas': sem(p['nao_implantadas']),
  });
  if (estavaDescartada) await Db.atualizar('animais', vacaId, {'descarte': false, 'descarte_motivo': null});
}

/// Tira a vaca do protocolo para descarte (refugo) e marca o animal.
Future<void> descartarDoProtocolo(int protocoloId, int vacaId, {String? motivo}) async {
  final p = Db.registro('protocolos', protocoloId);
  if (p == null) return;
  final descartes = {for (final d in (p['descartes'] as List?) ?? const []) _int(d)}..add(vacaId);
  await Db.atualizar('protocolos', protocoloId, {'descartes': descartes.toList()});
  await Db.atualizar('animais', vacaId, {'descarte': true, if (motivo != null) 'descarte_motivo': motivo});
}

/// Vacas vazias ou com perda do protocolo, ainda ativas e não descartadas.
List<int> vaziasParaRessinc(Reg p) {
  // Já ressincronizadas a partir deste protocolo não entram de novo.
  final jaRessinc = {
    for (final x in Db.registros('protocolos'))
      if (_int(x['origem_id']) == _int(p['id'])) ...((x['femeas'] as List?) ?? const []).map(_int),
  };
  return [
    for (final v in resultadoProtocolo(p).vacas)
      if ((v.situacao == SituacaoIatf.vazia || v.situacao == SituacaoIatf.perda) &&
          v.animal['status'] == 'Ativo' &&
          v.animal['descarte'] != true &&
          !jaRessinc.contains(_int(v.animal['id'])) &&
          // Emprenhou (ou foi servida de novo) depois, no repasse ou em outro serviço.
          !Db.servicosDaFemea(v.animal['id']).any((r) =>
              _int(r['femea_id']) == _int(v.animal['id']) &&
              r['parto_data'] == null &&
              (r['diagnostico'] == 'Pendente' || r['diagnostico'] == 'Prenhe')))
        _int(v.animal['id'])!,
  ];
}

/// Novo protocolo com as vazias, com as mesmas etapas, começando em [inicio].
Future<int?> ressincronizar(Reg p, String inicio) async {
  final vazias = vaziasParaRessinc(p);
  if (vazias.isEmpty) return null;
  final rodada = (_int(p['rodada']) ?? 1) + 1;
  final base = _t(p['nome']).replaceAll(RegExp(r' · ressinc\. \d+$'), '');
  return Db.salvarProtocolo(
    nome: '$base · ressinc. $rodada',
    inicio: inicio,
    etapas: etapasDe(p),
    femeas: vazias,
    extras: {
      'origem_id': p['id'],
      'rodada': rodada,
      'dg_dias': p['dg_dias'],
      'veterinario': p['veterinario'],
    },
  );
}

// ---------- Concepção por fator ----------

class LinhaConcepcao {
  LinhaConcepcao(this.valor);
  final String valor;
  int prenhes = 0, total = 0;
  double get taxa => total == 0 ? 0 : prenhes / total;
}

String _faixaEcc(Object? ecc) {
  if (ecc is! num) return 'Sem ECC';
  return ecc <= 2.5 ? faixasEcc[0] : (ecc < 3.5 ? faixasEcc[1] : faixasEcc[2]);
}

String _ordem(Object? o) {
  final n = _int(o);
  if (n == null) return 'Não informado';
  return n >= 3 ? '3º serviço ou mais' : '$nº serviço';
}

String _simNao(Object? v) => v == true ? 'Sim' : (v == false ? 'Não' : 'Não informado');

/// Fatores para comparar a concepção. Cada um tira o valor do serviço (com a vaca).
final fatoresConcepcao = <String, String Function(Reg servico, Reg? vaca)>{
  'Inseminador': (r, _) => _t(r['inseminador']),
  'Touro': (r, _) => _t(r['touro']),
  'Touro e partida': (r, _) => [_t(r['touro']), if (_t(r['partida']).isNotEmpty) 'partida ${r['partida']}'].join(' · '),
  'Raça da vaca': (_, a) => _t(a?['raca']),
  'Categoria': (r, _) => _t(r['categoria_ia']),
  'ECC': (r, a) => _faixaEcc(r['ecc'] ?? (a == null ? null : eccEm(_int(a['id'])!, _dia(r['data'])))),
  'Ordem do serviço': (r, _) => _ordem(r['ordem']),
  'Bezerro ao pé': (r, _) => _simNao(r['bezerro']),
  'Implante': (r, _) => _t(r['implante']),
  'Escore de cio': (r, _) => _t(r['escore_cio']),
  'Cio': (r, _) => _t(r['cio']),
  'Ciclicidade': (r, _) => _t(r['ciclicidade']),
  'Técnico': (r, _) => _t(r['tecnico']),
  'Protocolo': (r, _) => _t(r['protocolo']),
  'Tipo de serviço': (r, _) => _t(r['tipo']),
};

/// Taxa de concepção (prenhes ÷ diagnosticadas) pelo [fator], nos serviços
/// desta propriedade com diagnóstico. [protocoloId] limita a um lote; [ano] a um ano.
List<LinhaConcepcao> concepcaoPorFator(String fator, {int? protocoloId, int? ano}) {
  final valor = fatoresConcepcao[fator]!;
  final linhas = <String, LinhaConcepcao>{};
  final p = protocoloId == null ? null : Db.registro('protocolos', protocoloId);
  if (protocoloId != null && p == null) return []; // protocolo apagado: não mostra a fazenda toda
  final servicos = p != null
      ? [for (final v in resultadoProtocolo(p).vacas) if (v.servico != null) v.servico!]
      : Db.registros('reproducoes');
  for (final r in servicos) {
    if (r['tipo'] == 'Monta natural') continue;
    final a = Db.registro('animais', r['femea_id']);
    if (a == null || _int(a['propriedade_id']) != Db.pid) continue;
    if (ano != null && !_t(r['data']).startsWith('$ano')) continue;
    final sit = situacaoServico(r);
    if (sit == SituacaoIatf.aguardando) continue;
    var v = valor(r, a).trim();
    if (v.isEmpty) v = 'Não informado';
    final l = linhas.putIfAbsent(v, () => LinhaConcepcao(v));
    l.total++;
    if (sit == SituacaoIatf.prenhe) l.prenhes++;
  }
  return linhas.values.toList()
    ..sort((a, b) {
      final c = b.total.compareTo(a.total);
      return c != 0 ? c : a.valor.compareTo(b.valor);
    });
}

// ---------- Relatórios do protocolo ----------

String _pct(double? v) => v == null ? '-' : '${_num(v * 100, 0)}%';

String _linhaFicha(Reg? s) {
  if (s == null) return '';
  return [
    if (_t(s['categoria_ia']).isNotEmpty) _t(s['categoria_ia']),
    if (s['dias_parida'] != null) '${s['dias_parida']} d parida',
    if (s['ecc'] is num) 'ECC ${_num(s['ecc'] as num)}',
    if (_t(s['escore_cio']).isNotEmpty) 'cio ${_t(s['escore_cio']).split(' ').first}',
    if (_t(s['cio']).isNotEmpty) 'manifestou cio: ${_t(s['cio']).toLowerCase()}',
    if (_t(s['implante']).isNotEmpty && s['implante'] != 'Retirado normal') 'implante: ${s['implante']}',
    if (s['bezerro'] == true) 'bezerro ao pé',
    if (_t(s['ciclicidade']).isNotEmpty) 'cíclica: ${s['ciclicidade']}',
    if (_t(s['inseminador']).isNotEmpty) 'insem. ${s['inseminador']}',
  ].join(' · ');
}

/// Texto do resultado do protocolo para o WhatsApp. [completo]: versão do
/// veterinário (ficha de cada vaca e concepção por touro e inseminador).
String relatorioProtocolo(Reg p, {bool completo = false}) {
  final r = resultadoProtocolo(p);
  final prop = Db.registro('propriedades', Db.pid);
  final b = StringBuffer()
    ..writeln('*Resultado da IATF · ${p['nome']}*')
    ..writeln('Fazenda: ${_t(prop?['nome'])}${completo && _t(prop?['uf']).isNotEmpty ? ' (${prop!['uf']})' : ''}');
  if (completo && _t(p['veterinario']).isNotEmpty) b.writeln('Veterinário: ${p['veterinario']}');
  b.writeln('D0: ${_br(p['inicio'])} · IA: ${_br(r.dataIa)}');
  if (completo) {
    for (final e in etapasDe(p)) {
      b.writeln('  D${e['dia']} ${_br(Db.dataEtapa(p['inicio'], e['dia']))}${_t(e['hora']).isEmpty ? '' : ' ${e['hora']}'}: ${e['nome']}');
    }
    b.writeln('DG (${tiposDg.entries.firstWhere((e) => e.value == r.dgDias, orElse: () => MapEntry('${r.dgDias} dias', 0)).key}): '
        '${_br(r.dgPrevisto)} · confirmação: ${_br(r.confirmacaoPrevista)}');
  }
  b
    ..writeln()
    ..writeln('Implantadas: ${r.implantadas.length} · Não implantadas: ${r.naoImplantadasTotal}'
        '${r.descarteTotal > 0 ? ' · Descarte: ${r.descarteTotal}' : ''}')
    ..writeln('${r.inseminadas} inseminadas · ${r.prenhes} prenhes · ${r.vazias} vazias'
        '${r.perdas > 0 ? ' · ${r.perdas} perdas' : ''}${r.aguardando > 0 ? ' · ${r.aguardando} aguardando DG' : ''}')
    ..writeln('*Taxa de prenhez: ${_pct(r.taxaPrenhez)}*');
  if (r.perdas > 0) b.writeln('Perda embrionária: ${_pct(r.taxaPerda)}');
  if (r.prenhes > 0) b.writeln('Partos previstos a partir de ${_br(r.partoPrevisto)}');
  if (r.naoImplantadas.isNotEmpty) {
    b.writeln('Não implantadas no D0: ${r.naoImplantadas.length} (${r.prenhesNoD0} ${r.prenhesNoD0 == 1 ? 'prenhe' : 'prenhes'}, ${r.vaziasNoD0} ${r.vaziasNoD0 == 1 ? 'vazia' : 'vazias'}), fora da taxa');
    b.writeln('*Prenhes no lote (IATF + D0): ${r.prenhes + r.prenhesNoD0} de ${r.vacasNoD0} vacas*');
  }
  b
    ..writeln()
    ..writeln('Implantadas · Brinco · Touro · Resultado');
  for (final v in r.implantadas) {
    final s = v.servico;
    b.writeln([
      _t(v.animal['brinco']),
      if (_t(s?['touro']).isNotEmpty) _t(s!['touro']),
      rotuloSituacao[v.situacao]! + (v.confirmada ? ' (confirmada)' : ''),
      if (completo && _linhaFicha(s).isNotEmpty) _linhaFicha(s),
      if (_t(s?['obs']).isNotEmpty) 'obs: ${s!['obs']}',
    ].join(' · '));
  }
  if (r.naoImplantadasTotal > 0) {
    b
      ..writeln()
      ..writeln('Não implantadas (fora da IATF):');
    final linhas = [
      for (final v in r.naoImplantadas)
        (v.animal['brinco'], [
          _t(v.animal['brinco']),
          v.rotulo,
          if (v.partoPrevisto != null) 'parto ${_br(v.partoPrevisto)}',
          if (v.animal['descarte'] == true) 'descarte',
        ].join(' · ')),
      for (final v in r.descartadasDoLote) (v.animal['brinco'], '${_t(v.animal['brinco'])} · Descarte'),
    ]..sort((x, y) => Db.compararBrinco(x.$1, y.$1));
    for (final l in linhas) {
      b.writeln(l.$2);
    }
  }
  if (completo && r.diagnosticadas > 0) {
    for (final f in ['Touro', 'Inseminador']) {
      final linhas = concepcaoPorFator(f, protocoloId: _int(p['id']));
      if (linhas.length < 2) continue;
      b
        ..writeln()
        ..writeln('Concepção por ${f.toLowerCase()}:');
      for (final l in linhas) {
        b.writeln('  ${l.valor}: ${l.prenhes}/${l.total} (${_pct(l.taxa)})');
      }
    }
  }
  return b.toString().trimRight();
}

/// Ficha do lote em CSV (abre no Excel), uma linha por vaca.
String planilhaProtocolo(Reg p) {
  final t = tabelaProtocolo(p, numeros: false);
  return csv(t.cabecalho, t.linhas);
}

/// Ficha do lote para baixar em Excel ou Calc, uma linha por vaca.
/// Com [numeros], ECC, dias, peso e medidas vão como número.
TabelaPlanilha tabelaProtocolo(Reg p, {bool numeros = true}) {
  final r = resultadoProtocolo(p);
  final retiradas = retiradasDo(p);
  Object? n(Object? v) => v is num ? (numeros ? v : _num(v, v is int ? 0 : 1)) : _t(v);
  return TabelaPlanilha(
      aba: 'Lote IATF',
      titulo: 'LOTE DE IATF ${_t(p['nome'])} · D0 ${_br(p['inicio'])} · ${r.implantadas.length} implantadas'
          '${r.naoImplantadasTotal == 0 ? '' : ' + ${r.naoImplantadasTotal} não implantadas'} · EITO GESTÃO RURAL',
      larguras: const [10, 12, 16, 14, 12, 12, 10, 6, 7, 22, 10, 14, 14, 11, 7, 12, 7, 14, 10, 12, 12, 18, 9, 11, 10, 10, 12, 11, 14, 12, 24],
      cabecalho: [
    'Brinco', 'Brinco provisório', 'Serviço D0', 'Nome', 'Raça', 'Categoria', 'Dias de parida', 'ECC', 'Ordem', 'Touro', 'Partida', 'Inseminador',
    'Técnico', 'Data IA', 'Hora', 'Escore de cio', 'Cio', 'Implante', 'Bezerro ao pé', 'Ciclicidade', 'Saída do brete',
    'Tratamentos', 'Peso (kg)', 'Temperatura', 'Folículo D (mm)', 'Folículo E (mm)', 'Resultado', 'Data DG',
    'Confirmação', 'Parto previsto', 'Observação',
  ], linhas: [
    for (final v in r.vacas)
      [
        v.animal['brinco'],
        brincoProvisorio(v.animal['brinco']) ? v.animal['brinco'] : _t(v.animal['brinco_provisorio']),
        v.situacao == SituacaoIatf.descartada ? 'Não implantada' : 'Implantada', v.animal['nome'], v.animal['raca'],
        v.servico?['categoria_ia'], n(v.servico?['dias_parida']), n(v.servico?['ecc']), n(v.servico?['ordem']),
        v.servico?['touro'], v.servico?['partida'], v.servico?['inseminador'], v.servico?['tecnico'],
        v.servico == null ? '' : _br(v.servico!['data']), v.servico?['hora'], v.servico?['escore_cio'], v.servico?['cio'],
        v.servico?['implante'] ?? retiradas[_int(v.animal['id'])]?['status'], v.servico?['bezerro'] == null ? '' : _simNao(v.servico!['bezerro']),
        v.servico?['ciclicidade'], v.servico?['saida_brete'],
        ((v.servico?['tratamentos'] as List?) ?? const []).join(', '),
        n(v.servico?['peso']), n(v.servico?['temperatura']), n(v.servico?['foliculo_d']), n(v.servico?['foliculo_e']),
        rotuloSituacao[v.situacao], v.servico?['data_diagnostico'] == null ? '' : _br(v.servico!['data_diagnostico']),
        v.servico?['data_confirmacao'] == null ? '' : '${_br(v.servico!['data_confirmacao'])} ${v.confirmada ? 'P+' : 'V−'}',
        v.servico?['parto_previsto'] == null ? '' : _br(v.servico!['parto_previsto']),
        v.servico?['obs'],
      ],
    // Não implantadas (fora da IATF): prenhes ou vazias no D0.
    for (final v in r.naoImplantadas)
      [
        v.animal['brinco'],
        brincoProvisorio(v.animal['brinco']) ? v.animal['brinco'] : _t(v.animal['brinco_provisorio']),
        'Não implantada', v.animal['nome'], v.animal['raca'], v.animal['categoria'], ...List<Object?>.filled(20, ''),
        v.rotulo, v.prenhe ? _br(p['inicio']) : '', '',
        v.partoPrevisto == null ? '' : _br(v.partoPrevisto), v.servico?['obs'],
      ],
  ]..sort((x, y) => Db.compararBrinco(x[0], y[0])));
}

/// Linhas do lote no formato da planilha modelo de inseminação (as mesmas
/// colunas, na mesma ordem: RG, CATEGORIA, RAÇA, LOTE, ECC, PROTOCOLO, DATA D0,
/// SERVIÇO D0, DG NO D0, IMPLANTE, DATA IATF, TIPO, TOURO, PARTIDA,
/// INSEMINADOR, ESCORE DE CIO, CIO, DATA DG1, DG1, SEXO FETO, DATA DG2, DG2,
/// DESCARTE, OBS, BEZERRO AO PÉ, CICLICIDADE, SAÍDA DO BRETE, TRATAMENTOS,
/// PESO, TEMPERATURA, FOLÍCULO D, FOLÍCULO E, HORA DA IA, TÉCNICO, TOURO DE
/// REPASSE, ENTRADA DO TOURO). Datas vão como DateTime e números como num.
/// Importar esta planilha de volta não repete nada.
List<List<Object?>> linhasModeloIatf(Reg p) {
  DateTime? data(Object? v) => _dia(v).length == 10 ? DateTime.tryParse(_dia(v)) : null;
  String? simNao(Object? v) => v == true ? 'SIM' : (v == false ? 'NÃO' : null);
  final retiradas = retiradasDo(p);
  final r = resultadoProtocolo(p);
  final d0 = _dia(p['inicio']);
  return [
    for (final v in r.vacas)
      () {
        final a = v.animal, s = v.servico;
        final lote = Db.registro('lotes', a['lote_id']);
        final ecc = s?['ecc'] ?? (d0.length == 10 ? eccEm(_int(a['id'])!, d0) : null);
        final escore = RegExp(r'^\d+(?:[.,]\d+)?').firstMatch(_t(s?['escore_cio']))?[0];
        final cio = _t(s?['cio']).isEmpty ? null : _t(s?['cio']).toUpperCase();
        final dg1 = s?['data_diagnostico'] == null ? null : (s!['diagnostico'] == 'Prenhe' ? 'PRENHE' : (s['diagnostico'] == 'Vazia' ? 'VAZIA' : null));
        final dg2 = s?['data_confirmacao'] == null ? null : (s!['perda'] == true || !v.confirmada ? 'VAZIA' : 'PRENHE');
        return <Object?>[
          _t(a['brinco']), a['categoria'], a['raca'], lote?['nome'], ecc is num ? ecc : null, p['nome'], data(p['inicio']),
          // Descartada antes da IA conta como Não implantada (como no app).
          v.situacao == SituacaoIatf.descartada ? 'NÃO IMPLANTADA' : 'IMPLANTADA', null, s?['implante'] ?? retiradas[_int(a['id'])]?['status'], data(s?['data']), s?['tipo'], s?['touro'], s?['partida'],
          s?['inseminador'], escore == null ? null : num.parse(escore.replaceAll(',', '.')), cio, data(s?['data_diagnostico']), dg1, s?['sexo_feto'],
          data(s?['data_confirmacao']), dg2, v.situacao == SituacaoIatf.descartada ? 'SIM' : null, s?['obs'],
          simNao(s?['bezerro']), s?['ciclicidade'], s?['saida_brete'],
          ((s?['tratamentos'] as List?) ?? const []).join(', '), s?['peso'], s?['temperatura'], s?['foliculo_d'],
          s?['foliculo_e'], s?['hora'], s?['tecnico'], p['repasse_touro'], data(p['repasse_inicio']),
        ];
      }(),
    // Não implantadas: só o D0 (prenhe com os meses ou vazia).
    for (final v in r.naoImplantadas)
      () {
        final a = v.animal;
        final ecc = d0.length == 10 ? eccEm(_int(a['id'])!, d0) : null;
        return <Object?>[
          _t(a['brinco']), a['categoria'], a['raca'], Db.registro('lotes', a['lote_id'])?['nome'], ecc, p['nome'],
          data(p['inicio']), 'NÃO IMPLANTADA', v.dgNoD0, ...List<Object?>.filled(13, null),
          a['descarte'] == true ? 'SIM' : null, ...List<Object?>.filled(13, null),
        ];
      }(),
  ]..sort((x, y) => Db.compararBrinco(x[0], y[0]));
}

/// Título da planilha do lote (linha 1 do modelo).
String tituloModeloIatf(Reg p) =>
    'PLANILHA DE INSEMINAÇÃO · LOTE ${_t(p['nome'])} · D0 ${_br(p['inicio'])} · ${resultadoProtocolo(p).vacasNoD0} vacas · '
    'EITO GESTÃO RURAL   (uma linha por vaca; preencha cada fase depois do manejo e importe de novo)';

// ---------- Hormônios do protocolo ----------

/// Produtos de uma etapa: insumo do estoque e quantidade por vaca.
List<Map<String, Object?>> produtosDaEtapa(Map<String, Object?> etapa) =>
    [for (final p in (etapa['produtos'] as List?) ?? const []) Map<String, Object?>.from(p as Map)];

/// Vacas do protocolo que fazem as etapas (sem as descartadas).
List<int> vacasNoManejo(Reg p) {
  final descartes = {for (final d in (p['descartes'] as List?) ?? const []) _int(d)};
  return [
    for (final f in (p['femeas'] as List?) ?? const [])
      // Vaca vendida ou morta antes da etapa não recebe hormônio.
      if (!descartes.contains(_int(f)) && Db.registro('animais', f)?['status'] == 'Ativo') _int(f)!,
  ];
}

/// Vacas que entram no custo do protocolo: as do lote sem as descartadas,
/// mesmo as vendidas ou mortas depois do início (receberam o hormônio). Assim
/// o custo de uma estação passada não muda quando vacas saem do rebanho.
List<int> vacasNoCusto(Reg p) {
  final descartes = {for (final d in (p['descartes'] as List?) ?? const []) _int(d)};
  final inicio = _t(p['inicio']).length >= 10 ? _t(p['inicio']).substring(0, 10) : '';
  return [
    for (final f in (p['femeas'] as List?) ?? const [])
      if (!descartes.contains(_int(f)) && _recebeu(Db.registro('animais', f), inicio)) _int(f)!,
  ];
}

bool _recebeu(Reg? a, String inicio) {
  if (a == null) return false;
  if (a['status'] == 'Ativo') return true;
  final s = Db.registro('saidas', a['saida_id']);
  final saiu = _t(s?['data']);
  return inicio.isNotEmpty && saiu.length >= 10 && saiu.substring(0, 10).compareTo(inicio) >= 0;
}

/// Custo dos produtos de uma etapa por vaca (preço do insumo × quantidade).
double custoEtapaPorVaca(Map<String, Object?> etapa) => produtosDaEtapa(etapa).fold(0.0, (s, x) {
      final preco = precoKgInsumo(Db.registro('insumos', x['insumo_id']));
      return s + (preco ?? 0) * (x['qtd'] is num ? (x['qtd'] as num).toDouble() : 0);
    });

/// Custo dos hormônios do protocolo por vaca e no total do lote.
(double porVaca, double total) custoHormonal(Reg p) {
  final porVaca = etapasDe(p).fold(0.0, (s, e) => s + custoEtapaPorVaca(e));
  return (porVaca, porVaca * vacasNoCusto(p).length);
}

/// Etapas (pelo dia) que já tiveram baixa no estoque.
Set<int> baixasFeitas(Reg p) => {for (final d in (p['baixas'] as List?) ?? const []) _int(d)!};

/// Dá baixa no estoque dos produtos da etapa [dia] para as vacas do lote.
/// Retorna quantos produtos baixou (0 se já tinha baixado ou não há produtos).
Future<int> darBaixaEtapa(int protocoloId, int dia, String data) async {
  final p = Db.registro('protocolos', protocoloId);
  if (p == null || baixasFeitas(p).contains(dia)) return 0;
  final etapa = etapasDe(p).where((e) => _int(e['dia']) == dia).firstOrNull;
  if (etapa == null) return 0;
  final vacas = vacasNoManejo(p).length;
  // Marca antes de baixar: se algo falhar no meio, não baixa de novo no próximo toque.
  await Db.atualizar('protocolos', protocoloId, {'baixas': [...baixasFeitas(p), dia]});
  var n = 0;
  for (final x in produtosDaEtapa(etapa)) {
    final qtd = x['qtd'] is num ? (x['qtd'] as num).toDouble() : 0.0;
    if (_int(x['insumo_id']) == null || qtd <= 0 || vacas == 0) continue;
    await Db.inserir('estoque', {
      'propriedade_id': Db.pid,
      'insumo_id': _int(x['insumo_id']),
      'data': data,
      'qtd': -qtd * vacas,
      'motivo': '${p['nome']} D$dia ($vacas vacas)',
      'grupo': 'prot_${protocoloId}_$dia',
    });
    n++;
  }
  return n;
}

// ---------- Repasse com touro ----------

/// Vazias do protocolo que podem ir para o repasse (ativas, não descartadas e sem serviço aberto).
List<int> vaziasParaRepasse(Reg p) => [
      for (final id in vaziasParaRessinc(p))
        if (!Db.servicosDaFemea(id).any((r) =>
            _int(r['femea_id']) == id && r['parto_data'] == null && (r['diagnostico'] == 'Pendente' || r['diagnostico'] == 'Prenhe')))
          id,
    ];

/// Põe as vazias do protocolo com o touro de repasse (monta natural) a partir de [entrada].
/// O parto previsto conta da entrada do touro.
Future<int> repasseComTouro(Reg p, {required String touro, required String entrada, String? saida}) async {
  final vacas = vaziasParaRepasse(p);
  for (final v in vacas) {
    await Db.registrarInseminacao(
      femeaId: v,
      data: entrada,
      tipo: 'Monta natural',
      touro: touro,
      ficha: {...fichaAutomatica(v, entrada), 'repasse_de': p['id'], 'saida_touro': saida},
    );
  }
  return vacas.length;
}

/// Resultado do repasse de um protocolo: (prenhes, vazias, aguardando).
(int, int, int) resultadoRepasse(Reg p) {
  var pr = 0, vz = 0, ag = 0;
  for (final r in Db.registros('reproducoes')) {
    if (_int(r['repasse_de']) != _int(p['id'])) continue;
    switch (situacaoServico(r)) {
      case SituacaoIatf.prenhe:
        pr++;
      case SituacaoIatf.aguardando:
        ag++;
      default:
        vz++;
    }
  }
  return (pr, vz, ag);
}
