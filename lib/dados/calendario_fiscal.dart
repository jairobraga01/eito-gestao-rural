// Agendas do pecuarista: os prazos do ano mês a mês e o checklist do fim de
// cada mês, que o dono marca no app (config/checklist_<agenda>_AAAA).
// - Agenda Fiscal: Receita e Incra (calendarioFiscal, checklistMensal).
// - Agenda Sanitária: defesa agropecuária e manejo sanitário (agenda_sanitaria.dart).
//
// É a mesma lista do PDF e das páginas do site (web/calendario-fiscal.html e
// web/agenda-sanitaria.html) e do robô dos avisos no celular, que leem
// web/<arquivo>-AAAA.json. Mudou aqui: rode o teste
// test/calendario_fiscal_test.dart com ATUALIZAR_CALENDARIO=1 para regravar
// o .json e o .ics.
import 'db.dart';
import 'fiscal.dart' show TemaNorma;
import 'negocio.dart' show funruralPfNovo, funruralPfNovoDesde;

String _dois(int n) => n.toString().padLeft(2, '0');

const nomesMes = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
const siglasMes = ['JAN', 'FEV', 'MAR', 'ABR', 'MAI', 'JUN', 'JUL', 'AGO', 'SET', 'OUT', 'NOV', 'DEZ'];

/// Como a data foi obtida.
enum Fonte {
  /// Data fixa em lei ou norma já publicada.
  oficial,

  /// A Receita ou o Incra ainda não publicaram: repete o costume dos anos anteriores.
  estimada,

  /// Muda de estado para estado (o produtor confere no órgão do seu estado).
  doEstado,

  /// Boa prática de manejo, não é lei (confira com o veterinário).
  recomendada,
}

class PrazoDoAno {
  const PrazoDoAno(this.data, this.titulo, this.detalhe, this.tema, {this.fonte = Fonte.oficial, this.inicio});
  final String data, titulo, detalhe;
  final TemaNorma tema;
  final Fonte fonte;

  /// Começo do período, quando o prazo é uma janela (ex.: entrega do ITR).
  final String? inicio;

  int get mes => int.parse(data.substring(5, 7));
  bool get estimada => fonte == Fonte.estimada;
}

/// Datas já publicadas. Sem a do ano, vale a estimativa pelo costume.
const fimIrpfPublicado = {2026: '2026-05-29'};
const inicioIrpfPublicado = {2026: '2026-03-23'};
const fimItrPublicado = {2026: '2026-09-30'};
const inicioItrPublicado = {2026: '2026-08-10'};

/// Último dia útil (seg–sex) do mês, sem contar feriados.
String ultimoDiaUtil(int ano, int mes) {
  var d = DateTime(ano, mes + 1, 0);
  while (d.weekday > 5) {
    d = d.subtract(const Duration(days: 1));
  }
  return '${d.year}-${_dois(d.month)}-${_dois(d.day)}';
}

/// Prazos fiscais nacionais do ano [ano] (Receita e Incra), em ordem de data.
/// Os sanitários ficam na Agenda Sanitária.
List<PrazoDoAno> calendarioFiscal(int ano) => [
      for (final p in _calendarioCompleto(ano))
        if (p.tema == TemaNorma.impostos) p,
    ];

/// Prazos oficiais (fiscais e sanitários) do ano.
List<PrazoDoAno> prazosOficiaisDoAno(int ano) => _calendarioCompleto(ano);

