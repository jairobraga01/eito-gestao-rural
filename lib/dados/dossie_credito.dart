// Dossiê para pedir crédito rural: junta numa página para imprimir ou salvar
// em PDF o que o gerente do banco costuma pedir — identificação, área,
// rebanho por categoria e valor, bens, dívidas, patrimônio líquido,
// resultado dos dois últimos anos, fluxo de caixa previsto e os índices
// zootécnicos. Os valores de referência são os informados no Patrimônio.
import 'db.dart';
import 'dividas.dart' show parcelasAVencer, saldoDevedor;
import 'financeiro.dart' show dadosLcdpr, relatorioFinanceiro;
import 'indicadores.dart' show fluxoCaixa, indicadoresCria;
import 'patrimonio.dart' show calcularPatrimonio;

String _t(Object? v) => v == null ? '' : '$v';
double _n(Object? v) => v is num ? v.toDouble() : 0;

String _esc(Object? v) =>
    '${v ?? ''}'.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

String _milhar(String inteiro) => inteiro.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

String _reais(double v) {
  final p = v.abs().toStringAsFixed(2).split('.');
  return '${v < 0 ? '−' : ''}R\$ ${_milhar(p[0])},${p[1]}';
}

String _num(double v, [int casas = 1]) {
  final p = v.abs().toStringAsFixed(casas).split('.');
  return '${v < 0 ? '−' : ''}${_milhar(p[0])}${casas == 0 ? '' : ',${p[1]}'}';
}

String _pct(double? v) => v == null ? '-' : '${_num(v * 100, 1)}%';
String _br(String iso) => iso.length < 10 ? iso : '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
const _meses = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

/// Resumo numérico do dossiê (a tela mostra antes de gerar a página).
class ResumoCredito {
  ResumoCredito({
    required this.patrimonioBruto,
    required this.dividas,
    required this.cabecas,
    required this.valorRebanho,
    required this.area,
    required this.resultadoAno,
    required this.resultadoAnterior,
    required this.parcelas12,
    required this.faltando,
  });
  final double patrimonioBruto, dividas, valorRebanho, area, resultadoAno, resultadoAnterior, parcelas12;
  final int cabecas;

  /// O que falta preencher para o dossiê ficar completo.
  final List<String> faltando;

  double get liquido => patrimonioBruto - dividas;

  /// Dívidas ÷ patrimônio (endividamento).
  double? get endividamento => patrimonioBruto <= 0 ? null : dividas / patrimonioBruto;

  /// Quanto o rebanho cobre das parcelas dos próximos 12 meses.
  double? get coberturaRebanho => parcelas12 <= 0 ? null : valorRebanho / parcelas12;
}

ResumoCredito resumoCredito(String hoje) {
  final ano = int.parse(hoje.substring(0, 4));
  final p = calcularPatrimonio();
  final faltando = <String>[
    if (_t(dadosLcdpr()['cpf']).trim().isEmpty) 'CPF e nome do produtor (Exportações › Dados do produtor)',
    if (p.semPreco.isNotEmpty) 'valor por cabeça de: ${p.semPreco.join(', ')} (Patrimônio)',
    if (p.semValorTerra.isNotEmpty) 'valor do hectare de: ${p.semValorTerra.join(', ')} (Patrimônio)',
    if (p.terra.every((t) => t.area <= 0)) 'área das propriedades (Propriedades)',
  ];
  return ResumoCredito(
    patrimonioBruto: p.bruto,
    dividas: p.dividas,
    cabecas: p.cabecas,
    valorRebanho: p.totalRebanho,
    area: p.terra.fold(0.0, (s, t) => s + t.area),
    resultadoAno: relatorioFinanceiro(ano, todasPropriedades: true).resultado,
    resultadoAnterior: relatorioFinanceiro(ano - 1, todasPropriedades: true).resultado,
    parcelas12: parcelasAVencer(hoje, dias: 365, todasPropriedades: true).fold(0.0, (s, x) => s + x.valor),
    faltando: faltando,
  );
}

