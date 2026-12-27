// Vacinação obrigatória: a campanha nacional de vacinação contra a brucelose
// (Portaria MAPA nº 1.633/2026) — fêmeas bovinas e bubalinas de 3 a 8 meses,
// vacinação de janeiro a junho (comprovação até 10 de julho) e de julho a
// dezembro (comprovação até 10 de janeiro). Estados com campanha própria
// podem ter outro prazo de comprovação: ele fica ajustável em
// config/sanidade_oficial, junto com a raiva e o calendário da declaração
// de rebanho do estado.
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _dois(int n) => n.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year}-${_dois(d.month)}-${_dois(d.day)}';

int _dias(String de, String ate) {
  final a = DateTime.parse(de.substring(0, 10)), b = DateTime.parse(ate.substring(0, 10));
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// Data em que o animal nascido em [nascimento] completa [meses] meses.
String completaMeses(String nascimento, int meses) {
  final n = DateTime.parse(nascimento);
  // Sem transbordar no fim do mês (30/06 + 8 meses = 28/02, não 02/03).
  final ultimo = DateTime(n.year, n.month + meses + 1, 0).day;
  return _iso(DateTime(n.year, n.month + meses, n.day > ultimo ? ultimo : n.day));
}

/// Produto de vacina contra brucelose (B19, RB51 ou o item "Brucelose").
bool ehVacinaBrucelose(Object? produto) =>
    RegExp(r'brucel|b-?19|rb-?51', caseSensitive: false).hasMatch(_t(produto));

Reg configSanidadeOficial() => Db.registro('config', 'sanidade_oficial') ?? const {};

Future<void> salvarConfigSanidadeOficial(Reg v) =>
    Db.salvarConfig('sanidade_oficial', {
      for (final e in configSanidadeOficial().entries)
        if (e.key != 'id') e.key: e.value,
      ...v,
    });

class Semestre {
  Semestre(this.ano, this.numero);
  final int ano, numero;
  String get chave => '$ano-$numero';
  String get inicio => numero == 1 ? '$ano-01-01' : '$ano-07-01';
  String get fimVacinacao => numero == 1 ? '$ano-06-30' : '$ano-12-31';

  /// Prazo nacional de comprovação (ou o do estado, se ajustado: dia e mês).
  String get prazoComprovacao {
    final c = configSanidadeOficial()['comprovacao_${numero == 1 ? 1 : 2}'];
    final s = _t(c);
    if (RegExp(r'^\d\d-\d\d$').hasMatch(s)) return numero == 1 ? '$ano-$s' : '${ano + 1}-$s';
    return numero == 1 ? '$ano-07-10' : '${ano + 1}-01-10';
  }

  String get nome => '${numero == 1 ? '1º' : '2º'} semestre de $ano';
  Semestre get anterior => numero == 1 ? Semestre(ano - 1, 2) : Semestre(ano, 1);
}

Semestre semestreDe(String data) {
  final d = DateTime.parse(data);
  return Semestre(d.year, d.month <= 6 ? 1 : 2);
}

class SituacaoBrucelose {
  SituacaoBrucelose(this.semestre);
  final Semestre semestre;

  /// Fêmeas entre 3 e 8 meses hoje, ainda sem a vacina.
  final pendentes = <(Reg animal, String saiDaIdade)>[];

  /// Fêmeas que entram na idade até o fim do semestre (programar a vacinação).
  final vaoEntrar = <(Reg animal, String entraNaIdade)>[];

  /// Vacinadas no semestre (precisam de comprovação no órgão do estado).
  final vacinadas = <(Reg animal, String data)>[];

  /// Fêmeas que passaram dos 8 meses sem a vacina registrada (neste semestre).
  final perderam = <Reg>[];

  bool comprovado = false;
}

/// Situação da campanha no semestre de [hoje].
SituacaoBrucelose situacaoBrucelose(String hoje) {
  final sem = semestreDe(hoje);
  final r = SituacaoBrucelose(sem)..comprovado = configSanidadeOficial()['comprovado_${sem.chave}'] == true;
  final vacinas = <int, String>{};
  for (final s in Db.registros('sanidade')) {
    if (!ehVacinaBrucelose(s['produto'])) continue;
    final id = _int(s['animal_id']);
    if (id == null) continue;
    final d = _dia(s['data']);
    if ((vacinas[id] ?? '').compareTo(d) < 0) vacinas[id] = d;
  }
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid || a['status'] != 'Ativo' || a['sexo'] != 'F') continue;
    final nasc = _dia(a['nascimento']);
    if (nasc.length != 10) continue;
    final id = _int(a['id'])!;
    final entra = completaMeses(nasc, 3), sai = completaMeses(nasc, 8);
    final vac = vacinas[id];
    if (vac != null) {
      if (vac.compareTo(sem.inicio) >= 0) r.vacinadas.add((a, vac));
      continue;
    }
    if (entra.compareTo(hoje) <= 0 && sai.compareTo(hoje) > 0) {
      r.pendentes.add((a, sai));
    } else if (entra.compareTo(hoje) > 0 && entra.compareTo(sem.fimVacinacao) <= 0) {
      r.vaoEntrar.add((a, entra));
    } else if (sai.compareTo(hoje) <= 0 && sai.compareTo(sem.inicio) >= 0) {
      r.perderam.add(a);
    }
  }
  r.pendentes.sort((x, y) => x.$2.compareTo(y.$2));
  r.vaoEntrar.sort((x, y) => x.$2.compareTo(y.$2));
  return r;
}

