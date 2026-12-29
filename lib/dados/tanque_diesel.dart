// Tanque de diesel da fazenda: entra o que se compra, sai o que as máquinas
// abastecem no tanque, e a medida da régua acerta a conta e mostra a diferença.
//
// diario, tipo 'diesel': {movimento ('compra' | 'medida'), data, litros, valor, fornecedor, obs, custo_id}
// manutencoes (Abastecimento): do_tanque true, com os litros e sem valor: o
//   custo já entrou na compra do diesel.
// config 'tanque_{fazenda}': {capacidade, minimo}
import 'db.dart';
import 'dia_a_dia.dart' show doDiario, salvarNoDiario;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _n(Object? v) => v is num ? v.toDouble() : 0;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';

class MovimentoTanque {
  MovimentoTanque(this.reg, this.tipo, this.litros, {this.maquina});
  final Reg reg;

  /// 'compra', 'uso' ou 'medida'.
  final String tipo;
  final double litros;
  final Reg? maquina;

  /// Quanto ficou no tanque depois dele e, na medida, a diferença para a conta
  /// (null na primeira, que só dá a partida).
  double saldo = 0;
  double? diferenca;

  String get data => _dia(reg['data']);
}

Reg ajustesTanque() => Db.registro('config', 'tanque_${Db.pid}') ?? const {};
Future<void> salvarAjustesTanque({double? capacidade, double? minimo}) =>
    Db.salvarConfig('tanque_${Db.pid}', {'capacidade': capacidade, 'minimo': minimo});

/// Já tem compra ou medida lançada?
bool get tanqueEmUso => doDiario('diesel').isNotEmpty;

/// Tudo do tanque, do mais antigo para o mais novo, com o saldo depois de cada um.
List<MovimentoTanque> movimentosTanque() {
  final l = <MovimentoTanque>[
    for (final r in doDiario('diesel')) MovimentoTanque(r, r['movimento'] == 'medida' ? 'medida' : 'compra', _n(r['litros'])),
    for (final m in Db.registros('manutencoes'))
      if (m['do_tanque'] == true && _int(m['propriedade_id']) == Db.pid)
        MovimentoTanque(m, 'uso', _n(m['litros']), maquina: Db.registro('maquinas', m['maquina_id'])),
  ]..sort((a, b) {
      final c = a.data.compareTo(b.data);
      return c != 0 ? c : (_int(a.reg['id']) ?? 0).compareTo(_int(b.reg['id']) ?? 0); // o id segue a ordem de lançamento
    });
  var saldo = 0.0, primeiro = true;
  for (final m in l) {
    if (m.tipo == 'medida') {
      if (!primeiro) m.diferenca = m.litros - saldo;
      saldo = m.litros;
    } else {
      saldo += m.tipo == 'compra' ? m.litros : -m.litros;
    }
    m.saldo = saldo;
    primeiro = false;
  }
  return l;
}

double saldoTanque() => movimentosTanque().lastOrNull?.saldo ?? 0;

/// Avisa quando fica no mínimo escolhido ou, sem ele, em 15% do tanque.
bool tanqueBaixo(double saldo) {
  if (!tanqueEmUso) return false;
  final a = ajustesTanque();
  final minimo = a['minimo'] is num ? _n(a['minimo']) : _n(a['capacidade']) * 0.15;
  return saldo <= minimo;
}

/// Última compra com valor até [data]: preço do litro e a data.
(double, String)? precoDoLitro({String? ate}) {
  for (final r in doDiario('diesel')) {
    if (r['movimento'] == 'medida' || _n(r['valor']) <= 0 || _n(r['litros']) <= 0) continue;
    if (ate != null && _dia(r['data']).compareTo(ate) > 0) continue;
    return (_n(r['valor']) / _n(r['litros']), _dia(r['data']));
  }
  return null;
}

/// Litros que cada máquina tirou do tanque no ano, da que mais gastou para a que menos.
List<(String, double)> litrosPorMaquina(int ano) {
  final r = <String, double>{};
  for (final m in movimentosTanque()) {
    if (m.tipo != 'uso' || !m.data.startsWith('$ano')) continue;
    final nome = m.maquina == null ? 'Máquina apagada' : _t(m.maquina!['nome']);
    r[nome] = (r[nome] ?? 0) + m.litros;
  }
  return [for (final e in r.entries) (e.key, e.value)]..sort((a, b) => b.$2.compareTo(a.$2));
}

Future<int?> _custo(double? valor, String data, double litros) async => valor == null || valor <= 0 || !Db.podeGravar('custos')
    ? null
    : Db.inserir('custos', {
        'pagamento': true,
        'propriedade_id': Db.pid,
        'categoria': 'Combustível e máquinas',
        'descricao': 'Diesel para o tanque · ${litros.round()} litros',
        'valor': valor,
        'data': data,
      });

Future<void> comprarDiesel({required String data, required double litros, double? valor, String? fornecedor}) async {
  await salvarNoDiario('diesel', {
    'movimento': 'compra',
    'data': data,
    'litros': litros,
    'valor': valor,
    'fornecedor': fornecedor,
    'custo_id': await _custo(valor, data, litros),
  });
}

/// Compra lançada pelo peão, sem valor: o dono ou o gerente completa.
Future<void> porValorNaCompra(Reg r, double valor) async {
  if (r['custo_id'] != null) return;
  final custo = await _custo(valor, _dia(r['data']), _n(r['litros']));
  await Db.atualizar('diario', _int(r['id'])!, {'valor': valor, 'custo_id': custo});
}

Future<void> medirTanque({required String data, required double litros}) =>
    salvarNoDiario('diesel', {'movimento': 'medida', 'data': data, 'litros': litros});

/// Apaga a compra ou a medida; o custo da compra sai junto.
Future<void> apagarDiesel(Reg r) async {
  final c = _int(r['custo_id']);
  if (c != null && Db.registro('custos', c) != null && Db.podeGravar('custos')) await Db.excluir('custos', c);
  await Db.excluir('diario', _int(r['id'])!);
}
