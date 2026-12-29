// Modo Confinamento, além do ciclo: avisos do Painel, ração que falta até a
// saída, simulado x real e comparação dos ciclos encerrados.
import 'confinamento.dart';
import 'db.dart';
import 'estoque.dart';
import 'proteinado.dart';

int? _int(Object? v) => v is num ? v.toInt() : null;
double? _num(Object? v) => v is num ? v.toDouble() : null;

int _diasEntre(String de, String ate) => DateTime.parse('${ate}T00:00:00Z').difference(DateTime.parse('${de}T00:00:00Z')).inDays;

// ---------- Avisos ----------

enum TipoAvisoCocho { leitura, fase, saida, pesagem }

class AvisoCocho {
  AvisoCocho(this.ciclo, this.tipo, this.texto);
  final Ciclo ciclo;
  final TipoAvisoCocho tipo;
  final String texto;
}

const diasSemPesar = 30;

String _nDias(int n) => '$n dia${n == 1 ? '' : 's'}';

/// O que cada ciclo aberto pede em [hoje].
List<AvisoCocho> avisosDoCiclo(Ciclo c, String hoje) {
  if (!c.aberto || c.entrada.isEmpty || c.entrada.compareTo(hoje) > 0 || c.cabecas == 0) return const [];
  final fase = c.proximaFase(hoje);
  final temMeta = (c.metaPeso ?? 0) > 0 || (c.metaDias ?? 0) > 0;
  final faltam = c.diasPrevistos(hoje) - c.diasDeCocho(hoje);
  final semPesar = c.loteId == null ? 0 : _diasEntre(c.pesagem?.$2 ?? c.entrada, hoje);
  return [
    if (c.leituraDoDia(hoje) == null) AvisoCocho(c, TipoAvisoCocho.leitura, 'Sem leitura de cocho hoje'),
    if (fase != null && fase.$2 <= 0) AvisoCocho(c, TipoAvisoCocho.fase, 'Hora de trocar para ${fase.$1.nome}'),
    if (temMeta && faltam <= 7)
      AvisoCocho(c, TipoAvisoCocho.saida, faltam <= 0 ? 'Chegou na meta de saída' : 'Saída em ${_nDias(faltam)}'),
    if (semPesar >= diasSemPesar) AvisoCocho(c, TipoAvisoCocho.pesagem, 'Sem pesar há ${_nDias(semPesar)}'),
  ];
}

List<AvisoCocho> avisosConfinamento(String hoje) => [for (final c in ciclos(soAbertos: true)) ...avisosDoCiclo(c, hoje)];

// ---------- Ração até a saída ----------

/// Um insumo (ou a ração pronta) que os ciclos abertos ainda vão usar.
class NecessidadeRacao {
  NecessidadeRacao(this.insumo, this.precisa, this.tem, this.kgDia);
  final Reg insumo;

  /// Quilos até a saída de todos os ciclos, o saldo e o gasto por dia de agora.
  final double precisa, tem, kgDia;

  String get nome => '${insumo['nome'] ?? ''}';
  double get falta => precisa > tem ? precisa - tem : 0;
  double? get custoDaFalta => precoKgInsumo(insumo) == null ? null : falta * precoKgInsumo(insumo)!;

  /// Dias que o estoque dura no gasto de agora; null se ele ainda não é usado.
  int? get dias => kgDia <= 0 ? null : (tem / kgDia).floor();
}

/// Quilos do ciclo até a saída prevista.
double kgAteASaida(Ciclo c, String hoje) => c.trechosAteASaida(hoje).fold<double>(0, (s, t) => s + t.kgCab * t.dias) * c.cabecas;

/// O que falta comprar para levar os ciclos abertos até a saída, pelo trato de
/// agora. A ração pronta no estoque é usada antes dos ingredientes da fórmula.
List<NecessidadeRacao> racaoAteASaida(String hoje) {
  final precisa = <int, double>{}, porDia = <int, double>{};
  final formulas = <int, (Reg, double, double)>{};
  void soma(Map<int, double> m, int? id, double v) {
    if (id != null) m[id] = (m[id] ?? 0) + v;
  }

  for (final c in ciclos(soAbertos: true)) {
    for (final (i, t) in c.trechosAteASaida(hoje).indexed) {
      final kgDia = t.kgCab * c.cabecas, kg = kgDia * t.dias;
      final agora = i == 0 ? kgDia : 0.0; // só o trecho de agora gasta hoje
      if (t.formula != null) {
        final id = _int(t.formula!['id'])!;
        final antes = formulas[id];
        formulas[id] = (t.formula!, (antes?.$2 ?? 0) + kg, (antes?.$3 ?? 0) + agora);
      } else {
        soma(precisa, _int(t.insumo?['id']), kg);
        soma(porDia, _int(t.insumo?['id']), agora);
      }
    }
  }
  for (final (f, kg, kgDia) in formulas.values) {
    final idPronta = _int(racaoPronta(f['id'])?['id']);
    final pronta = idPronta == null ? 0.0 : saldo(idPronta).clamp(0.0, kg).toDouble();
    final calc = CalculoFormula(f);
    if (calc.kgBatida <= 0) continue;
    for (final l in calc.linhas) {
      soma(precisa, _int(l.insumo?['id']), (kg - pronta) * l.kg / calc.kgBatida);
      soma(porDia, _int(l.insumo?['id']), kgDia * l.kg / calc.kgBatida);
    }
  }
  return [
    for (final e in precisa.entries)
      if (Db.registro('insumos', e.key) case final i?)
        NecessidadeRacao(i, e.value, saldo(e.key).clamp(0, double.infinity).toDouble(), porDia[e.key] ?? 0),
  ]..sort((a, b) => b.falta.compareTo(a.falta));
}

