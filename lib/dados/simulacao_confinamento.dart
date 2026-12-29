// Simulação do confinamento antes de comprar o gado: raça, categoria, preço do
// boi magro, dieta e meta viram custo da arroba, lucro por cabeça e
// rentabilidade ao mês. As simulações salvas são comparadas lado a lado e a
// escolhida vira um ciclo.
//
// Ficam em config/simulacoes_confinamento_<fazenda>, numa lista.
import 'confinamento.dart' show Resultado, rentabilidadeMensal;
import 'db.dart';
import 'proteinado.dart';

double? _num(Object? v) => v is num ? v.toDouble() : null;

const racasConfinamento = ['Nelore', 'Cruzado (Angus e europeus)'];
const categoriasConfinamento = ['Macho inteiro', 'Macho castrado', 'Novilha'];

/// Ponto de partida por raça e categoria.
class Referencia {
  const Referencia(this.gmd, this.rendimento, this.consumoPv);
  final double gmd, rendimento, consumoPv;
}

/// Macho inteiro (Nelore e Angus x Nelore) e novilha Nelore: experimentos de
/// confinamento da UFR (Mattos, 2019). Novilha cruzada: a diferença entre macho
/// e fêmea Nelore aplicada ao cruzado. Castrado: estimativa entre os dois.
Referencia referencia(String raca, String categoria) {
  final cruzado = raca == racasConfinamento[1];
  return switch (categoria) {
    'Novilha' => cruzado ? const Referencia(1.43, 51.7, 2.2) : const Referencia(1.35, 51.7, 2.2),
    'Macho castrado' => cruzado ? const Referencia(1.6, 53.5, 2.3) : const Referencia(1.5, 53.5, 2.2),
    _ => cruzado ? const Referencia(1.76, 55, 2.3) : const Referencia(1.63, 55, 2.3),
  };
}

/// Uma simulação e as contas dela, por cabeça que entra no cocho.
class SimulacaoConfinamento {
  const SimulacaoConfinamento({
    this.id,
    this.nome = '',
    required this.raca,
    required this.categoria,
    this.cabecas,
    required this.pesoEntrada,
    required this.precoMagro,
    this.magroPorArroba = true,
    this.outrosCustos = 0,
    this.sanidade = 0,
    this.formulaId,
    this.insumoId,
    this.precoDigitado,
    this.ms = 88,
    required this.consumoPv,
    this.custoFixoDia = 0,
    required this.gmd,
    this.metaPeso,
    this.metaDias,
    this.rendEntrada = 50,
    required this.rendSaida,
    required this.arroba,
    this.mortePct = 0,
  });

  factory SimulacaoConfinamento.deReg(Reg r) => SimulacaoConfinamento(
        id: _num(r['id'])?.toInt(),
        nome: '${r['nome'] ?? ''}',
        raca: '${r['raca'] ?? racasConfinamento.first}',
        categoria: '${r['categoria'] ?? categoriasConfinamento.first}',
        cabecas: _num(r['cabecas'])?.toInt(),
        pesoEntrada: _num(r['peso_entrada']) ?? 0,
        precoMagro: _num(r['preco_magro']) ?? 0,
        magroPorArroba: r['magro_por_arroba'] != false,
        outrosCustos: _num(r['outros_custos']) ?? 0,
        sanidade: _num(r['sanidade']) ?? 0,
        formulaId: _num(r['formula_id'])?.toInt(),
        insumoId: _num(r['insumo_id'])?.toInt(),
        precoDigitado: _num(r['preco_kg']),
        ms: _num(r['ms']) ?? 88,
        consumoPv: _num(r['consumo_pv']) ?? 0,
        custoFixoDia: _num(r['custo_fixo_dia']) ?? 0,
        gmd: _num(r['gmd']) ?? 0,
        metaPeso: _num(r['meta_peso']),
        metaDias: _num(r['meta_dias'])?.toInt(),
        rendEntrada: _num(r['rend_entrada']) ?? 50,
        rendSaida: _num(r['rend_saida']) ?? 0,
        arroba: _num(r['arroba']) ?? 0,
        mortePct: _num(r['morte_pct']) ?? 0,
      );

