// Água por pasto: quanto o gado de cada pasto bebe por dia e se o bebedouro dá conta.
// config 'agua_{fazenda}': {por_ua, cap_{piquete}, vaz_{piquete}}
//
// Um boi de 450 kg bebe perto de 40 litros por dia em clima ameno e, no calor, de
// 9 a 10% do peso ou mais (Embrapa, Água na Pecuária; Cultivar). O padrão é 50.
import 'db.dart';
import 'mapa.dart' show lotacaoPiquetes;

double? _num(Object? v) => v is num ? v.toDouble() : null;

const litrosPorUaPadrao = 50.0;

Reg _config() => Db.registro('config', 'agua_${Db.pid}') ?? const {};
double litrosPorUa() => _num(_config()['por_ua']) ?? litrosPorUaPadrao;

Future<void> mudarLitrosPorUa(double v) => Db.salvarConfig('agua_${Db.pid}', {..._config(), 'por_ua': v});
Future<void> salvarBebedouro(int piquete, {double? capacidade, double? vazao}) =>
    Db.salvarConfig('agua_${Db.pid}', {..._config(), 'cap_$piquete': capacidade, 'vaz_$piquete': vazao});

enum SituacaoAgua { semGado, semDados, falta, aperto, sobra }

class AguaDoPasto {
  AguaDoPasto(this.piquete, this.cabecas, this.precisa, this.capacidade, this.vazao);
  final Reg piquete;
  final int cabecas;

  /// Litros por dia que o gado bebe.
  final double precisa;

  /// Litros que cabem no bebedouro e na caixa, e litros por hora que entram.
  final double? capacidade, vazao;

  double? get entraPorDia => vazao == null ? null : vazao! * 24;

  /// Horas que a água guardada dura se parar de entrar.
  double? get horasGuardadas => capacidade == null || precisa <= 0 ? null : capacidade! / precisa * 24;

  SituacaoAgua get situacao => cabecas == 0
      ? SituacaoAgua.semGado
      : vazao == null && capacidade == null
          ? SituacaoAgua.semDados
          : vazao == null
              ? (capacidade! < precisa ? SituacaoAgua.aperto : SituacaoAgua.sobra)
              : entraPorDia! < precisa
                  ? SituacaoAgua.falta
                  : entraPorDia! < precisa * 1.2
                      ? SituacaoAgua.aperto
                      : SituacaoAgua.sobra;
}

/// Os pastos, os que faltam água primeiro.
List<AguaDoPasto> aguaPorPasto() {
  final c = _config(), porUa = litrosPorUa();
  const ordem = [SituacaoAgua.falta, SituacaoAgua.aperto, SituacaoAgua.semDados, SituacaoAgua.sobra, SituacaoAgua.semGado];
  return [
    for (final MapEntry(key: id, value: l) in lotacaoPiquetes().entries)
      AguaDoPasto(l.piquete, l.cabecas, l.ua * porUa, _num(c['cap_$id']), _num(c['vaz_$id'])),
  ]..sort((a, b) {
      final x = ordem.indexOf(a.situacao).compareTo(ordem.indexOf(b.situacao));
      return x != 0 ? x : b.precisa.compareTo(a.precisa);
    });
}
