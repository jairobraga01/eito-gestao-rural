// Melhorias das Agendas Fiscal e Sanitária (pedido do Jairo, 24/12/2026):
// simulador do ITR, Funrural na venda ou na folha, PDF de fechamento para o
// contador, pasta do Imposto de Renda, vencimento dos documentos da fazenda,
// datas do estado, post pronto por prazo, fila do dia e estoque antes do manejo.
import 'agenda_sanitaria.dart' show calendarioSanitario;
import 'calendario_fiscal.dart';
import 'db.dart';
import 'documentos_fazenda.dart';
import 'estoque.dart' show categoriasMedicamento, saldo, unidadeInsumo;
import 'fiscal.dart' show funruralPfVigente;
import 'folha.dart' show folhaDoMes, htmlTabelaFolha;
import 'funcionarios.dart' show pagamentoDePrestador;
import 'gestao.dart' show calendarioLigado, pendenciasCalendario;
import 'sanidade_oficial.dart' show datasDeclaracao, situacaoBrucelose;

String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _n(Object? v) => v is num ? v.toDouble() : 0;
String _dois(int n) => n.toString().padLeft(2, '0');
String _br(String iso) => iso.length < 10 ? iso : '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
String _esc(Object? v) => _t(v).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
String _r(double v) {
  final s = v.toStringAsFixed(2).split('.');
  final i = s[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => '.');
  return 'R\$ $i,${s[1]}';
}