List<PrazoDoAno> _calendarioCompleto(int ano) {
  final a = ano, ant = ano - 1;
  final r = <PrazoDoAno>[
    PrazoDoAno('$a-01-10', 'Comprovar a vacinação da brucelose (2º semestre de $ant)',
        'No órgão de defesa do estado, com o atestado do veterinário. Sem comprovar, a GTA pode travar.', TemaNorma.sanitario),
    PrazoDoAno('$a-01-31', 'Escolher o Funrural de $a: venda ou folha',
        'Quem tem empregados escolhe em janeiro e a escolha vale o ano todo. Sem escolha, vale o desconto na venda.',
        TemaNorma.impostos),
    PrazoDoAno('$a-01-31', 'Fechar o livro caixa de $ant e separar as notas',
        'Receitas e despesas da atividade rural de $ant, notas de compra e venda, GTAs e o estoque do rebanho em 31/12.',
        TemaNorma.impostos),
    PrazoDoAno(inicioIrpfPublicado[a] ?? '$a-03-16', 'Começa a entrega do Imposto de Renda $a',
        'Ano-base $ant. Leve ao contador o livro caixa, o estoque do rebanho e as dívidas da atividade rural.', TemaNorma.impostos,
        fonte: inicioIrpfPublicado.containsKey(a) ? Fonte.oficial : Fonte.estimada),
    PrazoDoAno('$a-05-15', 'Atualização do rebanho no órgão do estado',
        'Muitos estados pedem em maio (e de novo em novembro). Cadastre as datas do seu estado em Vacinação obrigatória.',
        TemaNorma.sanitario, fonte: Fonte.doEstado),
    PrazoDoAno(fimIrpfPublicado[a] ?? ultimoDiaUtil(a, 5), 'Fim do prazo do Imposto de Renda e do LCDPR',
        'Atividade rural no IRPF (ano-base $ant). LCDPR assinado com certificado digital se a receita rural passou de R\$ 4,8 milhões. '
            'Quota única ou 1ª quota do imposto no mesmo dia.',
        TemaNorma.impostos, fonte: fimIrpfPublicado.containsKey(a) ? Fonte.oficial : Fonte.estimada,
        inicio: inicioIrpfPublicado[a]),
    PrazoDoAno('$a-06-15', 'CCIR $a: emitir e pagar a taxa',
        'O Incra costuma liberar entre maio e junho; a taxa vence em 30 dias. O CCIR quitado é exigido para vender, '
            'arrendar, hipotecar ou pegar crédito rural.',
        TemaNorma.impostos, fonte: Fonte.estimada),
    PrazoDoAno('$a-06-30', 'Fim da vacinação da brucelose (1º semestre)',
        'Bezerras de 3 a 8 meses, com veterinário cadastrado.', TemaNorma.sanitario),
    PrazoDoAno('$a-07-10', 'Comprovar a vacinação da brucelose (1º semestre de $a)', 'No órgão de defesa do estado.',
        TemaNorma.sanitario),
    PrazoDoAno('$a-07-31', 'Conferir o CAR e o CAFIR antes do ITR',
        'Recibo do CAR em dia e o CAFIR com a área certa (comprou, vendeu ou arrendou área? Atualize antes de declarar).',
        TemaNorma.impostos),
    PrazoDoAno(fimItrPublicado[a] ?? '$a-09-30', 'Fim do prazo da declaração do ITR $a',
        'Entrega pela internet a partir de meados de agosto, com o recibo do CAR. Quota única ou 1ª quota no mesmo dia. '
            'Atraso: multa de 1% ao mês, mínimo R\$ 50.',
        TemaNorma.impostos, fonte: fimItrPublicado.containsKey(a) ? Fonte.oficial : Fonte.estimada,
        inicio: inicioItrPublicado[a] ?? '$a-08-16'),
    PrazoDoAno('$a-10-31', 'Planejar os impostos de ${a + 1} com o contador',
        'Livro caixa ou 20% da receita, vender ou segurar gado até dezembro, opção pelo IBS/CBS e Funrural na folha ou na venda.',
        TemaNorma.impostos),
    PrazoDoAno('$a-11-15', 'Atualização do rebanho no órgão do estado (2ª etapa)',
        'Nos estados que pedem duas vezes no ano. Confira a data do seu estado.', TemaNorma.sanitario, fonte: Fonte.doEstado),
    PrazoDoAno('$a-11-30', 'Revisar contratos de arrendamento, parceria e venda',
        'Contratos vencendo, reajustes e o que entra como receita ou despesa da atividade rural.', TemaNorma.impostos),
    PrazoDoAno('$a-12-31', 'Fim da vacinação da brucelose (2º semestre)', 'Bezerras de 3 a 8 meses.', TemaNorma.sanitario),
    PrazoDoAno('$a-12-31', 'Contar o rebanho em 31/12',
        'Inventário por categoria e valor: entra no Imposto de Renda e no balanço da fazenda. O Eito tira pronto em Rebanho.',
        TemaNorma.impostos),
  ];
  // Marcos de anos certos.
  if (a == 2027) {
    r.addAll(const [
      PrazoDoAno('2027-01-01', 'Começa a cobrança da CBS',
          'PIS e Cofins acabam; IBS a 0,1% em 2027 e 2028. Produtor abaixo de R\$ 3,6 milhões não é contribuinte, mas pode optar.',
          TemaNorma.impostos),
      PrazoDoAno('2027-01-01', 'PNIB: brinco oficial nas fêmeas vacinadas contra brucelose',
          'Começa a etapa obrigatória em grupos (2027–2029): número oficial 076 antes da primeira movimentação.',
          TemaNorma.sanitario),
      PrazoDoAno(funruralPfNovoDesde, 'Funrural da pessoa física sobe para 1,76%',
          'LC nº 239/2026: 1,44% previdência + 0,12% RAT + 0,2% Senar. Pessoa jurídica: 2,41%. Confira com o contador e ajuste no Eito.',
          TemaNorma.impostos),
    ]);
  }
  return r..sort((x, y) => x.data.compareTo(y.data));
}

