// Fiscal e normas: as obrigações do produtor com a Receita (Funrural, ITR,
// Imposto de Renda, LCDPR, nota fiscal, Reforma Tributária) e com a defesa
// agropecuária (PNIB, GTA, brucelose, atualização do rebanho), a agenda de
// prazos e o arquivo das normas em vigor, com o link da fonte.
//
// As normas foram conferidas em [normasConferidasEm]. Quando sair norma nova,
// atualize a lista [normasVigentes] e a data. Datas de anos futuros que a
// Receita ainda não publicou aparecem como "estimada".
import 'financeiro.dart' show relatorioFinanceiro;
import 'agenda_sanitaria.dart' show calendarioSanitario;
import 'calendario_fiscal.dart' show calendarioFiscal, Fonte;
import 'negocio.dart' show funruralPadrao, funruralPfNaData, funruralPfNovo, funruralPfNovoDesde, lembrarAjustesNegocio;
import 'pnib.dart' show etapasPnib;
import 'reforma_tributaria.dart' show limiteProdutorRural, painelReforma;
import 'sanidade_oficial.dart' show Semestre, datasDeclaracao;

double _n(Object? v) => v is num ? v.toDouble() : 0;
String _dois(int n) => n.toString().padLeft(2, '0');
String _hoje() {
  final d = DateTime.now();
  return '${d.year}-${_dois(d.month)}-${_dois(d.day)}';
}

const normasConferidasEm = '2026-12-24';

// ---------- Arquivo das normas ----------

enum TemaNorma { impostos, sanitario }

class Norma {
  const Norma(this.tema, this.numero, this.assunto, this.resumo, this.url, {this.orgao = ''});
  final TemaNorma tema;
  final String numero, assunto, resumo, url, orgao;
}