// ---------- Simulado x real ----------

class LinhaSimulado {
  LinhaSimulado(this.nome, this.previsto, this.real, {this.dinheiro = false, this.casas = 1, this.menorMelhor = false});
  final String nome;
  final double? previsto, real;
  final bool dinheiro, menorMelhor;
  final int casas;

  /// O real saiu melhor que o previsto? Null se empatou ou não dá para comparar.
  bool? get melhor {
    // Até 1% de diferença conta como igual.
    if (previsto == null || real == null || (previsto! - real!).abs() <= previsto!.abs() * 0.01) return null;
    return (real! > previsto!) != menorMelhor;
  }
}

/// O previsto na simulação ao lado do ciclo (a projeção, se ainda está aberto).
List<LinhaSimulado> simuladoXReal(Ciclo c, String hoje) {
  final s = c.reg['simulado'];
  if (s is! Map) return const [];
  final r = c.resultado(hoje, naSaida: true);
  return [
    LinhaSimulado('Dias de cocho', _num(s['dias']), r.dias.toDouble(), casas: 0, menorMelhor: true),
    LinhaSimulado('Ganho por dia (kg)', _num(s['gmd']), r.gmd, casas: 2),
    LinhaSimulado('Peso de saída (kg)', _num(s['peso']), r.peso, casas: 0),
    LinhaSimulado('Consumo de MS (kg/dia)', _num(s['consumo_ms']), c.consumoMS, menorMelhor: true),
    LinhaSimulado('Custo por dia', _num(s['diaria']), c.diaria, dinheiro: true, menorMelhor: true),
    LinhaSimulado('Custo do cocho', _num(s['custo_cab']), r.custoCab, dinheiro: true, menorMelhor: true),
    LinhaSimulado('Arroba de venda', _num(s['arroba']), r.arroba, dinheiro: true),
    LinhaSimulado('Lucro por cabeça', _num(s['lucro']), c.margemPorCabecaQueEntrou(r), dinheiro: true),
  ];
}

// ---------- Comparar ciclos encerrados ----------

enum ComparaCiclos { ciclo, curral, dieta, mes }

const _meses = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

class GrupoCiclos {
  GrupoCiclos(this.nome, this.itens);
  final String nome;
  final List<Ciclo> itens;

  int get cabecas => itens.fold(0, (s, c) => s + c.cabecasEntrada);

  /// Média pelas cabeças que entraram.
  double? _media(double? Function(Ciclo c, Resultado r) valor) {
    var soma = 0.0, n = 0;
    for (final c in itens) {
      final v = valor(c, c.resultado(c.fim('')));
      if (v == null || c.cabecasEntrada == 0) continue;
      soma += v * c.cabecasEntrada;
      n += c.cabecasEntrada;
    }
    return n == 0 ? null : soma / n;
  }

  double? get lucro => _media((c, r) => c.margemPorCabecaQueEntrou(r));
  double? get gmd => _media((c, r) => r.gmd);
  double? get dias => _media((c, r) => r.dias.toDouble());
  double? get custoArroba => _media((c, r) => r.custoArroba);
  double? get conversao => _media((c, r) => c.conversao(c.fim('')));
}

/// Ciclos encerrados com o valor do boi magro e a arroba de venda (sem eles não há lucro).
List<Ciclo> ciclosComparaveis() => [
      for (final c in ciclos())
        if (!c.aberto && c.valorCompra > 0 && c.arroba != null && c.entrada.isNotEmpty && c.reg['data_saida'] != null) c,
    ];

/// Junta os ciclos por curral, dieta ou mês de entrada, do maior lucro para o menor.
List<GrupoCiclos> compararCiclos(ComparaCiclos por) {
  final g = <String, GrupoCiclos>{};
  for (final c in ciclosComparaveis()) {
    final nome = switch (por) {
      ComparaCiclos.ciclo => c.nome,
      ComparaCiclos.curral => c.nome,
      ComparaCiclos.dieta => c.dieta,
      ComparaCiclos.mes => 'Entrada em ${_meses[int.parse(c.entrada.substring(5, 7)) - 1]}',
    };
    final chave = por == ComparaCiclos.ciclo ? '${c.id}' : nome.trim().toLowerCase();
    g.putIfAbsent(chave, () => GrupoCiclos(nome, [])).itens.add(c);
  }
  return g.values.toList()..sort((a, b) => (b.lucro ?? double.negativeInfinity).compareTo(a.lucro ?? double.negativeInfinity));
}