String _pct(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

int _dias(String de, String ate) => DateTime.parse(ate).difference(DateTime.parse(de)).inDays;

Iterable<Reg> _daFazenda(String tabela) =>
    Db.registros(tabela).where((r) => r['propriedade_id'] == null || _int(r['propriedade_id']) == Db.pid);

// ---------- 1. Simulador do ITR (Lei 9.393/1996) ----------

/// Alíquota do ITR (%) pela área total (ha) e o grau de utilização (GU, %): anexo da Lei 9.393.
double aliquotaItr(double areaTotal, double gu) {
  const tabela = [
    (50.0, [0.03, 0.20, 0.40, 0.70, 1.00]),
    (200.0, [0.07, 0.40, 0.80, 1.40, 2.00]),
    (500.0, [0.10, 0.60, 1.30, 2.30, 3.30]),
    (1000.0, [0.15, 0.85, 1.90, 3.30, 4.70]),
    (5000.0, [0.30, 1.60, 3.40, 6.00, 8.60]),
    (double.infinity, [0.45, 3.00, 6.40, 12.00, 20.00]),
  ];
  final linha = tabela.firstWhere((l) => areaTotal <= l.$1).$2;
  final col = gu > 80 ? 0 : (gu > 65 ? 1 : (gu > 50 ? 2 : (gu > 30 ? 3 : 4)));
  return linha[col];
}

class SimulacaoItr {
  SimulacaoItr(this.areaTributavel, this.areaUtilizada, this.gu, this.aliquota, this.vtnTributavel, this.imposto,
      this.uaPara80, this.impostoCom80);
  final double areaTributavel, areaUtilizada, gu, aliquota, vtnTributavel, imposto;

  /// Cabeças (UA) que levam o GU acima de 80% e o imposto com elas.
  final double uaPara80, impostoCom80;
}

/// Simula o ITR do ano. [preservada]: APP, reserva legal e outras áreas não
/// tributáveis; [lotacaoMinima]: índice de rendimento mínimo da região (UA/ha).
SimulacaoItr simularItr({
  required double areaTotal,
  required double preservada,
  required double pastagem,
  required double cabecasUa,
  required double lotacaoMinima,
  required double vtnHa,
}) {
  final trib = (areaTotal - preservada).clamp(0, areaTotal).toDouble();
  double utilizada(double ua) => lotacaoMinima <= 0 ? pastagem : (ua / lotacaoMinima).clamp(0, pastagem).toDouble();
  double gu(double ua) => trib <= 0 ? 100 : utilizada(ua) / trib * 100;
  final vtnTrib = areaTotal <= 0 ? 0.0 : vtnHa * areaTotal * trib / areaTotal;
  double imposto(double g) {
    final v = vtnTrib * aliquotaItr(areaTotal, g) / 100;
    return v < 10 ? 10 : v;
  }

  final g = gu(cabecasUa);
  final ua80 = trib * 0.8 * lotacaoMinima;
  final pode80 = pastagem >= trib * 0.8;
  return SimulacaoItr(trib, utilizada(cabecasUa), g, aliquotaItr(areaTotal, g), vtnTrib, imposto(g),
      pode80 ? ua80 : 0, pode80 ? imposto(81) : imposto(g));
}

/// Cabeças ativas da fazenda aberta (1 cabeça adulta ≈ 1 UA; bezerro ≈ 0,4).
double uaDaFazenda() {
  var ua = 0.0;
  for (final a in _daFazenda('animais')) {
    if ((a['status'] ?? 'Ativo') != 'Ativo') continue;
    final nasc = _dia(a['nascimento']);
    final meses = nasc.length == 10 ? DateTime.now().difference(DateTime.parse(nasc)).inDays / 30.4 : 24;
    ua += meses < 12 ? 0.4 : (meses < 24 ? 0.75 : 1);
  }
  return ua;
}

// ---------- 2. Funrural: sobre a venda ou sobre a folha ----------

class ComparaFunrural {
  ComparaFunrural(this.receita, this.folha, this.naVenda, this.naFolha);
  final double receita, folha, naVenda, naFolha;
  bool get folhaCompensa => naFolha < naVenda;
  double get diferenca => (naVenda - naFolha).abs();
}

/// Pessoa física: na venda paga o Funrural vigente sobre a receita bruta; na
/// folha, 20% + RAT sobre os salários e o Senar (0,2%) continua sobre a venda.
ComparaFunrural compararFunrural(double receita, double folha, {double ratPct = 3, String? hoje}) =>
    ComparaFunrural(receita, folha, receita * funruralPfVigente(hoje: hoje) / 100,
        folha * (20 + ratPct) / 100 + receita * 0.2 / 100);

/// Receita bruta das vendas e a folha dos últimos 12 meses da fazenda aberta.
(double receita, double folha) receitaEFolha12Meses(String hoje) {
  final desde = DateTime.parse(hoje).subtract(const Duration(days: 365)).toIso8601String().substring(0, 10);
  bool noPeriodo(Reg r) => _dia(r['data']).compareTo(desde) > 0 && _dia(r['data']).compareTo(hoje) <= 0;
  var receita = 0.0, folha = 0.0;
  for (final s in _daFazenda('saidas')) {
    if (s['tipo'] == 'Venda' && noPeriodo(s)) receita += s['bruto'] is num ? _n(s['bruto']) : _n(s['valor_total']);
  }
  for (final p in _daFazenda('pagamentos_func')) {
    if (noPeriodo(p) && !pagamentoDePrestador(p)) folha += _n(p['valor']);
  }
  return (receita, folha);
}

// ---------- 4. PDF de fechamento do mês para o contador ----------

String htmlFechamento(int ano, int mes) {
  final pref = '$ano-${_dois(mes)}';
  final nomeMes = '${nomesMes[mes - 1]} de $ano';
  bool doMes(Reg r) => _dia(r['data']).startsWith(pref);
  final vendas = [for (final s in _daFazenda('saidas')) if (s['tipo'] == 'Venda' && doMes(s)) s]
    ..sort((a, b) => _dia(a['data']).compareTo(_dia(b['data'])));
  final compras = [for (final e in _daFazenda('entradas')) if (doMes(e)) e]
    ..sort((a, b) => _dia(a['data']).compareTo(_dia(b['data'])));
  final contas = [
    for (final c in _daFazenda('contas'))
      if (_dia(c['pago_em']).startsWith(pref) && c['casa'] != true) c,
  ];
  final receitas = contas.where((c) => c['tipo'] == 'Receita').fold(0.0, (s, c) => s + _n(c['valor']));
  final despesas = contas.where((c) => c['tipo'] != 'Receita').fold(0.0, (s, c) => s + _n(c['valor']));
  final feitos = checklistFeitos(ano), auto = checklistAutomatico(ano, mes), ig = checklistIgnorados(ano);
  final por = checklistPor(ano);
  final fazenda = _t(Db.prop.value?['nome']);
  final b = StringBuffer('''<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Fechamento de $nomeMes</title>
<style>body{font-family:Arial,sans-serif;color:#222;margin:24px}h1{color:#283593;margin:0}h2{color:#283593;font-size:15px;margin:18px 0 6px}
table{border-collapse:collapse;width:100%;font-size:12px}td,th{border:1px solid #ccc;padding:4px 6px;text-align:left}th{background:#E8EAF6}
.n{text-align:right}.falta{color:#C62828;font-weight:bold}.ok{color:#2E7D32;font-weight:bold}small{color:#666}</style></head><body>
<h1>Fechamento de $nomeMes</h1><p><b>${_esc(fazenda)}</b> · Agenda Fiscal do Pecuarista · Eito Gestão Rural</p>
<h2>Resumo do caixa (contas pagas no mês)</h2>
<table><tr><th>Receitas</th><th>Despesas</th><th>Saldo</th></tr>
<tr><td class="n">${_r(receitas)}</td><td class="n">${_r(despesas)}</td><td class="n">${_r(receitas - despesas)}</td></tr></table>
<h2>Vendas de gado (${vendas.length})</h2>''');
  if (vendas.isEmpty) {
    b.write('<p><small>Nenhuma venda no mês.</small></p>');
  } else {
    b.write('<table><tr><th>Data</th><th>Destino</th><th class="n">Cabeças</th><th class="n">Bruto</th><th class="n">Funrural</th>'
        '<th>Nota fiscal</th><th>GTA</th></tr>');
    for (final v in vendas) {
      b.write('<tr><td>${_br(_dia(v['data']))}</td><td>${_esc(v['destino'])}</td><td class="n">${_esc(v['quantidade'])}</td>'
          '<td class="n">${_r(v['bruto'] is num ? _n(v['bruto']) : _n(v['valor_total']))}</td>'
          '<td class="n">${_r(_n(v['funrural']))}</td>'
          '<td>${_t(v['nota_fiscal']).isEmpty ? '<span class="falta">falta</span>' : _esc(v['nota_fiscal'])}</td>'
          '<td>${_t(v['gta']).isEmpty ? '<span class="falta">falta</span>' : _esc(v['gta'])}</td></tr>');
    }
    b.write('</table>');
  }
  b.write('<h2>Compras de gado (${compras.length})</h2>');
  if (compras.isEmpty) {
    b.write('<p><small>Nenhuma compra no mês.</small></p>');
  } else {
    b.write('<table><tr><th>Data</th><th>Origem</th><th class="n">Cabeças</th><th class="n">Total</th><th>GTA</th></tr>');
    for (final e in compras) {
      b.write('<tr><td>${_br(_dia(e['data']))}</td><td>${_esc(e['origem'] ?? e['vendedor'])}</td>'
          '<td class="n">${_esc(e['quantidade'])}</td><td class="n">${_r(_n(e['valor_total']))}</td>'
          '<td>${_t(e['gta']).isEmpty ? '<span class="falta">falta</span>' : _esc(e['gta'])}</td></tr>');
    }
    b.write('</table>');
  }
  final folha = folhaDoMes(ano, mes);
  if (folha.linhas.isNotEmpty) b.write('<h2>Folha (${folha.linhas.length})</h2>${htmlTabelaFolha(folha)}');
  b.write('<h2>Checklist do mês</h2><table><tr><th>Item</th><th>Situação</th></tr>');
  for (final i in itensDoMes(checklistMensal, mes)) {
    final k = chaveChecklist(mes, i.id);
    final sit = ig.contains(i.id)
        ? '<small>não se aplica</small>'
        : feitos.contains(k)
            ? '<span class="ok">feito</span>${por[k] == null ? '' : ' <small>(${_esc(por[k])})</small>'}'
            : auto.contains(i.id)
                ? '<span class="ok">feito</span> <small>(pelos lançamentos)</small>'
                : '<span class="falta">pendente</span>';
    b.write('<tr><td>${_esc(i.titulo)}${i.prazo == null ? '' : ' <small>(até ${_br(i.prazo!(ano, mes))})</small>'}</td><td>$sit</td></tr>');
  }
  b.write('</table><p><small>Gerado pelo Eito em ${_br(DateTime.now().toIso8601String())}. '
      'Os valores vêm dos lançamentos do app; confira com os documentos.</small></p></body></html>');
  return b.toString();
}

// ---------- 5. Pasta do Imposto de Renda ----------

class ItemPastaIr {
  const ItemPastaIr(this.id, this.titulo, this.detalhe);
  final String id, titulo, detalhe;
}

const pastaIr = [
  ItemPastaIr('informes', 'Informes de rendimentos', 'Bancos, aplicações, salário e aposentadoria do ano.'),
  ItemPastaIr('notas_venda', 'Notas de venda do gado', 'Uma NF de produtor para cada venda, com o Funrural.'),
  ItemPastaIr('notas_compra', 'Notas de compra e recibos', 'Gado, insumos, remédios, serviços e investimentos.'),
  ItemPastaIr('lcdpr', 'Livro caixa / LCDPR', 'Receitas e despesas da atividade rural mês a mês.'),
  ItemPastaIr('rebanho', 'Movimentação do rebanho', 'Saldo em 31/12 por categoria, nascimentos, mortes, compras e vendas.'),
  ItemPastaIr('dividas', 'Dívidas e financiamentos', 'Saldo em 31/12 e parcelas pagas no ano (custeio, investimento).'),
  ItemPastaIr('itr', 'Recibo do ITR e CCIR', 'Do imóvel rural, com o NIRF/CIB.'),
  ItemPastaIr('bens', 'Bens da atividade', 'Máquinas, benfeitorias e terra: notas de compra ou venda no ano.'),
  ItemPastaIr('recibo_ano', 'Recibo da declaração do ano passado', 'Número do recibo para a declaração nova.'),
];

String _chavePasta(int ano) => 'pasta_ir_$ano';

Set<String> pastaIrFeitos(int ano) =>
    {for (final c in (Db.registro('config', _chavePasta(ano))?['feitos'] as List?) ?? const []) '$c'};

Future<void> marcarPastaIr(int ano, String id, bool feito) {
  final f = pastaIrFeitos(ano);
  feito ? f.add(id) : f.remove(id);
  return Db.salvarConfig(_chavePasta(ano), {'feitos': f.toList()..sort()});
}

/// Itens que os lançamentos já cobrem no ano-calendário.
Map<String, String> pastaIrPeloApp(int ano) {
  final vendas = [
    for (final s in Db.registros('saidas'))
      if (s['tipo'] == 'Venda' && _dia(s['data']).startsWith('$ano-')) s,
  ];
  final semNf = vendas.where((v) => _t(v['nota_fiscal']).trim().isEmpty).length;
  return {
    if (vendas.isNotEmpty)
      'notas_venda': semNf == 0 ? '${vendas.length} venda(s), todas com NF' : '$semNf de ${vendas.length} venda(s) sem NF',
    if (Db.registros('contas').any((c) => _dia(c['pago_em']).startsWith('$ano-'))) 'lcdpr': 'Lançado no Financeiro do Eito',
    if (Db.registros('animais').isNotEmpty) 'rebanho': 'Sai pronto do Eito',
  };
}

// ---------- 6. Vencimento dos documentos da fazenda ----------

class SituacaoDocumento {
  SituacaoDocumento(this.campo, this.nome, this.texto, {this.atrasado = false, this.ok = false});
  final String campo, nome, texto;
  final bool atrasado, ok;
}

/// Quando o documento foi anexado (o id guarda o momento: p<prop>_<campo>_<ano>_<micros>).
String? _anexadoEm(DocumentoFazenda d) {
  final m = int.tryParse(d.id.split('_').last);
  return m == null ? null : DateTime.fromMicrosecondsSinceEpoch(m).toIso8601String().substring(0, 10);
}

/// O que vence ou falta nos documentos da fazenda aberta.
Future<List<SituacaoDocumento>> situacaoDocumentos(String hoje) async {
  final docs = await documentosDaPropriedade(Db.pid);
  final ano = int.parse(hoje.substring(0, 4));
  int? ultimoAno(String campo) => docs[campo]?.map((d) => d.ano).fold<int?>(null, (m, a) => m == null || a > m ? a : m);
  final r = <SituacaoDocumento>[];
  final ccir = ultimoAno('ccir');
  r.add(ccir != null && ccir >= ano
      ? SituacaoDocumento('ccir', 'CCIR', 'CCIR de $ano anexado.', ok: true)
      : SituacaoDocumento('ccir', 'CCIR', 'Falta o CCIR de $ano (o Incra libera no meio do ano; sem ele não vende nem financia).',
          atrasado: hoje.compareTo('$ano-07-31') > 0));
  final itr = ultimoAno('areas');
  r.add(itr != null && itr >= ano
      ? SituacaoDocumento('areas', 'ITR', 'Declaração do ITR de $ano anexada.', ok: true)
      : SituacaoDocumento('areas', 'ITR', 'Entregue o ITR de $ano até 30/09 e anexe o recibo.',
          atrasado: hoje.compareTo('$ano-09-30') > 0));
  final cnds = [for (final d in docs['cnd'] ?? const <DocumentoFazenda>[]) if (_anexadoEm(d) != null) _anexadoEm(d)!]..sort();
  if (cnds.isEmpty) {
    r.add(SituacaoDocumento('cnd', 'Certidão negativa (CND)', 'Nenhuma certidão anexada. Vale 180 dias; tire antes de vender ou financiar.'));
  } else {
    final vence = DateTime.parse(cnds.last).add(const Duration(days: 180)).toIso8601String().substring(0, 10);
    final falta = _dias(hoje, vence);
    r.add(SituacaoDocumento('cnd', 'Certidão negativa (CND)',
        falta < 0 ? 'Venceu em ${_br(vence)}. Tire outra na Receita.' : 'Vale até ${_br(vence)} (faltam $falta dias).',
        atrasado: falta < 0, ok: falta > 30));
  }
  if ((docs['car'] ?? const []).isEmpty) {
    r.add(SituacaoDocumento('car', 'CAR', 'O CAR não está anexado. Ele é pedido no ITR, no crédito rural e na venda.'));
  }
  final atestados = ultimoAno('atestado_brucelose');
  if (atestados == null || atestados < ano - 1) {
    r.add(SituacaoDocumento('atestado_brucelose', 'Atestado da brucelose',
        'Anexe o atestado do veterinário em cada comprovação (julho e janeiro).'));
  }
  return r;
}

// ---------- 7. Datas do estado (atualização do rebanho) ----------

/// Fim de cada etapa da declaração/atualização do rebanho por UF (dia-mês),
/// pelas notícias dos órgãos em 2026 (GO: etapas de maio e novembro; MS: até
/// 30/11; MT: até 10/12). O órgão pode mudar ou prorrogar a cada ano.
const datasRebanhoPorUf = {
  'GO': ['05-31', '11-30'],
  'MS': ['11-30'],
  'MT': ['12-10'],
};

const orgaoPorUf = {'GO': 'Agrodefesa', 'MS': 'Iagro', 'MT': 'Indea'};

String? ufDaFazenda() {
  final uf = _t(Db.prop.value?['uf']).trim().toUpperCase();
  return uf.isEmpty ? null : uf;
}

/// Datas do estado a partir de [hoje] (este ano e o próximo), ou vazio se a UF não está na tabela.
List<String> datasDoEstado(String hoje, String? uf) {
  final l = datasRebanhoPorUf[uf];
  if (l == null) return const [];
  final ano = int.parse(hoje.substring(0, 4));
  return [
    for (final a in [ano, ano + 1])
      for (final d in l)
        if ('$a-$d'.compareTo(hoje) >= 0) '$a-$d',
  ];
}

/// Sugere as datas quando o dono ainda não cadastrou nenhuma.
bool podeSugerirDatasDoEstado(String hoje) =>
    datasDeclaracao().where((d) => d.compareTo(hoje) >= 0).isEmpty && datasDoEstado(hoje, ufDaFazenda()).isNotEmpty;

// ---------- 10. Post pronto para cada prazo ----------

String postDoPrazo(PrazoDoAno p, String hoje, {Agenda agenda = agendaFiscalDef}) {
  final faltam = _dias(hoje, p.data);
  final quando = faltam < 0
      ? 'Foi em ${_br(p.data)}'
      : (faltam == 0 ? 'É HOJE (${_br(p.data)})' : 'Faltam $faltam dias (${_br(p.data)})');
  final obs = switch (p.fonte) {
    Fonte.estimada => '\n(Data estimada: confira quando a norma sair.)',
    Fonte.doEstado => '\n(A data muda de estado para estado: confira no órgão de defesa.)',
    Fonte.recomendada => '\n(Boa prática: ajuste com o seu veterinário.)',
    Fonte.oficial => '',
  };
  return '${agenda.id == 'fiscal' ? '📅' : '🐄'} $quando: ${p.titulo}\n\n${p.detalhe}$obs\n\n'
      'Baixe grátis a ${agenda.titulo} ${p.data.substring(0, 4)}: https://eitogestao.com.br/${agenda.pagina}';
}

// ---------- 12. Fila do dia pela agenda ----------

/// Item do calendário da Fila do dia que cuida deste prazo (ou null).
String? itemFilaDoPrazo(String titulo) {
  final t = titulo.toLowerCase();
  if (t.contains('vermífugo')) return 'vermifugo';
  if (t.contains('raiva')) return 'raiva';
  if (t.contains('clostrid')) return 'clostridiose';
  if (t.contains('vacinação da brucelose') && t.startsWith('fim')) return 'brucelose';
  return null;
}

/// Situação do prazo na Fila do dia: (ligado, animais na fila hoje).
(bool ligado, int animais) filaDoPrazo(String item, String hoje) {
  final ligado = calendarioLigado().contains(item);
  if (!ligado) return (false, 0);
  final p = pendenciasCalendario(hoje).where((x) => x.$1.id == item).firstOrNull;
  return (true, p?.$2.length ?? 0);
}

// ---------- 13. Estoque antes do manejo ----------

class FaltaEstoque {
  FaltaEstoque(this.prazo, this.produto, this.saldo, this.precisa, this.insumos);
  final PrazoDoAno prazo;
  final String produto;
  final double saldo;

  /// Doses que o manejo pede (0 quando a unidade não é dose: só avisa se acabou).
  final double precisa;
  final List<int> insumos;
}

const _produtos = <String, (String, List<String>)>{
  'vermífugo': ('Vermífugo', ['vermif', 'ivermec', 'abamec', 'doramec', 'moxidec', 'albendaz', 'levamis', 'fenbendaz']),
  'raiva': ('Vacina de raiva', ['raiva']),
  'clostrid': ('Vacina de clostridioses', ['clostrid', 'polivalente', 'carbúnculo', 'carbunculo']),
  'reprodutivas': ('Vacina reprodutiva (IBR, BVD, lepto)', ['ibr', 'bvd', 'lepto', 'reprodut']),
  'brucelose': ('Vacina de brucelose', ['brucel', 'b19', 'b-19', 'rb51', 'rb-51']),
};

/// Manejos sanitários dos próximos [dias] dias sem produto suficiente no estoque.
List<FaltaEstoque> estoqueParaManejos(String hoje, {int dias = 15}) {
  final ano = int.parse(hoje.substring(0, 4));
  final prazos = [...calendarioSanitario(ano), ...calendarioSanitario(ano + 1)]
      .where((p) => p.data.compareTo(hoje) >= 0 && _dias(hoje, p.data) <= dias);
  final remedios = [
    for (final i in Db.registros('insumos'))
      if (categoriasMedicamento.contains(_t(i['categoria']))) i,
  ];
  final ativos = _daFazenda('animais').where((a) => (a['status'] ?? 'Ativo') == 'Ativo').toList();
  final r = <FaltaEstoque>[];
  for (final p in prazos) {
    final t = p.titulo.toLowerCase();
    final chave = _produtos.keys.where(t.contains).firstOrNull;
    if (chave == null) continue;
    final (nome, palavras) = _produtos[chave]!;
    final achados = [
      for (final i in remedios)
        if (palavras.any((w) => _t(i['nome']).toLowerCase().contains(w))) i,
    ];
    final ids = [for (final i in achados) _int(i['id'])!];
    final tem = ids.fold(0.0, (s, id) => s + saldo(id));
    final emDose = achados.isNotEmpty && achados.every((i) => unidadeInsumo(i) == 'dose');
    final precisa = !emDose
        ? 0.0
        : switch (chave) {
            'brucelose' => situacaoBrucelose(hoje).pendentes.length + 0.0,
            'reprodutivas' => ativos.where((a) => a['sexo'] == 'F').length + 0.0,
            _ => ativos.length + 0.0,
          };
    if (tem <= 0 || (emDose && tem < precisa)) r.add(FaltaEstoque(p, nome, tem, precisa, ids));
  }
  return r;
}

String textoFalta(FaltaEstoque f) => f.saldo <= 0
    ? '${f.produto}: nada no estoque para ${f.prazo.titulo.toLowerCase()} (${_br(f.prazo.data)}).'
    : '${f.produto}: ${f.saldo.toStringAsFixed(0)} dose(s) para ${f.precisa.toStringAsFixed(0)} animal(is) '
        '(${_br(f.prazo.data)}).';

String pctBr(double v) => _pct(v);
String reais(double v) => _r(v);
