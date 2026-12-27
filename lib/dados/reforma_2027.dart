// Reforma Tributária 2027 no dia a dia do pecuarista (ideias da "Maleta do
// Imposto do Agro"): simular a mesma venda como não contribuinte e no regime
// regular, prever o mês em que a receita passa do limite, somar a receita do
// grupo, conferir o Funrural das notas, preço mínimo da arroba, cenários de
// 2026 a 2029, tabela de preço por comprador, registro de decisões, perguntas
// ao contador, fechamento do ano rural, cartas prontas e documentos (declaração
// ao comprador e aditivo de tributos dos contratos).
//
// Tudo é estimativa: as alíquotas ficam editáveis, com a fonte de cada número,
// e o crédito presumido de quem compra de produtor não contribuinte depende
// de ato do governo (o usuário digita). Nada substitui o contador.
//
// config/reforma_aliquotas: {cbs, ibs, reducao, credito_presumido, ibs_referencia, taxa_mes}
// config/reforma_grupo: {outras: [{nome, documento, valor}]}
// config/decisoes_fiscais: {lista: [{id, data, tema, decisao, motivo}]}
// config/perguntas_contador: {feitas: [ids], notas: {id: texto}}
// config/precos_compradores: {lista: [{id, nome, preco_arroba, prazo_dias, desconta_funrural, contribuinte, obs}]}
// config/fechamento_ano_<ano>: {feitos: [ids]}
import 'contratos.dart' show tiposContrato;
import 'db.dart';
import 'financeiro.dart' show dadosLcdpr, relatorioFinanceiro;
import 'negocio.dart' show funruralPfNaData;
import 'reforma_tributaria.dart' show limiteProdutorRural, painelReforma;