const normasVigentes = <Norma>[
  // ----- Impostos -----
  Norma(TemaNorma.impostos, 'Lei Complementar nº 214/2025', 'Reforma Tributária: IBS e CBS',
      'Produtor rural (PF ou PJ) com receita abaixo de R\$ 3,6 milhões no ano não é contribuinte do IBS e da CBS, '
          'mas pode optar. O limite é corrigido pelo IPCA. Passou do limite: vira contribuinte no 2º mês seguinte '
          '(excesso de até 20%: só no ano seguinte). 2026 é ano de teste; em 2027 começa a CBS e acabam PIS e Cofins; '
          'o IBS fica em 0,1% em 2027–2028 e substitui ICMS e ISS de 2029 a 2033.',
      'https://www.planalto.gov.br/ccivil_03/leis/lcp/lcp214.htm',
      orgao: 'Presidência da República'),
  Norma(TemaNorma.impostos, 'Ato Conjunto RFB/CGIBS nº 8/2026', 'CNPJ do produtor pessoa física',
      'Produtor rural pessoa física não contribuinte do IBS/CBS fica dispensado de se inscrever no CNPJ de '
          '01/01/2027 a 31/12/2028 e segue emitindo nota com o CPF e a inscrição estadual. Quem optar pelo regime regular não tem a dispensa.',
      'https://www.cgibs.gov.br/upload/arquivos/202611/18223257-ato-conjunto-n-8-2026-dispensa-cnpj-pf-2028-e-tac-assinado-1.pdf',
      orgao: 'Receita Federal e Comitê Gestor do IBS'),
  Norma(TemaNorma.impostos, 'LC nº 224/2025 e IN RFB nº 2.321/2026', 'Funrural (alíquotas desde 01/04/2026)',
      'Pessoa física e segurado especial: 1,63% sobre a venda da produção (1,32% previdência + 0,11% RAT + 0,2% Senar). '
          'Até 31/03/2026 era 1,5%. Pessoa jurídica: 2,23% (era 2,05%). Quem compra de PF desconta na nota.',
      'https://www.legisweb.com.br/legislacao/?id=494154',
      orgao: 'Receita Federal'),
  Norma(TemaNorma.impostos, 'LC nº 239/2026 (altera a LC nº 224/2025)', 'Funrural sobe em 01/03/2027',
      'Aumenta a redução dos benefícios fiscais da LC 224. Pessoa física: 1,76% sobre a venda (1,44% previdência + 0,12% RAT + 0,2% Senar). '
          'Pessoa jurídica: 2,41%. Vale a partir de 01/03/2027 (4º mês depois da publicação, em 24/11/2026). Confira com o contador.',
      'https://www.planalto.gov.br/ccivil_03/leis/lcp/lcp239.htm',
      orgao: 'Presidência da República'),
  Norma(TemaNorma.impostos, 'Lei nº 5.868/1972 e Lei nº 10.267/2001', 'CCIR (Certificado de Cadastro de Imóvel Rural)',
      'Emitido todo ano pelo Incra (SNCR), com taxa que vence em 30 dias. Exigido para vender, arrendar, hipotecar, desmembrar ou pegar crédito rural. '
          'Em 2026 a emissão abriu em 19/05.',
      'https://www.gov.br/pt-br/servicos/emitir-o-certificado-de-cadastro-de-imovel-rural-ccir',
      orgao: 'Incra'),
  Norma(TemaNorma.impostos, 'Lei nº 8.212/1991, art. 25', 'Funrural: receita ou folha',
      'O produtor que tem empregados escolhe todo ano, em janeiro, se recolhe sobre a venda da produção ou sobre a folha. '
          'A escolha vale o ano todo. O Senar (0,2%) é sempre sobre a venda.',
      'https://www.planalto.gov.br/ccivil_03/leis/l8212cons.htm',
      orgao: 'Presidência da República'),
  Norma(TemaNorma.impostos, 'IN RFB nº 2.330/2026', 'ITR: declaração de 2026',
      'DITR entregue de 10/08 a 30/09/2026, só pela internet, com o recibo do CAR. Atraso: multa de 1% ao mês sobre o imposto, mínimo R\$ 50. '
          'Quota única ou 1ª quota vence no último dia do prazo.',
      'https://www.normaslegais.com.br/legislacao/instrucao-normativa-rfb-2330-2026.htm',
      orgao: 'Receita Federal'),
  Norma(TemaNorma.impostos, 'Lei nº 9.393/1996', 'ITR (lei do imposto)',
      'Imposto anual sobre o imóvel rural, apurado pela área e pelo grau de utilização da terra.',
      'https://www.planalto.gov.br/ccivil_03/leis/l9393.htm',
      orgao: 'Presidência da República'),
  Norma(TemaNorma.impostos, 'IN RFB nº 2.312/2026', 'Imposto de Renda 2026 (ano-base 2025)',
      'Entrega de 23/03 a 29/05/2026. Quem vai compensar prejuízo da atividade rural não pode usar o modelo simplificado.',
      'https://documentacao.senior.com.br/exigenciaslegais/noticias/federal/2026/2026-03-16-receita-federal-define-regras-do-irrf-2026-e-altera-prazos-de-declaracoes-especificas',
      orgao: 'Receita Federal'),
  Norma(TemaNorma.impostos, 'Lei nº 8.023/1990', 'Atividade rural no Imposto de Renda',
      'O resultado da atividade rural é apurado pelo livro caixa (receitas menos despesas) ou, por opção, em 20% da receita bruta.',
      'https://www.planalto.gov.br/ccivil_03/leis/l8023.htm',
      orgao: 'Presidência da República'),
  Norma(TemaNorma.impostos, 'IN RFB nº 1.848/2018 (alterada pela IN nº 1.903/2019)', 'Livro Caixa Digital (LCDPR)',
      'Obrigatório para quem tem receita bruta da atividade rural acima de R\$ 4,8 milhões no ano. Assinado com certificado digital e entregue até o fim do prazo do Imposto de Renda.',
      'https://www.ibet.com.br/?p=69323',
      orgao: 'Receita Federal'),
  Norma(TemaNorma.impostos, 'Legislação de cada estado (Sefaz)', 'Nota fiscal eletrônica do produtor',
      'Desde 05/01/2026 todo produtor rural emite nota eletrônica (NF-e modelo 55 ou NFC-e 65) no lugar do talão de papel (modelo 4). '
          'Venda para outro estado sempre exige NF-e. Cada estado tem o seu emissor.',
      'https://cnabrasil.org.br/noticias/sistema-faesc-senar-alerta-para-o-prazo-da-obrigatoriedade-da-nota-fiscal-eletronica',
      orgao: 'Secretarias da Fazenda'),
  // ----- Sanitário e rastreabilidade -----
  Norma(TemaNorma.sanitario, 'Lei nº 12.097/2009', 'Rastreabilidade da cadeia de bovinos e búfalos',
      'Base legal da rastreabilidade: identificação dos animais e registro da movimentação. O PNIB põe a lei em prática animal por animal.',
      'https://www.planalto.gov.br/ccivil_03/_ato2007-2010/2009/lei/l12097.htm',
      orgao: 'Presidência da República'),
  Norma(TemaNorma.sanitario, 'Portaria SDA/MAPA nº 1.730/2026', 'PNIB: cronograma adiado em um ano',
      'Até 31/12/2027 os estados adequam seus sistemas; 2028–2030 obrigatório para os vacinados contra brucelose e protocolos privados homologados; '
          '2031–2033 etapa final; a partir de 01/01/2034 proibido movimentar bovino ou búfalo sem identificação individual e cadastro. Publicada no DOU de 24/12/2026.',
      'https://www.in.gov.br/web/dou/-/portaria-sda/mapa-n-1.730-de-23-de-dezembro-de-2026-752636820',
      orgao: 'MAPA'),
  Norma(TemaNorma.sanitario, 'Portaria SDA/MAPA nº 1.331/2025', 'PNIB: portaria original',
      'Criou o cronograma do PNIB (antes com proibição em 01/01/2033). As datas valem agora pela Portaria nº 1.730/2026.',
      'https://www.in.gov.br/en/web/dou/-/portaria-sda/mapa-n-1.331-de-21-de-julho-de-2025-643581903',
      orgao: 'MAPA'),
  Norma(TemaNorma.sanitario, 'Plano Estratégico PNIB 2025–2032', 'PNIB: brinco, número e dados',
      'Brinco amarelo inviolável (bandeira ou botton eletrônico, ou dois visuais), número 076 + 12 dígitos gratuito na Base Central. '
          'Dados: espécie, sexo, mês/ano de nascimento, datas de cadastro, identificação e baixa, importado e se nasceu na propriedade.',
      'https://www.gov.br/agricultura/pt-br/assuntos/sanidade-animal-e-vegetal/saude-animal/rastreabilidade-animal/pnib-1/PNIBVersofinalDEFESOELEITORAL.pdf',
      orgao: 'MAPA'),
  Norma(TemaNorma.sanitario, 'Portaria SDA/MAPA nº 1.633/2026', 'Campanha nacional da brucelose',
      'Vacinação obrigatória de fêmeas bovinas e bubalinas de 3 a 8 meses (B19 ou RB51), por veterinário cadastrado. '
          '1º semestre: vacinar até 30/06 e comprovar até 10/07. 2º semestre: até 31/12 e comprovar até 10/01. A GTA depende da comprovação.',
      'https://www.gov.br/agricultura/pt-br/assuntos/sanidade-animal-e-vegetal/saude-animal/programas-de-saude-animal/pncebt/principais-normas-pncebt/portaria-1-633-de-12-de-junho-de-2026.pdf',
      orgao: 'MAPA'),
  Norma(TemaNorma.sanitario, 'Instrução Normativa MAPA nº 9/2021', 'GTA e e-GTA',
      'Modelo nacional da Guia de Trânsito Animal e da e-GTA. Todo trânsito de bovinos e búfalos precisa de GTA. Cada estado complementa as regras.',
      'https://www.gov.br/agricultura/pt-br/assuntos/sanidade-animal-e-vegetal/saude-animal/transito-animal/cgtqa-legis/in-mapa-no-9-16-06-2021.pdf',
      orgao: 'MAPA'),
  Norma(TemaNorma.sanitario, 'Reconhecimento OMSA (29/05/2025)', 'Febre aftosa: livre sem vacinação',
      'O Brasil é livre de febre aftosa sem vacinação. A vacina saiu do calendário e a atualização do rebanho no órgão estadual passou a ser '
          'obrigatória (em vários estados a GTA fica bloqueada sem ela).',
      'https://cnabrasil.org.br/noticias/para-cna-brasil-livre-de-aftosa-sem-vacinacao-e-uma-conquista-historica-para-a-pecuaria-e-para-o-pais',
      orgao: 'OMSA e MAPA'),
  Norma(TemaNorma.sanitario, 'Decreto nº 5.741/2006', 'Sistema Unificado de Atenção à Sanidade Agropecuária (SUASA)',
      'Organiza a defesa agropecuária entre União, estados e municípios: é a base das atribuições dos órgãos estaduais (ADAB, Agrodefesa, Adapec…).',
      'http://www.planalto.gov.br/ccivil_03/_Ato2004-2006/2006/Decreto/D5741.htm',
      orgao: 'Presidência da República'),
];

