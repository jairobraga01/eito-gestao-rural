// Cavalos e burros da fazenda (a tropa de serviço): cadastro, exames, vacinas,
// vermífugo e ferrageamento. Não entram no rebanho, na lotação nem no custo do gado.
//
// diario, tipo 'tropa':         {data, nome, especie, pelagem, nascimento, chip, obs, saiu_em, saiu_por, tem_foto}
// diario, tipo 'tropa_cuidado': {cavalo_id, cuidado, data, proxima, obs}
import 'db.dart';
import 'dia_a_dia.dart' show doDiario, salvarNoDiario;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';

const especiesTropa = ['Cavalo', 'Égua', 'Potro', 'Burro', 'Mula', 'Jumento'];
const exameAie = 'Exame de anemia (AIE)', exameMormo = 'Exame de mormo';

/// O cuidado e os dias sugeridos até o próximo (null: a data vem do laudo ou do
/// veterinário). São sugestões: a pessoa muda a data.
const cuidadosTropa = <String, int?>{
  'Ferrageamento': 45,
  'Casqueamento': 45,
  'Vermífugo': 90,
  'Vacina da raiva': 365,
  'Vacina da gripe (influenza)': 365,
  'Vacina do tétano e encefalomielite': 365,
  exameAie: null,
  exameMormo: null,
  'Dentista': 365,
  'Outro': null,
};

bool ehExame(String cuidado) => cuidado == exameAie || cuidado == exameMormo;

List<Reg> tropa({bool fora = false}) => [
      for (final c in doDiario('tropa'))
        if (_t(c['saiu_em']).isNotEmpty == fora) c,
    ]..sort((a, b) => _t(a['nome']).toLowerCase().compareTo(_t(b['nome']).toLowerCase()));

List<Reg> cuidadosDe(int cavaloId) => [
      for (final x in doDiario('tropa_cuidado'))
        if (_int(x['cavalo_id']) == cavaloId) x,
    ];

/// O último de cada cuidado que tem próxima data, do mais urgente para o mais folgado.
List<Reg> proximosDe(int cavaloId) {
  final vistos = <String>{};
  return [
    for (final x in cuidadosDe(cavaloId))
      // "Outro" pode ser qualquer coisa: separa pela observação.
      if (vistos.add(x['cuidado'] == 'Outro' ? 'Outro ${_t(x['obs']).trim().toLowerCase()}' : _t(x['cuidado'])) && _dia(x['proxima']).isNotEmpty) x,
  ]..sort((a, b) => _dia(a['proxima']).compareTo(_dia(b['proxima'])));
}

/// Vencidos e os que vencem em [dias] dias: (cavalo, cuidado).
List<(Reg, Reg)> avisosTropa(String hoje, {int dias = 7}) {
  final ate = Db.dataEtapa(hoje, dias);
  return [
    for (final c in tropa())
      for (final x in proximosDe(_int(c['id'])!))
        if (_dia(x['proxima']).compareTo(ate) <= 0) (c, x),
  ]..sort((a, b) => _dia(a.$2['proxima']).compareTo(_dia(b.$2['proxima'])));
}

Future<int> salvarCavalo(Reg v, {int? id}) => salvarNoDiario('tropa', v, id: id);

/// Lança o mesmo cuidado para um ou vários (o ferrador vem para todos).
Future<void> lancarCuidado(List<int> cavalos, Reg v) async {
  for (final id in cavalos) {
    await salvarNoDiario('tropa_cuidado', {...v, 'cavalo_id': id});
  }
}

/// Os cuidados ficam guardados sem aparecer: se ele voltar da lixeira, o histórico volta junto.
Future<void> apagarCavalo(int id) => Db.excluir('diario', id);
