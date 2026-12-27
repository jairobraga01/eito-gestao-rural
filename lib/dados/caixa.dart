// Caixa e análises do financeiro, sempre da fazenda aberta (ou das escolhidas):
// fluxo de caixa mês a mês (ano ou safra), aviso de caixa negativo, simulação,
// conferência com o banco, empréstimo entre fazendas, retirada do produtor,
// fazendas lado a lado, despesas por categoria e comparativos, despesa por
// cabeça, quem me deve por atraso, lançamento repetido, fechamento do mês e do
// ano, reserva de caixa, custo fixo × variável, margem por atividade, despesas
// sem nota, conta dos funcionários, contas fixas do mês, arroba equivalente e
// etiquetas.
import 'contas_extras.dart';
import 'db.dart';
import 'dividas.dart' show dividas, parcelas;
import 'financeiro.dart';
import 'funcionarios.dart' show contaDoMes, funcionarios;
import 'indicadores.dart' show fluxoCaixa;
import 'proteinado.dart' show cotacoes;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _n(Object? v) => v is num ? v.toDouble() : 0;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _dois(int n) => n.toString().padLeft(2, '0');
String _mesDe(DateTime d) => '${d.year}-${_dois(d.month)}';
String _iso(DateTime d) => '${_mesDe(d)}-${_dois(d.day)}';
double _arred(double v) => (v * 100).roundToDouble() / 100;
bool _receita(Reg c) => c['tipo'] == 'Receita';

