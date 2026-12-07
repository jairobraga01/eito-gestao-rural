// Aparte planejado: regras que dizem para qual lote (porteira) vai cada
// animal. No escritório o dono monta as regras e vê a prévia; no curral,
// encostou o bastão no brinco, o app mostra em letra grande a porteira do
// animal e, com um toque, muda o lote. Se a balança mandar o peso, o app
// grava a pesagem e refaz a conta com o peso do dia.
//
// Regras ficam em config/aparte; o andamento do dia em config/aparte_feitos.
import 'db.dart';
import 'iatf.dart' show SituacaoIatf, situacaoServico;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.replaceAll(',', '.'));
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

int _dias(String de, String ate) {
  final a = DateTime.parse(de.substring(0, 10)), b = DateTime.parse(ate.substring(0, 10));
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// Critérios do aparte: chave gravada → texto da tela.
const criteriosAparte = <String, String>{
  'peso_min': 'Peso igual ou acima de (kg)',
  'peso_max': 'Peso abaixo de (kg)',
  'gmd_min': 'Ganho (GMD) igual ou acima de (kg/dia)',
  'gmd_max': 'Ganho (GMD) abaixo de (kg/dia)',
  'idade_min': 'Idade igual ou acima de (meses)',
  'idade_max': 'Idade abaixo de (meses)',
  'vazia': 'Fêmea vazia (último diagnóstico)',
  'prenhe': 'Fêmea prenhe',
  'sem_peso': 'Sem pesagem há mais de (dias)',
  'sexo': 'Sexo',
  'categoria': 'Categoria',
  'todos': 'Todos os que sobrarem',
};

/// Critérios que pedem um número.
const criteriosComNumero = {'peso_min', 'peso_max', 'gmd_min', 'gmd_max', 'idade_min', 'idade_max', 'sem_peso'};

/// Critérios que pedem um texto (sexo ou categoria).
const criteriosComTexto = {'sexo', 'categoria'};

class RegraAparte {
  RegraAparte({required this.criterio, this.valor, this.texto, this.loteId, this.porteira = ''});

  factory RegraAparte.de(Map m) => RegraAparte(
        criterio: _t(m['criterio']),
        valor: _num(m['valor']),
        texto: m['texto'] == null ? null : _t(m['texto']),
        loteId: _int(m['lote_id']),
        porteira: _t(m['porteira']),
      );

  final String criterio;
  final double? valor;
  final String? texto;

  /// Lote para onde o animal vai (null = fica no lote em que está).
  final int? loteId;

  /// Nome curto da porteira ou do curral (ex.: "1", "Engorda", "Descarte").
  final String porteira;

  Reg toMap() => {
        'criterio': criterio,
        'valor': valor,
        'texto': texto,
        'lote_id': loteId,
        'porteira': porteira,
      };

  String get descricao {
    String n(double v) => v % 1 == 0 ? v.toInt().toString() : v.toString().replaceAll('.', ',');
    final v = valor;
    return switch (criterio) {
      'peso_min' => 'Peso ≥ ${n(v ?? 0)} kg',
      'peso_max' => 'Peso < ${n(v ?? 0)} kg',
      'gmd_min' => 'GMD ≥ ${n(v ?? 0)} kg/dia',
      'gmd_max' => 'GMD < ${n(v ?? 0)} kg/dia',
      'idade_min' => 'Idade ≥ ${n(v ?? 0)} meses',
      'idade_max' => 'Idade < ${n(v ?? 0)} meses',
      'vazia' => 'Fêmeas vazias',
      'prenhe' => 'Fêmeas prenhes',
      'sem_peso' => 'Sem pesagem há mais de ${n(v ?? 0)} dias',
      'sexo' => texto == 'F' ? 'Fêmeas' : 'Machos',
      'categoria' => 'Categoria ${texto ?? ''}',
      _ => 'Todos os que sobrarem',
    };
  }
}

/// Regras salvas, na ordem: vale a primeira que o animal atender.
/// Cada fazenda tem as suas (config/aparte_<propriedade>); a chave antiga, da
/// conta toda, vale até salvar, e só na fazenda dona dos lotes dela.
List<RegraAparte> regrasAparte() {
  var l = Db.registro('config', 'aparte_${Db.pid}')?['regras'];
  if (l == null) {
    final antigo = Db.registro('config', 'aparte')?['regras'];
    final lotes = [
      if (antigo is List)
        for (final m in antigo)
          if (m is Map && _int(m['lote_id']) != null) _int(m['lote_id'])!,
    ];
    final daqui = lotes.every((id) => _int(Db.registro('lotes', id)?['propriedade_id']) == Db.pid);
    if (daqui) l = antigo;
  }
  return [
    if (l is List)
      for (final m in l)
        if (m is Map) RegraAparte.de(m),
  ];
}

Future<void> salvarRegrasAparte(List<RegraAparte> regras) =>
    Db.salvarConfig('aparte_${Db.pid}', {'regras': [for (final r in regras) r.toMap()]});

/// Dados do animal usados pelas regras.
class FichaAparte {
  FichaAparte({this.peso, this.dataPeso, this.gmd, this.meses, this.situacao});
  final double? peso;
  final String? dataPeso;
  final double? gmd;
  final int? meses;
  final SituacaoIatf? situacao;
}

List<Reg> _pesagensDe(int animalId) => [
      for (final p in Db.registros('pesagens'))
        if (_int(p['animal_id']) == animalId && p['peso'] is num && _dia(p['data']).length == 10) p,
    ]..sort((a, b) {
        final c = _dia(a['data']).compareTo(_dia(b['data']));
        return c != 0 ? c : (_int(a['id']) ?? 0).compareTo(_int(b['id']) ?? 0);
      });

/// No aparte, a vaca que já pariu está vazia (com bezerro ao pé), embora no
/// relatório da IATF o serviço dela conte como prenhez.
SituacaoIatf? _situacaoNoAparte(Reg? s) {
  if (s == null) return null;
  if (_t(s['parto_data']).isNotEmpty) return SituacaoIatf.vazia;
  return situacaoServico(s);
}

/// Último serviço da fêmea (o mais recente).
Reg? _ultimoServico(int femeaId) {
  Reg? r;
  for (final s in Db.registros('reproducoes')) {
    if (_int(s['femea_id']) != femeaId) continue;
    if (r == null || _dia(s['data']).compareTo(_dia(r['data'])) > 0) r = s;
  }
  return r;
}

int? _mesesEm(Object? nascimento, String hoje) {
  final n = DateTime.tryParse(_dia(nascimento));
  if (n == null) return null;
  final h = DateTime.parse(hoje);
  var m = (h.year - n.year) * 12 + h.month - n.month;
  if (h.day < n.day) m--;
  return m < 0 ? 0 : m;
}

/// Junta peso, GMD, idade e situação reprodutiva do animal. Com [pesoAgora]
/// (lido na balança no curral), o GMD é do último peso até hoje.
FichaAparte fichaAparte(Reg animal, String hoje, {double? pesoAgora}) {
  final id = _int(animal['id'])!;
  final ps = _pesagensDe(id);
  double? peso, gmd;
  String? data;
  if (pesoAgora != null) {
    peso = pesoAgora;
    data = hoje;
    final ant = ps.where((p) => _dia(p['data']).compareTo(hoje) < 0).lastOrNull;
    if (ant != null) {
      final d = _dias(_dia(ant['data']), hoje);
      if (d >= 1) gmd = (pesoAgora - (ant['peso'] as num)) / d;
    }
  } else if (ps.isNotEmpty) {
    final u = ps.last;
    peso = (u['peso'] as num).toDouble();
    data = _dia(u['data']);
    for (var i = ps.length - 2; i >= 0; i--) {
      final d = _dias(_dia(ps[i]['data']), data);
      if (d >= 1) {
        gmd = (peso - (ps[i]['peso'] as num)) / d;
        break;
      }
    }
  }
  return FichaAparte(
    peso: peso,
    dataPeso: data,
    gmd: gmd,
    meses: _mesesEm(animal['nascimento'], hoje),
    situacao: animal['sexo'] == 'F' ? _situacaoNoAparte(_ultimoServico(id)) : null,
  );
}

bool atendeRegra(RegraAparte r, Reg animal, FichaAparte f, String hoje) {
  final v = r.valor;
  switch (r.criterio) {
    case 'peso_min':
      return v != null && f.peso != null && f.peso! >= v;
    case 'peso_max':
      return v != null && f.peso != null && f.peso! < v;
    case 'gmd_min':
      return v != null && f.gmd != null && f.gmd! >= v;
    case 'gmd_max':
      return v != null && f.gmd != null && f.gmd! < v;
    case 'idade_min':
      return v != null && f.meses != null && f.meses! >= v;
    case 'idade_max':
      return v != null && f.meses != null && f.meses! < v;
    case 'vazia':
      return animal['sexo'] == 'F' && (f.situacao == SituacaoIatf.vazia || f.situacao == SituacaoIatf.perda);
    case 'prenhe':
      return animal['sexo'] == 'F' && f.situacao == SituacaoIatf.prenhe;
    case 'sem_peso':
      return v != null && (f.dataPeso == null || _dias(f.dataPeso!, hoje) > v);
    case 'sexo':
      return animal['sexo'] == r.texto;
    case 'categoria':
      return _t(animal['categoria']).toLowerCase() == _t(r.texto).toLowerCase();
    case 'todos':
      return true;
  }
  return false;
}

/// Para onde vai o animal: a primeira regra que ele atende (null = nenhuma, fica onde está).
class DestinoAparte {
  DestinoAparte(this.indice, this.regra);
  final int indice;
  final RegraAparte regra;
  int? get loteId => regra.loteId;

  /// Nome da porteira, ou o nome do lote quando a porteira ficou em branco.
  String get porteira {
    if (regra.porteira.trim().isNotEmpty) return regra.porteira.trim();
    final l = Db.registro('lotes', regra.loteId);
    return l == null ? 'Fica no lote' : _t(l['nome']);
  }
}

DestinoAparte? destinoAparte(Reg animal, List<RegraAparte> regras, String hoje, {double? pesoAgora}) {
  if (regras.isEmpty) return null;
  final f = fichaAparte(animal, hoje, pesoAgora: pesoAgora);
  for (final (i, r) in regras.indexed) {
    if (atendeRegra(r, animal, f, hoje)) return DestinoAparte(i, r);
  }
  return null;
}

/// Prévia: quantos animais ativos da propriedade vão para cada regra
/// (índice da regra; -1 = não atendeu nenhuma).
Map<int, List<Reg>> previaAparte(List<RegraAparte> regras, String hoje, {int? loteId}) {
  final r = <int, List<Reg>>{};
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid || a['status'] != 'Ativo') continue;
    if (loteId != null && _int(a['lote_id']) != loteId) continue;
    final d = destinoAparte(a, regras, hoje);
    r.putIfAbsent(d?.indice ?? -1, () => []).add(a);
  }
  return r;
}