// ---------- Checklist do fim do mês ----------

class ItemChecklist {
  const ItemChecklist(this.id, this.titulo, this.detalhe, {this.quem = '', this.grupo = '', this.mes, this.prazo});
  final String id, titulo, detalhe;

  /// Itens que aparecem juntos e deixam de valer juntos (ex.: [grupoFolha]).
  final String grupo;

  /// Só neste mês do ano (null: todo mês).
  final int? mes;

  /// Vencimento (aaaa-mm-dd) do item do mês fechado.
  final String Function(int ano, int mes)? prazo;

  /// Para quem vale (vazio: todo produtor).
  final String quem;
}

const checklistMensal = [
  ItemChecklist('notas_compra', 'Notas de compra lançadas', 'Insumos, remédios, gado e serviços, com o número da nota.'),
  ItemChecklist('notas_venda', 'Notas de venda emitidas e lançadas', 'NF-e de cada venda de gado, com o Funrural conferido.'),
  ItemChecklist('extrato', 'Extrato do banco conferido', 'Cada entrada e saída do banco tem o seu lançamento.'),
  ItemChecklist('livro_caixa', 'Livro caixa / LCDPR em dia', 'Receitas e despesas da atividade rural fechadas no mês.'),
  ItemChecklist('rebanho', 'Rebanho batendo', 'Nascimentos, mortes, compras e vendas lançados; contagem igual ao app.'),
  ItemChecklist('gta', 'GTAs e documentos guardados', 'GTA, romaneio e nota de cada saída e entrada anexados.'),
  ItemChecklist('folha_esocial', 'eSocial', 'Folha do mês enviada e fechada.', quem: _temEmpregados, grupo: grupoFolha, prazo: prazoEsocial),
  ItemChecklist('folha_fgts', 'Guia do FGTS', 'Paga por Pix, no FGTS Digital.', quem: _temEmpregados, grupo: grupoFolha, prazo: prazoFgtsEDarf),
  ItemChecklist('folha_darf', 'DARF da DCTFWeb', 'Envie a DCTFWeb para gerar o DARF do INSS.', quem: _temEmpregados, grupo: grupoFolha, prazo: prazoFgtsEDarf),
  ItemChecklist('folha_13', 'Folha do 13º', 'eSocial, DCTFWeb e DARF do 13º.',
      quem: _temEmpregados, grupo: grupoFolha, mes: 12, prazo: prazoDecimo),
];

const _temEmpregados = 'quem tem empregados';
const grupoFolha = 'folha', tituloFolha = 'Folha, eSocial e DCTFWeb';

