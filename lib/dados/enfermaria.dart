// Enfermaria do gado: o animal em tratamento, o remédio e a dose de cada dia.
// Dose dada vira um lançamento da Sanidade: conta a carência e sai do estoque.
//
// diario, tipo 'tratamento': {animal_id, data (primeira dose), doenca, produto,
//   dose, carencia, total (quantas doses), intervalo (dias entre elas),
//   aplicadas: [{data, grupo}], encerrado_em, resultado, obs}
import 'db.dart';
import 'dia_a_dia.dart' show salvarNoDiario;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

const intervalosDose = {1: 'Todo dia', 2: 'Dia sim, dia não', 3: 'A cada 3 dias', 7: 'Uma vez por semana'};
/// A morte se lança em Mortes: tira o animal do rebanho e do tratamento.
const resultadosTratamento = ['Sarou', 'Parou o tratamento', 'Trocou o remédio'];

class Tratamento {
  Tratamento(this.reg, this.animal);
  final Reg reg, animal;

  int get id => _int(reg['id'])!;
  int get total => _int(reg['total']) ?? 1;
  List<Reg> get aplicadas => [
        for (final x in (reg['aplicadas'] as List?) ?? const [])
          if (x is Map) Map<String, Object?>.from(x),
      ]..sort((a, b) => _t(a['data']).compareTo(_t(b['data'])));
  bool get encerrado => _t(reg['encerrado_em']).isNotEmpty;
  bool get dosesFeitas => aplicadas.length >= total;

  /// Dia da próxima dose, ou null quando acabaram ou o tratamento foi encerrado.
  String? get proxima {
    if (encerrado || dosesFeitas) return null;
    final l = aplicadas;
    return l.isEmpty ? _dia(reg['data']) : Db.dataEtapa(_t(l.last['data']), _int(reg['intervalo']) ?? 1);
  }

  bool paraHoje(String hoje) => proxima != null && proxima!.compareTo(hoje) <= 0;
  bool atrasada(String hoje) => proxima != null && proxima!.compareTo(hoje) < 0;
}

/// Tratamentos dos animais desta fazenda. Abertos: só de quem está no rebanho.
List<Tratamento> tratamentos({bool encerrados = false}) {
  final r = <Tratamento>[];
  for (final t in Db.registros('diario')) {
    if (t['tipo'] != 'tratamento') continue;
    final a = Db.registro('animais', t['animal_id']);
    // Vale a fazenda onde o animal está agora: se ele mudar, o tratamento vai junto.
    if (a == null || _int(a['propriedade_id']) != Db.pid) continue;
    final x = Tratamento(t, a);
    if ((x.encerrado || a['status'] != 'Ativo') == encerrados) r.add(x);
  }
  if (encerrados) return r..sort((a, b) => _dia(b.reg['data']).compareTo(_dia(a.reg['data'])));
  // A dose mais atrasada primeiro; quem já tomou todas espera a decisão no fim.
  return r..sort((a, b) => (a.proxima ?? '9999').compareTo(b.proxima ?? '9999'));
}

List<Tratamento> dosesDeHoje(String hoje) => [for (final t in tratamentos()) if (t.paraHoje(hoje)) t];

/// Tomaram todas as doses e ninguém disse se sarou.
List<Tratamento> esperandoResultado() => [for (final t in tratamentos()) if (t.dosesFeitas) t];

Future<int> salvarTratamento(Reg v, {int? id}) => salvarNoDiario('tratamento', v, id: id);

/// Dá a dose: lança na Sanidade (carência e estoque) e anota no tratamento.
Future<void> darDose(Tratamento t, String data) async {
  if (!Db.podeGravar('sanidade') || !Db.podeGravar('diario')) return;
  // Toque duplo ou dois aparelhos: uma dose por dia.
  final atual = Db.registro('diario', t.id);
  if (atual == null || Tratamento(atual, t.animal).aplicadas.any((x) => x['data'] == data)) return;
  final grupo = await Db.lancarSanidade([_int(t.animal['id'])!], {
    'data': data,
    'tipo': 'Tratamento',
    'produto': t.reg['produto'],
    'dose': t.reg['dose'],
    'carencia': _int(t.reg['carencia']),
    'obs': 'Enfermaria: ${_t(t.reg['doenca'])}',
  });
  await Db.lista('diario', t.id, 'aplicadas', {'data': data, 'grupo': grupo});
}

/// Desfaz a dose nos dois lugares. false: outra pessoa lançou e o papel não deixa apagar.
Future<bool> desfazerDose(Tratamento t, Reg dose) async {
  final grupo = _t(dose['grupo']);
  await Db.excluirGrupoSanidade(grupo);
  if (Db.registros('sanidade').any((s) => _t(s['grupo']) == grupo)) return false;
  await Db.lista('diario', t.id, 'aplicadas', dose, tirar: true);
  return true;
}

Future<void> encerrarTratamento(int id, String data, String resultado) =>
    Db.atualizar('diario', id, {'encerrado_em': data, 'resultado': resultado});

Future<void> reabrirTratamento(int id) => Db.atualizar('diario', id, {'encerrado_em': null, 'resultado': null});