// ---------- Andamento do aparte no dia ----------

/// Animais já apartados hoje (id → índice da regra).
Map<int, int> apartadosHoje(String hoje) {
  final c = Db.registro('config', 'aparte_feitos_${Db.pid}');
  if (c == null || c['data'] != hoje) return {};
  final m = c['animais'];
  return {
    if (m is Map)
      for (final e in m.entries)
        if (_int(e.key) != null && _int(e.value) != null) _int(e.key)!: _int(e.value)!,
  };
}

/// Aparta o animal: muda o lote (se a regra tiver lote) e anota no andamento do dia.
Future<void> apartar(Reg animal, DestinoAparte? destino, String hoje) async {
  final id = _int(animal['id'])!;
  final lote = destino?.loteId;
  // Lote de outra fazenda (regra antiga): não muda.
  final loteDaqui = lote != null && _int(Db.registro('lotes', lote)?['propriedade_id']) == Db.pid;
  if (destino != null && lote != null && loteDaqui && _int(animal['lote_id']) != lote) {
    await Db.definirLote([id], lote);
  }
  final feitos = apartadosHoje(hoje)..[id] = destino?.indice ?? -1;
  await Db.salvarConfig('aparte_feitos_${Db.pid}', {
    'data': hoje,
    'animais': {for (final e in feitos.entries) '${e.key}': e.value},
  });
}

Future<void> zerarAparteDoDia(String hoje) => Db.salvarConfig('aparte_feitos_${Db.pid}', {'data': hoje, 'animais': <String, int>{}});