/// Os itens que valem no mês (o 13º só aparece em dezembro).
List<ItemChecklist> itensDoMes(List<ItemChecklist> itens, int mes) => [for (final i in itens) if (i.mes == null || i.mes == mes) i];

// ---------- Prazos da folha ----------

/// Dia com expediente bancário: fora fim de semana, feriado nacional, Carnaval e Corpus Christi.
bool ehDiaUtil(DateTime dia) {
  final d = DateTime.utc(dia.year, dia.month, dia.day);
  if (d.weekday > 5) return false;
  if (const {'01-01', '04-21', '05-01', '09-07', '10-12', '11-02', '11-15', '11-20', '12-25'}.contains('${_dois(d.month)}-${_dois(d.day)}')) {
    return false;
  }
  return !const {-48, -47, -2, 60}.contains(d.difference(_pascoa(d.year)).inDays);
}

DateTime _pascoa(int ano) {
  final a = ano % 19, b = ano ~/ 100, c = ano % 100;
  final h = (19 * a + b - b ~/ 4 - (b - (b + 8) ~/ 25 + 1) ~/ 3 + 15) % 30;
  final l = (32 + 2 * (b % 4) + 2 * (c ~/ 4) - h - c % 4) % 7;
  final n = h + l - 7 * ((a + 11 * h + 22 * l) ~/ 451) + 114;
  return DateTime.utc(ano, n ~/ 31, n % 31 + 1);
}

String _diaUtil(DateTime d, int passo) {
  while (!ehDiaUtil(d)) {
    d = d.add(Duration(days: passo));
  }
  return '${d.year}-${_dois(d.month)}-${_dois(d.day)}';
}

/// Dia 15 do mês seguinte; sem expediente, o próximo dia útil.
String prazoEsocial(int ano, int mes) => _diaUtil(DateTime.utc(ano, mes + 1, 15), 1);

/// Dia 20 do mês seguinte; sem expediente, o dia útil anterior.
String prazoFgtsEDarf(int ano, int mes) => _diaUtil(DateTime.utc(ano, mes + 1, 20), -1);

/// 20 de dezembro do próprio ano, antecipado.
String prazoDecimo(int ano, int mes) => _diaUtil(DateTime.utc(ano, 12, 20), -1);

/// Uma agenda (fiscal ou sanitária): prazos do ano, checklist do mês e arquivos do site.
class Agenda {
  const Agenda({
    required this.id,
    required this.titulo,
    required this.lema,
    required this.assuntos,
    required this.prazos,
    required this.checklist,
    required this.arquivo,
    required this.pagina,
  });

  /// Chave no config (checklist_<id>_AAAA).
  final String id;
  final String titulo, lema, assuntos;
  final List<PrazoDoAno> Function(int ano) prazos;
  final List<ItemChecklist> checklist;

  /// Nome dos arquivos no site (web/<arquivo>-AAAA.json, .ics e marketing/<arquivo>-AAAA.pdf).
  final String arquivo;

  /// Página do site que libera o PDF.
  final String pagina;
}

const agendaFiscalDef = Agenda(
  id: 'fiscal',
  titulo: 'Agenda Fiscal do Pecuarista',
  lema: 'Nenhum prazo passa da porteira',
  assuntos: 'Imposto de Renda, LCDPR, ITR, CCIR, CAR, Funrural e reforma tributária',
  prazos: calendarioFiscal,
  checklist: checklistMensal,
  arquivo: 'calendario-fiscal',
  pagina: 'calendario-fiscal.html',
);

/// O mês tem prazo oficial (não conta boa prática nem data do estado)?
bool mesComPrazoOficial(List<PrazoDoAno> prazos, int mes) =>
    prazos.any((p) => p.mes == mes && (p.fonte == Fonte.oficial || p.fonte == Fonte.estimada));

String _chaveConfig(Agenda ag, int ano) => 'checklist_${ag.id}_$ano';

/// Itens marcados no ano, como "MM|id".
Set<String> checklistFeitos(int ano, {Agenda agenda = agendaFiscalDef}) =>
    {for (final c in (Db.registro('config', _chaveConfig(agenda, ano))?['feitos'] as List?) ?? const []) ..._chavesDe('$c')};

