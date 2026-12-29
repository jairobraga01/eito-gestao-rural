// Pasto com herbicida: os dias sem gado da bula (pastagens: dias_sem_gado).
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';

bool ehHerbicida(Object? tipo) => _t(tipo).startsWith('Herbicida');

class PastoFechado {
  PastoFechado(this.piquete, this.manejo, this.liberadoEm, this.cabecas);
  final Reg piquete, manejo;

  /// Primeiro dia em que o gado pode entrar.
  final String liberadoEm;

  /// Gado que está lá agora (não devia).
  final int cabecas;
}

/// Pastos ainda no prazo da bula em [data] (um por pasto: o que libera por último).
List<PastoFechado> pastosFechados(String data) {
  final r = <int, PastoFechado>{};
  for (final m in Db.registros('pastagens')) {
    final id = _int(m['piquete_id']), dias = _int(m['dias_sem_gado']) ?? 0, q = Db.registro('piquetes', id);
    if (!ehHerbicida(m['tipo']) || dias <= 0 || q == null || _int(q['propriedade_id']) != Db.pid || _dia(m['data']).isEmpty) continue;
    if (_dia(m['data']).compareTo(data) > 0) continue; // ainda não aplicou
    final livre = Db.dataEtapa(_dia(m['data']), dias);
    if (livre.compareTo(data) <= 0 || livre.compareTo(r[id]?.liberadoEm ?? '') <= 0) continue;
    final n = Db.registros('animais').where((a) => a['status'] == 'Ativo' && _int(a['piquete_id']) == id).length;
    r[id!] = PastoFechado(q, m, livre, n);
  }
  return r.values.toList()..sort((a, b) => a.liberadoEm.compareTo(b.liberadoEm));
}

/// Aviso para quem vai pôr gado no pasto, ou null.
String? avisoHerbicida(int? piquete, String data) {
  final p = pastosFechados(data).where((x) => _int(x.piquete['id']) == piquete).firstOrNull;
  if (p == null) return null;
  final l = p.liberadoEm;
  return '${_t(p.piquete['nome'])} recebeu herbicida. Pela bula informada, o gado só pode entrar em ${l.substring(8)}/${l.substring(5, 7)}/${l.substring(0, 4)}.';
}
