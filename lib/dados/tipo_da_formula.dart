// A que ração do mercado corresponde uma fórmula da fazenda, pela proteína
// da receita e pelo consumo por cabeça.
import 'db.dart';
import 'formular_racao.dart';
import 'proteinado.dart';
import 'racoes_mercado.dart';
import '../util/util.dart' show semAcento;

/// Escolha guardada em `racao` quando o usuário não quer nenhum tipo.
const semTipoDeRacao = 'Nenhum';

/// Nomes de todos os tipos, sem repetir os que servem para corte e recria.
final nomesDasRacoes = <String>{for (final l in racoesMercado.values) for (final m in l) m.nome}.toList();

/// Proteína do insumo (%), como se pesa. Aceita o nome curto que se usa na
/// fazenda ("Sal", "Soja"). Null quando o app não conhece.
double? _proteinaDoInsumo(String nome) {
  final i = ingredienteDoInsumo(nome);
  if (i != null) return i.ms * i.pb / 100;
  final n = semAcento(nome).trim();
  if (n == 'soja') return _proteinaDoInsumo('Farelo de soja');
  if (n == 'algodao') return _proteinaDoInsumo('Farelo de algodão');
  // Sais, minerais e aditivos não têm proteína.
  return RegExp(r'\b(sal|mineral|calcario|fosfato|enxofre|monensina|aditivo|bicarbonato|cloreto)\b').hasMatch(n) ? 0 : null;
}

/// Proteína da mistura (%), pela composição média; não conta a do núcleo.
/// Null quando mais de 5% da batida é ingrediente que o app não conhece.
double? proteinaDaFormula(Reg f) {
  final c = CalculoFormula(f);
  if (c.kgBatida <= 0) return null;
  var pb = 0.0, fora = 0.0;
  for (final l in c.linhas) {
    final p = _proteinaDoInsumo(l.nome);
    p == null ? fora += l.kg : pb += l.kg * p / 100;
  }
  return fora > c.kgBatida * 0.05 ? null : pb / c.kgBatida * 100;
}

/// Fórmulas do atalho que ficaram sem tipo, com o motivo: nunca somem da tela.
List<(Reg, String)> formulasSemTipo(TipoRacao tipo) => [
      for (final f in formulas())
        if (racaoDaFormula(f) == null && _doAtalho(f, tipo)) (f, _motivo(f)),
    ];

/// Quantas fórmulas da fazenda aparecem dentro do atalho.
int quantasNoAtalho(TipoRacao tipo) =>
    racoesMercado[tipo]!.fold(0, (s, m) => s + formulasDaRacao(m).length) + formulasSemTipo(tipo).length;

bool _doAtalho(Reg f, TipoRacao tipo) => switch (tipoFormula(f)) {
      'Ração creep' => tipo == TipoRacao.creep,
      'Ração leite' => tipo == TipoRacao.leite,
      _ => tipo.porGanho,
    };

String _motivo(Reg f) {
  if (f['racao'] == semTipoDeRacao) return 'você escolheu nenhum';
  final c = CalculoFormula(f);
  if (c.kgBatida <= 0) return 'sem ingredientes';
  final estranhos = [for (final l in c.linhas) if (_proteinaDoInsumo(l.nome) == null) l.nome];
  if (proteinaDaFormula(f) == null) return 'o app não conhece ${estranhos.join(', ')}';
  if (c.gramasDia <= 0) return 'falta o consumo por cabeça';
  return 'proteína e consumo diferentes dos tipos';
}

/// Energia (NDT, % da matéria seca) da mistura. Null quando falta conhecer algum ingrediente.
double? ndtDaFormula(Reg f) {
  if (proteinaDaFormula(f) == null) return null;
  var ndt = 0.0, ms = 0.0;
  for (final l in CalculoFormula(f).linhas) {
    final i = ingredienteDoInsumo(l.nome);
    if (i == null && _proteinaDoInsumo(l.nome) != 0) return null;
    final seco = l.kg * (i?.ms ?? 98) / 100;
    ms += seco;
    ndt += seco * (i?.ndt ?? 0);
  }
  return ms <= 0 ? null : ndt / ms;
}