/// A folha era um item só: o que foi marcado antes vale para todos os itens dela.
List<String> _idsDe(String id) => id == grupoFolha ? [for (final i in checklistMensal) if (i.grupo == grupoFolha) i.id] : [id];
List<String> _chavesDe(String chave) {
  if (!chave.endsWith('|$grupoFolha')) return [chave];
  final mes = int.parse(chave.split('|').first);
  return [for (final i in itensDoMes(checklistMensal, mes)) if (i.grupo == grupoFolha) chaveChecklist(mes, i.id)];
}

/// Quem marcou cada item ("MM|id" → "Nome · AAAA-MM-DD"): o dono vê o que o
/// contador ou o veterinário marcaram.
Map<String, String> checklistPor(int ano, {Agenda agenda = agendaFiscalDef}) {
  final m = Db.registro('config', _chaveConfig(agenda, ano))?['por'];
  return m is Map ? {for (final e in m.entries) for (final k in _chavesDe('${e.key}')) k: '${e.value}'} : {};
}

String chaveChecklist(int mes, String id) => '${_dois(mes)}|$id';

Future<void> _salvarChecklist(int ano, Agenda agenda, {Set<String>? feitos, Set<String>? ignorar, Map<String, String>? por}) =>
    Db.salvarConfig(_chaveConfig(agenda, ano), {
      'feitos': (feitos ?? checklistFeitos(ano, agenda: agenda)).toList()..sort(),
      'ignorar': (ignorar ?? checklistIgnorados(ano, agenda: agenda)).toList()..sort(),
      'por': por ?? checklistPor(ano, agenda: agenda),
    });

Future<void> marcarChecklist(int ano, int mes, String id, bool feito, {Agenda agenda = agendaFiscalDef}) =>
    marcarVariosChecklist(ano, mes, [id], feito, agenda: agenda);

/// Marca (ou desmarca) vários itens do mês numa gravação só, guardando quem marcou.
Future<void> marcarVariosChecklist(int ano, int mes, Iterable<String> ids, bool feito, {Agenda agenda = agendaFiscalDef}) {
  final f = checklistFeitos(ano, agenda: agenda), por = checklistPor(ano, agenda: agenda);
  final hoje = DateTime.now().toIso8601String().substring(0, 10);
  final quem = Db.autor?.nome ?? (Db.papel.value == 'dono' ? 'Dono' : Db.papel.value);
  for (final id in ids) {
    final k = chaveChecklist(mes, id);
    if (feito) {
      f.add(k);
      por[k] = '$quem · $hoje';
    } else {
      f.remove(k);
      por.remove(k);
    }
  }
  return _salvarChecklist(ano, agenda, feitos: f, por: por);
}

/// Itens que o produtor marcou como "não se aplica" (ex.: sem empregados).
Set<String> checklistIgnorados(int ano, {Agenda agenda = agendaFiscalDef}) =>
    {for (final c in (Db.registro('config', _chaveConfig(agenda, ano))?['ignorar'] as List?) ?? const []) ..._idsDe('$c')};

Future<void> ignorarItemChecklist(int ano, String id, bool ignorar, {Agenda agenda = agendaFiscalDef}) {
  final i = checklistIgnorados(ano, agenda: agenda);
  ignorar ? i.addAll(_idsDe(id)) : i.removeAll(_idsDe(id));
  return _salvarChecklist(ano, agenda, ignorar: i);
}

// ---------- Checklist que se marca sozinho com os lançamentos ----------