Future<void> marcarComprovado(Semestre s, bool v) =>
    salvarConfigSanidadeOficial({'comprovado_${s.chave}': v, if (v) 'comprovado_em_${s.chave}': _iso(DateTime.now())});

/// Raiva: se é obrigatória na UF (o dono marca; em Goiás deixou de ser).
bool? raivaObrigatoria(String? uf) {
  final c = configSanidadeOficial()['raiva_obrigatoria'];
  if (c is bool) return c;
  if (uf == 'GO') return false;
  return null; // não sabemos: confira com o órgão do estado
}

/// Datas da declaração de rebanho do estado (o dono cadastra: yyyy-mm-dd).
List<String> datasDeclaracao() => [
      for (final d in (configSanidadeOficial()['declaracao'] as List?) ?? const [])
        if (_dia(d).length == 10) _dia(d),
    ]..sort();

/// Avisos para a Fila do dia: bezerras para vacinar, saindo da idade e prazo de comprovação.
List<(String chave, String titulo, String detalhe, bool atrasado)> avisosSanidadeOficial(String hoje) {
  final r = <(String, String, String, bool)>[];
  final s = situacaoBrucelose(hoje);
  if (s.pendentes.isNotEmpty) {
    final logo = s.pendentes.where((p) => _dias(hoje, p.$2) <= 15).length;
    r.add((
      'bruc_${s.semestre.chave}_$hoje',
      'Brucelose · ${s.pendentes.length} ${s.pendentes.length == 1 ? 'bezerra' : 'bezerras'} de 3 a 8 meses',
      'Vacinar até ${_br(s.semestre.fimVacinacao)} (veterinário cadastrado)'
          '${logo > 0 ? ' · $logo saem da idade em até 15 dias' : ''}'
          ' · ${s.pendentes.map((p) => _t(p.$1['brinco'])).join(', ')}',
      logo > 0,
    ));
  }
  // Comprovação do semestre anterior (e do atual, perto do prazo).
  for (final sem in [s.semestre.anterior, s.semestre]) {
    final prazo = sem.prazoComprovacao;
    final faltam = _dias(hoje, prazo);
    if (faltam < 0 || faltam > 20) continue;
    if (configSanidadeOficial()['comprovado_${sem.chave}'] == true) continue;
    final vac = situacaoBruceloseVacinadasNo(sem);
    if (vac == 0) continue;
    r.add(('bruc_comp_${sem.chave}', 'Comprovar a vacinação da brucelose',
        '$vac vacinada(s) no ${sem.nome} · prazo ${_br(prazo)}', faltam <= 5));
  }
  for (final d in datasDeclaracao()) {
    final faltam = _dias(hoje, d);
    if (faltam >= 0 && faltam <= 15) {
      r.add(('decl_$d', 'Declaração de rebanho', 'Prazo ${_br(d)} no órgão de defesa do estado', faltam <= 3));
    }
  }
  return r;
}

int situacaoBruceloseVacinadasNo(Semestre sem) {
  final ids = {
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == Db.pid) _int(a['id']),
  };
  final vistos = <int>{};
  for (final s in Db.registros('sanidade')) {
    final d = _dia(s['data']);
    final id = _int(s['animal_id']);
    if (id == null || !ids.contains(id) || !ehVacinaBrucelose(s['produto'])) continue;
    if (d.compareTo(sem.inicio) >= 0 && d.compareTo(sem.fimVacinacao) <= 0) vistos.add(id);
  }
  return vistos.length;
}

String _br(String iso) => iso.length < 10 ? iso : '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
