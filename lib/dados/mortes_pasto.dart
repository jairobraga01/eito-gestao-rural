// Mortes por pasto: onde o animal estava quando morreu (piquete_antes, guardado na saída).
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';

const semPasto = 'Sem pasto anotado';

class MortesNoPasto {
  MortesNoPasto(this.nome);
  final String nome;
  int mortes = 0;
  final causas = <String, int>{};

  String get causaPrincipal => (causas.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
}

/// Mortes do [ano] em cada pasto, do que perdeu mais para o que perdeu menos.
/// [causa] dá o nome da causa de uma saída.
List<MortesNoPasto> mortesPorPasto(int ano, String Function(Reg) causa) {
  final r = <String, MortesNoPasto>{};
  final saidas = {
    for (final s in Db.registros('saidas'))
      if (s['tipo'] == 'Morte' && _int(s['propriedade_id']) == Db.pid && _t(s['data']).startsWith('$ano')) _int(s['id']): s,
  };
  final contados = <int?, int>{};
  void somar(String nome, Reg s, int n) {
    final x = r.putIfAbsent(nome, () => MortesNoPasto(nome));
    x.mortes += n;
    x.causas[causa(s)] = (x.causas[causa(s)] ?? 0) + n;
  }

  for (final a in Db.registros('animais')) {
    final s = saidas[_int(a['saida_id'])];
    if (s == null) continue;
    contados[_int(s['id'])] = (contados[_int(s['id'])] ?? 0) + 1;
    final id = _int(a['piquete_antes']);
    final nome = _t(Db.registro('piquetes', id)?['nome']);
    somar(id == null ? semPasto : nome.isEmpty ? 'Pasto apagado' : nome, s, 1);
  }
  // Mortes lançadas só pela quantidade, sem dizer quais animais.
  for (final s in saidas.values) {
    final faltam = (_int(s['quantidade']) ?? 1) - (contados[_int(s['id'])] ?? 0);
    if (faltam > 0) somar(semPasto, s, faltam);
  }
  return r.values.toList()
    ..sort((a, b) {
      if ((a.nome == semPasto) != (b.nome == semPasto)) return a.nome == semPasto ? 1 : -1;
      return b.mortes.compareTo(a.mortes);
    });
}

/// O pasto que concentra as mortes: 3 ou mais, e pelo menos metade das que têm pasto.
MortesNoPasto? pastoComMaisMortes(List<MortesNoPasto> l) {
  final com = [for (final x in l) if (x.nome != semPasto) x];
  final total = com.fold(0, (s, x) => s + x.mortes);
  return com.length < 2 || com.first.mortes < 3 || com.first.mortes * 2 < total ? null : com.first;
}
