// De quem vale a pena comprar gado: junta as compras de cada vendedor e compara
// o ganho de peso, as mortes e o lucro dos animais que vieram dele.
import '../util/util.dart' show semAcento;
import 'db.dart';
import 'negocio.dart' show custoPorAnimal;
import 'resultado.dart' show vendaDoAnimal;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : '';

const semVendedor = 'Sem vendedor informado';

/// Com menos animais que isso, um caso só muda a conta.
const minimoParaComparar = 5;

class Vendedor {
  Vendedor(this.nome);
  final String nome;
  int compras = 0, cabecas = 0, animais = 0, mortos = 0, pesados = 0, vendidos = 0;
  double valor = 0, _gmd = 0, _lucro = 0;
  int _cabComValor = 0;
  String ultima = '';

  double? get precoCabeca => _cabComValor == 0 ? null : valor / _cabComValor;

  /// Ganho médio por dia (kg), da pesagem de entrada até a última.
  double? get gmd => pesados == 0 ? null : _gmd / pesados;
  double? get mortesPct => animais == 0 ? null : mortos * 100 / animais;

  /// Venda menos o custo do animal (compra e despesas), por cabeça vendida.
  double? get lucroCabeca => vendidos == 0 ? null : _lucro / vendidos;
  bool get poucos => animais < minimoParaComparar;
}

enum OrdemVendedor { lucro, gmd, mortes }

List<Vendedor> compararVendedores({OrdemVendedor ordem = OrdemVendedor.gmd, bool comLucro = true}) {
  final por = <String, Vendedor>{}, daEntrada = <int, Vendedor>{};
  final entradas = [
    for (final e in Db.registros('entradas'))
      if (e['tipo'] == 'Compra' && _int(e['propriedade_id']) == Db.pid && e['interna_de'] == null) e,
  ]..sort((a, b) => _dia(b['data']).compareTo(_dia(a['data'])));
  for (final e in entradas) {
    final nome = _t(e['origem']).trim();
    final chave = semAcento(nome).replaceAll(RegExp(r'\s+'), ' ');
    final v = por.putIfAbsent(chave, () => Vendedor(nome.isEmpty ? semVendedor : nome));
    final n = _int(e['quantidade']) ?? 0, total = _num(e['valor_total']);
    v.compras++;
    v.cabecas += n;
    if (total != null) {
      v.valor += total;
      v._cabComValor += n;
    }
    if (v.ultima.compareTo(_dia(e['data'])) < 0) v.ultima = _dia(e['data']);
    daEntrada[_int(e['id'])!] = v;
  }
  if (por.isEmpty) return const [];

  final pesos = <int?, List<Reg>>{};
  for (final p in Db.registros('pesagens')) {
    if (_num(p['peso']) != null && _dia(p['data']).isNotEmpty) pesos.putIfAbsent(_int(p['animal_id']), () => []).add(p);
  }
  final custos = comLucro ? custoPorAnimal() : const <int, double>{};
  for (final a in Db.registros('animais')) {
    final v = daEntrada[_int(a['entrada_id'])];
    if (v == null) continue;
    v.animais++;
    if (a['status'] == 'Morto') v.mortos++;
    final l = pesos[_int(a['id'])] ?? const <Reg>[];
    final entrada = l.where((p) => p['evento'] == 'Entrada').firstOrNull;
    if (entrada != null) {
      final ultimo = l.reduce((x, y) => _dia(y['data']).compareTo(_dia(x['data'])) > 0 ? y : x);
      final dias = DateTime.parse('${_dia(ultimo['data'])}T00:00:00Z').difference(DateTime.parse('${_dia(entrada['data'])}T00:00:00Z')).inDays;
      if (dias > 0) {
        v._gmd += (_num(ultimo['peso'])! - _num(entrada['peso'])!) / dias;
        v.pesados++;
      }
    }
    if (comLucro) {
      final venda = vendaDoAnimal(a, custos: custos);
      if (venda != null) {
        v.vendidos++;
        v._lucro += venda.receita - venda.custo;
      }
    }
  }

  // Quem tem poucos animais, ou nada medido, vai para o fim: não dá para comparar.
  double? medida(Vendedor v) => switch (ordem) {
        OrdemVendedor.lucro => v.lucroCabeca,
        OrdemVendedor.gmd => v.gmd,
        OrdemVendedor.mortes => v.mortesPct == null ? null : -v.mortesPct!,
      };
  int grupo(Vendedor v) => v.nome == semVendedor ? 3 : medida(v) == null ? 2 : v.poucos ? 1 : 0;
  return por.values.toList()
    ..sort((a, b) {
      final g = grupo(a).compareTo(grupo(b));
      if (g != 0) return g;
      final c = (medida(b) ?? 0).compareTo(medida(a) ?? 0);
      return c != 0 ? c : b.cabecas.compareTo(a.cabecas);
    });
}