String reaisTexto(double v) {
  final partes = v.abs().toStringAsFixed(2).split('.');
  final inteiro = partes[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${v < 0 ? '-' : ''}R\$ $inteiro,${partes[1]}';
}

String _esc(Object? v) =>
    '${v ?? ''}'.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

const nomesMes = ['Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun', 'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez'];
String nomeDoMes(String mes) => '${nomesMes[int.parse(mes.substring(5, 7)) - 1]}/${mes.substring(2, 4)}';
String nomeFazenda([int? pid]) => _t(Db.registro('propriedades', pid ?? Db.pid)?['nome']);

/// Contas pagas da fazenda (sem as que esperam aprovação): o dinheiro que mexeu.
List<Reg> _pagas({int? pid}) => [
      for (final c in Db.registros('contas'))
        if (_int(c['propriedade_id']) == (pid ?? Db.pid) && c['pago'] == true && c['aprovar'] != true) c,
    ];

/// Saldo em Caixa de qualquer fazenda (para a visão lado a lado).
double saldoDaFazenda(int pid) {
  var s = saldosIniciais(pid: pid).values.fold(0.0, (a, b) => a + b);
  for (final c in _pagas(pid: pid)) {
    s += (_receita(c) ? 1 : -1) * _n(c['valor']);
  }
  return _arred(s);
}

// ---------- 1, 16, 17. Fluxo de caixa mês a mês (ano ou safra) e simulação ----------

class MesFluxo {
  MesFluxo(this.mes);

  /// aaaa-mm
  final String mes;
  double entrou = 0, saiu = 0, aEntrar = 0, aSair = 0;
  double saldoInicio = 0, saldoFim = 0;
  double get entradas => entrou + aEntrar;
  double get saidas => saiu + aSair;
  double get resultado => entradas - saidas;
}

/// Lançamento só de simulação ("e se eu comprar 50 bezerros em março?").
class Simulado {
  Simulado(this.descricao, this.valor, this.data, {this.receita = false});
  final String descricao;
  final double valor;
  final String data;
  final bool receita;
}

/// [meses] meses a partir de [inicio] (aaaa-mm). Até hoje vale o que foi pago
/// e recebido; daqui para a frente, o previsto: contas em aberto (as atrasadas
/// caem no mês de hoje), parcelas de dívidas, contas fixas ainda não lançadas,
/// venda do gado pela projeção de abate e os [simulados].
List<MesFluxo> fluxoDeCaixa(String inicio, String hoje,
    {int meses = 12, List<Simulado> simulados = const [], bool comVendaPrevista = true}) {
  final i0 = DateTime(int.parse(inicio.substring(0, 4)), int.parse(inicio.substring(5, 7)));
  final lista = [for (var i = 0; i < meses; i++) MesFluxo(_mesDe(DateTime(i0.year, i0.month + i)))];
  final porMes = {for (final m in lista) m.mes: m};
  final mesHoje = hoje.substring(0, 7);
  MesFluxo? futuro(String dia) {
    if (dia.length < 7) return null;
    final k = dia.substring(0, 7).compareTo(mesHoje) < 0 ? mesHoje : dia.substring(0, 7);
    return porMes[k];
  }

  var saldo = saldosIniciais().values.fold(0.0, (a, b) => a + b);
  for (final c in _pagas()) {
    final d = _dia(c['pago_em']);
    final v = _n(c['valor']) * (_receita(c) ? 1 : -1);
    if (d.compareTo('${lista.first.mes}-01') < 0) {
      saldo += v;
      continue;
    }
    final m = porMes[d.length >= 7 ? d.substring(0, 7) : ''];
    if (m == null) continue;
    _receita(c) ? m.entrou += _n(c['valor']) : m.saiu += _n(c['valor']);
  }
  for (final c in contas(pagas: false)) {
    if (c['aprovar'] == true) continue;
    final m = futuro(_dia(c['vencimento']));
    if (m == null) continue;
    _receita(c) ? m.aEntrar += _n(c['valor']) : m.aSair += _n(c['valor']);
  }
  for (final d in dividas()) {
    for (final p in parcelas(d)) {
      if (p['pago'] == true) continue;
      futuro(_dia(p['vencimento']))?.aSair += _n(p['valor']);
    }
  }
  for (final m in lista) {
    if (m.mes.compareTo(mesHoje) < 0) continue;
    for (final f in fixasDoMes(m.mes)) {
      if (f.lancada) continue;
      f.receita ? m.aEntrar += f.valor : m.aSair += f.valor;
    }
  }
  if (comVendaPrevista) {
    try {
      for (final v in fluxoCaixa(hoje, quantos: 12).meses) {
        porMes[v.mes]?.aEntrar += v.vendas;
      }
    } catch (_) {} // sem pesagens ou sem arroba: fica sem a venda prevista
  }
  for (final s in simulados) {
    final m = futuro(s.data);
    if (m == null) continue;
    s.receita ? m.aEntrar += s.valor : m.aSair += s.valor;
  }
  for (final m in lista) {
    m.saldoInicio = _arred(saldo);
    saldo += m.resultado;
    m.saldoFim = _arred(saldo);
  }
  return lista;
}

/// Primeiro mês da safra (julho) que contém [hoje].
String inicioDaSafra(String hoje) {
  final d = DateTime.parse(hoje);
  return '${d.month >= 7 ? d.year : d.year - 1}-07';
}

// ---------- 2. Aviso de caixa negativo ----------

class AvisoCaixa {
  AvisoCaixa(this.data, this.saldo, this.dias);
  final String data;
  final double saldo;
  final int dias;
}

/// Dia em que o caixa fica negativo nos próximos [dias], somando o saldo de
/// hoje, as contas em aberto, as contas fixas e as parcelas das dívidas. Null se não fica.
AvisoCaixa? quandoFicaNegativo(String hoje, {int dias = 90}) {
  final limite = _iso(DateTime.parse(hoje).add(Duration(days: dias)));
  final mov = <String, double>{};
  void soma(String dia, double v) {
    final d = dia.compareTo(hoje) < 0 ? hoje : dia;
    if (d.compareTo(limite) <= 0) mov[d] = (mov[d] ?? 0) + v;
  }

  for (final c in contas(pagas: false)) {
    if (c['aprovar'] == true || _dia(c['vencimento']).length < 10) continue;
    soma(_dia(c['vencimento']), (_receita(c) ? 1 : -1) * _n(c['valor']));
  }
  for (final d in dividas()) {
    for (final p in parcelas(d)) {
      if (p['pago'] != true && _dia(p['vencimento']).length == 10) soma(_dia(p['vencimento']), -_n(p['valor']));
    }
  }
  // Contas fixas (salário, energia...) ainda não lançadas: contam como as outras.
  for (var mes = hoje.substring(0, 7); mes.compareTo(limite.substring(0, 7)) <= 0; mes = mesMais(mes, 1)) {
    for (final f in fixasDoMes(mes)) {
      if (!f.lancada) soma(f.vencimento, (f.receita ? 1 : -1) * f.valor);
    }
  }
  var saldo = saldoEmCaixa();
  if (saldo < 0) return AvisoCaixa(hoje, saldo, 0);
  for (final d in mov.keys.toList()..sort()) {
    saldo += mov[d]!;
    if (saldo < -0.004) return AvisoCaixa(d, _arred(saldo), DateTime.parse(d).difference(DateTime.parse(hoje)).inDays);
  }
  return null;
}

// ---------- 3. Conferir com o banco ----------

/// Saldo do extrato que a pessoa digitou para cada conta desta fazenda.
Map<int, ({double saldo, String data})> extratosInformados() {
  final r = <int, ({double saldo, String data})>{};
  final m = (ajustesContas()['extrato_banco'] as Map?) ?? const {};
  for (final MapEntry(:key, :value) in m.entries) {
    final k = '$key';
    if (!k.startsWith('${Db.pid}:') || value is! Map) continue;
    r[int.parse(k.substring(k.indexOf(':') + 1))] = (saldo: _n(value['saldo']), data: _t(value['data']));
  }
  return r;
}

Future<void> informarExtrato(int conta, double saldo, String data) => salvarAjustesContas({
      'extrato_banco': {
        ...((ajustesContas()['extrato_banco'] as Map?) ?? const {}),
        '${Db.pid}:$conta': {'saldo': saldo, 'data': data},
      },
    });

/// Saldo do app numa conta até [data] (inclusive).
double saldoAte(int conta, String data) {
  var s = saldosIniciais()['$conta'] ?? 0.0;
  for (final c in _pagas()) {
    if ((_int(c['conta_banco']) ?? 0) != conta || _dia(c['pago_em']).compareTo(data) > 0) continue;
    s += (_receita(c) ? 1 : -1) * _n(c['valor']);
  }
  for (final t in transferencias()) {
    if (_dia(t['data']).compareTo(data) > 0) continue;
    if (_int(t['de']) == conta) s -= _n(t['valor']);
    if (_int(t['para']) == conta) s += _n(t['valor']);
  }
  return _arred(s);
}

/// Lançamentos pagos da conta ainda não conferidos com o extrato.
List<Reg> naoConferidos(int conta) => [
      for (final c in _pagas())
        if ((_int(c['conta_banco']) ?? 0) == conta && c['conferido'] != true) c,
    ]..sort((a, b) => _dia(b['pago_em']).compareTo(_dia(a['pago_em'])));

Future<void> marcarConferido(Reg c, bool v) => Db.atualizar('contas', _int(c['id'])!, {'conferido': v ? true : null});

// ---------- 4. Empréstimo entre fazendas ----------

const categoriaEntreFazendas = 'Empréstimo entre fazendas';

/// Uma fazenda empresta (ou paga uma conta) para a outra: sai do caixa de [de]
/// e entra no de [para]. Não é despesa nem receita: fica fora do resultado,
/// do LCDPR e do IR, mas mexe no saldo de cada uma.
Future<void> emprestarEntreFazendas({required int de, required int para, required double valor, required String data, String? obs}) async {
  final grupo = DateTime.now().microsecondsSinceEpoch;
  final base = {
    'categoria': categoriaEntreFazendas,
    'valor': _arred(valor),
    'vencimento': data,
    'pago': true,
    'pago_em': data,
    'tipo_doc': 6,
    'emprestimo_grupo': grupo,
  };
  await Db.inserir('contas', {
    ...base,
    'propriedade_id': de,
    'tipo': 'Despesa',
    'entre_fazendas': para,
    'descricao': 'Emprestado para ${nomeFazenda(para)}${obs == null ? '' : ' · $obs'}',
  });
  await Db.inserir('contas', {
    ...base,
    'propriedade_id': para,
    'tipo': 'Receita',
    'entre_fazendas': de,
    'descricao': 'Recebido de ${nomeFazenda(de)}${obs == null ? '' : ' · $obs'}',
  });
}

/// Quanto cada outra fazenda deve a esta (+) ou esta deve a ela (−).
Map<int, double> saldoEntreFazendas({int? pid}) {
  final p = pid ?? Db.pid;
  final r = <int, double>{};
  for (final c in Db.registros('contas')) {
    final outra = _int(c['entre_fazendas']);
    if (outra == null || _int(c['propriedade_id']) != p) continue;
    // Despesa aqui = emprestei: a outra me deve.
    r[outra] = _arred((r[outra] ?? 0) + (_receita(c) ? -1 : 1) * _n(c['valor']));
  }
  r.removeWhere((_, v) => v.abs() < 0.005);
  return r;
}

// ---------- 5. Fazendas lado a lado ----------

class ResumoFazenda {
  ResumoFazenda(this.pid, this.nome, this.saldo, this.receitas, this.despesas);
  final int pid;
  final String nome;
  final double saldo, receitas, despesas;
  double get resultado => receitas - despesas;
}

List<ResumoFazenda> fazendasLadoALado(int ano) {
  final r = <ResumoFazenda>[];
  for (final p in [...Db.registros('propriedades')]..sort((a, b) => _t(a['nome']).compareTo(_t(b['nome'])))) {
    final pid = _int(p['id']);
    if (pid == null) continue;
    final movs = [
      for (final m in relatorioFinanceiro(ano, todasPropriedades: true).movimentos)
        if (_int(m['propriedade_id']) == pid) m,
    ];
    final rec = movs.where(_receita).fold(0.0, (s, m) => s + _n(m['valor']));
    final des = movs.where((m) => !_receita(m)).fold(0.0, (s, m) => s + _n(m['valor']));
    r.add(ResumoFazenda(pid, _t(p['nome']), saldoDaFazenda(pid), _arred(rec), _arred(des)));
  }
  return r;
}

// ---------- 6. Retirada do produtor ----------

const categoriaRetirada = 'Retirada do produtor';

/// Dinheiro que o produtor tirou para uso pessoal: sai do caixa, mas fica
/// fora do resultado da fazenda e do LCDPR (conta "da casa").
Future<int> lancarRetirada(double valor, String data, {String? obs, int contaBanco = 0}) => Db.inserir('contas', {
      'propriedade_id': Db.pid,
      'tipo': 'Despesa',
      'categoria': categoriaRetirada,
      'descricao': obs ?? categoriaRetirada,
      'valor': _arred(valor),
      'vencimento': data,
      'pago': true,
      'pago_em': data,
      'pessoal': true,
      'retirada': true,
      'conta_banco': contaBanco,
      'tipo_doc': 6,
    });

double retiradasDoAno(int ano) =>
    _pagas().where((c) => c['retirada'] == true && _dia(c['pago_em']).startsWith('$ano-')).fold(0.0, (s, c) => s + _n(c['valor']));

// ---------- 7 e 8. Despesas por categoria e comparativos ----------

/// Despesas da fazenda (sem casa, sem entre fazendas) pagas no período (prefixo aaaa ou aaaa-mm).
Map<String, double> despesasPorCategoria(String periodo) {
  final r = <String, double>{};
  for (final c in contas(pagas: true, soFazenda: true)) {
    if (_receita(c) || !_dia(c['pago_em']).startsWith(periodo)) continue;
    final k = _t(c['categoria']).isEmpty ? 'Sem categoria' : _t(c['categoria']);
    r[k] = _arred((r[k] ?? 0) + _n(c['valor']));
  }
  return Map.fromEntries(r.entries.toList()..sort((a, b) => b.value.compareTo(a.value)));
}

class Comparativo {
  Comparativo(this.categoria, this.atual, this.mesAnterior, this.anoAnterior);
  final String categoria;
  final double atual, mesAnterior, anoAnterior;
  double? pct(double base) => base == 0 ? null : (atual - base) / base * 100;
}

String mesMais(String mes, int n) => _mesDe(DateTime(int.parse(mes.substring(0, 4)), int.parse(mes.substring(5, 7)) + n));

/// Despesas do [mes] por categoria, contra o mês anterior e o mesmo mês do ano passado.
List<Comparativo> comparativoDoMes(String mes) {
  final a = despesasPorCategoria(mes), m = despesasPorCategoria(mesMais(mes, -1)), y = despesasPorCategoria(mesMais(mes, -12));
  final cats = {...a.keys, ...m.keys, ...y.keys};
  return [for (final k in cats) Comparativo(k, a[k] ?? 0, m[k] ?? 0, y[k] ?? 0)]
    ..sort((x, z) => z.atual.compareTo(x.atual));
}

// ---------- 9. Despesa por cabeça ----------

int cabecasAtivas() =>
    Db.registros('animais').where((a) => _int(a['propriedade_id']) == Db.pid && (a['status'] ?? 'Ativo') == 'Ativo').length;

/// Despesa da fazenda no mês dividida pelas cabeças ativas. Null sem gado.
double? despesaPorCabeca(String mes) {
  final n = cabecasAtivas();
  if (n == 0) return null;
  return _arred(despesasPorCategoria(mes).values.fold(0.0, (a, b) => a + b) / n);
}

// ---------- 10. Quem me deve, por atraso ----------

class FaixaAtraso {
  FaixaAtraso(this.titulo);
  final String titulo;
  final contas = <Reg>[];
  double get total => contas.fold(0.0, (s, c) => s + _n(c['valor']));
}

/// Receitas em aberto vencidas, em faixas: até 30, 31 a 60, 61 a 90 e mais de 90 dias.
List<FaixaAtraso> quemMeDeve(String hoje) {
  final f = [FaixaAtraso('Até 30 dias'), FaixaAtraso('31 a 60 dias'), FaixaAtraso('61 a 90 dias'), FaixaAtraso('Mais de 90 dias')];
  final h = DateTime.parse(hoje);
  for (final c in contas(receita: true, pagas: false)) {
    final v = DateTime.tryParse(_dia(c['vencimento']));
    if (v == null || !v.isBefore(h) || c['entre_fazendas'] != null) continue;
    final d = h.difference(v).inDays;
    f[d <= 30 ? 0 : d <= 60 ? 1 : d <= 90 ? 2 : 3].contas.add(c);
  }
  return f;
}

// ---------- 11. Lançamento repetido ----------

/// Conta já lançada com o mesmo valor, o mesmo fornecedor (ou a mesma
/// descrição) e data até 3 dias de diferença. Null se não há.
Reg? possivelRepetida(Reg nova, {int? ignorarId}) {
  final v = _n(nova['valor']);
  final d = DateTime.tryParse(_dia(nova['pago_em'] ?? nova['vencimento']));
  if (v <= 0 || d == null) return null;
  String norm(Object? x) => _t(x).trim().toLowerCase();
  for (final c in contas()) {
    if (_int(c['id']) == ignorarId || c['tipo'] != nova['tipo']) continue;
    if ((_n(c['valor']) - v).abs() > 0.004) continue;
    final mesmo = (norm(nova['participante']).isNotEmpty && norm(c['participante']) == norm(nova['participante'])) ||
        (norm(nova['descricao']).isNotEmpty && norm(c['descricao']) == norm(nova['descricao']));
    if (!mesmo) continue;
    final dc = DateTime.tryParse(_dia(c['pago'] == true ? c['pago_em'] : c['vencimento']));
    if (dc != null && dc.difference(d).inDays.abs() <= 3) return c;
  }
  return null;
}

// ---------- 12 e 28. Fechamento do mês (WhatsApp) e do ano ----------

String textoFechamentoDoMes(String mes) {
  final m = movimentoDoMes(mes);
  final cats = despesasPorCategoria(mes).entries.take(5);
  final b = StringBuffer()
    ..writeln('*Fechamento de ${nomeDoMes(mes)} · ${nomeFazenda()}*')
    ..writeln()
    ..writeln('Entrou: ${reaisTexto(m.entrou)}')
    ..writeln('Saiu: ${reaisTexto(m.saiu)}')
    ..writeln('*Resultado do mês: ${reaisTexto(m.entrou - m.saiu)}*')
    ..writeln('Saldo em Caixa hoje: ${reaisTexto(saldoEmCaixa())}');
  if (cats.isNotEmpty) {
    b
      ..writeln()
      ..writeln('Maiores despesas:');
    for (final e in cats) {
      b.writeln('  ${e.key}: ${reaisTexto(e.value)}');
    }
  }
  final pc = despesaPorCabeca(mes);
  if (pc != null) b.writeln('\nDespesa por cabeça: ${reaisTexto(pc)}');
  return b.toString().trimRight();
}

class FechamentoAno {
  FechamentoAno(this.ano, this.atual, this.anterior, this.porCategoria, this.porCategoriaAnterior, this.retiradas);
  final int ano;
  final RelatorioFinanceiro atual, anterior;
  final Map<String, double> porCategoria, porCategoriaAnterior;
  final double retiradas;
}

FechamentoAno fechamentoDoAno(int ano) => FechamentoAno(ano, relatorioFinanceiro(ano), relatorioFinanceiro(ano - 1),
    despesasPorCategoria('$ano'), despesasPorCategoria('${ano - 1}'), retiradasDoAno(ano));

String _var(double a, double b) => b == 0 ? '' : '${a >= b ? '+' : ''}${((a - b) / b.abs() * 100).toStringAsFixed(0)}%';

const _css = '''
@page{size:A4;margin:14mm}
body{font-family:-apple-system,"Segoe UI",Roboto,Arial,sans-serif;color:#18201B;font-size:12px;margin:0}
h1{font-size:20px;margin:0 0 2px}h2{font-size:14px;margin:18px 0 6px;text-transform:uppercase;letter-spacing:.04em;color:#2F6A40}
.sub{color:#5A675F;margin-bottom:12px}
.kpis{display:flex;gap:8px}.kpi{flex:1;border:1px solid #CDD5C8;border-radius:6px;padding:8px 10px}
.kpi b{display:block;font-size:16px;margin-top:2px}.kpi span{color:#5A675F;font-size:11px}
table{width:100%;border-collapse:collapse;margin-top:4px}td,th{padding:4px 6px;border-bottom:1px solid #E3E8DE;text-align:left}
th{background:#EEF1EA;font-size:11px;color:#5A675F}.n{text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}
.neg{color:#AE3A2C}.muted{color:#5A675F}.rod{margin-top:20px;color:#5A675F;font-size:10px}
''';

String _hoje(String hoje) => '${hoje.substring(8, 10)}/${hoje.substring(5, 7)}/${hoje.substring(0, 4)}';

String htmlFechamentoDoAno(int ano, String hoje) {
  final f = fechamentoDoAno(ano);
  String cls(double v) => v < 0 ? ' class="n neg"' : ' class="n"';
  final cats = {...f.porCategoria.keys, ...f.porCategoriaAnterior.keys};
  final linhasCat = [
    for (final k in cats)
      '<tr><td>${_esc(k)}</td><td class="n">${reaisTexto(f.porCategoria[k] ?? 0)}</td>'
          '<td class="n muted">${reaisTexto(f.porCategoriaAnterior[k] ?? 0)}</td>'
          '<td class="n">${_var(f.porCategoria[k] ?? 0, f.porCategoriaAnterior[k] ?? 0)}</td></tr>',
  ].join();
  final pm = f.atual.porMes;
  final meses = [
    for (var i = 0; i < 12; i++)
      '<tr><td>${nomesMes[i]}</td><td class="n">${reaisTexto(pm[i].$1)}</td><td class="n">${reaisTexto(pm[i].$2)}</td>'
          '<td${cls(pm[i].$1 - pm[i].$2)}>${reaisTexto(pm[i].$1 - pm[i].$2)}</td></tr>',
  ].join();
  return '''<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>Fechamento $ano · ${_esc(nomeFazenda())}</title>
<style>$_css</style></head><body>
<h1>Fechamento do ano $ano</h1>
<div class="sub">${_esc(nomeFazenda())} · emitido em ${_hoje(hoje)} pelo Eito</div>
<div class="kpis">
<div class="kpi"><span>Receitas</span><b>${reaisTexto(f.atual.receitas)}</b><span>${ano - 1}: ${reaisTexto(f.anterior.receitas)} ${_var(f.atual.receitas, f.anterior.receitas)}</span></div>
<div class="kpi"><span>Despesas</span><b>${reaisTexto(f.atual.despesas)}</b><span>${ano - 1}: ${reaisTexto(f.anterior.despesas)} ${_var(f.atual.despesas, f.anterior.despesas)}</span></div>
<div class="kpi"><span>Resultado</span><b>${reaisTexto(f.atual.resultado)}</b><span>${ano - 1}: ${reaisTexto(f.anterior.resultado)}</span></div>
<div class="kpi"><span>Retiradas do produtor</span><b>${reaisTexto(f.retiradas)}</b><span>fora do resultado</span></div>
</div>
<h2>Mês a mês</h2><table><tr><th>Mês</th><th class="n">Receitas</th><th class="n">Despesas</th><th class="n">Resultado</th></tr>$meses</table>
<h2>Despesas por categoria</h2><table><tr><th>Categoria</th><th class="n">$ano</th><th class="n">${ano - 1}</th><th class="n">Variação</th></tr>$linhasCat</table>
<div class="rod">Contas pagas e recebidas da fazenda, sem as da casa e sem os empréstimos entre fazendas.</div>
</body></html>''';
}

// ---------- 13. Relatório de Despesas e Receitas em PDF ----------

String htmlDespesasReceitas({required String de, required String ate, required String hoje, String? categoria, bool? receita, String? etiqueta}) {
  final l = [
    for (final c in contas(pagas: true))
      if (_dia(c['pago_em']).compareTo(de) >= 0 &&
          _dia(c['pago_em']).compareTo(ate) <= 0 &&
          (categoria == null || c['categoria'] == categoria) &&
          (receita == null || _receita(c) == receita) &&
          (etiqueta == null || etiquetasDa(c).contains(etiqueta)))
        c,
  ];
  final rec = l.where(_receita).fold(0.0, (s, c) => s + _n(c['valor']));
  final des = l.where((c) => !_receita(c)).fold(0.0, (s, c) => s + _n(c['valor']));
  final linhas = [
    for (final c in l)
      '<tr><td>${_hoje(_dia(c['pago_em']))}</td><td>${_esc(c['categoria'])}</td>'
          '<td>${_esc(_t(c['descricao']).isEmpty ? c['categoria'] : c['descricao'])}${_t(c['participante']).isEmpty ? '' : ' · ${_esc(c['participante'])}'}</td>'
          '<td class="n">${_receita(c) ? reaisTexto(_n(c['valor'])) : ''}</td><td class="n neg">${_receita(c) ? '' : reaisTexto(_n(c['valor']))}</td></tr>',
  ].join();
  final filtro = [
    if (receita != null) receita ? 'só receitas' : 'só despesas',
    if (categoria != null) categoria,
    if (etiqueta != null) 'etiqueta $etiqueta',
  ].join(' · ');
  return '''<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>Despesas e receitas · ${_esc(nomeFazenda())}</title>
<style>$_css</style></head><body>
<h1>Despesas e receitas</h1>
<div class="sub">${_esc(nomeFazenda())} · ${_hoje(de)} a ${_hoje(ate)}${filtro.isEmpty ? '' : ' · ${_esc(filtro)}'} · emitido em ${_hoje(hoje)} pelo Eito</div>
<div class="kpis"><div class="kpi"><span>Receitas</span><b>${reaisTexto(rec)}</b></div><div class="kpi"><span>Despesas</span><b>${reaisTexto(des)}</b></div>
<div class="kpi"><span>Resultado</span><b>${reaisTexto(rec - des)}</b></div></div>
<h2>Lançamentos (${l.length})</h2>
<table><tr><th>Data</th><th>Categoria</th><th>Descrição</th><th class="n">Receita</th><th class="n">Despesa</th></tr>$linhas</table>
</body></html>''';
}

// ---------- 25. Relatório para o banco (crédito rural) ----------

String htmlRelatorioBanco(String hoje) {
  final ano = int.parse(hoje.substring(0, 4));
  final r = relatorioFinanceiro(ano), a = relatorioFinanceiro(ano - 1);
  final fluxo = fluxoDeCaixa(hoje.substring(0, 7), hoje, meses: 12);
  var saldoDiv = 0.0;
  final divs = StringBuffer();
  for (final d in dividas()) {
    final aberto = parcelas(d).where((p) => p['pago'] != true).fold(0.0, (s, p) => s + _n(p['valor']));
    if (aberto <= 0) continue;
    saldoDiv += aberto;
    divs.write('<tr><td>${_esc(d['credor'] ?? d['descricao'] ?? d['nome'])}</td><td class="n">${reaisTexto(aberto)}</td></tr>');
  }
  final linhasFluxo = [
    for (final m in fluxo)
      '<tr><td>${nomeDoMes(m.mes)}</td><td class="n">${reaisTexto(m.entradas)}</td><td class="n">${reaisTexto(m.saidas)}</td>'
          '<td class="n${m.saldoFim < 0 ? ' neg' : ''}">${reaisTexto(m.saldoFim)}</td></tr>',
  ].join();
  return '''<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>Relatório para o banco · ${_esc(nomeFazenda())}</title>
<style>$_css</style></head><body>
<h1>Relatório para o banco</h1>
<div class="sub">${_esc(nomeFazenda())} · CPF ${_esc(dadosLcdpr()['cpf'])} · emitido em ${_hoje(hoje)} pelo Eito</div>
<div class="kpis">
<div class="kpi"><span>Saldo em Caixa</span><b>${reaisTexto(saldoEmCaixa())}</b></div>
<div class="kpi"><span>Cabeças</span><b>${cabecasAtivas()}</b></div>
<div class="kpi"><span>Dívidas em aberto</span><b>${reaisTexto(saldoDiv)}</b></div>
</div>
<h2>Resultado</h2><table><tr><th></th><th class="n">${ano - 1}</th><th class="n">$ano (até hoje)</th></tr>
<tr><td>Receitas</td><td class="n">${reaisTexto(a.receitas)}</td><td class="n">${reaisTexto(r.receitas)}</td></tr>
<tr><td>Despesas</td><td class="n">${reaisTexto(a.despesas)}</td><td class="n">${reaisTexto(r.despesas)}</td></tr>
<tr><td><b>Resultado</b></td><td class="n">${reaisTexto(a.resultado)}</td><td class="n">${reaisTexto(r.resultado)}</td></tr></table>
<h2>Fluxo de caixa (12 meses)</h2><table><tr><th>Mês</th><th class="n">Entradas</th><th class="n">Saídas</th><th class="n">Saldo</th></tr>$linhasFluxo</table>
${divs.isEmpty ? '' : '<h2>Dívidas e financiamentos</h2><table><tr><th>Credor</th><th class="n">Em aberto</th></tr>$divs</table>'}
<div class="rod">Meses passados pelo que foi pago e recebido; daqui para a frente pelas contas em aberto, parcelas, contas fixas e venda prevista do gado.</div>
</body></html>''';
}

// ---------- 14. Reserva de caixa ----------

/// Quantos meses completos antes de [hoje] entram na média (até 3): a fazenda
/// que começou a lançar há pouco divide só pelos meses que tem.
int mesesNaMedia(String hoje) {
  final m = hoje.substring(0, 7);
  String? primeiro;
  for (final c in _pagas()) {
    final d = _dia(c['pago_em']);
    if (d.length >= 7 && (primeiro == null || d.compareTo(primeiro) < 0)) primeiro = d;
  }
  if (primeiro == null) return 0;
  final p = primeiro.substring(0, 7);
  return [for (var i = 1; i <= 3; i++) if (mesMais(m, -i).compareTo(p) >= 0) i].length;
}

double _mediaDosMeses(String hoje, double Function(String mes) valor) {
  final n = mesesNaMedia(hoje);
  if (n == 0) return 0;
  var t = 0.0;
  for (var i = 1; i <= n; i++) {
    t += valor(mesMais(hoje.substring(0, 7), -i));
  }
  return _arred(t / n);
}

/// Média das despesas pagas nos 3 meses completos antes de [hoje] (ou nos que houver).
double despesaMediaMensal(String hoje) =>
    _mediaDosMeses(hoje, (m) => despesasPorCategoria(m).values.fold(0.0, (a, b) => a + b));

/// Quantos meses de despesas o caixa aguenta. Null sem despesas.
double? mesesDeFolego(String hoje) {
  final d = despesaMediaMensal(hoje);
  return d <= 0 ? null : saldoEmCaixa() / d;
}

int metaReservaMeses() => _int(ajustesContas()['meta_reserva_meses']) ?? 3;
Future<void> salvarMetaReserva(int meses) => salvarAjustesContas({'meta_reserva_meses': meses});

// ---------- 15. Assistente do saldo inicial ----------

bool precisaAssistenteSaldo() {
  final feitos = ((ajustesContas()['saldo_assistente'] as List?) ?? const []).map((x) => '$x');
  return saldosIniciais().isEmpty && !feitos.contains('${Db.pid}');
}

Future<void> concluirAssistenteSaldo(Map<int, double> saldos) async {
  final todos = {...((ajustesContas()['saldo_inicial'] as Map?) ?? const {})};
  for (final e in saldos.entries) {
    todos['${Db.pid}:${e.key}'] = e.value;
  }
  await salvarAjustesContas({
    'saldo_inicial': todos,
    'saldo_assistente': {...((ajustesContas()['saldo_assistente'] as List?) ?? const []), '${Db.pid}'}.toList(),
  });
}

// ---------- 18. Custo fixo × variável ----------

const categoriasFixas = {'Mão de obra', 'Arrendamento pago', 'Impostos e taxas', 'Vale / adiantamento', categoriaCasa};

bool ehFixa(String categoria) =>
    categoriasFixas.contains(categoria) || (((ajustesContas()['fixas_categorias'] as List?) ?? const []).contains(categoria));

/// Despesas do período (aaaa ou aaaa-mm) separadas em fixas e variáveis.
({double fixo, double variavel, Map<String, double> fixas, Map<String, double> variaveis}) fixoVariavel(String periodo) {
  final fixas = <String, double>{}, vari = <String, double>{};
  despesasPorCategoria(periodo).forEach((k, v) => ehFixa(k) ? fixas[k] = v : vari[k] = v);
  double s(Map<String, double> m) => _arred(m.values.fold(0.0, (a, b) => a + b));
  return (fixo: s(fixas), variavel: s(vari), fixas: fixas, variaveis: vari);
}

/// Quanto custa a fazenda "parada" por mês: média das despesas fixas, fora as
/// parcelas dos financiamentos.
double custoFixoMensal(String hoje) => _mediaDosMeses(hoje, (m) => fixoVariavel(m).fixo);

// ---------- 19. Margem por atividade ----------

class MargemAtividade {
  MargemAtividade(this.atividade, this.receitas, this.despesas);
  final String atividade;
  final double receitas, despesas;
  double get resultado => receitas - despesas;
  double? get margem => receitas <= 0 ? null : resultado / receitas * 100;
}

List<MargemAtividade> margemPorAtividade(int ano) => [
      for (final e in resultadoPorAtividade(ano).entries)
        if (e.value.receitas != 0 || e.value.despesas != 0) MargemAtividade(e.key, e.value.receitas, e.value.despesas),
    ];

// ---------- 20. Despesas sem nota ----------

/// Despesas pagas da fazenda sem número de nota/recibo. [comAnexo]: ids de
/// contas que já têm documento anexado (a busca dos anexos é assíncrona).
List<Reg> despesasSemNota(int ano, {Set<int> comAnexo = const {}}) => [
      for (final c in contas(receita: false, pagas: true, ano: ano, soFazenda: true))
        if (_t(c['num_doc']).trim().isEmpty && !comAnexo.contains(_int(c['id'])) && c['origem'] == null) c,
    ];

// ---------- 21. Conta de cada funcionário ----------

class ContaFuncionario {
  ContaFuncionario(this.funcionario, this.devido, this.pago, this.vales);
  final Reg funcionario;
  final double devido, pago, vales;
  double get falta => devido - pago;
}

List<ContaFuncionario> contasDosFuncionarios(String mes) => [
      for (final (f, m) in [for (final f in funcionarios()) (f, contaDoMes(f, mes))])
        if (f['ativo'] != false || m.devido > 0) () {
          final vales = somaDosVales(valesAbertos(_t(f['nome'])));
          return ContaFuncionario(f, m.devido, m.pago, vales);
        }(),
    ];

// ---------- 22. Contas fixas do mês ----------

/// Contas que se repetem todo mês nesta fazenda (energia, internet, salário...).
List<Reg> contasFixas() => [
      for (final f in (ajustesContas()['fixas'] as List?) ?? const [])
        if (f is Map && (f['propriedade_id'] == null || _int(f['propriedade_id']) == Db.pid)) Map<String, Object?>.from(f),
    ];

Future<void> salvarContaFixa(Reg f) {
  final todas = [for (final x in (ajustesContas()['fixas'] as List?) ?? const []) if (x is Map) Map<String, Object?>.from(x)];
  final id = f['id'] ?? DateTime.now().microsecondsSinceEpoch;
  todas.removeWhere((x) => x['id'] == id);
  todas.add({...f, 'id': id, 'propriedade_id': Db.pid});
  return salvarAjustesContas({'fixas': todas});
}

Future<void> apagarContaFixa(Object id) => salvarAjustesContas({
      'fixas': [
        for (final x in (ajustesContas()['fixas'] as List?) ?? const [])
          if (x is Map && x['id'] != id) x,
      ],
    });

class FixaDoMes {
  FixaDoMes(this.fixa, this.mes, this.conta);
  final Reg fixa;
  final String mes;
  final Reg? conta;
  bool get lancada => conta != null;
  bool get receita => fixa['tipo'] == 'Receita';
  double get valor => _n(fixa['valor']);
  String get vencimento {
    final dia = (_int(fixa['dia']) ?? 10).clamp(1, 28);
    return '$mes-${_dois(dia)}';
  }
}

String _origemFixa(Reg f, String mes) => 'fixa:${f['id']}:$mes';

List<FixaDoMes> fixasDoMes(String mes) {
  final porOrigem = {for (final c in Db.registros('contas')) _t(c['origem']): c}..remove('');
  return [for (final f in contasFixas()) FixaDoMes(f, mes, porOrigem[_origemFixa(f, mes)])];
}

/// Lança a conta fixa do mês (em aberto, no dia de vencimento).
Future<int> lancarFixa(FixaDoMes f) => Db.inserir('contas', {
      'propriedade_id': Db.pid,
      'tipo': f.receita ? 'Receita' : 'Despesa',
      'categoria': f.fixa['categoria'],
      'descricao': f.fixa['descricao'],
      'participante': f.fixa['participante'],
      'valor': f.valor,
      'vencimento': f.vencimento,
      'pago': false,
      'tipo_doc': 6,
      'origem': _origemFixa(f.fixa, f.mes),
    });

/// Contas fixas do mês que já venceram (ou vencem em 3 dias) e não foram lançadas.
List<FixaDoMes> fixasAtrasadas(String hoje) => [
      for (final f in fixasDoMes(hoje.substring(0, 7)))
        if (!f.lancada && DateTime.parse(f.vencimento).difference(DateTime.parse(hoje)).inDays <= 3) f,
    ];

// ---------- 26. Juros dos financiamentos ----------

class ParcelaFluxo {
  ParcelaFluxo(this.credor, this.vencimento, this.valor, this.juros);
  final String credor, vencimento;
  final double valor;
  final double? juros;
  double? get principal => juros == null ? null : valor - juros!;
}

/// Parcelas de dívidas em aberto nos próximos [meses], com juros e principal
/// quando a parcela traz os juros (campo 'juros') ou a dívida traz a taxa ao ano.
List<ParcelaFluxo> parcelasDoFluxo(String hoje, {int meses = 12}) {
  final limite = '${mesMais(hoje.substring(0, 7), meses)}-01';
  final r = <ParcelaFluxo>[];
  for (final d in dividas()) {
    final ps = parcelas(d);
    var saldo = ps.where((p) => p['pago'] != true).fold(0.0, (s, p) => s + _n(p['valor']));
    final taxa = _n(d['taxa_ano'] ?? d['juros_ano'] ?? d['taxa']);
    for (final p in ps) {
      if (p['pago'] == true) continue;
      final v = _dia(p['vencimento']);
      double? juros = p['juros'] is num ? _n(p['juros']) : null;
      if (juros == null && taxa > 0) juros = _arred(saldo * taxa / 100 / (ps.length > 1 ? 12 / _intervalo(ps) : 1));
      if (v.compareTo(limite) < 0) r.add(ParcelaFluxo(_t(d['credor'] ?? d['descricao'] ?? d['nome']), v, _n(p['valor']), juros));
      saldo -= _n(p['valor']);
    }
  }
  return r..sort((a, b) => a.vencimento.compareTo(b.vencimento));
}

double _intervalo(List<Map<String, Object?>> ps) {
  if (ps.length < 2) return 12;
  final a = DateTime.tryParse(_dia(ps[0]['vencimento'])), b = DateTime.tryParse(_dia(ps[1]['vencimento']));
  if (a == null || b == null) return 12;
  return ((b.year - a.year) * 12 + b.month - a.month).clamp(1, 12).toDouble();
}

// ---------- 27. Arroba equivalente ----------

/// Preço da arroba mais recente lançado em Preço do boi. Null sem cotação.
double? arrobaDeReferencia() {
  for (final c in cotacoes()) {
    if (c['valor'] is num && (c['valor'] as num) > 0) return (c['valor'] as num).toDouble();
  }
  return null;
}

/// Quantas arrobas de boi o valor representa ("esta conta = 12 @").
double? emArrobas(num? valor, {double? arroba}) {
  final a = arroba ?? arrobaDeReferencia();
  if (valor == null || a == null || a <= 0) return null;
  return valor / a;
}

// ---------- 30. Etiquetas ----------

List<String> etiquetasDa(Reg c) => [for (final e in (c['etiquetas'] as List?) ?? const []) '$e'];

/// Todas as etiquetas usadas nesta fazenda, das mais usadas para as menos.
List<String> etiquetasUsadas() {
  final n = <String, int>{};
  for (final c in contas()) {
    for (final e in etiquetasDa(c)) {
      n[e] = (n[e] ?? 0) + 1;
    }
  }
  return n.keys.toList()..sort((a, b) => n[b]!.compareTo(n[a]!));
}

/// Total de receitas, despesas e resultado de cada etiqueta (contas pagas).
Map<String, ({double receitas, double despesas, int qtd})> somaPorEtiqueta() {
  final r = <String, ({double receitas, double despesas, int qtd})>{};
  for (final c in contas(pagas: true)) {
    for (final e in etiquetasDa(c)) {
      final x = r[e] ?? (receitas: 0.0, despesas: 0.0, qtd: 0);
      r[e] = (
        receitas: x.receitas + (_receita(c) ? _n(c['valor']) : 0),
        despesas: x.despesas + (_receita(c) ? 0 : _n(c['valor'])),
        qtd: x.qtd + 1,
      );
    }
  }
  return r;
}

// ---------- 29. Permissão por fazenda ----------

/// Fazendas que a pessoa da equipe pode abrir (null = todas). Fica no
/// vínculo da equipe (campo 'fazendas'), que só o dono muda.
Set<int>? fazendasPermitidas(Reg? vinculo) {
  final l = vinculo?['fazendas'];
  if (l is! List || l.isEmpty) return null;
  return {for (final x in l) if (_int(x) != null) _int(x)!};
}
