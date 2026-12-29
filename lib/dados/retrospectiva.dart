// Retrospectiva: os números bons do ano para mandar no WhatsApp.
import 'db.dart';
import 'dia_a_dia.dart' show compararAnos;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

class NumeroDoAno {
  const NumeroDoAno(this.chave, this.valor, this.texto, {this.dinheiro = false});
  final String chave, texto;
  final double valor;
  final bool dinheiro;
}

/// Só o que tem número; mortes ficam fora (é para mostrar aos outros). O dinheiro
/// vem marcado para a pessoa escolher se mostra.
List<NumeroDoAno> retrospectiva(int ano, {String? hoje}) {
  final linhas = compararAnos(ano, hoje: hoje);
  double de(String rotulo) => linhas.firstWhere((l) => l.rotulo == rotulo).atual;
  final daqui = {
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == Db.pid) _int(a['id']),
  };
  final pesagens = Db.registros('pesagens').where((p) => daqui.contains(_int(p['animal_id'])) && '${p['data']}'.startsWith('$ano')).length;
  return [
    NumeroDoAno('nascimentos', de('Nascimentos'), 'bezerros nascidos'),
    NumeroDoAno('vendidos', de('Vendidos'), 'cabeças vendidas'),
    NumeroDoAno('comprados', de('Comprados'), 'cabeças compradas'),
    NumeroDoAno('pesagens', pesagens.toDouble(), 'pesagens feitas'),
    NumeroDoAno('doses', de('Vacinas e remédios aplicados'), 'vacinas e remédios'),
    NumeroDoAno('chuva', de('Chuva'), 'mm de chuva'),
    NumeroDoAno('receita', de('Dinheiro das vendas'), 'em gado vendido', dinheiro: true),
  ].where((n) => n.valor > 0).toList();
}

/// Até meados de fevereiro a retrospectiva é a do ano que passou.
int anoDaRetrospectiva(DateTime hoje) => hoje.month <= 2 ? hoje.year - 1 : hoje.year;