// ---------- Funrural ----------

const funruralPfAnterior = 1.5;

/// Percentual da pessoa física em vigor no dia (1,63% até 28/02/2027; 1,76% depois).
double funruralPfVigente({String? hoje}) => funruralPfNaData(hoje ?? _hoje());
String funruralVigenteDesde({String? hoje}) =>
    (hoje ?? _hoje()).compareTo(funruralPfNovoDesde) >= 0 ? funruralPfNovoDesde : '2026-04-01';

/// O percentual lembrado nas vendas está abaixo do que vale hoje.
bool funruralDesatualizado({String? hoje}) => funruralPadrao(hoje: hoje) < funruralPfVigente(hoje: hoje) - 0.001;

/// Falta pouco para o Funrural subir (até 60 dias antes) e as vendas ainda usam o percentual antigo.
bool funruralVaiSubir({String? hoje}) {
  final d = hoje ?? _hoje();
  final dias = DateTime.parse(funruralPfNovoDesde).difference(DateTime.parse(d)).inDays;
  return dias > 0 && dias <= 60 && funruralPadrao(hoje: d) < funruralPfNovo - 0.001;
}

Future<void> atualizarFunrural({String? hoje}) => lembrarAjustesNegocio({'funrural_pct': funruralPfVigente(hoje: hoje)});