double _n(Object? v) => v is num ? v.toDouble() : 0;
double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.replaceAll(',', '.'));
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _dois(int n) => n.toString().padLeft(2, '0');
String _br(String iso) => iso.length < 10 ? iso : '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
String _esc(Object? v) => _t(v).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
String _r(double v) {
  final neg = v < 0;
  final s = v.abs().toStringAsFixed(2).split('.');
  final inteiro = s[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${neg ? '-' : ''}R\$ $inteiro,${s[1]}';
}

String _pct(double v) {
  final s = v.toStringAsFixed(2).replaceAll('.', ',');
  return s.endsWith(',00') ? s.substring(0, s.length - 3) : (s.endsWith('0') ? s.substring(0, s.length - 1) : s);
}

/// Limite em que o excesso só muda o regime no ano seguinte (20% acima).
const limiteComTolerancia = limiteProdutorRural * 1.2;

// ---------- 15. Alíquotas editáveis, com a fonte ----------

class Fonte2027 {
  const Fonte2027(this.texto, this.url);
  final String texto, url;
}

class Aliquotas2027 {
  const Aliquotas2027({
    this.cbs = 10.5,
    this.ibs = 0.1,
    this.reducao = 60,
    this.creditoPresumido = 0,
    this.ibsReferencia = 17.7,
    this.taxaMes = 1,
  });

  /// CBS de referência (%), IBS (%) em 2027–2028, redução do produto
  /// agropecuário in natura (%), crédito presumido de quem compra de produtor
  /// não contribuinte (% do valor), IBS cheio de referência (para 2029 em
  /// diante) e juro ao mês para comparar prazos de pagamento.
  final double cbs, ibs, reducao, creditoPresumido, ibsReferencia, taxaMes;

  /// Alíquota que vale na venda do gado em pé e na compra de insumos com redução.
  double get efetiva => (cbs + ibs) * (1 - reducao / 100);

  Reg get mapa => {
        'cbs': cbs,
        'ibs': ibs,
        'reducao': reducao,
        'credito_presumido': creditoPresumido,
        'ibs_referencia': ibsReferencia,
        'taxa_mes': taxaMes,
      };

  static const fontes = <String, Fonte2027>{
    'cbs': Fonte2027('CBS de referência de 10,5% para 2027, aprovada pelo Senado em 09/12/2026 (CNA).',
        'https://cnabrasil.org.br/noticias/reforma-tributaria-define-cbs-de-10-5-e-reduz-aliquota-para-4-2-no-agro'),
    'ibs': Fonte2027('IBS de 0,1% em 2027 e 2028 (LC nº 214/2025, art. 343 e seguintes).',
        'https://www.planalto.gov.br/ccivil_03/leis/lcp/lcp214.htm'),
    'reducao': Fonte2027('Redução de 60% para produtos agropecuários in natura e insumos agropecuários (LC nº 214/2025, arts. 137 e 138).',
        'https://www.planalto.gov.br/ccivil_03/leis/lcp/lcp214.htm'),
    'credito_presumido': Fonte2027(
        'Crédito presumido de quem compra de produtor não contribuinte (LC nº 214/2025, art. 168). O percentual é fixado por ato do governo: digite quando sair.',
        'https://www.planalto.gov.br/ccivil_03/leis/lcp/lcp214.htm'),
    'ibs_referencia': Fonte2027('Estimativa do IBS cheio (soma estadual e municipal). De 2029 a 2032 o IBS sobe 1/10 por ano e o ICMS cai na mesma medida.',
        'https://www.planalto.gov.br/ccivil_03/leis/lcp/lcp214.htm'),
    'taxa_mes': Fonte2027('Juro que você usa para comparar receber à vista ou a prazo (ex.: o rendimento da sua aplicação).', ''),
  };
}

Aliquotas2027 aliquotas2027() {
  final c = Db.registro('config', 'reforma_aliquotas') ?? const {};
  const p = Aliquotas2027();
  return Aliquotas2027(
    cbs: _num(c['cbs']) ?? p.cbs,
    ibs: _num(c['ibs']) ?? p.ibs,
    reducao: _num(c['reducao']) ?? p.reducao,
    creditoPresumido: _num(c['credito_presumido']) ?? p.creditoPresumido,
    ibsReferencia: _num(c['ibs_referencia']) ?? p.ibsReferencia,
    taxaMes: _num(c['taxa_mes']) ?? p.taxaMes,
  );
}

Future<void> salvarAliquotas2027(Aliquotas2027 a) => Db.salvarConfig('reforma_aliquotas', a.mapa);

// ---------- 1 e 7. Simular a mesma venda nos dois regimes ----------

class CenarioVenda {
  CenarioVenda({
    required this.precoCobrado,
    required this.funrural,
    required this.impostoDevido,
    required this.creditoComprador,
  });

  /// O que a nota cobra do comprador (com o imposto, no regime regular).
  final double precoCobrado, funrural;

  /// IBS/CBS que o produtor recolhe, já descontados os créditos das compras.
  final double impostoDevido;

  /// Crédito que o comprador aproveita.
  final double creditoComprador;

  double get produtorFica => precoCobrado - funrural - impostoDevido;
  double get custoComprador => precoCobrado - creditoComprador;
}

class SimulacaoVenda {
  SimulacaoVenda(this.valor, this.naoContribuinte, this.regular, this.imposto, this.creditosCompras);
  final double valor, imposto, creditosCompras;
  final CenarioVenda naoContribuinte, regular;

  /// Quanto a mais (ou a menos) o produtor fica no regime regular.
  double get diferencaProdutor => regular.produtorFica - naoContribuinte.produtorFica;

  /// Quanto o comprador economiza comprando do não contribuinte.
  double get vantagemComprador => regular.custoComprador - naoContribuinte.custoComprador;
}

/// A mesma venda de [valor] (sem imposto) nos dois regimes. No regime regular
/// o IBS/CBS vai por fora na nota e o comprador toma o crédito cheio; o
/// produtor recolhe o imposto menos o crédito das compras com nota
/// ([creditosCompras]). Sendo não contribuinte, o comprador só tem o crédito
/// presumido. O Funrural é igual nos dois.
SimulacaoVenda simularVenda(double valor, {Aliquotas2027? aliquotas, double? funruralPct, double creditosCompras = 0, String? hoje}) {
  final a = aliquotas ?? aliquotas2027();
  final f = valor * (funruralPct ?? funruralPfNaData(hoje ?? _hoje())) / 100;
  final imposto = valor * a.efetiva / 100;
  final nao = CenarioVenda(precoCobrado: valor, funrural: f, impostoDevido: 0, creditoComprador: valor * a.creditoPresumido / 100);
  final devido = (imposto - creditosCompras).clamp(0, double.infinity).toDouble();
  final reg = CenarioVenda(precoCobrado: valor + imposto, funrural: f, impostoDevido: devido, creditoComprador: imposto);
  return SimulacaoVenda(valor, nao, reg, imposto, creditosCompras);
}

String _hoje() {
  final d = DateTime.now();
  return '${d.year}-${_dois(d.month)}-${_dois(d.day)}';
}

/// Despesas com nota nos últimos 12 meses (todas as fazendas) e o crédito de
/// IBS/CBS que dariam no regime regular, pela alíquota reduzida dos insumos.
({double comNota, double credito}) creditoDasCompras12m(String hoje, {Aliquotas2027? aliquotas}) {
  final p = painelReforma(hoje);
  final a = aliquotas ?? aliquotas2027();
  return (comNota: p.despesasComNota, credito: p.despesasComNota * a.efetiva / 100);
}

/// Crédito das compras na proporção da venda (a venda leva a parte dela).
double creditoProporcional(double valorVenda, String hoje, {Aliquotas2027? aliquotas}) {
  final p = painelReforma(hoje);
  if (p.faturamento12m <= 0) return 0;
  final c = creditoDasCompras12m(hoje, aliquotas: aliquotas).credito;
  return c * (valorVenda / p.faturamento12m).clamp(0, 1);
}

// ---------- 3. Receita do grupo ----------

class OutraReceita {
  OutraReceita(this.nome, this.documento, this.valor);
  final String nome, documento;
  final double valor;
  Reg get mapa => {'nome': nome, 'documento': documento, 'valor': valor};
}

List<OutraReceita> outrasReceitasGrupo() => [
      for (final o in (Db.registro('config', 'reforma_grupo')?['outras'] as List?) ?? const [])
        if (o is Map) OutraReceita(_t(o['nome']), _t(o['documento']), _n(o['valor'])),
    ];

Future<void> salvarOutrasReceitas(List<OutraReceita> l) =>
    Db.salvarConfig('reforma_grupo', {'outras': [for (final o in l) o.mapa]});

// ---------- 2. Mês em que passa do limite ----------

class MesLimite {
  MesLimite(this.mes, this.receita, this.acumulado, this.previsto);
  final int mes;
  final double receita, acumulado;
  final bool previsto;
}

class ProjecaoLimite {
  ProjecaoLimite(this.ano, this.meses, this.grupo);
  final int ano;
  final List<MesLimite> meses;

  /// Receita de outras pessoas do grupo, somada ao ano.
  final double grupo;

  double get totalPrevisto => (meses.isEmpty ? 0 : meses.last.acumulado) + grupo;
  double get realizado => meses.where((m) => !m.previsto).fold(0.0, (s, m) => s + m.receita) + grupo;

  int? _mesQuePassa(double limite) {
    for (final m in meses) {
      if (m.acumulado + grupo > limite) return m.mes;
    }
    return null;
  }

  /// Mês em que a receita do ano passa de R$ 3,6 milhões (null = não passa).
  int? get mesQuePassa => _mesQuePassa(limiteProdutorRural);

  /// Mês em que passa de 20% acima do limite (aí muda no 2º mês seguinte).
  int? get mesQuePassaTolerancia => _mesQuePassa(limiteComTolerancia);

  /// 'verde' (folga), 'amarelo' (acima de 80%) ou 'vermelho' (passa).
  String get semaforo => totalPrevisto > limiteProdutorRural
      ? 'vermelho'
      : (totalPrevisto > limiteProdutorRural * 0.8 ? 'amarelo' : 'verde');

  /// O que acontece, em uma frase.
  String get resumo {
    final t = mesQuePassaTolerancia, p = mesQuePassa;
    if (t != null) {
      final m = t + 2;
      final quando = m > 12 ? '${_mesNome(m - 12)} de ${ano + 1}' : '${_mesNome(m)} de $ano';
      return 'Pela previsão, em ${_mesNome(t)} a receita passa de 20% acima do limite: '
          'você vira contribuinte do IBS/CBS a partir de $quando.';
    }
    if (p != null) {
      return 'Pela previsão, em ${_mesNome(p)} a receita passa de ${_r(limiteProdutorRural)}. Como o excesso fica abaixo de 20%, '
          'você vira contribuinte só em janeiro de ${ano + 1}.';
    }
    return 'Pela previsão, a receita de $ano fica abaixo de ${_r(limiteProdutorRural)}: você pode ficar fora do IBS/CBS.';
  }
}

const _meses = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
String _mesNome(int m) => _meses[(m - 1) % 12];

/// Receita mês a mês do ano de [hoje] (todas as fazendas). Os meses que ainda
/// não chegaram repetem o mesmo mês do ano passado (a safra se repete).
ProjecaoLimite projetarLimite(String hoje) {
  final ano = int.parse(hoje.substring(0, 4)), mesHoje = int.parse(hoje.substring(5, 7));
  final atual = relatorioFinanceiro(ano, todasPropriedades: true, fiscal: true).porMes;
  final passado = relatorioFinanceiro(ano - 1, todasPropriedades: true, fiscal: true).porMes;
  final meses = <MesLimite>[];
  var acc = 0.0;
  for (var m = 1; m <= 12; m++) {
    final previsto = m > mesHoje;
    final r = previsto ? passado[m - 1].$1 : atual[m - 1].$1;
    acc += r;
    meses.add(MesLimite(m, r, acc, previsto));
  }
  final grupo = outrasReceitasGrupo().fold(0.0, (s, o) => s + o.valor);
  return ProjecaoLimite(ano, meses, grupo);
}

// ---------- 4. Conferir o Funrural e a nota das vendas ----------

class ConferenciaVenda {
  ConferenciaVenda(this.venda, this.bruto, this.funruralLancado, this.funruralEsperado, this.problemas);
  final Reg venda;
  final double bruto, funruralLancado, funruralEsperado;
  final List<String> problemas;
  bool get ok => problemas.isEmpty;
}

/// Vendas de gado dos últimos [dias] dias (todas as fazendas): Funrural
/// descontado diferente da alíquota da data, sem número da nota ou sem bruto.
List<ConferenciaVenda> conferirVendas(String hoje, {int dias = 365}) {
  final desde = DateTime.parse(hoje).subtract(Duration(days: dias)).toIso8601String().substring(0, 10);
  final r = <ConferenciaVenda>[];
  for (final s in Db.registros('saidas')) {
    if (s['tipo'] != 'Venda') continue;
    final d = _dia(s['data']);
    if (d.length != 10 || d.compareTo(desde) < 0 || d.compareTo(hoje) > 0) continue;
    final bruto = s['bruto'] is num ? _n(s['bruto']) : _n(s['valor_total']);
    final lancado = _n(s['funrural']);
    final esperado = bruto * funruralPfNaData(d) / 100;
    final p = <String>[];
    if (_t(s['nota_fiscal']).trim().isEmpty) p.add('Sem o número da nota fiscal');
    if (bruto <= 0) {
      p.add('Sem o valor bruto');
    } else if (s['sem_funrural'] != true) {
      if (lancado <= 0) {
        p.add('Funrural não lançado (esperado ${_r(esperado)})');
      } else if ((lancado - esperado).abs() > 1 && (lancado - esperado).abs() / esperado > 0.02) {
        p.add('Funrural de ${_r(lancado)} (${_pct(lancado * 100 / bruto)}%), esperado ${_r(esperado)} (${_pct(funruralPfNaData(d))}%)');
      }
    }
    r.add(ConferenciaVenda(s, bruto, lancado, esperado, p));
  }
  r.sort((a, b) => _dia(b.venda['data']).compareTo(_dia(a.venda['data'])));
  return r;
}

// ---------- 8. Preço mínimo da arroba ----------

/// Preço mínimo da arroba para cobrir o custo, a margem desejada e os
/// descontos da venda (Funrural, comissão e, no regime regular, o IBS/CBS
/// líquido). [freteArroba] entra como custo por arroba.
double precoMinimoArroba({
  required double custoArroba,
  double margemPct = 0,
  double funruralPct = 1.76,
  double comissaoPct = 0,
  double freteArroba = 0,
  double impostoLiquidoPct = 0,
}) {
  final descontos = (funruralPct + comissaoPct + impostoLiquidoPct) / 100;
  if (descontos >= 1) return double.infinity;
  return (custoArroba * (1 + margemPct / 100) + freteArroba) / (1 - descontos);
}

// ---------- 9. Cenários de 2026 a 2029 ----------

class AnoTransicao {
  const AnoTransicao(this.ano, this.cbs, this.ibs, this.funrural, this.texto);
  final int ano;
  final double cbs, ibs, funrural;
  final String texto;
}

/// Alíquotas de cada ano da transição (as de 2029 são estimativa).
List<AnoTransicao> anosTransicao({Aliquotas2027? aliquotas}) {
  final a = aliquotas ?? aliquotas2027();
  return [
    const AnoTransicao(2026, 0.9, 0.1, 1.63,
        'Ano de teste: CBS 0,9% e IBS 0,1% só destacados na nota, compensados com PIS/Cofins. Nada muda no bolso.'),
    AnoTransicao(2027, a.cbs, a.ibs, 1.76,
        'CBS no lugar de PIS e Cofins; IBS de 0,1%. Quem passa do limite vira contribuinte. Funrural PF sobe para 1,76% em 01/03.'),
    AnoTransicao(2028, a.cbs, a.ibs, 1.76, 'Igual a 2027. Último ano da dispensa do CNPJ para o produtor pessoa física não contribuinte.'),
    AnoTransicao(2029, a.cbs, a.ibsReferencia * 0.1, 1.76,
        'O IBS começa a substituir o ICMS: 1/10 do IBS cheio e o ICMS cai 10%. Sobe 1/10 por ano até 2033.'),
  ];
}

class CenarioAno {
  CenarioAno(this.ano, this.simulacao);
  final AnoTransicao ano;
  final SimulacaoVenda simulacao;
}

/// A receita do ano ([receitaAno]) em cada ano da transição.
List<CenarioAno> cenariosTransicao(double receitaAno, {Aliquotas2027? aliquotas, double creditosCompras = 0}) {
  final a = aliquotas ?? aliquotas2027();
  return [
    for (final t in anosTransicao(aliquotas: a))
      CenarioAno(
        t,
        simularVenda(
          receitaAno,
          aliquotas: Aliquotas2027(
              cbs: t.ano == 2026 ? 0 : t.cbs,
              ibs: t.ano == 2026 ? 0 : t.ibs,
              reducao: a.reducao,
              creditoPresumido: a.creditoPresumido),
          funruralPct: t.funrural,
          creditosCompras: t.ano == 2026 ? 0 : creditosCompras * (t.cbs + t.ibs) / (a.cbs + a.ibs == 0 ? 1 : a.cbs + a.ibs),
        ),
      ),
  ];
}

// ---------- 14. Tabela de preço por comprador ----------

class PrecoComprador {
  PrecoComprador({
    required this.id,
    required this.nome,
    required this.precoArroba,
    this.prazoDias = 0,
    this.descontaFunrural = true,
    this.contribuinte = true,
    this.obs = '',
  });
  final String id, nome, obs;
  final double precoArroba;
  final int prazoDias;
  final bool descontaFunrural, contribuinte;

  Reg get mapa => {
        'id': id,
        'nome': nome,
        'preco_arroba': precoArroba,
        'prazo_dias': prazoDias,
        'desconta_funrural': descontaFunrural,
        'contribuinte': contribuinte,
        'obs': obs,
      };

  static PrecoComprador de(Map m) => PrecoComprador(
        id: _t(m['id']),
        nome: _t(m['nome']),
        precoArroba: _n(m['preco_arroba']),
        prazoDias: (m['prazo_dias'] as num?)?.toInt() ?? 0,
        descontaFunrural: m['desconta_funrural'] != false,
        contribuinte: m['contribuinte'] != false,
        obs: _t(m['obs']),
      );
}

class OfertaComparada {
  OfertaComparada(this.oferta, this.liquidoArroba, this.valorHojeArroba, this.creditoCompradorArroba);
  final PrecoComprador oferta;

  /// O que sobra por arroba depois do Funrural, e trazido para hoje pelo juro do prazo.
  final double liquidoArroba, valorHojeArroba;

  /// Crédito que o comprador ganha por arroba (argumento para negociar).
  final double creditoCompradorArroba;
}

List<PrecoComprador> precosCompradores() => [
      for (final m in (Db.registro('config', 'precos_compradores')?['lista'] as List?) ?? const [])
        if (m is Map) PrecoComprador.de(m),
    ];

Future<void> salvarPrecosCompradores(List<PrecoComprador> l) =>
    Db.salvarConfig('precos_compradores', {'lista': [for (final p in l) p.mapa]});

/// Ofertas do melhor para o pior valor de hoje por arroba.
List<OfertaComparada> compararOfertas(List<PrecoComprador> ofertas, {Aliquotas2027? aliquotas, double? funruralPct, String? hoje}) {
  final a = aliquotas ?? aliquotas2027();
  final f = funruralPct ?? funruralPfNaData(hoje ?? _hoje());
  final r = [
    for (final o in ofertas)
      () {
        final liq = o.precoArroba * (1 - (o.descontaFunrural ? f : 0) / 100);
        final hojeV = liq / _potencia(1 + a.taxaMes / 100, o.prazoDias / 30);
        // Sendo o produtor não contribuinte, o comprador contribuinte tem o crédito presumido.
        final cred = o.contribuinte ? o.precoArroba * a.creditoPresumido / 100 : 0.0;
        return OfertaComparada(o, liq, hojeV, cred);
      }(),
  ]..sort((x, y) => y.valorHojeArroba.compareTo(x.valorHojeArroba));
  return r;
}

double _potencia(double base, double exp) {
  if (exp <= 0) return 1;
  // Juros compostos por meses fracionados: e^(exp * ln(base)).
  var r = 1.0, n = exp.floor();
  for (var i = 0; i < n; i++) {
    r *= base;
  }
  final resto = exp - n;
  return r * (1 + (base - 1) * resto);
}

// ---------- 11. Registro das decisões fiscais ----------

class DecisaoFiscal {
  DecisaoFiscal(this.id, this.data, this.tema, this.decisao, this.motivo);
  final String id, data, tema, decisao, motivo;
  Reg get mapa => {'id': id, 'data': data, 'tema': tema, 'decisao': decisao, 'motivo': motivo};
}

const temasDecisao = [
  'Funrural: venda ou folha',
  'IBS/CBS: ficar fora ou optar pelo regime regular',
  'CNPJ do produtor',
  'Arrendamento e parceria',
  'Venda para comprador',
  'Compra de insumos e máquinas',
  'Outro',
];

List<DecisaoFiscal> decisoesFiscais() => [
      for (final m in (Db.registro('config', 'decisoes_fiscais')?['lista'] as List?) ?? const [])
        if (m is Map) DecisaoFiscal(_t(m['id']), _t(m['data']), _t(m['tema']), _t(m['decisao']), _t(m['motivo'])),
    ]..sort((a, b) => b.data.compareTo(a.data));

Future<void> salvarDecisao(DecisaoFiscal d) {
  final l = [for (final x in decisoesFiscais()) if (x.id != d.id) x, d];
  return Db.salvarConfig('decisoes_fiscais', {'lista': [for (final x in l) x.mapa]});
}

Future<void> apagarDecisao(String id) =>
    Db.salvarConfig('decisoes_fiscais', {'lista': [for (final x in decisoesFiscais()) if (x.id != id) x.mapa]});

/// Já decidiu o Funrural do ano [ano]? (registrada de 01/10 do ano anterior em diante)
bool decidiuFunrural(int ano) => decisoesFiscais()
    .any((d) => d.tema.startsWith('Funrural') && d.data.compareTo('${ano - 1}-10-01') >= 0 && d.data.compareTo('$ano-12-31') <= 0);

// ---------- 12. Perguntas para levar ao contador ----------

class PerguntaContador {
  const PerguntaContador(this.id, this.texto);
  final String id, texto;
}

const perguntasContador = [
  PerguntaContador('limite', 'Minha receita (e a do grupo/família) passa de R\$ 3,6 milhões? Quem entra nessa soma?'),
  PerguntaContador('optar', 'Vale a pena optar pelo regime regular do IBS/CBS no meu caso? Por quê?'),
  PerguntaContador('credito', 'Qual o percentual do crédito presumido de quem compra de mim? Já saiu o ato do governo?'),
  PerguntaContador('funrural', 'Em janeiro, recolho o Funrural sobre a venda ou sobre a folha?'),
  PerguntaContador('cnpj', 'Preciso de CNPJ? Até quando estou dispensado?'),
  PerguntaContador('nota', 'Minhas notas de venda saem certas com o novo leiaute (CBS/IBS destacados)?'),
  PerguntaContador('insumos', 'Quais insumos que compro têm redução de 60% ou alíquota zero? E o diferimento?'),
  PerguntaContador('arrendamento', 'Como ficam meus contratos de arrendamento e parceria com o IBS/CBS?'),
  PerguntaContador('maquinas', 'Comprar máquina ou fazer benfeitoria agora ou depois de 2027 muda o crédito?'),
  PerguntaContador('lcdpr', 'Preciso entregar o LCDPR este ano? Meu livro caixa está em dia?'),
  PerguntaContador('pf_pj', 'Compensa continuar como pessoa física ou abrir pessoa jurídica (holding/empresa rural)?'),
  PerguntaContador('contratos', 'Preciso pôr cláusula de tributos nos meus contratos de venda e arrendamento?'),
];

Reg _perguntas() => Db.registro('config', 'perguntas_contador') ?? const {};
Set<String> perguntasFeitas() => {for (final x in (_perguntas()['feitas'] as List?) ?? const []) '$x'};
Map<String, String> notasPerguntas() => {
      for (final e in ((_perguntas()['notas'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}',
    };

Future<void> marcarPergunta(String id, bool feita) {
  final f = perguntasFeitas();
  feita ? f.add(id) : f.remove(id);
  return Db.salvarConfig('perguntas_contador', {..._perguntas(), 'feitas': f.toList()..sort()});
}

Future<void> anotarResposta(String id, String texto) {
  final n = notasPerguntas();
  texto.trim().isEmpty ? n.remove(id) : n[id] = texto.trim();
  return Db.salvarConfig('perguntas_contador', {..._perguntas(), 'notas': n});
}

/// Mensagem com as perguntas ainda sem resposta.
String mensagemPerguntas() {
  final f = perguntasFeitas();
  final l = [for (final p in perguntasContador) if (!f.contains(p.id)) p.texto];
  final b = StringBuffer('Olá! Tenho algumas dúvidas sobre a Reforma Tributária de 2027 na fazenda:\n');
  for (var i = 0; i < l.length; i++) {
    b.write('\n${i + 1}. ${l[i]}');
  }
  b.write('\n\nPodemos conversar? Obrigado!');
  return b.toString();
}

// ---------- 13. Fechamento do ano rural ----------

class ItemFechamento {
  const ItemFechamento(this.id, this.titulo, this.detalhe);
  final String id, titulo, detalhe;
}

const itensFechamentoAno = [
  ItemFechamento('inventario', 'Contar o rebanho em 31/12', 'Saldo por categoria: vacas, novilhas, bezerros, bois.'),
  ItemFechamento('notas_venda', 'Todas as vendas com nota fiscal', 'Número da NF em cada venda de gado.'),
  ItemFechamento('notas_compra', 'Notas das compras guardadas', 'Gado, insumos, remédios, serviços e máquinas.'),
  ItemFechamento('caixa', 'Livro caixa do ano lançado', 'Receitas e despesas pagas de janeiro a dezembro.'),
  ItemFechamento('saldos', 'Saldo do banco e do caixa em 31/12', 'Extrato do último dia do ano.'),
  ItemFechamento('dividas', 'Dívidas e financiamentos em 31/12', 'Saldo devedor e parcelas pagas no ano.'),
  ItemFechamento('estoque', 'Estoque de insumos e remédios', 'O que sobrou em 31/12 (custo do ano seguinte).'),
  ItemFechamento('funrural', 'Decisão do Funrural do ano que vem', 'Venda ou folha: decidir e registrar antes da folha de janeiro.'),
  ItemFechamento('limite', 'Conferir o limite do IBS/CBS', 'Receita do ano e do grupo contra R\$ 3,6 milhões.'),
  ItemFechamento('contratos', 'Contratos de arrendamento e parceria', 'Vigência, reajuste e cláusula de tributos.'),
  ItemFechamento('documentos', 'Documentos da fazenda em dia', 'CCIR, ITR, CAR e certidões anexados.'),
  ItemFechamento('contador', 'Enviar o fechamento ao contador', 'Resumo do ano e os documentos acima.'),
];

String _chaveFech(int ano) => 'fechamento_ano_$ano';

Set<String> fechamentoFeitos(int ano) =>
    {for (final x in (Db.registro('config', _chaveFech(ano))?['feitos'] as List?) ?? const []) '$x'};

Future<void> marcarFechamento(int ano, String id, bool feito) {
  final f = fechamentoFeitos(ano);
  feito ? f.add(id) : f.remove(id);
  return Db.salvarConfig(_chaveFech(ano), {'feitos': f.toList()..sort()});
}

/// O que os lançamentos do Eito já mostram para o fechamento de [ano].
Map<String, String> fechamentoPeloApp(int ano) {
  final vendas = [for (final s in Db.registros('saidas')) if (s['tipo'] == 'Venda' && _dia(s['data']).startsWith('$ano-')) s];
  final semNf = vendas.where((v) => _t(v['nota_fiscal']).trim().isEmpty).length;
  final rel = relatorioFinanceiro(ano, todasPropriedades: true, fiscal: true);
  return {
    if (vendas.isNotEmpty)
      'notas_venda': semNf == 0 ? '${vendas.length} venda(s), todas com NF' : '$semNf de ${vendas.length} venda(s) sem NF',
    if (rel.movimentos.isNotEmpty) 'caixa': 'Receitas ${_r(rel.receitas)} · despesas ${_r(rel.despesas)}',
    if (decidiuFunrural(ano + 1)) 'funrural': 'Decisão registrada',
    'limite': 'Receita do ano ${_r(rel.receitas + outrasReceitasGrupo().fold(0.0, (s, o) => s + o.valor))}',
  };
}

/// Mensagem do fechamento do ano para o contador.
String mensagemFechamento(int ano) {
  final f = fechamentoFeitos(ano), app = fechamentoPeloApp(ano);
  final b = StringBuffer('Olá! Segue o fechamento do ano rural de $ano da ${_t(Db.prop.value?['nome'])}:\n');
  for (final i in itensFechamentoAno) {
    if (i.id == 'contador') continue;
    final ok = f.contains(i.id);
    b.write('\n${ok ? '✅' : '⬜'} ${i.titulo}${app[i.id] == null ? '' : ' (${app[i.id]})'}');
  }
  b.write('\n\nO relatório do Imposto de Renda e o livro caixa saem pelo Eito. Qualquer dúvida me avise.');
  return b.toString();
}

// ---------- 10. Cartas e mensagens prontas ----------

class CartaPronta {
  const CartaPronta(this.id, this.para, this.titulo, this.texto);
  final String id, para, titulo, texto;
}

/// Mensagens prontas, já com o nome da fazenda e os números do app.
List<CartaPronta> cartasProntas({String? hoje}) {
  final h = hoje ?? _hoje();
  final faz = _t(Db.prop.value?['nome']).isEmpty ? 'minha fazenda' : _t(Db.prop.value?['nome']);
  final nome = _t(dadosLcdpr()['nome']);
  final assina = nome.isEmpty ? '' : '\n\n$nome';
  final a = aliquotas2027();
  final cp = a.creditoPresumido > 0 ? ' de ${_pct(a.creditoPresumido)}%' : '';
  final p = projetarLimite(h);
  final contrib = p.totalPrevisto > limiteProdutorRural;
  return [
    CartaPronta('comprador_situacao', 'Comprador', 'Minha situação no IBS/CBS',
        'Prezado comprador,\n\nInformo que, em ${p.ano}, a $faz ${contrib ? 'deve passar do limite de R\$ 3,6 milhões e ser contribuinte do IBS/CBS' : 'fica abaixo do limite de R\$ 3,6 milhões e não é contribuinte do IBS/CBS'}. '
            '${contrib ? 'As próximas notas virão com o IBS/CBS destacado, que vocês podem tomar como crédito.' : 'Nas compras que fizerem de mim, vocês têm direito ao crédito presumido$cp previsto na LC nº 214/2025.'}'
            '\n\nFico à disposição para conversarmos sobre os preços.$assina'),
    CartaPronta('comprador_preco', 'Comprador', 'Negociar o preço com o crédito',
        'Olá! Com a Reforma Tributária, cada arroba que vocês compram de mim gera crédito de IBS/CBS para a empresa$cp. '
            'Gostaria que esse ganho fosse considerado no preço da arroba. Podemos conversar sobre uma tabela para 2027?$assina'),
    CartaPronta('contador_reforma', 'Contador', 'Pedir orientação sobre 2027',
        'Olá! Preciso de orientação para 2027 na $faz: se fico fora ou opto pelo regime regular do IBS/CBS, '
            'se recolho o Funrural pela venda ou pela folha e como ficam os contratos de arrendamento. '
            'Pelo Eito, a previsão de receita de ${p.ano} é ${_r(p.totalPrevisto)}. Podemos marcar uma conversa?$assina'),
    CartaPronta('contador_envio', 'Contador', 'Envio dos documentos do mês',
        'Olá! Segue o fechamento do mês da $faz, gerado pelo Eito, com as vendas, compras, notas e GTAs. '
            'Qualquer pendência me avise.$assina'),
    CartaPronta('fornecedor_nota', 'Fornecedor', 'Pedir nota fiscal com IBS/CBS',
        'Olá! A partir de 2027, por favor emitam todas as notas das minhas compras com o meu CPF e a inscrição estadual da $faz, '
            'com o IBS e a CBS destacados (e a redução de 60% quando o insumo tiver direito). Sem a nota eu perco o crédito. Obrigado!$assina'),
    CartaPronta('fornecedor_preco', 'Fornecedor', 'Pedir preço já com o imposto novo',
        'Olá! Para a próxima cotação, por favor informem o preço com o IBS/CBS separado e se o produto tem redução de 60%, '
            'alíquota zero ou diferimento. Assim comparo os fornecedores pelo custo real.$assina'),
    CartaPronta('arrendatario', 'Arrendatário / parceiro', 'Aviso sobre o contrato e os tributos',
        'Olá! Com a Reforma Tributária, vamos incluir no nosso contrato uma cláusula dizendo quem paga cada tributo (IBS/CBS) '
            'e como o valor se ajusta se a lei mudar. Mando o aditivo para você ler.$assina'),
  ];
}

/// "As 10 regras de 2027" para o produtor (para ler e compartilhar).
const regras2027 = [
  'A CBS começa em 01/01/2027 e acaba com o PIS e a Cofins.',
  'O IBS fica em 0,1% em 2027 e 2028 e só sobe a partir de 2029.',
  'Produtor com receita abaixo de R\$ 3,6 milhões no ano não é contribuinte, mas pode optar.',
  'A receita conta todas as fazendas e, em alguns casos, a do grupo/família: confira com o contador.',
  'Passou do limite em mais de 20%: vira contribuinte no 2º mês seguinte. Até 20%: só no ano seguinte.',
  'Gado em pé e insumos agropecuários têm redução de 60% da alíquota.',
  'Quem compra de produtor não contribuinte tem crédito presumido: use isso para negociar o preço.',
  'Só a compra com nota fiscal gera crédito: peça a nota de tudo.',
  'O produtor pessoa física não contribuinte fica sem CNPJ até 31/12/2028.',
  'O Funrural continua: 1,76% na venda (pessoa física) a partir de 01/03/2027, ou pela folha, se escolher em janeiro.',
];

/// Glossário da reforma (termo, explicação).
const glossario2027 = [
  ('IBS', 'Imposto sobre Bens e Serviços, dos estados e municípios. Substitui o ICMS e o ISS até 2033.'),
  ('CBS', 'Contribuição sobre Bens e Serviços, federal. Substitui o PIS e a Cofins em 2027.'),
  ('Contribuinte', 'Quem recolhe o IBS/CBS sobre as vendas e toma crédito das compras.'),
  ('Não contribuinte', 'Produtor abaixo de R\$ 3,6 milhões por ano que não optou: não recolhe IBS/CBS.'),
  ('Regime regular', 'A opção de ser contribuinte mesmo abaixo do limite, para dar crédito cheio ao comprador.'),
  ('Crédito', 'O imposto pago nas compras que se desconta do imposto das vendas.'),
  ('Crédito presumido', 'Crédito que o comprador ganha ao comprar de quem não é contribuinte, num percentual fixado pelo governo.'),
  ('Alíquota reduzida', 'Alíquota com desconto de 60% para produtos agropecuários in natura e insumos.'),
  ('Alíquota zero', 'Produtos sem IBS/CBS, como os da cesta básica nacional (inclui carnes).'),
  ('Diferimento', 'O imposto do insumo não é cobrado na compra; fica para a etapa seguinte.'),
  ('Funrural', 'Contribuição previdenciária do produtor, sobre a venda ou sobre a folha. Não acaba com a reforma.'),
  ('Split payment', 'O banco separa o imposto na hora do pagamento e manda direto ao governo.'),
];

// ---------- 5. Declaração ao comprador ----------

String _cabecalho(String titulo) => '''<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>${_esc(titulo)}</title>
<style>body{font-family:Arial,sans-serif;color:#222;margin:40px;line-height:1.5;font-size:14px}h1{color:#1B5E20;font-size:20px;margin:0 0 16px}
.ass{margin-top:60px;border-top:1px solid #444;width:320px;padding-top:4px;text-align:center}small{color:#666}</style></head><body>''';

/// Declaração ao comprador de que o produtor é (ou não) contribuinte do IBS/CBS no ano.
String htmlDeclaracaoComprador({required String comprador, required bool contribuinte, required int ano, String? hoje}) {
  final d = dadosLcdpr();
  final p = Db.prop.value ?? const {};
  final nome = _t(d['nome']).isEmpty ? '______________________________' : _t(d['nome']);
  final cpf = _t(d['cpf']).isEmpty ? '______________' : _t(d['cpf']);
  final ie = _t(p['lcdpr_ie']).isEmpty ? '______________' : _t(p['lcdpr_ie']);
  final h = hoje ?? _hoje();
  final texto = contribuinte
      ? 'é contribuinte do Imposto sobre Bens e Serviços (IBS) e da Contribuição Social sobre Bens e Serviços (CBS) em $ano, '
          'seja por ter receita acima do limite do art. 164 da Lei Complementar nº 214/2025, seja por opção pelo regime regular, '
          'e que as notas fiscais de venda trarão o IBS e a CBS destacados.'
      : 'não é contribuinte do IBS e da CBS em $ano, por ter receita anual inferior ao limite do art. 164 da Lei Complementar nº 214/2025 '
          'e não ter optado pelo regime regular. Nas aquisições que fizer deste produtor, o adquirente poderá apropriar o crédito presumido '
          'previsto no art. 168 da mesma lei, conforme a regulamentação.';
  return '''${_cabecalho('Declaração ao comprador')}
<h1>Declaração de enquadramento no IBS/CBS</h1>
<p>Ao comprador: <b>${_esc(comprador)}</b></p>
<p>Eu, <b>${_esc(nome)}</b>, inscrito no CPF sob o nº <b>${_esc(cpf)}</b>, produtor rural, com inscrição estadual nº <b>${_esc(ie)}</b>,
estabelecido na <b>${_esc(p['nome'])}</b>${_t(p['uf']).isEmpty ? '' : ' (${_esc(p['uf'])})'}, declaro, para os devidos fins, que $texto</p>
<p>Comprometo-me a comunicar qualquer mudança desta situação.</p>
<p>${_esc(p['nome'])}, ${_br(h)}.</p>
<div class="ass">${_esc(nome)}</div>
<p><small>Modelo gerado pelo Eito Gestão Rural. Confira o texto com o seu contador antes de assinar.</small></p></body></html>''';
}

// ---------- 6. Cláusula de tributos nos contratos ----------

const clausulaTributos =
    'CLÁUSULA DE TRIBUTOS. Os preços e valores deste contrato não incluem o Imposto sobre Bens e Serviços (IBS) e a Contribuição '
    'Social sobre Bens e Serviços (CBS) instituídos pela Lei Complementar nº 214/2025. Cabe a cada parte recolher os tributos de que '
    'for contribuinte, na forma da lei. Se a lei, a alíquota ou o enquadramento de qualquer das partes mudar durante a vigência e '
    'alterar o custo ou o crédito de qualquer delas, as partes renegociarão os valores, de boa-fé, em até 30 dias da mudança; '
    'sem acordo, qualquer parte poderá encerrar o contrato com aviso de 60 dias, sem multa. As notas fiscais serão emitidas com '
    'os tributos destacados conforme a legislação vigente.';

/// Aditivo ao contrato de arrendamento, parceria ou pastoreio com a cláusula de tributos.
String htmlAditivoTributos(Reg contrato, {String? hoje}) {
  final d = dadosLcdpr();
  final p = Db.prop.value ?? const {};
  final tipo = tiposContrato.contains(contrato['tipo']) ? _t(contrato['tipo']) : 'contrato';
  final eu = _t(d['nome']).isEmpty ? '______________________________' : _t(d['nome']);
  final outra = _t(contrato['parte']).isEmpty ? '______________________________' : _t(contrato['parte']);
  final h = hoje ?? _hoje();
  return '''${_cabecalho('Aditivo de tributos')}
<h1>Termo aditivo ao contrato de ${_esc(tipo.toLowerCase())}</h1>
<p>Partes: <b>${_esc(eu)}</b> e <b>${_esc(outra)}</b>, no contrato de ${_esc(tipo.toLowerCase())} referente à <b>${_esc(p['nome'])}</b>,
iniciado em ${_br(_dia(contrato['inicio']))}${_dia(contrato['fim']).isEmpty ? '' : ', com término em ${_br(_dia(contrato['fim']))}'}.</p>
<p>As partes resolvem acrescentar ao contrato a seguinte cláusula, mantidas todas as demais:</p>
<p>${_esc(clausulaTributos)}</p>
<p>${_esc(p['nome'])}, ${_br(h)}.</p>
<div class="ass">${_esc(eu)}</div>
<div class="ass">${_esc(outra)}</div>
<p><small>Modelo gerado pelo Eito Gestão Rural. Leve ao seu contador ou advogado antes de assinar.</small></p></body></html>''';
}
