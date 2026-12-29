// Ronda da água e do cocho: quem passou marca como estava, e o Eito avisa qual
// ponto está há dias sem ninguém olhar. Usa os pontos do mapa.
//
// diario, tipo 'ronda': {data, hora, ponto_id, estado, obs}
// pontos: ronda_dias (de quantos em quantos dias olhar; 0 = fora da ronda)
import 'db.dart';
import 'dia_a_dia.dart' show doDiario, salvarNoDiario;
import 'mapa.dart' show pontos;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';

const estadoCerto = 'Tudo certo', estadoPouco = 'Está acabando', estadoProblema = 'Com problema';

/// De quantos em quantos dias olhar, quando ninguém escolheu.
const rondaPadrao = {'Aguada': 3, 'Cocho': 3, 'Saleiro': 7};

int diasDaRonda(Reg ponto) => _int(ponto['ronda_dias']) ?? rondaPadrao[ponto['tipo']] ?? 0;

class PontoDaRonda {
  PontoDaRonda(this.ponto, this.ultima, this.dias);
  final Reg ponto;
  final Reg? ultima;

  /// Dias desde a última visita (null: nunca).
  final int? dias;

  int get limite => diasDaRonda(ponto);
  bool get atrasado => dias == null || dias! >= limite;
  bool get comProblema => ultima != null && ultima!['estado'] != estadoCerto;
}

/// Pontos que entram na ronda: os com problema, depois os há mais tempo sem visita.
List<PontoDaRonda> pontosDaRonda(String hoje) {
  final ultimas = <int?, Reg>{};
  for (final r in doDiario('ronda')) {
    ultimas.putIfAbsent(_int(r['ponto_id']), () => r); // vem do mais novo para o mais velho
  }
  return [
    for (final p in pontos())
      if (diasDaRonda(p) > 0)
        PontoDaRonda(p, ultimas[_int(p['id'])], ultimas[_int(p['id'])] == null
            ? null
            : DateTime.parse('${hoje}T00:00:00Z').difference(DateTime.parse('${_dia(ultimas[_int(p['id'])]!['data'])}T00:00:00Z')).inDays),
  ]..sort((a, b) {
      if (a.comProblema != b.comProblema) return a.comProblema ? -1 : 1;
      return ((b.dias ?? 9999) - b.limite).compareTo((a.dias ?? 9999) - a.limite);
    });
}

/// Atrasados, para a Fila do dia. Só depois da primeira ronda: quem não usa não é incomodado.
List<PontoDaRonda> rondaAtrasada(String hoje) =>
    doDiario('ronda').isEmpty ? const [] : [for (final p in pontosDaRonda(hoje)) if (p.atrasado) p];

/// Marca a visita. Com problema, abre também um conserto na Manutenção da fazenda.
Future<void> marcarRonda(Reg ponto, String estado, {required String data, required String hora, String? obs}) async {
  await salvarNoDiario('ronda', {'data': data, 'hora': hora, 'ponto_id': _int(ponto['id']), 'estado': estado, 'obs': obs});
  if (estado != estadoProblema) return;
  await salvarNoDiario('manutencao', {
    'data': data,
    'item': ponto['tipo'] == 'Aguada' ? 'Bebedouro' : 'Cocho',
    'descricao': '${_t(ponto['nome'])}: ${_t(obs).isEmpty ? 'visto com problema na ronda' : obs}',
    'prazo': data,
    'feito': false,
  });
}

Future<void> mudarDiasDaRonda(Reg ponto, int dias) => Db.atualizar('pontos', _int(ponto['id'])!, {'ronda_dias': dias});