// ---------- Limites ----------

const limiteLcdpr = 4800000.0;

class SituacaoFiscal {
  SituacaoFiscal(this.faturamento12m, this.receitaAno, this.ano, this.funruralUsado);
  final double faturamento12m, receitaAno, funruralUsado;
  final int ano;

  bool get contribuinteIbsCbs => faturamento12m >= limiteProdutorRural;
  double get pctLimiteIbs => faturamento12m / limiteProdutorRural;
  bool get obrigadoLcdpr => receitaAno > limiteLcdpr;
  double get pctLimiteLcdpr => receitaAno / limiteLcdpr;
}

SituacaoFiscal situacaoFiscal({String? hoje}) {
  final dia = hoje ?? _hoje();
  final ano = int.parse(dia.substring(0, 4));
  var rec = 0.0;
  for (final m in relatorioFinanceiro(ano, todasPropriedades: true, fiscal: true).movimentos) {
    if (m['tipo'] == 'Receita') rec += _n(m['valor']);
  }
  return SituacaoFiscal(painelReforma(dia).faturamento12m, rec, ano, funruralPadrao());
}

// ---------- Agenda ----------

class PrazoFiscal {
  const PrazoFiscal(this.data, this.titulo, this.detalhe, this.tema, {this.estimada = false, this.recomendada = false});
  final String data, titulo, detalhe;
  final TemaNorma tema;

  /// Data de um ano em que a norma ainda não saiu (repete a do ano anterior).
  final bool estimada;

  /// Boa prática de manejo (Agenda Sanitária), não é obrigação.
  final bool recomendada;
}

