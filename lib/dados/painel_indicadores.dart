// Painel de indicadores: os cinco números que dizem como a fazenda vai
// (desembolso por cabeça/mês, GMD, lotação, mortalidade e valor médio de
// venda), cada um num relógio verde/amarelo/vermelho comparado com uma faixa
// de referência da pecuária de corte a pasto. As mesmas faixas estão no
// diagnóstico grátis do site (web/diagnostico.html): mudou aqui, mude lá.
import 'db.dart';
import 'forragem.dart' show orcamentoForrageiro;
import 'gestao.dart' show ajustesArroba;
import 'mapa.dart' show lotacaoPiquetes;
import 'metas.dart' show gmdRecente;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

enum CorFaixa { verde, amarelo, vermelho, semDado }

/// Faixa de referência: até [verde] é bom, até [amarelo] é atenção, depois é
/// ruim ([menorMelhor]); ao contrário quando maior é melhor.
/// [min] e [max] são as pontas do relógio.
class Referencia {
  const Referencia({
    required this.verde,
    required this.amarelo,
    required this.min,
    required this.max,
    this.menorMelhor = false,
  });
  final double verde, amarelo, min, max;
  final bool menorMelhor;

  CorFaixa cor(double? v) {
    if (v == null) return CorFaixa.semDado;
    if (menorMelhor) return v <= verde ? CorFaixa.verde : (v <= amarelo ? CorFaixa.amarelo : CorFaixa.vermelho);
    return v >= verde ? CorFaixa.verde : (v >= amarelo ? CorFaixa.amarelo : CorFaixa.vermelho);
  }

  /// Posição do ponteiro de 0 (esquerda) a 1 (direita).
  double posicao(double v) {
    final p = (v - min) / (max - min);
    return p < 0 ? 0 : (p > 1 ? 1 : p);
  }
}

/// Referências da pecuária de corte a pasto no Brasil (valores aproximados,
/// de fazendas acompanhadas por consultorias; a média nacional de lotação é
/// perto de 1 UA/ha e a de GMD a pasto, perto de 0,4 kg/dia).
const refDesembolso = Referencia(verde: 90, amarelo: 130, min: 0, max: 200, menorMelhor: true);
const refGmd = Referencia(verde: 0.5, amarelo: 0.35, min: 0, max: 1);
const refLotacao = Referencia(verde: 1.5, amarelo: 0.9, min: 0, max: 3);
const refMortalidade = Referencia(verde: 0.02, amarelo: 0.04, min: 0, max: 0.08, menorMelhor: true);

/// Venda: preço médio da arroba ÷ preço de referência (1,0 = vendeu pelo preço).
const refVenda = Referencia(verde: 1.0, amarelo: 0.95, min: 0.85, max: 1.1);

class Indicador {
  Indicador({
    required this.chave,
    required this.nome,
    required this.unidade,
    required this.valor,
    required this.texto,
    required this.ref,
    required this.comoCalcula,
    required this.dica,
    this.medida,
    this.detalhe = '',
  });
  final String chave, nome, unidade;

  /// Valor mostrado (null = sem dados).
  final double? valor;

  /// Valor já formatado para mostrar.
  final String texto;

  /// O que vai no relógio, quando é diferente do valor (venda: % da referência).
  final double? medida;
  final Referencia ref;
  final String comoCalcula, dica, detalhe;

  double? get noRelogio => medida ?? valor;
  CorFaixa get cor => ref.cor(noRelogio);
}

String _br(double v, [int casas = 1]) {
  final s = v.toStringAsFixed(casas).replaceAll('.', ',');
  final partes = s.split(',');
  final inteiro = partes[0].replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
  return partes.length > 1 ? '$inteiro,${partes[1]}' : inteiro;
}

String _de12Meses(String hoje) {
  final d = DateTime.parse(hoje);
  final de = DateTime.utc(d.year - 1, d.month, d.day + 1);
  return '${de.year}-${de.month.toString().padLeft(2, '0')}-${de.day.toString().padLeft(2, '0')}';
}

bool _nos12(String data, String de, String hoje) => data.length >= 10 && data.compareTo(de) >= 0 && data.compareTo(hoje) <= 0;

/// Resultado do painel, com os dados de apoio usados nos textos.
class PainelIndicadores {
  PainelIndicadores(this.indicadores, this.despesasPorCategoria, this.cabecas, this.area);
  final List<Indicador> indicadores;

  /// Despesas dos últimos 12 meses por categoria, da maior para a menor.
  final List<(String, double)> despesasPorCategoria;
  final int cabecas;
  final double? area;