String htmlDossieCredito(String hoje, {String finalidade = '', double? valorPedido}) {
  final ano = int.parse(hoje.substring(0, 4));
  final p = calcularPatrimonio();
  final r = resumoCredito(hoje);
  final lcdpr = dadosLcdpr();
  final atual = relatorioFinanceiro(ano, todasPropriedades: true);
  final anterior = relatorioFinanceiro(ano - 1, todasPropriedades: true);
  final cria = indicadoresCria(ano - 1);
  final fluxo = fluxoCaixa(hoje, quantos: 12, todasPropriedades: true);
  final parcelas = parcelasAVencer(hoje, dias: 365, todasPropriedades: true);
  String cls(double v) => v < 0 ? ' class="n neg"' : ' class="n"';

  final props = StringBuffer();
  for (final t in p.terra) {
    final pr = t.propriedade;
    // Documentos que o banco pede para o crédito rural.
    final docs = [
      for (final (k, r) in [('car', 'CAR'), ('matricula', 'Matrícula'), ('lcdpr_cod_itr', 'CIB'), ('ccir', 'CCIR')])
        if ('${pr[k] ?? ''}'.trim().isNotEmpty) '$r ${_esc(pr[k])}',
    ].join(' · ');
    props.write('<tr><td>${_esc(pr['nome'])}${docs.isEmpty ? '' : '<br><small>$docs</small>'}</td><td>${_esc(pr['uf'])}</td>'
        '<td class="n">${_num(t.area)} ha</td><td class="n">${_num(_n(pr['area_pastagem']))} ha</td>'
        '<td class="n">${t.precoHa == null ? '-' : _reais(t.precoHa!)}</td><td class="n">${_reais(t.valor)}</td></tr>');
  }
  final reb = StringBuffer();
  for (final l in p.rebanho) {
    reb.write('<tr><td>${_esc(l.categoria)}</td><td class="n">${l.cabecas}</td>'
        '<td class="n">${l.preco == null ? '-' : _reais(l.preco!)}</td><td class="n">${_reais(l.valor)}</td></tr>');
  }
  final bens = StringBuffer();
  for (final b in p.bens) {
    bens.write('<tr><td>${_esc(b['nome'])}</td><td>${_esc(b['tipo'])}</td><td class="n">${_reais(_n(b['valor']))}</td></tr>');
  }
  final divs = StringBuffer();
  for (final d in Db.registros('dividas')) {
    final saldo = saldoDevedor(d);
    if (saldo <= 0) continue;
    divs.write('<tr><td>${_esc(d['credor'])}</td><td>${_esc(d['tipo'])}</td><td class="n">${_reais(saldo)}</td></tr>');
  }
  final caixa = StringBuffer();
  for (final m in fluxo.meses) {
    final mes = int.parse(m.mes.substring(5, 7));
    caixa.write('<tr><td>${_meses[mes - 1]}/${m.mes.substring(2, 4)}</td><td class="n">${_reais(m.vendas)}</td>'
        '<td class="n">${_reais(m.parcelas)}</td><td class="n">${_reais(m.custos)}</td><td${cls(m.saldo)}>${_reais(m.saldo)}</td></tr>');
  }
  final parc = StringBuffer();
  for (final x in parcelas.take(24)) {
    parc.write('<tr><td>${_br(x.vencimento)}</td><td>${_esc(x.divida['credor'] ?? x.divida['tipo'])}</td><td class="n">${_reais(x.valor)}</td></tr>');
  }
  final nome = _esc(lcdpr['nome']);
  final cpf = _esc(lcdpr['cpf']);

  return '''<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
<title>Dossiê para crédito rural${nome.isEmpty ? '' : ' · $nome'}</title>
<style>
@page{size:A4;margin:14mm}
body{font-family:-apple-system,"Segoe UI",Roboto,Arial,sans-serif;color:#18201B;font-size:11.5px;margin:0}
h1{font-size:20px;margin:0 0 2px}h2{font-size:13px;margin:16px 0 6px;text-transform:uppercase;letter-spacing:.04em;color:#00602A;border-bottom:2px solid #00602A;padding-bottom:2px}
.sub{color:#5A675F;margin-bottom:10px}
.kpis{display:grid;grid-template-columns:repeat(4,1fr);gap:6px}.kpi{border:1px solid #CDD5C8;border-radius:6px;padding:6px 8px}
.kpi b{display:block;font-size:15px;margin-top:2px}.kpi span{color:#5A675F;font-size:10.5px}
table{width:100%;border-collapse:collapse;margin-top:4px}td,th{padding:3px 6px;border-bottom:1px solid #E3E8DE;text-align:left}
th{background:#EEF1EA;font-size:10.5px;color:#5A675F}.n{text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}
.neg{color:#AE3A2C}.tot td{font-weight:700;border-top:2px solid #CDD5C8}.cols{display:flex;gap:14px}.cols>div{flex:1}
.nota{margin-top:16px;color:#5A675F;font-size:10px}.ass{margin-top:36px;display:flex;gap:40px}.ass div{flex:1;border-top:1px solid #18201B;padding-top:4px;text-align:center}
</style></head><body>
<h1>Dossiê para crédito rural</h1>
<div class="sub">${nome.isEmpty ? 'Produtor rural' : nome}${cpf.isEmpty ? '' : ' · CPF $cpf'} · posição em ${_br(hoje)} · gerado pelo Eito Gestão Rural</div>
${finalidade.trim().isEmpty && valorPedido == null ? '' : '<p><b>Pedido:</b> ${_esc(finalidade)}${valorPedido == null ? '' : ' · valor ${_reais(valorPedido)}'}</p>'}
<div class="kpis">
<div class="kpi"><span>Patrimônio bruto</span><b>${_reais(r.patrimonioBruto)}</b></div>
<div class="kpi"><span>Dívidas em aberto</span><b>${_reais(r.dividas)}</b></div>
<div class="kpi"><span>Patrimônio líquido</span><b${r.liquido < 0 ? ' class="neg"' : ''}>${_reais(r.liquido)}</b></div>
<div class="kpi"><span>Endividamento (dívidas ÷ patrimônio)</span><b>${_pct(r.endividamento)}</b></div>
<div class="kpi"><span>Rebanho</span><b>${r.cabecas} cab.</b><span>${_reais(r.valorRebanho)}</span></div>
<div class="kpi"><span>Área total</span><b>${_num(r.area)} ha</b></div>
<div class="kpi"><span>Resultado $ano (até ${_br(hoje)})</span><b${r.resultadoAno < 0 ? ' class="neg"' : ''}>${_reais(r.resultadoAno)}</b><span>${ano - 1}: ${_reais(r.resultadoAnterior)}</span></div>
<div class="kpi"><span>Parcelas nos próximos 12 meses</span><b>${_reais(r.parcelas12)}</b>${r.coberturaRebanho == null ? '' : '<span>Rebanho cobre ${_num(r.coberturaRebanho!, 1)}×</span>'}</div>
</div>

<h2>Propriedades</h2>
<table><tr><th>Imóvel</th><th>UF</th><th class="n">Área total</th><th class="n">Pastagem</th><th class="n">Valor/ha</th><th class="n">Valor</th></tr>$props
<tr class="tot"><td colspan="5">Total em terras</td><td class="n">${_reais(p.totalTerra)}</td></tr></table>

<div class="cols">
<div><h2>Rebanho bovino</h2>
<table><tr><th>Categoria</th><th class="n">Cab.</th><th class="n">Valor/cab.</th><th class="n">Total</th></tr>$reb
<tr class="tot"><td>Total</td><td class="n">${p.cabecas}</td><td></td><td class="n">${_reais(p.totalRebanho)}</td></tr></table></div>
<div><h2>Máquinas, benfeitorias e outros bens</h2>
<table><tr><th>Bem</th><th>Tipo</th><th class="n">Valor</th></tr>${bens.isEmpty ? '<tr><td colspan="3">Nenhum bem informado</td></tr>' : '$bens'}
<tr class="tot"><td colspan="2">Total</td><td class="n">${_reais(p.totalBens)}</td></tr></table></div>
</div>

<div class="cols">
<div><h2>Dívidas em aberto</h2>
<table><tr><th>Credor</th><th>Tipo</th><th class="n">Saldo</th></tr>${divs.isEmpty ? '<tr><td colspan="3">Sem dívidas em aberto</td></tr>' : '$divs'}
<tr class="tot"><td colspan="2">Total</td><td class="n">${_reais(p.dividas)}</td></tr></table></div>
<div><h2>Parcelas dos próximos 12 meses</h2>
<table><tr><th>Vencimento</th><th>Credor</th><th class="n">Valor</th></tr>${parc.isEmpty ? '<tr><td colspan="3">Nenhuma</td></tr>' : '$parc'}</table></div>
</div>

<h2>Resultado da atividade (contas pagas e recebidas, todas as propriedades)</h2>
<table><tr><th></th><th class="n">${ano - 1}</th><th class="n">$ano (até ${_br(hoje)})</th></tr>
<tr><td>Receitas</td><td class="n">${_reais(anterior.receitas)}</td><td class="n">${_reais(atual.receitas)}</td></tr>
<tr><td>Despesas</td><td class="n">${_reais(anterior.despesas)}</td><td class="n">${_reais(atual.despesas)}</td></tr>
<tr class="tot"><td>Resultado</td><td${cls(anterior.resultado)}>${_reais(anterior.resultado)}</td><td${cls(atual.resultado)}>${_reais(atual.resultado)}</td></tr></table>

<h2>Fluxo de caixa previsto (12 meses, todas as propriedades)</h2>
<table><tr><th>Mês</th><th class="n">Venda de gado prevista</th><th class="n">Parcelas</th><th class="n">Custeio (média)</th><th class="n">Saldo</th></tr>$caixa</table>
${fluxo.semArroba ? '<div class="nota">Sem preço da arroba na Projeção de abate: as vendas previstas não entraram.</div>' : ''}

<h2>Índices zootécnicos de ${ano - 1} (propriedade aberta)</h2>
<table>
<tr><td>Matrizes no início do ano</td><td class="n">${cria.matrizes}</td><td>Natalidade</td><td class="n">${_pct(cria.natalidade)}</td></tr>
<tr><td>Nascimentos</td><td class="n">${cria.nascimentos}</td><td>Taxa de desmame</td><td class="n">${_pct(cria.taxaDesmame)}</td></tr>
<tr><td>Peso médio à desmama</td><td class="n">${cria.pesoMedioDesmama == null ? '-' : '${_num(cria.pesoMedioDesmama!)} kg'}</td><td>Kg desmamado por matriz</td><td class="n">${cria.kgPorMatriz == null ? '-' : '${_num(cria.kgPorMatriz!)} kg'}</td></tr>
<tr><td>Mortalidade de bezerros</td><td class="n">${_pct(cria.mortalidadeBezerros)}</td><td></td><td></td></tr>
</table>

<div class="nota">Valores do rebanho, da terra e dos bens são os de referência informados pelo produtor no aplicativo.
Resultado pelas contas lançadas; fluxo de caixa previsto pela projeção de abate, pelas parcelas em aberto e pela média dos custos dos últimos 3 meses.</div>
<div class="ass"><div>${nome.isEmpty ? 'Produtor' : nome}</div><div>Data</div></div>
</body></html>''';
}