/// Prazos de [hoje] até [meses] meses à frente: os do calendário fiscal de
/// cada ano, as datas de declaração do rebanho do estado e os marcos da
/// reforma e do PNIB.
/// [tema]: só os fiscais ou só os sanitários; sem tema, todos. [recomendadas]:
/// inclui as boas práticas da Agenda Sanitária.
List<PrazoFiscal> agendaFiscal({String? hoje, int meses = 14, TemaNorma? tema, bool recomendadas = false}) {
  final dia = hoje ?? _hoje();
  final ini = DateTime.parse(dia);
  final fim = DateTime(ini.year, ini.month + meses, ini.day);
  final ate = '${fim.year}-${_dois(fim.month)}-${_dois(fim.day)}';
  final temDatasDoEstado = datasDeclaracao().isNotEmpty;
  final r = <PrazoFiscal>[];
  for (var ano = ini.year; ano <= fim.year; ano++) {
    for (final p in [...calendarioFiscal(ano), ...calendarioSanitario(ano)]) {
      if (p.fonte == Fonte.recomendada && !recomendadas) continue;
      // Quem cadastrou as datas do estado vê só as dele.
      if (p.fonte == Fonte.doEstado && temDatasDoEstado) continue;
      if (p.titulo.startsWith('PNIB') || p.titulo.startsWith('Começa a cobrança da CBS')) continue; // vêm abaixo
      var data = p.data;
      // Comprovação da brucelose: o estado pode ter outro prazo.
      if (p.titulo.startsWith('Comprovar a vacinação da brucelose (2º')) data = Semestre(ano - 1, 2).prazoComprovacao;
      if (p.titulo.startsWith('Comprovar a vacinação da brucelose (1º')) data = Semestre(ano, 1).prazoComprovacao;
      r.add(PrazoFiscal(data, p.titulo, p.detalhe, p.tema,
          estimada: p.fonte == Fonte.estimada || p.fonte == Fonte.doEstado, recomendada: p.fonte == Fonte.recomendada));
    }
  }
  for (final d in datasDeclaracao()) {
    r.add(PrazoFiscal(d, 'Atualização / declaração do rebanho', 'No órgão de defesa do estado (sem ela a GTA pode travar).',
        TemaNorma.sanitario));
  }
  r.addAll(const [
    PrazoFiscal('2027-01-01', 'Começa a cobrança da CBS', 'PIS e Cofins acabam; IBS a 0,1% em 2027 e 2028.', TemaNorma.impostos),
    PrazoFiscal('2028-12-31', 'Fim da dispensa do CNPJ do produtor pessoa física',
        'Para o não contribuinte do IBS/CBS (Ato Conjunto RFB/CGIBS nº 8/2026).', TemaNorma.impostos),
    PrazoFiscal('2029-01-01', 'IBS começa a substituir ICMS e ISS', 'Transição até 2032; em 2033 o ICMS e o ISS acabam.', TemaNorma.impostos),
  ]);
  for (final e in etapasPnib.skip(2)) {
    r.add(PrazoFiscal(e.inicio, 'PNIB · ${e.titulo}', e.detalhe, TemaNorma.sanitario));
  }
  final vistos = <String>{};
  return [
    for (final p in r..sort((a, b) => a.data.compareTo(b.data)))
      if ((tema == null || p.tema == tema) && p.data.compareTo(dia) >= 0 && p.data.compareTo(ate) <= 0 &&
          vistos.add('${p.data}|${p.titulo}'))
        p,
  ];
}

// ---------- Arquivo para baixar ----------

String _html(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/// Página (HTML) com as normas em vigor e a agenda, para imprimir ou guardar.
String arquivoNormasHtml({String? hoje}) {
  final dia = hoje ?? _hoje();
  String br(String iso) => '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
  final b = StringBuffer()
    ..write('<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Normas em vigor · Eito</title>'
        '<style>body{font-family:Arial,sans-serif;max-width:860px;margin:24px auto;padding:0 16px;color:#0B1F14}'
        'h1{color:#00602A}h2{color:#002776;border-bottom:3px solid #FFDF00;padding-bottom:4px}'
        '.n{margin:14px 0;padding:10px 12px;border-left:4px solid #009C3B;background:#F5F8F3}'
        '.n b{display:block}.o{color:#555;font-size:13px}td{padding:4px 8px;border-bottom:1px solid #ddd;vertical-align:top}'
        'a{color:#002776}</style></head><body>')
    ..write('<h1>Fiscal e normas em vigor · Eito Gestão Rural</h1>')
    ..write('<p class="o">Normas conferidas em ${br(normasConferidasEm)} · arquivo gerado em ${br(dia)}. '
        'Não substitui o contador nem o órgão de defesa do estado.</p>');
  for (final (tema, titulo) in [(TemaNorma.impostos, 'Impostos e obrigações com a Receita'), (TemaNorma.sanitario, 'Sanidade e rastreabilidade')]) {
    b.write('<h2>${_html(titulo)}</h2>');
    for (final n in normasVigentes.where((n) => n.tema == tema)) {
      b.write('<div class="n"><b>${_html(n.numero)} · ${_html(n.assunto)}</b>${_html(n.resumo)}'
          '<div class="o">${_html(n.orgao)} · <a href="${_html(n.url)}">${_html(n.url)}</a></div></div>');
    }
  }
  b.write('<h2>Agenda dos próximos meses</h2><table>');
  for (final p in agendaFiscal(hoje: dia)) {
    b.write('<tr><td>${br(p.data)}${p.estimada ? ' (estimada)' : ''}</td><td><b>${_html(p.titulo)}</b><br>${_html(p.detalhe)}</td></tr>');
  }
  b.write('</table></body></html>');
  return b.toString();
}