  int contar(CorFaixa c) => indicadores.where((i) => i.cor == c).length;

  /// Nota de 0 a 100: verde vale 100, amarelo 60, vermelho 20 (sem dado não conta).
  int? get nota {
    final com = indicadores.where((i) => i.cor != CorFaixa.semDado).toList();
    if (com.isEmpty) return null;
    final soma = com.fold(0, (s, i) => s + switch (i.cor) { CorFaixa.verde => 100, CorFaixa.amarelo => 60, _ => 20 });
    return (soma / com.length).round();
  }
}

/// Indicadores da propriedade aberta nos últimos 12 meses até [hoje].
/// [arrobaReferencia]: preço da arroba para comparar a venda (B3 ou do ajuste).
PainelIndicadores painelIndicadores(String hoje, {double? arrobaReferencia}) {
  final pid = Db.pid;
  final de = _de12Meses(hoje);
  final ativos = [
    for (final a in Db.registros('animais'))
      if (_int(a['propriedade_id']) == pid && a['status'] == 'Ativo') a,
  ];
  final cab = ativos.length;

  // Desembolso: custos lançados nos 12 meses ÷ cabeças ÷ 12.
  var custos = 0.0;
  final porCat = <String, double>{};
  for (final c in Db.registros('custos')) {
    if (_int(c['propriedade_id']) != pid) continue;
    final v = _num(c['valor']);
    if (v == null || !_nos12(_dia(c['data']), de, hoje)) continue;
    custos += v;
    final cat = _t(c['categoria']).isEmpty ? 'Outros' : _t(c['categoria']);
    porCat[cat] = (porCat[cat] ?? 0) + v;
  }
  final desembolso = cab == 0 || custos == 0 ? null : custos / cab / 12;

  // GMD global: animais ativos com duas pesagens nos últimos 120 dias.
  final gmd = gmdRecente(hoje);

  // Lotação: UA do rebanho (450 kg) ÷ área de pastagem (cadastro ou piquetes).
  final prop = Db.registro('propriedades', pid);
  var area = _num(prop?['area_pastagem']);
  if (area == null || area <= 0) {
    final soma = lotacaoPiquetes().values.map((l) => l.area ?? 0).fold(0.0, (a, b) => a + b);
    area = soma > 0 ? soma : null;
  }
  final ua = cab == 0 ? 0.0 : orcamentoForrageiro().uaAtual;
  final lotacao = area == null || ua <= 0 ? null : ua / area;

  // Mortalidade: mortes nos 12 meses ÷ (rebanho de hoje + mortos).
  var mortes = 0;
  final vendas = <Reg>[];
  for (final s in Db.registros('saidas')) {
    if (_int(s['propriedade_id']) != pid || !_nos12(_dia(s['data']), de, hoje)) continue;
    if (s['tipo'] == 'Morte') mortes += _int(s['quantidade']) ?? 1;
    if (s['tipo'] == 'Venda') vendas.add(s);
  }
  final mortalidade = cab + mortes == 0 ? null : mortes / (cab + mortes);

  // Valor médio de venda: R$ por arroba das vendas com peso.
  var valorVendas = 0.0, arrobas = 0.0, cabVendidas = 0, valorTodas = 0.0;
  for (final s in vendas) {
    final v = _num(s['bruto']) ?? _num(s['valor_total']) ?? 0;
    final q = _int(s['quantidade']) ?? 0;
    valorTodas += v;
    cabVendidas += q;
    final arr = _num(s['arrobas']) ?? ((_num(s['peso_total']) ?? 0) > 0 ? _num(s['peso_total'])! / 15 : 0);
    if (arr > 0 && v > 0) {
      valorVendas += v;
      arrobas += arr;
    }
  }
  final porArroba = arrobas > 0 ? valorVendas / arrobas : null;
  final refArroba = arrobaReferencia ?? ajustesArroba().$2;
  final porCabeca = cabVendidas > 0 ? valorTodas / cabVendidas : null;

  final indicadores = [
    Indicador(
      chave: 'desembolso',
      nome: 'Desembolso',
      unidade: 'R\$/cab/mês',
      valor: desembolso,
      texto: desembolso == null ? 'sem dados' : 'R\$ ${_br(desembolso, 2)}',
      ref: refDesembolso,
      detalhe: desembolso == null ? 'Lance as despesas em Quanto custa cada cabeça.' : 'R\$ ${_br(custos, 0)} em 12 meses · $cab cab.',
      comoCalcula: 'Despesas lançadas nos últimos 12 meses (Quanto custa cada cabeça) ÷ cabeças de hoje ÷ 12. '
          'Compra de gado não entra. Referência: até R\$ 90 bom, até R\$ 130 atenção.',
      dica: 'Veja abaixo onde o dinheiro mais vai. Cotar insumos e medicamentos com vários fornecedores '
          'e acertar a dieta do cocho costuma ser onde mais se economiza.',
    ),
    Indicador(
      chave: 'gmd',
      nome: 'GMD global',
      unidade: 'kg/dia',
      valor: gmd,
      texto: gmd == null ? 'sem dados' : '${_br(gmd, 3)} kg',
      ref: refGmd,
      detalhe: gmd == null ? 'Pese o gado duas vezes, com 14 dias ou mais de intervalo.' : 'Últimos 120 dias',
      comoCalcula: 'Média do ganho por dia dos animais ativos pesados duas vezes nos últimos 120 dias '
          '(14 dias ou mais entre as pesagens). Referência a pasto: 0,500 kg ou mais bom, de 0,350 a 0,500 atenção.',
      dica: 'Ganho baixo costuma ser pasto cansado ou falta de suplemento na seca. Use o rodízio de piquetes, '
          'o proteinado/sal certo para a época e pese de 60 em 60 dias para ver a resposta.',
    ),
    Indicador(
      chave: 'lotacao',
      nome: 'Lotação',
      unidade: 'UA/ha',
      valor: lotacao,
      texto: lotacao == null ? 'sem dados' : '${_br(lotacao, 2)} UA/ha',
      ref: refLotacao,
      detalhe: lotacao == null
          ? 'Informe a área de pastagem em Propriedades.'
          : '${_br(ua, 0)} UA em ${_br(area!, 1)} ha',
      comoCalcula: 'Peso vivo do rebanho ativo em UA (1 UA = 450 kg; quem não tem pesagem entra pelo peso típico '
          'da categoria) ÷ área de pastagem do cadastro da propriedade (ou a soma das áreas dos piquetes). '
          'Referência: 1,5 UA/ha ou mais bom; a média do Brasil é perto de 1.',
      dica: 'Lotação baixa é pasto sobrando ou degradado. Recuperar e adubar pastagens, dividir em piquetes e '
          'fazer rodízio aumenta a lotação. Confira a capacidade no Orçamento forrageiro (Pastagem).',
    ),
    Indicador(
      chave: 'mortalidade',
      nome: 'Mortalidade',
      unidade: '%',
      valor: mortalidade,
      texto: mortalidade == null ? 'sem dados' : '${_br(mortalidade * 100, 1)}%',
      ref: refMortalidade,
      detalhe: mortalidade == null ? 'Sem rebanho cadastrado.' : '$mortes morte(s) em 12 meses',
      comoCalcula: 'Mortes lançadas nos últimos 12 meses ÷ (cabeças de hoje + mortes). '
          'Referência: até 2% bom, até 4% atenção.',
      dica: 'Anote a causa de cada morte (Mortes) para achar o problema. Calendário sanitário em dia, '
          'cura de umbigo e colostro nos bezerros e atenção na seca derrubam a mortalidade.',
    ),
    Indicador(
      chave: 'venda',
      nome: 'Valor de venda',
      unidade: porArroba != null ? 'R\$/@' : 'R\$/cab',
      valor: porArroba ?? porCabeca,
      medida: porArroba != null && refArroba != null && refArroba > 0 ? porArroba / refArroba : null,
      texto: porArroba != null
          ? 'R\$ ${_br(porArroba, 2)}/@'
          : (porCabeca != null ? 'R\$ ${_br(porCabeca, 0)}/cab' : 'sem vendas'),
      ref: refVenda,
      detalhe: porArroba == null
          ? (porCabeca == null ? 'Nenhuma venda nos últimos 12 meses.' : 'Lance o peso das vendas para comparar por arroba.')
          : (refArroba == null
              ? '$cabVendidas cab. vendidas · sem preço de referência'
              : '$cabVendidas cab. · referência R\$ ${_br(refArroba, 2)}/@'),
      comoCalcula: 'Valor bruto das vendas dos últimos 12 meses ÷ arrobas vendidas (peso ÷ 15, ou as arrobas '
          'lançadas). O relógio compara com a cotação da arroba (B3) ou o preço do ajuste da arroba: '
          'pelo preço ou acima é bom, até 5% abaixo é atenção.',
      dica: 'Antes de vender, veja a Cotação da arroba e o "Vender ou esperar". Vender com rendimento de carcaça '
          'conferido no romaneio e em lotes mais pesados costuma melhorar o preço.',
    ),
  ];
  final cats = porCat.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2));
  return PainelIndicadores(indicadores, cats, cab, area);
}
