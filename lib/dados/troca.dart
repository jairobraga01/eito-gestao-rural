// Relação de troca: quantos bezerros (ou garrotes) o boi gordo compra.
// Boi gordo = peso de venda × rendimento ÷ 15 × preço da arroba (o da
// projeção de abate ou o primeiro vencimento da B3). O preço da reposição o
// dono informa; cada conta fica guardada para ver a tendência.
import 'db.dart';
import 'gestao.dart' show ajustesArroba;

double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';

Reg configTroca() => Db.registro('config', 'troca') ?? const {};

class ContaTroca {
  ContaTroca({required this.pesoBoi, required this.rendimento, required this.arroba, required this.precoReposicao});
  final double pesoBoi, rendimento, arroba, precoReposicao;
  double get arrobasBoi => pesoBoi * rendimento / 15;
  double get valorBoi => arrobasBoi * arroba;

  /// Quantos animais de reposição um boi gordo compra.
  double get relacao => precoReposicao <= 0 ? 0 : valorBoi / precoReposicao;
}

/// Valores iniciais da tela: peso alvo e rendimento da projeção de abate, arroba salva.
({double peso, double rendimento, double? arroba}) padroesTroca() {
  final (rend, arroba) = ajustesArroba();
  final alvo = _num(Db.registro('config', 'abate')?['alvo']) ?? 540;
  return (peso: alvo, rendimento: rend, arroba: arroba);
}

/// Histórico das contas salvas (mais recentes primeiro).
List<Reg> historicoTroca() {
  final l = configTroca()['historico'];
  return [
    if (l is List)
      for (final x in l)
        if (x is Map) Map<String, Object?>.from(x),
  ]..sort((a, b) => _t(b['data']).compareTo(_t(a['data'])));
}

Future<void> salvarTroca(String data, String tipo, ContaTroca c) async {
  final h = historicoTroca().where((x) => !(x['data'] == data && x['tipo'] == tipo)).toList()
    ..insert(0, {
      'data': data,
      'tipo': tipo,
      'arroba': c.arroba,
      'preco_reposicao': c.precoReposicao,
      'peso_boi': c.pesoBoi,
      'rendimento': c.rendimento,
      'relacao': double.parse(c.relacao.toStringAsFixed(3)),
    });
  await Db.salvarConfig('troca', {'historico': h.take(60).toList()});
}