  final int? id, cabecas, formulaId, insumoId, metaDias;
  final String nome, raca, categoria;
  final bool magroPorArroba;
  final double pesoEntrada, precoMagro, outrosCustos, sanidade, ms, consumoPv, custoFixoDia, gmd, rendEntrada, rendSaida, arroba, mortePct;
  final double? precoDigitado, metaPeso;

  /// Guarda também o preço do quilo de agora: se a dieta for apagada, a conta continua.
  Reg paraReg() => {
        'nome': nome,
        'raca': raca,
        'categoria': categoria,
        'cabecas': cabecas,
        'peso_entrada': pesoEntrada,
        'preco_magro': precoMagro,
        'magro_por_arroba': magroPorArroba,
        'outros_custos': outrosCustos,
        'sanidade': sanidade,
        'formula_id': formulaId,
        'insumo_id': insumoId,
        'preco_kg': precoKg,
        'ms': ms,
        'consumo_pv': consumoPv,
        'custo_fixo_dia': custoFixoDia,
        'gmd': gmd,
        'meta_peso': metaPeso,
        'meta_dias': metaDias,
        'rend_entrada': rendEntrada,
        'rend_saida': rendSaida,
        'arroba': arroba,
        'morte_pct': mortePct,
      };

  /// Preço do quilo da dieta como vai ao cocho: o de hoje da fórmula ou do insumo.
  double? get precoKg {
    final f = formulaId == null ? null : Db.registro('formulas', formulaId);
    final i = insumoId == null ? null : Db.registro('insumos', insumoId);
    return (f == null ? precoKgInsumo(i) : CalculoFormula(f).precoKg) ?? precoDigitado;
  }

  String get dieta {
    final r = formulaId != null ? Db.registro('formulas', formulaId) : (insumoId != null ? Db.registro('insumos', insumoId) : null);
    return r == null ? 'Dieta com preço digitado' : '${r['nome'] ?? ''}';
  }

  int get dias {
    if (metaPeso != null && metaPeso! > pesoEntrada && gmd > 0) {
      // A folga evita um dia a mais por arredondamento (150 ÷ 1,5 = 100, não 101).
      return ((metaPeso! - pesoEntrada) / gmd - 1e-9).ceil();
    }
    return metaPeso == null ? metaDias ?? 0 : 0;
  }

  /// Tem o mínimo para fazer a conta?
  bool get completa =>
      pesoEntrada > 0 && precoMagro > 0 && gmd > 0 && dias > 0 && consumoPv > 0 && ms > 0 && ms <= 100 && rendEntrada > 0 && rendSaida > 0 &&
      arroba > 0 && mortePct >= 0 && mortePct < 100 && (precoKg ?? 0) > 0;

  double get pesoSaida => pesoEntrada + gmd * dias;
  double get arrobasEntrada => pesoEntrada * rendEntrada / 100 / 15;

  /// Boi magro posto na fazenda, sem os outros custos.
  double get valorMagro => magroPorArroba ? precoMagro * arrobasEntrada : precoMagro;

  /// Quilos de matéria seca por dia, sobre o peso médio do período.
  double get kgMsDia => consumoPv / 100 * (pesoEntrada + pesoSaida) / 2;
  double get kgCochoDia => kgMsDia / (ms / 100);
  double get diaria => kgCochoDia * (precoKg ?? 0) + custoFixoDia;

  double get _vivos => 1 - mortePct / 100;

  /// A conta do boi que chega ao abate, a mesma do ciclo.
  Resultado get boi => Resultado(
        dias: dias,
        peso: pesoSaida,
        gmd: gmd,
        custoCab: custoCocho,
        arrobasProduzidas: pesoSaida * rendSaida / 100 / 15 - arrobasEntrada,
        arrobasSaida: pesoSaida * rendSaida / 100 / 15,
        valorCompra: valorMagro + outrosCustos,
        arroba: arroba,
      );

