// Relatório completo do protocolo de IATF em página para imprimir ou salvar
// em PDF, com gráficos (situação das vacas, concepção por fator, partos
// previstos e ressincronizações) e a ficha de cada vaca.
import 'db.dart';
import 'custos_iatf.dart';
import 'iatf.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _t(Object? v) => v == null ? '' : '$v';

String _esc(Object? v) =>
    _t(v).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

String _br(Object? iso) {
  final d = _t(iso);
  return d.length < 10 ? '-' : '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
}

String _n(num v, [int casas = 1]) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(casas).replaceAll('.', ',');
String _pct(double? v) => v == null ? '-' : '${(v * 100).round()}%';

String _reais(double v) {
  final partes = v.abs().toStringAsFixed(2).split('.');
  final inteiro = partes[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${v < 0 ? '−' : ''}R\$ $inteiro,${partes[1]}';
}

const _meses = ['Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun', 'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez'];

const corSituacao = {
  SituacaoIatf.prenhe: '#2E7D32',
  SituacaoIatf.vazia: '#C62828',
  SituacaoIatf.perda: '#EF6C00',
  SituacaoIatf.aguardando: '#F9A825',
  SituacaoIatf.semIa: '#9E9E9E',
  SituacaoIatf.descartada: '#6D4C41',
};

const _nomeSituacao = {
  SituacaoIatf.prenhe: 'Prenhes',
  SituacaoIatf.vazia: 'Vazias',
  SituacaoIatf.perda: 'Perda embrionária',
  SituacaoIatf.aguardando: 'Aguardando DG',
  SituacaoIatf.semIa: 'Sem IA',
  SituacaoIatf.descartada: 'Descarte',
};

/// Rosca com as fatias [partes] (rótulo, valor, cor) e o [centro] escrito no meio.
String graficoRosca(List<(String, int, String)> partes, String centro, String legendaCentro) {
  final total = partes.fold<int>(0, (s, p) => s + p.$2);
  const r = 60.0, c = 2 * 3.141592653589793 * r;
  final b = StringBuffer('<svg viewBox="0 0 160 160" width="150" height="150" role="img">'
      '<circle cx="80" cy="80" r="$r" fill="none" stroke="#EEF1EA" stroke-width="22"/>');
  var feito = 0.0;
  for (final p in partes) {
    if (total == 0 || p.$2 == 0) continue;
    final len = c * p.$2 / total;
    b.write('<circle cx="80" cy="80" r="$r" fill="none" stroke="${p.$3}" stroke-width="22" '
        'stroke-dasharray="${len.toStringAsFixed(2)} ${(c - len).toStringAsFixed(2)}" '
        'stroke-dashoffset="${(-feito).toStringAsFixed(2)}" transform="rotate(-90 80 80)"/>');
    feito += len;
  }
  b.write('<text x="80" y="82" text-anchor="middle" font-size="26" font-weight="700" fill="#18201B">${_esc(centro)}</text>'
      '<text x="80" y="102" text-anchor="middle" font-size="11" fill="#5A675F">${_esc(legendaCentro)}</text></svg>');
  return b.toString();
}

/// Barras horizontais de taxa (0 a 100%) com o "n" de cada linha.
String graficoTaxas(List<LinhaConcepcao> linhas, {double? media}) {
  const larg = 190.0, rot = 140.0, alt = 24.0;
  final h = linhas.length * alt + 20;
  final b = StringBuffer('<svg viewBox="0 0 ${rot + larg + 100} $h" width="100%" role="img">');
  for (var i = 0; i < linhas.length; i++) {
    final l = linhas[i];
    final y = i * alt + 4;
    final w = larg * l.taxa;
    final cor = l.taxa >= 0.5 ? '#2E7D32' : (l.taxa >= 0.35 ? '#F9A825' : '#C62828');
    final nome = l.valor.length > 19 ? "${l.valor.substring(0, 18)}…" : l.valor;
    b.write('<text x="${rot - 6}" y="${y + 13}" text-anchor="end" font-size="12" fill="#18201B">${_esc(nome)}</text>'
        '<rect x="$rot" y="$y" width="$larg" height="16" rx="3" fill="#EEF1EA"/>'
        '<rect x="$rot" y="$y" width="${w.toStringAsFixed(1)}" height="16" rx="3" fill="$cor"/>'
        '<text x="${rot + larg + 6}" y="${y + 13}" font-size="12" font-weight="700" fill="#18201B">${_pct(l.taxa)} '
        '<tspan font-weight="400" fill="#5A675F">(${l.prenhes}/${l.total})</tspan></text>');
  }
  if (media != null) {
    final x = rot + larg * media;
    b.write('<line x1="$x" y1="0" x2="$x" y2="${h - 16}" stroke="#18201B" stroke-dasharray="3 3"/>'
        '<text x="$x" y="${h - 4}" text-anchor="middle" font-size="10" fill="#5A675F">média ${_pct(media)}</text>');
  }
  b.write('</svg>');
  return b.toString();
}

/// Barras horizontais em reais (rótulo, valor).
String graficoValores(List<(String, double)> linhas) {
  final maior = linhas.fold<double>(1, (m, l) => l.$2 > m ? l.$2 : m);
  const larg = 150.0, rot = 130.0, alt = 24.0;
  final h = linhas.length * alt + 6;
  final b = StringBuffer('<svg viewBox="0 0 ${rot + larg + 95} $h" width="100%" role="img">');
  for (var i = 0; i < linhas.length; i++) {
    final (nome, v) = linhas[i];
    final y = i * alt + 4;
    b.write('<text x="${rot - 6}" y="${y + 13}" text-anchor="end" font-size="12">${_esc(nome)}</text>'
        '<rect x="$rot" y="$y" width="${(larg * v / maior).toStringAsFixed(1)}" height="16" rx="3" fill="#2F6A40"/>'
        '<text x="${rot + larg * v / maior + 6}" y="${y + 13}" font-size="12" font-weight="700">${_reais(v)}</text>');
  }
  b.write('</svg>');
  return b.toString();
}

/// Colunas verticais (rótulo, valor).
String graficoColunas(List<(String, int)> colunas, {String cor = '#2F6A40'}) {
  final maior = colunas.fold<int>(1, (m, c) => c.$2 > m ? c.$2 : m);
  const alt = 120.0, larg = 44.0;
  final w = colunas.length * larg + 10;
  final b = StringBuffer('<svg viewBox="0 0 $w ${alt + 40}" width="${w > 520 ? '100%' : '$w'}" role="img">');
  for (var i = 0; i < colunas.length; i++) {
    final (rot, v) = colunas[i];
    final h = alt * v / maior;
    final x = i * larg + 8;
    b.write('<rect x="$x" y="${(alt - h + 14).toStringAsFixed(1)}" width="${larg - 12}" height="${h.toStringAsFixed(1)}" rx="3" fill="$cor"/>'
        '<text x="${x + (larg - 12) / 2}" y="${(alt - h + 10).toStringAsFixed(1)}" text-anchor="middle" font-size="11" font-weight="700">$v</text>'
        '<text x="${x + (larg - 12) / 2}" y="${alt + 30}" text-anchor="middle" font-size="10" fill="#5A675F">${_esc(rot)}</text>');
  }
  b.write('</svg>');
  return b.toString();
}

/// Protocolos da mesma estação: o original e as ressincronizações (em ordem).
List<Reg> rodadasDoProtocolo(Reg p) {
  var raiz = p;
  for (var i = 0; i < 20 && _int(raiz['origem_id']) != null; i++) {
    final o = Db.registro('protocolos', raiz['origem_id']);
    if (o == null) break;
    raiz = o;
  }
  final lista = [raiz];
  for (var i = 0; i < lista.length && i < 20; i++) {
    for (final x in Db.registros('protocolos')) {
      if (_int(x['origem_id']) == _int(lista[i]['id'])) lista.add(x);
    }
  }
  return lista;
}

/// Fatores mostrados no relatório, na ordem.
const fatoresRelatorio = ['Touro', 'Inseminador', 'Categoria', 'ECC', 'Raça da vaca', 'Escore de cio', 'Cio', 'Implante',
  'Bezerro ao pé', 'Ordem do serviço', 'Ciclicidade', 'Técnico'];

/// Página HTML do relatório completo do protocolo, pronta para imprimir/salvar em PDF.
String htmlRelatorioIatf(Reg p, {required String hoje}) {
  final r = resultadoProtocolo(p);
  final f = Db.registro('propriedades', Db.pid) ?? {};
  final id = _int(p['id']);

  // Custos: despesas lançadas, mais sêmen das doses e hormônios do estoque quando não lançados.
  final cus = custosDoProtocolo(p);
  final custo = cus.total;
  final despesas = despesasDo(p)..sort((a, b) => (a.data ?? '').compareTo(b.data ?? ''));
  var secCustos = '';
  if (custo > 0 || cus.orcado > 0) {
    final porFase = StringBuffer();
    for (final fase in [...fasesIatf(p), ...cus.porFase.keys.where((k) => !fasesIatf(p).contains(k))]) {
      final v = cus.porFase[fase];
      if (v == null || v == 0) continue;
      porFase.write('<tr><td>${_esc(fase)}</td><td class="n">${_reais(v)}</td><td class="n">${_pct(custo == 0 ? null : v / custo)}</td></tr>');
    }
    final lista = StringBuffer();
    for (final d in despesas) {
      lista.write('<tr><td class="n">${_br(d.data)}</td><td>${_esc(d.fase)}</td><td>${_esc(d.tipo)}</td><td>${_esc(d.descricao)}${d.fornecedor.isEmpty ? '' : '<br><small>${_esc(d.fornecedor)}</small>'}</td>'
          '<td class="n">${_n(d.qtd, 2)}</td><td class="n">${_reais(d.valor)}</td><td class="n">${_reais(d.total(0))}</td></tr>');
    }
    final doses = semenUsado(p);
    final semenAuto = !despesas.any((d) => d.tipo == 'Sêmen') && doses.isNotEmpty;
    final tabSemen = !semenAuto
        ? ''
        : '<h3>Sêmen das doses usadas</h3><table><tr><th>Touro</th><th class="n">Doses</th><th class="n">Valor</th></tr>'
            '${doses.map((x) => '<tr><td>${_esc(x.$1)}</td><td class="n">${x.$2}</td><td class="n">${x.$3 == 0 ? 'sem preço' : _reais(x.$3)}</td></tr>').join()}</table>';
    final porFornecedor = <String, double>{};
    for (final d in despesas) {
      if (d.fornecedor.isNotEmpty) porFornecedor[d.fornecedor] = (porFornecedor[d.fornecedor] ?? 0) + d.total(0);
    }
    final tabFornecedor = porFornecedor.isEmpty
        ? ''
        : '<h3>Por prestador/fornecedor</h3><table><tr><th>Prestador/fornecedor</th><th class="n">Valor</th><th class="n">%</th></tr>'
            '${(porFornecedor.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).map((e) => '<tr><td>${_esc(e.key)}</td><td class="n">${_reais(e.value)}</td><td class="n">${_pct(custo == 0 ? null : e.value / custo)}</td></tr>').join()}</table>';
    final tipos = cus.porTipo.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    secCustos = '''<h2>Custos da inseminação</h2>
<div class="cols"><div>${graficoValores([for (final e in tipos) (e.key, e.value)])}</div>
<div><table><tr><th>Fase</th><th class="n">Valor</th><th class="n">%</th></tr>$porFase
<tr><td><b>Total</b></td><td class="n"><b>${_reais(custo)}</b></td><td></td></tr>
${cus.orcado > 0 ? '<tr><td>Orçado (${cus.animaisOrcamento} animais)</td><td class="n">${_reais(cus.orcado)}</td><td class="n">${custo > cus.orcado ? '+' : ''}${_reais(custo - cus.orcado)}</td></tr>' : ''}</table></div></div>
$tabSemen
$tabFornecedor
${lista.isEmpty ? '<div class="sub">Sem despesas lançadas: o custo vem do preço das doses de sêmen e dos hormônios cadastrados nas etapas.</div>' : '<table><tr><th class="n">Data</th><th>Fase</th><th>Tipo</th><th>Descrição</th><th class="n">Qtd.</th><th class="n">Unit.</th><th class="n">Total</th></tr>$lista</table>'}''';
  }

  // Situação das vacas.
  final partes = [
    for (final s in SituacaoIatf.values)
      (_nomeSituacao[s]!, r.vacas.where((v) => v.situacao == s).length, corSituacao[s]!),
  ];
  final legenda = partes
      .where((x) => x.$2 > 0)
      .map((x) => '<div class="leg"><i style="background:${x.$3}"></i>${_esc(x.$1)} <b>${x.$2}</b>'
          ' <span>${_pct(r.vacas.isEmpty ? null : x.$2 / r.vacas.length)}</span></div>')
      .join();

  // Concepção por fator (só os que têm mais de um valor ou algum valor informado).
  final fatores = StringBuffer();
  for (final fator in fatoresRelatorio) {
    final linhas = concepcaoPorFator(fator, protocoloId: id);
    if (linhas.isEmpty || (linhas.length == 1 && linhas.first.valor == 'Não informado')) continue;
    fatores.write('<div class="fator"><h3>${_esc(fator)}</h3>${graficoTaxas(linhas, media: r.taxaPrenhez)}</div>');
  }

  // Partos previstos por mês.
  final partos = <String, int>{};
  for (final v in r.vacas.where((v) => v.situacao == SituacaoIatf.prenhe)) {
    final pp = _t(v.servico?['parto_previsto']);
    if (pp.length < 7) continue;
    partos[pp.substring(0, 7)] = (partos[pp.substring(0, 7)] ?? 0) + 1;
  }
  for (final v in r.naoImplantadas) {
    final pp = _t(v.partoPrevisto);
    if (pp.length < 7) continue;
    partos[pp.substring(0, 7)] = (partos[pp.substring(0, 7)] ?? 0) + 1;
  }
  final mesesPartos = partos.keys.toList()..sort();
  final grafPartos = mesesPartos.isEmpty
      ? ''
      : '<h2>Partos previstos por mês</h2>${r.prenhesNoD0 == 0 ? '' : '<div class="sub">Inclui as ${r.prenhesNoD0} prenhes do D0 (não implantadas).</div>'}${graficoColunas([
          for (final m in mesesPartos) ('${_meses[int.parse(m.substring(5, 7)) - 1]}/${m.substring(2, 4)}', partos[m]!),
        ])}';

  // Estação: protocolo original e ressincronizações.
  final rodadas = rodadasDoProtocolo(p);
  var estacao = '';
  if (rodadas.length > 1) {
    final res = [for (final x in rodadas) resultadoProtocolo(x)];
    final femeas = {for (final x in res) for (final v in x.vacas) _int(v.animal['id'])};
    final prenhesTotal = {
      for (final x in res) for (final v in x.vacas) if (v.situacao == SituacaoIatf.prenhe) _int(v.animal['id']),
    };
    final linhas = StringBuffer();
    for (var i = 0; i < rodadas.length; i++) {
      linhas.write('<tr><td>${i == 0 ? '1ª IATF' : '${i + 1}ª IATF (ressinc.)'} · ${_esc(rodadas[i]['nome'])}</td>'
          '<td class="n">${_br(rodadas[i]['inicio'])}</td><td class="n">${res[i].inseminadas}</td>'
          '<td class="n">${res[i].prenhes}</td><td class="n">${_pct(res[i].taxaPrenhez)}</td></tr>');
    }
    estacao = '''<h2>Estação: IATF e ressincronizações</h2>
${graficoColunas([for (var i = 0; i < res.length; i++) ('${i + 1}ª', res[i].prenhes)], cor: '#2E7D32')}
<table><tr><th>Rodada</th><th class="n">D0</th><th class="n">Inseminadas</th><th class="n">Prenhes</th><th class="n">Taxa</th></tr>$linhas
<tr><td><b>Prenhez acumulada da estação</b></td><td></td><td class="n">${femeas.length} vacas</td><td class="n"><b>${prenhesTotal.length}</b></td>
<td class="n"><b>${_pct(femeas.isEmpty ? null : prenhesTotal.length / femeas.length)}</b></td></tr></table>''';
  }

  // Etapas.
  final etapas = StringBuffer();
  for (final e in etapasDe(p)) {
    etapas.write('<tr><td>D${e['dia']}</td><td class="n">${_br(Db.dataEtapa(p['inicio'], e['dia']))}</td>'
        '<td>${_esc(e['hora'])}</td><td>${_esc(e['nome'])}</td></tr>');
  }

  // Ficha de cada vaca.
  final ordem = [SituacaoIatf.prenhe, SituacaoIatf.perda, SituacaoIatf.vazia, SituacaoIatf.aguardando,
    SituacaoIatf.semIa, SituacaoIatf.descartada];
  final vacas = [...r.vacas]..sort((a, b) {
      final c = ordem.indexOf(a.situacao).compareTo(ordem.indexOf(b.situacao));
      return c != 0 ? c : Db.compararBrinco(a.animal['brinco'], b.animal['brinco']);
    });
  final fichas = StringBuffer();
  for (final v in vacas) {
    final s = v.servico;
    fichas.write('<tr><td><b>${_esc(v.animal['brinco'])}</b></td><td>${v.situacao == SituacaoIatf.descartada ? 'Não implantada' : 'Implantada'}</td><td>${_esc(s?['categoria_ia'] ?? v.animal['categoria'])}</td>'
        '<td>${_esc(v.animal['raca'])}</td><td class="n">${s?['ecc'] is num ? _n(s!['ecc'] as num) : ''}</td>'
        '<td>${_esc(s?['touro'])}</td><td>${_esc(s?['inseminador'])}</td>'
        '<td>${_esc([_t(s?['escore_cio']).split(' ').first, _t(s?['cio'])].where((x) => x.isNotEmpty).join(' · '))}</td>'
        '<td><span class="sit" style="background:${corSituacao[v.situacao]}">${_esc(rotuloSituacao[v.situacao])}'
        '${v.confirmada ? ' ✓' : ''}</span></td>'
        '<td class="n">${s?['data_diagnostico'] == null ? '' : _br(s!['data_diagnostico'])}</td>'
        '<td class="n">${s?['parto_previsto'] == null ? '' : _br(s!['parto_previsto'])}</td>'
        '<td class="obs">${_esc(s?['obs'])}</td></tr>');
  }
  // Não implantadas: prenhes ou vazias no D0, fora das taxas.
  for (final v in r.naoImplantadas) {
    fichas.write('<tr><td><b>${_esc(v.animal['brinco'])}</b></td><td>Não implantada</td><td>${_esc(v.animal['categoria'])}</td>'
        '<td>${_esc(v.animal['raca'])}</td><td class="n"></td><td></td><td></td><td></td>'
        '<td><span class="sit" style="background:${v.prenhe ? '#66BB6A' : '#9E9E9E'}">${_esc(v.prenhe ? 'Prenhe no D0' : 'Vazia no D0')}</span></td>'
        '<td class="n">${v.prenhe ? _br(p['inicio']) : ''}</td>'
        '<td class="n">${v.partoPrevisto == null ? '' : _br(v.partoPrevisto)}</td>'
        '<td class="obs">${_esc(v.meses == null ? '' : '${_n(v.meses!)} meses no D0')}</td></tr>');
  }

  // Próximos passos.
  final passos = <String>[
    if (r.aguardando > 0) '${r.aguardando} vaca(s) aguardando diagnóstico: DG a partir de ${_br(r.dgPrevisto)}.',
    if (r.prenhes > 0 && r.vacas.any((v) => v.situacao == SituacaoIatf.prenhe && !v.confirmada))
      'Confirmar as prenhes (2º DG) a partir de ${_br(r.confirmacaoPrevista)}.',
    if (r.vazias + r.perdas > 0) '${r.vazias + r.perdas} vazia(s): ressincronizar ou mandar para o repasse com touro.',
    if (r.semIa > 0) '${r.semIa} vaca(s) no lote sem inseminação registrada.',
    if (r.vaziasNoD0 > 0) '${r.vaziasNoD0} vaca(s) vazia(s) no D0 sem implante: incluir num próximo protocolo ou no repasse.',
    if (r.prenhes > 0) 'Partos a partir de ${_br(r.partoPrevisto)}: separar o lote de maternidade.',
  ];

  String kpi(String rot, String v, [String sub = '']) =>
      '<div class="kpi"><span>${_esc(rot)}</span><b>${_esc(v)}</b>${sub.isEmpty ? '' : '<span>${_esc(sub)}</span>'}</div>';

  return '''<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
<title>Relatório da IATF · ${_esc(p['nome'])} · D0 ${_br(p['inicio'])}</title>
<style>
@page{size:A4;margin:14mm}
body{font-family:-apple-system,"Segoe UI",Roboto,Arial,sans-serif;color:#18201B;font-size:11.5px;margin:0;-webkit-print-color-adjust:exact;print-color-adjust:exact}
h1{font-size:20px;margin:0 0 2px;color:#00602A}h2{font-size:13px;margin:16px 0 6px;text-transform:uppercase;letter-spacing:.04em;color:#2F6A40;border-bottom:2px solid #E3E8DE;padding-bottom:3px}
h3{font-size:12px;margin:8px 0 2px}
.sub{color:#5A675F;margin-bottom:4px}
.kpis{display:flex;flex-wrap:wrap;gap:6px;margin-top:8px}.kpi{flex:1 1 90px;border:1px solid #CDD5C8;border-radius:6px;padding:6px 8px}
.kpi b{display:block;font-size:17px;margin-top:2px}.kpi span{color:#5A675F;font-size:10px;display:block}
.kpi.dest{background:#E8F3EA;border-color:#2E7D32}
.res{display:flex;gap:18px;align-items:center}.leg{margin:3px 0}.leg i{display:inline-block;width:10px;height:10px;border-radius:2px;margin-right:6px}
.leg span{color:#5A675F}
.fatores{display:grid;grid-template-columns:1fr 1fr;gap:4px 18px}.fator{break-inside:avoid}
table{width:100%;border-collapse:collapse;margin-top:4px}td,th{padding:3px 5px;border-bottom:1px solid #E3E8DE;text-align:left;vertical-align:top}
th{background:#EEF1EA;font-size:10px;color:#5A675F}.n{text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}
.sit{color:#fff;border-radius:3px;padding:1px 5px;font-size:10px;white-space:nowrap}.obs{font-size:10px;color:#5A675F}
ul{margin:4px 0;padding-left:18px}.rod{margin-top:16px;color:#5A675F;font-size:10px}
.quebra{break-before:page}.cols{display:flex;gap:16px;align-items:flex-start}.cols>div{flex:1}
</style></head><body>
<h1>Relatório da IATF</h1>
<div class="sub"><b>${_esc(f['nome'])}</b>${_t(f['uf']).isEmpty ? '' : ' · ${_esc(f['uf'])}'} · protocolo ${_esc(p['nome'])}${_t(p['veterinario']).isEmpty ? '' : ' · veterinário ${_esc(p['veterinario'])}'}</div>
<div class="sub">D0 ${_br(p['inicio'])} · IA ${_br(r.dataIa)} · DG ${_br(r.dgPrevisto)} · confirmação ${_br(r.confirmacaoPrevista)} · emitido em ${_br(hoje)} pelo Eito</div>
<div class="kpis">
${kpi('Vacas no D0', '${r.vacasNoD0}')}
${kpi('Implantadas', '${r.implantadas.length}', 'na IATF')}
${kpi('Não implantadas', '${r.naoImplantadasTotal}', r.naoImplantadas.isEmpty ? '' : '${r.prenhesNoD0} ${r.prenhesNoD0 == 1 ? 'prenhe' : 'prenhes'} · ${r.vaziasNoD0} ${r.vaziasNoD0 == 1 ? 'vazia' : 'vazias'}')}
${kpi('Descarte', '${r.descarteTotal}')}
${kpi('Inseminadas', '${r.inseminadas}')}
${kpi('Prenhes', '${r.prenhes}', '${r.vacas.where((v) => v.confirmada).length} confirmadas')}
${kpi('Vazias', '${r.vazias}', r.perdas > 0 ? '+ ${r.perdas} perdas' : '')}
${kpi('Aguardando DG', '${r.aguardando}')}
<div class="kpi dest"><span>Taxa de prenhez</span><b>${_pct(r.taxaPrenhez)}</b><span>prenhes ÷ diagnosticadas</span></div>
</div>
<div class="kpis">
${kpi('Perda embrionária', _pct(r.taxaPerda))}
${kpi('Custo total', custo == 0 ? '-' : _reais(custo), cus.orcado > 0 ? 'orçado ${_reais(cus.orcado)}' : '')}
${kpi('Por vaca inseminada', r.inseminadas == 0 || custo == 0 ? '-' : _reais(custo / r.inseminadas))}
${kpi('Serviço do veterinário', _reais((cus.porTipo['Serviço veterinário'] ?? 0) + (cus.porTipo['Deslocamento'] ?? 0)), 'com deslocamento')}
${kpi('Custo por prenhe', r.prenhes == 0 || custo == 0 ? '-' : _reais(custo / r.prenhes))}
</div>
<h2>Resultado</h2>
<div class="res">${graficoRosca([for (final x in partes) (x.$1, x.$2, x.$3)], _pct(r.taxaPrenhez), 'prenhez')}<div>$legenda</div></div>
${fatores.isEmpty ? '' : '<h2>Concepção por fator</h2><div class="sub">Taxa de prenhez de cada grupo (prenhes/diagnosticadas). A linha tracejada é a média do lote.</div><div class="fatores">$fatores</div>'}
$grafPartos
$estacao
$secCustos
<h2>Etapas do protocolo</h2>
<table><tr><th>Dia</th><th class="n">Data</th><th>Hora</th><th>Manejo</th></tr>$etapas</table>
${passos.isEmpty ? '' : '<h2>Próximos passos</h2><ul>${passos.map((x) => '<li>${_esc(x)}</li>').join()}</ul>'}
<h2 class="quebra">Ficha das vacas</h2>
<table><tr><th>Brinco</th><th>Serviço D0</th><th>Categoria</th><th>Raça</th><th class="n">ECC</th><th>Touro</th><th>Inseminador</th><th>Cio</th><th>Resultado</th><th class="n">DG</th><th class="n">Parto</th><th>Obs.</th></tr>$fichas</table>
<div class="rod">Relatório gerado pelo Eito a partir dos lançamentos do protocolo. Taxa de prenhez = prenhes ÷ vacas com diagnóstico (perda embrionária conta como vazia). As não implantadas ficam fora das taxas.</div>
</body></html>''';
}