/// Quanto da batida (%) é este ingrediente.
double parteDaFormula(Reg f, Ingrediente ing) {
  final c = CalculoFormula(f);
  final kg = c.linhas.where((l) => identical(ingredienteDoInsumo(l.nome), ing)).fold<double>(0, (s, l) => s + l.kg);
  return c.kgBatida <= 0 ? 0 : kg / c.kgBatida * 100;
}

/// Atalho da fórmula, para a cor e o desenho.
TipoRacao atalhoDaFormula(Reg f) {
  final t = tipoFormula(f);
  if (t == 'Ração creep') return TipoRacao.creep;
  if (t == 'Ração leite') return TipoRacao.leite;
  final r = racaoDaFormula(f);
  for (final e in racoesMercado.entries) {
    if (e.value.any((m) => m.nome == r)) return e.key;
  }
  return TipoRacao.corte;
}

/// Tipo do mercado da fórmula, com as faixas dele.
RacaoMercado? mercadoDaFormula(Reg f) {
  final r = racaoDaFormula(f);
  return racoesMercado.values.expand((l) => l).where((m) => m.nome == r).firstOrNull;
}

/// Sal branco na mistura (%).
double _sal(Reg f) => parteDaFormula(f, salBranco);

/// Tipo que o app deduz da receita, ou null quando nenhum serve.
String? tipoDeduzido(Reg f) {
  final pb = proteinaDaFormula(f);
  final g = CalculoFormula(f).gramasDia;
  if (pb == null || g <= 0) return null;
  switch (tipoFormula(f)) {
    case 'Ração creep':
      // Creep é uma fase só: entra sempre, e a tela avisa o que está fora.
      return _sal(f) >= 5 ? 'Creep de baixo consumo' : 'Creep 18%';
    case 'Ração leite':
      if (pb < 15 || pb > 29) return null;
      return pb < 19.5 ? 'Lactação 18%' : (pb < 23 ? 'Lactação 22%' : 'Lactação 24%');
    case 'Alto consumo' || 'Médio consumo' || 'Baixo consumo':
      if (g <= 600) return pb < 18 || pb > 48 ? null : (pb >= 30 ? 'Proteinado da seca' : 'Proteinado das águas');
      if (g <= 1500) return pb < 14 || pb > 35 ? null : (pb >= 23 ? 'Proteico-energético da seca' : 'Proteico-energético das águas');
      if (pb < 14 || pb > 26) return null;
      if (g > 5500) return pb <= 19 ? 'Terminação intensiva a pasto (TIP)' : null;
      return pb >= 19.5 ? 'Recria intensiva a pasto (RIP)' : 'Semiconfinamento';
  }
  return null;
}

/// Tipo da fórmula: o escolhido pelo usuário ou o deduzido.
String? racaoDaFormula(Reg f) {
  final r = f['racao'];
  if (r == semTipoDeRacao) return null;
  return r is String && nomesDasRacoes.contains(r) ? r : tipoDeduzido(f);
}

/// O que a fórmula tem de diferente do tipo dela, para conferir.
List<String> foraDoTipo(Reg f, RacaoMercado m) {
  final pb = proteinaDaFormula(f);
  final kg = CalculoFormula(f).gramasDia / 1000;
  return [
    if (pb != null && pb < m.pb * 0.8) 'proteína baixa (o usual é ${m.pbRotulo})',
    // Pelo peso médio do tipo, com folga de metade.
    if (m.medida == MedidaRacao.peso && kg > m.animal * m.ate / 100 * 1.5) 'quantidade alta para o peso',
  ];
}

/// Fórmulas da fazenda que são deste tipo do mercado.
List<Reg> formulasDaRacao(RacaoMercado m) => [for (final f in formulas()) if (racaoDaFormula(f) == m.nome) f];