  /// Trato, operacional e sanidade do período.
  double get custoCocho => diaria * dias + sanidade;

  double get investimento => valorMagro + outrosCustos + custoCocho;

  /// Receita por cabeça que entra: as que morrem gastam até o fim e não vendem.
  double get receita => boi.arrobasSaida * arroba * _vivos;
  double get lucro => receita - investimento;
  double? get lucroDoLote => cabecas == null ? null : lucro * cabecas!;

  /// Arroba de venda que empata a conta, já com as mortes.
  double get arrobaDeEmpate => investimento / (boi.arrobasSaida * _vivos);

  /// Ganho ao mês sobre todo o dinheiro posto (juros compostos).
  double? get rentabilidadeMes => rentabilidadeMensal(receita, investimento, dias);

  /// O máximo a pagar no boi magro para não perder dinheiro (por cabeça e por arroba).
  double get magroMaximo => receita - outrosCustos - custoCocho;
  double get magroMaximoArroba => magroMaximo / arrobasEntrada;

  /// Lucro por cabeça com a arroba de venda [pct]% diferente.
  double lucroComArroba(double pct) => receita * (1 + pct / 100) - investimento;

  /// Campos já preenchidos para o cadastro do ciclo.
  Reg paraCiclo() => {
        'nome': nome,
        'cabecas': cabecas,
        'peso_entrada': pesoEntrada,
        'valor_compra': double.parse((valorMagro + outrosCustos).toStringAsFixed(2)),
        'formula_id': formulaId,
        'insumo_id': insumoId,
        'ms': ms,
        'kg_cab_dia': double.parse(kgCochoDia.toStringAsFixed(1)),
        'gmd_previsto': gmd,
        'meta_peso': metaPeso,
        'meta_dias': metaPeso == null ? metaDias : null,
        'rend_entrada': rendEntrada,
        'rend_saida': rendSaida,
        'custo_fixo_dia': custoFixoDia,
        // O previsto fica no ciclo para comparar com o real.
        'simulado': {
          'dias': dias,
          'gmd': gmd,
          'peso': pesoSaida,
          'consumo_ms': kgMsDia,
          'diaria': diaria,
          'custo_cab': custoCocho,
          'arroba': arroba,
          'lucro': lucro,
          'rentabilidade': rentabilidadeMes,
        },
      };
}

String get _chave => 'simulacoes_confinamento_${Db.pid}';

/// Simulações salvas da fazenda, a de maior rentabilidade ao mês primeiro.
List<SimulacaoConfinamento> simulacoesConfinamento({bool porLucro = false}) {
  final lista = [
    for (final r in (Db.registro('config', _chave)?['lista'] as List?) ?? const [])
      SimulacaoConfinamento.deReg(Map<String, Object?>.from(r as Map)),
  ];
  double valor(SimulacaoConfinamento s) => !s.completa ? double.negativeInfinity : (porLucro ? s.lucro : s.rentabilidadeMes ?? -1);
  return lista..sort((a, b) => valor(b).compareTo(valor(a)));
}

/// Salva (nova, ou por cima da de mesmo id) e devolve o id.
Future<int> salvarSimulacao(SimulacaoConfinamento s) async {
  final id = s.id ?? DateTime.now().microsecondsSinceEpoch;
  await _gravar([
    for (final x in simulacoesConfinamento())
      if (x.id != id) {...x.paraReg(), 'id': x.id},
    {...s.paraReg(), 'id': id},
  ]);
  return id;
}

Future<void> apagarSimulacao(int id) => _gravar([
      for (final x in simulacoesConfinamento())
        if (x.id != id) {...x.paraReg(), 'id': x.id},
    ]);

Future<void> _gravar(List<Reg> lista) => Db.salvarConfig(_chave, {'lista': lista});