String _t(Object? v) => v == null ? '' : '$v';
String _diaDe(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

/// Itens do mês que os lançamentos já mostram como feitos (só marca quando há
/// o que conferir e tudo está em ordem; sem lançamento no mês, fica para o produtor).
Set<String> checklistAutomatico(int ano, int mes, {Agenda agenda = agendaFiscalDef}) {
  final pref = '$ano-${_dois(mes)}';
  bool doMes(Reg r) => _diaDe(r['data']).startsWith(pref);
  bool daFazenda(Reg r) => r['propriedade_id'] == null || _int(r['propriedade_id']) == Db.pid;
  final saidas = [for (final s in Db.registros('saidas')) if (doMes(s) && daFazenda(s)) s];
  final vendas = [for (final s in saidas) if (s['tipo'] == 'Venda') s];
  final entradas = [for (final e in Db.registros('entradas')) if (doMes(e) && daFazenda(e)) e];
  final comGta = [...vendas, ...entradas];
  final r = <String>{};
  if (comGta.isNotEmpty && comGta.every((x) => _t(x['gta']).trim().isNotEmpty)) r.add('gta');
  if (agenda.id == 'fiscal') {
    if (vendas.isNotEmpty && vendas.every((v) => _t(v['nota_fiscal']).trim().isNotEmpty)) r.add('notas_venda');
    final fechado = _t(Db.configFin('contas_ajustes')?['fechado_ate']);
    if (fechado.length == 7 && fechado.compareTo(pref) >= 0) r.add('livro_caixa');
  } else {
    final doses = [for (final s in Db.registros('sanidade')) if (doMes(s)) s];
    if (doses.isNotEmpty) r.add('vacinas');
    final mortes = [for (final s in saidas) if (s['tipo'] == 'Morte') s];
    if (mortes.isNotEmpty && mortes.every((m) => _t(m['causa']).trim().isNotEmpty)) r.add('mortes');
    if (vendas.isNotEmpty) {
      final ids = {for (final v in vendas) _int(v['id'])};
      final vendidos = [
        for (final a in Db.registros('animais'))
          if (ids.contains(_int(a['saida_id']))) a,
      ];
      final emCarencia = vendidos.any((a) {
        final dataVenda = _diaDe(vendas.firstWhere((v) => _int(v['id']) == _int(a['saida_id']))['data']);
        return Db.registros('sanidade').any((s) {
          final dias = _int(s['carencia']) ?? 0;
          if (dias <= 0 || _int(s['animal_id']) != _int(a['id'])) return false;
          final d = DateTime.tryParse(_diaDe(s['data']));
          return d != null && !d.add(Duration(days: dias)).isBefore(DateTime.parse(dataVenda));
        });
      });
      if (!emCarencia) r.add('carencia');
    }
  }
  return r;
}

/// Feito à mão ou pelos lançamentos.
bool itemFeito(int ano, int mes, String id, {Agenda agenda = agendaFiscalDef, Set<String>? feitos, Set<String>? auto}) =>
    (feitos ?? checklistFeitos(ano, agenda: agenda)).contains(chaveChecklist(mes, id)) ||
    (auto ?? checklistAutomatico(ano, mes, agenda: agenda)).contains(id);

/// Quantos itens faltam no mês (sem contar os ignorados).
int faltamNoMes(int ano, int mes, {Agenda agenda = agendaFiscalDef}) {
  final f = checklistFeitos(ano, agenda: agenda), ig = checklistIgnorados(ano, agenda: agenda);
  final auto = checklistAutomatico(ano, mes, agenda: agenda);
  return itensDoMes(agenda.checklist, mes)
      .where((i) => !ig.contains(i.id) && !itemFeito(ano, mes, i.id, agenda: agenda, feitos: f, auto: auto))
      .length;
}

/// Mês cujo checklist deve ser feito agora: do dia 25 em diante é o mês
/// corrente; antes, o mês anterior (se ainda tiver item aberto).
(int ano, int mes)? checklistPendente(String hoje, {Agenda agenda = agendaFiscalDef}) {
  final d = DateTime.parse(hoje);
  final alvo = d.day >= 25 ? DateTime(d.year, d.month) : DateTime(d.year, d.month - 1);
  return faltamNoMes(alvo.year, alvo.month, agenda: agenda) > 0 ? (alvo.year, alvo.month) : null;
}

// ---------- Arquivos: agenda do celular (.ics) e lista do site (.json) ----------

String _ics(String s) => s.replaceAll('\\', '\\\\').replaceAll(';', '\\;').replaceAll(',', '\\,').replaceAll('\n', '\\n');

/// Arquivo para pôr os prazos na agenda do celular (Google Agenda, iPhone),
/// com lembrete 7 dias antes e na véspera.
String calendarioIcs(int ano, {Agenda agenda = agendaFiscalDef}) {
  final b = StringBuffer()
    ..write('BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Eito Gestao Rural//${agenda.arquivo} $ano//PT\r\n'
        'CALSCALE:GREGORIAN\r\nX-WR-CALNAME:${agenda.titulo} $ano · Eito\r\nX-WR-TIMEZONE:America/Sao_Paulo\r\n');
  var n = 0;
  for (final p in agenda.prazos(ano)) {
    final d = p.data.replaceAll('-', '');
    final fim = DateTime.parse(p.data).add(const Duration(days: 1));
    final aviso = p.fonte == Fonte.estimada
        ? '\n\nData estimada: confira quando a norma de $ano sair.'
        : (p.fonte == Fonte.doEstado
            ? '\n\nA data muda de estado para estado.'
            : (p.fonte == Fonte.recomendada ? '\n\nBoa prática de manejo: confira com o seu veterinário.' : ''));
    b.write('BEGIN:VEVENT\r\nUID:eito-${agenda.id}-$ano-${n++}@eitogestao.com.br\r\nDTSTAMP:${ano - 1}1201T120000Z\r\n'
        'DTSTART;VALUE=DATE:$d\r\nDTEND;VALUE=DATE:${fim.year}${_dois(fim.month)}${_dois(fim.day)}\r\n'
        'SUMMARY:${_ics(p.titulo)}\r\nDESCRIPTION:${_ics('${p.detalhe}$aviso\n\nEito Gestão Rural · eitogestao.com.br')}\r\n'
        'TRANSP:TRANSPARENT\r\n'
        'BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:${_ics(p.titulo)}\r\nTRIGGER:-P7D\r\nEND:VALARM\r\n'
        'BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:${_ics(p.titulo)}\r\nTRIGGER:-PT15H\r\nEND:VALARM\r\n'
        'END:VEVENT\r\n');
  }
  b.write('END:VCALENDAR\r\n');
  return b.toString();
}

String _js(String s) => s.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', '\\n');

/// Lista dos prazos e do checklist para o site e para o robô dos avisos.
String calendarioJson(int ano, {Agenda agenda = agendaFiscalDef}) {
  final b = StringBuffer('{\n  "ano": $ano,\n  "agenda": "${agenda.id}",\n  "titulo": "${_js(agenda.titulo)}",\n  "prazos": [\n');
  final l = agenda.prazos(ano);
  for (var i = 0; i < l.length; i++) {
    final p = l[i];
    b.write('    {"data": "${p.data}", ${p.inicio == null ? '' : '"inicio": "${p.inicio}", '}"tema": "${p.tema.name}", '
        '"fonte": "${p.fonte.name}", "titulo": "${_js(p.titulo)}", "detalhe": "${_js(p.detalhe)}"}'
        '${i < l.length - 1 ? ',' : ''}\n');
  }
  b.write('  ],\n  "checklist": [\n');
  // No site a folha é uma linha só; no app, cada parte tem a sua caixinha.
  const folha = ItemChecklist(grupoFolha, tituloFolha, 'eSocial até o dia 15; FGTS e DARF até o dia 20 do mês seguinte.', quem: _temEmpregados);
  final ck = [
    for (final i in agenda.checklist) if (i.grupo.isEmpty) i,
    if (agenda.checklist.any((i) => i.grupo == grupoFolha)) folha,
  ];
  for (var i = 0; i < ck.length; i++) {
    final c = ck[i];
    b.write('    {"id": "${c.id}", "titulo": "${_js(c.titulo)}", "detalhe": "${_js(c.detalhe)}", "quem": "${_js(c.quem)}"}'
        '${i < ck.length - 1 ? ',' : ''}\n');
  }
  b.write('  ],\n  "funrural_pf_novo": $funruralPfNovo\n}\n');
  return b.toString();
}
