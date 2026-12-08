// Vacas sem brinco no protocolo de IATF: entram com um número provisório
// (SN-01, SN-02...) e, quando recebem o brinco, tudo o que foi lançado (lote
// da IATF, inseminação, diagnósticos, ficha) passa a aparecer com o número
// novo, porque os registros apontam para o animal e não para o brinco.
import 'db.dart';
import 'iatf.dart' show servicoNoProtocolo;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

final _reSn = RegExp(r'^sn\s*-?\s*(\d+)$', caseSensitive: false);

/// Brinco provisório de vaca sem número (SN-01, SN-02...).
bool brincoProvisorio(Object? brinco) => _reSn.hasMatch('${brinco ?? ''}'.trim());

int _numeroSn(Object? brinco) => int.parse(_reSn.firstMatch('${brinco ?? ''}'.trim())![1]!);

/// Próximo número provisório livre nesta propriedade (pula os de [usados]).
String proximoProvisorio([Set<String> usados = const {}]) {
  var maior = 0;
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid) continue;
    for (final b in [a['brinco'], a['brinco_provisorio']]) {
      if (brincoProvisorio(b)) maior = _numeroSn(b) > maior ? _numeroSn(b) : maior;
    }
  }
  for (final b in usados) {
    if (brincoProvisorio(b) && _numeroSn(b) > maior) maior = _numeroSn(b);
  }
  return 'SN-${(maior + 1).toString().padLeft(2, '0')}';
}

/// Vacas do protocolo ainda com número provisório, na ordem do número.
List<Reg> semBrincoNoProtocolo(Reg p) {
  final ids = {for (final f in (p['femeas'] as List?) ?? const []) _int(f)};
  return [
    for (final a in Db.registros('animais'))
      if (ids.contains(_int(a['id'])) && a['status'] == 'Ativo' && brincoProvisorio(a['brinco'])) a,
  ]..sort((x, y) => _numeroSn(x['brinco']).compareTo(_numeroSn(y['brinco'])));
}

/// Lotes desta propriedade com vacas ainda sem brinco, com a quantidade.
/// Os do D0 mais recente primeiro; a vaca conta só no lote mais recente dela.
List<(Reg, int)> lotesComSemBrinco() {
  final lotes = [
    for (final p in Db.registros('protocolos'))
      if (_int(p['propriedade_id']) == Db.pid) p,
  ]..sort((a, b) => '${b['inicio'] ?? ''}'.compareTo('${a['inicio'] ?? ''}'));
  final vistas = <int?>{};
  return [
    for (final p in lotes)
      if (semBrincoNoProtocolo(p).where((a) => vistas.add(_int(a['id']))).length case final n when n > 0) (p, n),
  ];
}

/// Cadastra uma fêmea e põe no protocolo que já existe. Sem [brinco], ela
/// entra com o próximo número provisório. Devolve o id do animal.
Future<int> incluirNoProtocolo(int protocoloId,
    {String? brinco, String categoria = 'Vaca', String? raca, String? obs}) async {
  final p = Db.registro('protocolos', protocoloId);
  if (p == null) throw StateError('Protocolo não encontrado.');
  final b = (brinco ?? '').trim();
  final id = await Db.inserir('animais', {
    'propriedade_id': Db.pid,
    'brinco': b.isEmpty ? proximoProvisorio() : b,
    'sexo': 'F',
    'status': 'Ativo',
    'categoria': categoria,
    if ((raca ?? '').trim().isNotEmpty) 'raca': raca!.trim(),
    'origem': 'Outro',
    'obs': [
      'Incluída no protocolo ${p['nome']} (D0 ${_br(p['inicio'])})${b.isEmpty ? ' sem brinco' : ''}',
      if ((obs ?? '').trim().isNotEmpty) obs!.trim(),
    ].join(' · '),
    'criado_em': DateTime.now().toIso8601String(),
  });
  final femeas = Db.ordenarPorBrinco([...((p['femeas'] as List?) ?? const []).map(_int).whereType<int>(), id]);
  await Db.atualizar('protocolos', protocoloId, {'femeas': femeas});
  return id;
}

/// Põe a vaca que já existe (com ou sem brinco) no protocolo.
Future<void> porNoProtocolo(int protocoloId, int animalId) async {
  final p = Db.registro('protocolos', protocoloId);
  if (p == null) return;
  final femeas = ((p['femeas'] as List?) ?? const []).map(_int).whereType<int>().toList();
  if (femeas.contains(animalId)) return;
  await Db.atualizar('protocolos', protocoloId, {'femeas': Db.ordenarPorBrinco([...femeas, animalId])});
}

/// Tira a vaca do protocolo, se ela ainda não tem serviço lançado nele.
/// Devolve false (e não mexe) quando já tem IA no lote.
Future<bool> tirarDoProtocolo(int protocoloId, int animalId) async {
  final p = Db.registro('protocolos', protocoloId);
  if (p == null) return false;
  if (servicoNoProtocolo(p, animalId) != null) return false;
  final femeas = ((p['femeas'] as List?) ?? const []).map(_int).whereType<int>().where((f) => f != animalId).toList();
  await Db.atualizar('protocolos', protocoloId, {'femeas': femeas});
  return true;
}

/// Protocolos desta propriedade para escolher na ficha: D0 mais recente
/// primeiro, até [dias] para trás (os da vaca sempre aparecem).
List<Reg> protocolosParaEscolher(int animalId, String hoje, {int dias = 365}) {
  final limite = DateTime.parse(hoje).subtract(Duration(days: dias)).toIso8601String().substring(0, 10);
  return [
    for (final p in Db.registros('protocolos'))
      if (_int(p['propriedade_id']) == Db.pid &&
          ('${p['inicio'] ?? ''}'.compareTo(limite) >= 0 ||
              ((p['femeas'] as List?) ?? const []).map(_int).contains(animalId)))
        p,
  ]..sort((a, b) => '${b['inicio'] ?? ''}'.compareTo('${a['inicio'] ?? ''}'));
}

/// Dá o brinco definitivo à vaca de número provisório. O número provisório
/// fica guardado em brinco_provisorio. Erro se o brinco já é de outro animal.
Future<void> darBrinco(int animalId, String brinco) async {
  final a = Db.registro('animais', animalId);
  if (a == null) throw StateError('Animal não encontrado.');
  final b = brinco.trim();
  if (b.isEmpty) throw ArgumentError('Informe o brinco.');
  final outro = await Db.buscarPorCodigo(b, soDestaFazenda: true);
  if (outro != null && _int(outro['id']) != animalId && outro['status'] == 'Ativo') {
    throw RegistroDuplicado('O brinco $b já é de outro animal (${outro['brinco']}).');
  }
  await Db.atualizar('animais', animalId, {
    'brinco': b,
    if (brincoProvisorio(a['brinco'])) 'brinco_provisorio': a['brinco'],
  });
  // Com o número novo, a vaca muda de lugar na lista do lote.
  for (final p in [...Db.registros('protocolos')]) {
    final femeas = ((p['femeas'] as List?) ?? const []).map(_int).whereType<int>().toList();
    if (!femeas.contains(animalId)) continue;
    final ordem = Db.ordenarPorBrinco(femeas);
    if (ordem.join(',') != femeas.join(',')) await Db.atualizar('protocolos', _int(p['id'])!, {'femeas': ordem});
  }
}

String _br(Object? iso) {
  final s = '${iso ?? ''}';
  return s.length >= 10 ? '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)}' : s;
}
