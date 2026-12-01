// Preparação para o PNIB (Plano Nacional de Identificação Individual de
// Bovinos e Búfalos): quem ainda está sem número oficial, em que ordem
// identificar (fêmeas primeiro, como no cronograma, e quem vai sair da
// fazenda) e a lista para mandar ao órgão de defesa ou à certificadora.
// O número oficial fica no campo SISBOV/PNIB do animal (animais.sisbov).
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

bool temNumeroOficial(Reg a) => _t(a['sisbov']).trim().isNotEmpty;

class SituacaoPnib {
  SituacaoPnib(this.ativos, this.identificados, this.semNumero, this.soEletronico);
  final int ativos;
  final int identificados;

  /// Sem número oficial, em ordem de prioridade (fêmeas, depois os mais velhos).
  final List<Reg> semNumero;

  /// Têm brinco eletrônico, mas sem número oficial lançado.
  final int soEletronico;

  double get percentual => ativos == 0 ? 0 : identificados / ativos;
  int get femeasSemNumero => semNumero.where((a) => a['sexo'] == 'F').length;
}

SituacaoPnib situacaoPnib({bool todasPropriedades = false}) {
  final ativos = [
    for (final a in Db.registros('animais'))
      if (a['status'] == 'Ativo' && (todasPropriedades || _int(a['propriedade_id']) == Db.pid)) a,
  ];
  final sem = ativos.where((a) => !temNumeroOficial(a)).toList()
    ..sort((x, y) {
      final fx = x['sexo'] == 'F' ? 0 : 1, fy = y['sexo'] == 'F' ? 0 : 1;
      if (fx != fy) return fx.compareTo(fy);
      final nx = _dia(x['nascimento']), ny = _dia(y['nascimento']);
      if (nx.isEmpty != ny.isEmpty) return nx.isEmpty ? 1 : -1;
      return nx.compareTo(ny);
    });
  final soEle = sem.where((a) => _t(a['rfid']).trim().isNotEmpty).length;
  return SituacaoPnib(ativos.length, ativos.length - sem.length, sem, soEle);
}

/// Grava o número oficial (confere se já não é de outro animal).
Future<void> gravarNumeroOficial(int animalId, String numero) async {
  final n = numero.replaceAll(RegExp(r'\s'), '');
  if (n.isEmpty) return;
  await Db.atualizar('animais', animalId, {'sisbov': n});
}

String _csv(Object? v) {
  final s = _t(v).replaceAll('"', '""');
  return s.contains(';') || s.contains('"') || s.contains('\n') ? '"$s"' : s;
}

/// Planilha (CSV com ;) do rebanho ativo com a identificação de cada animal.
String csvIdentificacao({bool todasPropriedades = false}) {
  final b = StringBuffer('numero_oficial;brinco;brinco_eletronico;sexo;nascimento;raca;categoria;mae_brinco;propriedade;uf\n');
  final animais = [
    for (final a in Db.registros('animais'))
      if (a['status'] == 'Ativo' && (todasPropriedades || _int(a['propriedade_id']) == Db.pid)) a,
  ]..sort((x, y) => _t(x['brinco']).compareTo(_t(y['brinco'])));
  for (final a in animais) {
    final p = Db.registro('propriedades', a['propriedade_id']);
    final mae = Db.registro('animais', a['mae_id']);
    b.writeln([
      a['sisbov'], a['brinco'], a['rfid'], a['sexo'], _dia(a['nascimento']), a['raca'], a['categoria'],
      mae?['brinco'], p?['nome'], p?['uf'],
    ].map(_csv).join(';'));
  }
  return b.toString();
}
