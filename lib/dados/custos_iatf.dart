// Orçamento e despesas do protocolo de IATF: materiais, hormônios, sêmen,
// serviço do veterinário por fase e deslocamento. Ficam no próprio protocolo
// (campos 'orcamento' e 'despesas') e entram nos custos do relatório.
import 'dart:convert';

import 'contatos.dart' show contatosPara;
import 'db.dart';
import 'iatf.dart';
import '../util/planilha_escrita.dart' show TabelaPlanilha;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0;
String _t(Object? v) => v == null ? '' : '$v';

const tiposDespesaIatf = ['Hormônios', 'Materiais', 'Sêmen', 'Serviço veterinário', 'Deslocamento', 'Outros'];

/// Fases para separar os custos: as etapas do protocolo, o DG e "Geral".
List<String> fasesIatf(Reg p) => [
      for (final e in etapasDe(p)) 'D${e['dia']}',
      'DG',
      'Geral',
    ];

/// Item do orçamento ou despesa: {fase, tipo, descricao, qtd, valor, por_animal, fornecedor}.
/// [porAnimal]: o valor é por vaca inseminada (a quantidade é o nº de vacas).
class ItemCustoIatf {
  ItemCustoIatf({this.fase = 'Geral', this.tipo = 'Materiais', this.descricao = '', this.qtd = 1, this.valor = 0,
      this.porAnimal = false, this.data, this.fornecedor = '', this.contatoId});
  String fase, tipo, descricao;
  /// Prestador do serviço ou fornecedor; [contatoId] liga ao Cadastro de Fornecedores.
  String fornecedor;
  int? contatoId;
  double qtd, valor;
  bool porAnimal;
  String? data;

  factory ItemCustoIatf.de(Map m) => ItemCustoIatf(
        fase: _t(m['fase']).isEmpty ? 'Geral' : _t(m['fase']),
        tipo: _t(m['tipo']).isEmpty ? 'Outros' : _t(m['tipo']),
        descricao: _t(m['descricao']),
        qtd: _d(m['qtd']),
        valor: _d(m['valor']),
        porAnimal: m['por_animal'] == true,
        data: m['data'] as String?,
        fornecedor: _t(m['fornecedor']),
        contatoId: _int(m['contato_id']),
      );

  Map<String, Object?> get mapa => {
        'fase': fase,
        'tipo': tipo,
        'descricao': descricao,
        'qtd': qtd,
        'valor': valor,
        if (porAnimal) 'por_animal': true,
        if (data != null) 'data': data,
        if (fornecedor.isNotEmpty) 'fornecedor': fornecedor,
        if (contatoId != null) 'contato_id': contatoId,
      };

  /// Cópia com outra quantidade e data (orçamento que vira despesa).
  ItemCustoIatf copia({double? qtd, String? data}) => ItemCustoIatf(
      fase: fase, tipo: tipo, descricao: descricao, qtd: qtd ?? this.qtd, valor: valor,
      data: data ?? this.data, fornecedor: fornecedor, contatoId: contatoId);

  /// Total do item; [animais] vale para os itens por animal.
  double total(int animais) => (porAnimal ? animais : qtd) * valor;
}

/// Preço médio da dose dos sêmens desta propriedade (os com estoque primeiro).
(double, String)? precoDoseMedio() {
  final semens = [
    for (final s in Db.registros('semens'))
      if (_int(s['propriedade_id']) == Db.pid && s['preco_dose'] is num && (s['preco_dose'] as num) > 0) s,
  ];
  if (semens.isEmpty) return null;
  final comEstoque = semens.where((s) => (_int(s['doses']) ?? 0) > 0).toList();
  final usar = comEstoque.isEmpty ? semens : comEstoque;
  final media = usar.fold<double>(0, (a, s) => a + _d(s['preco_dose'])) / usar.length;
  return (double.parse(media.toStringAsFixed(2)), usar.map((s) => _t(s['touro'])).where((t) => t.isNotEmpty).join(', '));
}

/// Orçamento modelo para [animais] vacas, com base no pedido de um
/// veterinário para 50 cabeças (quantidades proporcionais, arredondadas para cima).
List<ItemCustoIatf> orcamentoModelo(int animais) {
  int q(num base) => (base * animais / 50).ceil().clamp(1, 1 << 30);
  return [
    ItemCustoIatf(fase: 'D0', tipo: 'Serviço veterinário', descricao: 'Avaliação de todos os animais (ultrassom e palpação) e implante', valor: 700),
    ItemCustoIatf(fase: 'D0', tipo: 'Deslocamento', descricao: 'Deslocamento do veterinário', valor: 250),
    ItemCustoIatf(fase: 'D8', tipo: 'Serviço veterinário', descricao: 'Retirada do implante e aplicação de hormônios', valor: 300),
    ItemCustoIatf(fase: 'D8', tipo: 'Deslocamento', descricao: 'Deslocamento do veterinário', valor: 250),
    ItemCustoIatf(fase: 'D10', tipo: 'Serviço veterinário', descricao: 'Inseminação (por animal inseminado)', valor: 40, porAnimal: true),
    ItemCustoIatf(fase: 'D10', tipo: 'Deslocamento', descricao: 'Deslocamento do veterinário', valor: 250),
    ItemCustoIatf(
        fase: 'D10',
        tipo: 'Sêmen',
        descricao: precoDoseMedio() == null ? 'Dose de sêmen (por animal)' : 'Dose de sêmen (${precoDoseMedio()!.$2})',
        valor: precoDoseMedio()?.$1 ?? 0,
        porAnimal: true),
    ItemCustoIatf(fase: 'D0', tipo: 'Hormônios', descricao: 'Pacote de implante Prime monodose', qtd: q(5).toDouble()),
    ItemCustoIatf(fase: 'D0', tipo: 'Hormônios', descricao: 'RIC BE (benzoato de estradiol)', qtd: q(2).toDouble()),
    ItemCustoIatf(fase: 'D8', tipo: 'Hormônios', descricao: 'Estron (PGF)', qtd: q(2).toDouble()),
    ItemCustoIatf(fase: 'D8', tipo: 'Hormônios', descricao: 'Cipiotec (cipionato de estradiol)', qtd: q(1).toDouble()),
    ItemCustoIatf(fase: 'D8', tipo: 'Hormônios', descricao: 'Novormon 100 ml (eCG)', qtd: q(1).toDouble()),
    ItemCustoIatf(fase: 'D10', tipo: 'Materiais', descricao: 'Pacote de bainha Intragen', qtd: q(1).toDouble(), valor: 44),
    ItemCustoIatf(fase: 'Geral', tipo: 'Materiais', descricao: 'Bastão detector de cio vermelho', qtd: q(1).toDouble(), valor: 17),
    ItemCustoIatf(fase: 'Geral', tipo: 'Materiais', descricao: 'Seringa de 3 ml', qtd: q(20).toDouble(), valor: 0.45),
    ItemCustoIatf(fase: 'Geral', tipo: 'Materiais', descricao: 'Seringa de 10 ml', qtd: q(5).toDouble(), valor: 0.55),
    ItemCustoIatf(fase: 'Geral', tipo: 'Materiais', descricao: 'Caixa de agulha 40x12 (ponta rosa)', qtd: q(1).toDouble(), valor: 23),
  ];
}

/// Orçamento salvo no protocolo: (nº de animais, itens).
(int, List<ItemCustoIatf>) orcamentoDo(Reg p) {
  final o = p['orcamento'];
  if (o is! Map) return (0, const []);
  return (
    _int(o['animais']) ?? 0,
    [for (final i in (o['itens'] as List?) ?? const []) ItemCustoIatf.de(i as Map)],
  );
}

Future<void> salvarOrcamento(int protocoloId, int animais, List<ItemCustoIatf> itens) =>
    Db.atualizar('protocolos', protocoloId, {
      'orcamento': {'animais': animais, 'itens': [for (final i in itens) i.mapa]},
    });

/// Despesas lançadas no protocolo (a mais recente primeiro).
List<ItemCustoIatf> despesasDo(Reg p) =>
    [for (final i in (p['despesas'] as List?) ?? const []) ItemCustoIatf.de(i as Map)];

Future<void> salvarDespesas(int protocoloId, List<ItemCustoIatf> despesas) =>
    Db.atualizar('protocolos', protocoloId, {'despesas': [for (final d in despesas) d.mapa]});

/// Passa o orçamento para as despesas, com as vacas realmente inseminadas nos itens por animal.
Future<int> lancarOrcamento(Reg p, {required String data}) async {
  final (_, itens) = orcamentoDo(p);
  final inseminadas = resultadoProtocolo(p).inseminadas;
  final novas = [
    for (final i in itens)
      // O sêmen entra pelas doses usadas na inseminação (touro e preço de cada uma).
      if (i.valor > 0 && i.tipo != 'Sêmen')
        i.copia(qtd: i.porAnimal ? inseminadas.toDouble() : i.qtd, data: data),
  ];
  // Lançado de novo: troca as despesas que vieram do orçamento anterior em
  // vez de somar (senão os serviços entravam em dobro).
  final antes = {for (final m in (p['orcamento_lancado'] as List?) ?? const []) jsonEncode(ItemCustoIatf.de(m as Map).mapa)};
  final ficam = [for (final d in despesasDo(p)) if (!antes.remove(jsonEncode(d.mapa))) d];
  await Db.atualizar('protocolos', _int(p['id'])!, {
    'despesas': [for (final d in [...ficam, ...novas]) d.mapa],
    'orcamento_lancado': [for (final d in novas) d.mapa],
    'orcamento_lancado_em': data,
  });
  return novas.length;
}

/// Custos do protocolo para o relatório: despesas lançadas por tipo e por
/// fase, mais o sêmen das doses e os hormônios do estoque quando não há despesa
/// lançada desses tipos (para não contar duas vezes).
class CustosIatf {
  CustosIatf(this.porTipo, this.porFase, this.orcado, this.animaisOrcamento);
  final Map<String, double> porTipo;
  final Map<String, double> porFase;
  final double orcado;
  final int animaisOrcamento;
  double get total => porTipo.values.fold(0, (a, b) => a + b);
}

CustosIatf custosDoProtocolo(Reg p) {
  final r = resultadoProtocolo(p);
  final porTipo = <String, double>{};
  final porFase = <String, double>{};
  final desp = despesasDo(p);
  for (final d in desp) {
    final v = d.total(0);
    porTipo[d.tipo] = (porTipo[d.tipo] ?? 0) + v;
    porFase[d.fase] = (porFase[d.fase] ?? 0) + v;
  }
  if (!desp.any((d) => d.tipo == 'Sêmen')) {
    final semen = r.vacas.fold<double>(0, (s, v) => s + _d(v.servico?['custo_dose']));
    if (semen > 0) {
      porTipo['Sêmen'] = (porTipo['Sêmen'] ?? 0) + semen;
      final f = 'D${etapasDe(p).isEmpty ? '' : etapasDe(p).last['dia']}';
      porFase[f] = (porFase[f] ?? 0) + semen;
    }
  }
  if (!desp.any((d) => d.tipo == 'Hormônios')) {
    final (_, horm) = custoHormonal(p);
    if (horm > 0) {
      porTipo['Hormônios'] = (porTipo['Hormônios'] ?? 0) + horm;
      porFase['Geral'] = (porFase['Geral'] ?? 0) + horm;
    }
  }
  final (animais, itens) = orcamentoDo(p);
  final orcado = itens.fold<double>(0, (s, i) => s + i.total(animais));
  return CustosIatf(porTipo, porFase, orcado, animais);
}

/// Doses de sêmen usadas no protocolo, por touro: (touro, doses, valor).
List<(String, int, double)> semenUsado(Reg p) {
  final por = <String, (int, double)>{};
  for (final v in resultadoProtocolo(p).vacas) {
    final s = v.servico;
    if (s == null) continue;
    final touro = _t(s['touro']).isEmpty ? 'Sem touro informado' : _t(s['touro']);
    final atual = por[touro] ?? (0, 0.0);
    por[touro] = (atual.$1 + 1, atual.$2 + _d(s['custo_dose']));
  }
  return [for (final e in por.entries) (e.key, e.value.$1, e.value.$2)]..sort((a, b) => b.$2.compareTo(a.$2));
}

String _reais(double v) {
  final partes = v.abs().toStringAsFixed(2).split('.');
  final inteiro = partes[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${v < 0 ? '−' : ''}R\$ $inteiro,${partes[1]}';
}

String _q(double v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(2).replaceAll('.', ',');

/// Texto do orçamento para mandar pelo WhatsApp.
String textoOrcamento(Reg p) {
  final (animais, itens) = orcamentoDo(p);
  final f = Db.registro('propriedades', Db.pid);
  final b = StringBuffer()
    ..writeln('*Orçamento da IATF · ${p['nome']}*')
    ..writeln('Fazenda: ${_t(f?['nome'])} · $animais animais');
  for (final fase in fasesIatf(p)) {
    final doFase = itens.where((i) => i.fase == fase).toList();
    if (doFase.isEmpty) continue;
    final dia = fase.startsWith('D') && fase != 'DG' ? int.tryParse(fase.substring(1)) : null;
    b
      ..writeln()
      ..writeln('*$fase*${dia == null || p['inicio'] == null ? '' : ' · ${_br(Db.dataEtapa(p['inicio'], dia))}'}');
    for (final i in doFase) {
      final qtd = i.porAnimal ? '$animais animais' : _q(i.qtd);
      b.writeln('• $qtd × ${i.descricao}${i.valor > 0 ? ' · ${_reais(i.valor)} = ${_reais(i.total(animais))}' : ' · (sem preço)'}');
    }
  }
  final total = itens.fold<double>(0, (s, i) => s + i.total(animais));
  b
    ..writeln()
    ..writeln('*Total: ${_reais(total)}*${animais > 0 ? ' · ${_reais(total / animais)} por animal' : ''}');
  final semPreco = itens.where((i) => i.valor <= 0).length;
  if (semPreco > 0) b.writeln('($semPreco item(ns) ainda sem preço)');
  return b.toString().trimRight();
}

String _br(Object? iso) {
  final d = _t(iso);
  return d.length < 10 ? '-' : '${d.substring(8, 10)}/${d.substring(5, 7)}/${d.substring(0, 4)}';
}

String _esc(Object? v) =>
    _t(v).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// Orçamento em página para imprimir ou salvar em PDF.
String htmlOrcamento(Reg p, {required String hoje}) {
  final (animais, itens) = orcamentoDo(p);
  final f = Db.registro('propriedades', Db.pid) ?? {};
  final total = itens.fold<double>(0, (s, i) => s + i.total(animais));
  final linhas = StringBuffer();
  for (final fase in fasesIatf(p)) {
    final doFase = itens.where((i) => i.fase == fase).toList();
    if (doFase.isEmpty) continue;
    final dia = fase.startsWith('D') && fase != 'DG' ? int.tryParse(fase.substring(1)) : null;
    final sub = doFase.fold<double>(0, (s, i) => s + i.total(animais));
    linhas.write('<tr class="fase"><td colspan="4">${_esc(fase)}'
        '${dia == null || p['inicio'] == null ? '' : ' · ${_br(Db.dataEtapa(p['inicio'], dia))}'}</td>'
        '<td class="n">${_reais(sub)}</td></tr>');
    for (final i in doFase) {
      linhas.write('<tr><td>${_esc(i.descricao)}${i.fornecedor.isEmpty ? '' : '<br><small>${_esc(i.fornecedor)}</small>'}</td><td>${_esc(i.tipo)}</td>'
          '<td class="n">${i.porAnimal ? '$animais animais' : _q(i.qtd)}</td>'
          '<td class="n">${i.valor > 0 ? _reais(i.valor) : 'a cotar'}</td>'
          '<td class="n">${i.valor > 0 ? _reais(i.total(animais)) : '-'}</td></tr>');
    }
  }
  final porTipo = <String, double>{};
  for (final i in itens) {
    porTipo[i.tipo] = (porTipo[i.tipo] ?? 0) + i.total(animais);
  }
  final resumo = porTipo.entries
      .where((e) => e.value > 0)
      .map((e) => '<div class="kpi"><span>${_esc(e.key)}</span><b>${_reais(e.value)}</b></div>')
      .join();
  final semPreco = itens.where((i) => i.valor <= 0).length;
  return '''<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
<title>Orçamento da IATF · ${_esc(p['nome'])}</title>
<style>
@page{size:A4;margin:16mm}
body{font-family:-apple-system,"Segoe UI",Roboto,Arial,sans-serif;color:#18201B;font-size:12px;margin:0;-webkit-print-color-adjust:exact;print-color-adjust:exact}
h1{font-size:20px;margin:0 0 2px;color:#00602A}.sub{color:#5A675F;margin-bottom:4px}
.kpis{display:flex;flex-wrap:wrap;gap:6px;margin:10px 0}.kpi{flex:1 1 110px;border:1px solid #CDD5C8;border-radius:6px;padding:6px 8px}
.kpi b{display:block;font-size:15px;margin-top:2px}.kpi span{color:#5A675F;font-size:10px}.kpi.dest{background:#E8F3EA;border-color:#2E7D32}
table{width:100%;border-collapse:collapse;margin-top:6px}td,th{padding:4px 6px;border-bottom:1px solid #E3E8DE;text-align:left}
th{background:#EEF1EA;font-size:10px;color:#5A675F}.n{text-align:right;white-space:nowrap;font-variant-numeric:tabular-nums}
tr.fase td{background:#F5F8F3;font-weight:700;color:#2F6A40;padding-top:8px}
.total td{font-size:14px;font-weight:700;border-top:2px solid #2F6A40}.rod{margin-top:18px;color:#5A675F;font-size:10px}
</style></head><body>
<h1>Orçamento da IATF</h1>
<div class="sub"><b>${_esc(f['nome'])}</b>${_t(f['uf']).isEmpty ? '' : ' · ${_esc(f['uf'])}'} · protocolo ${_esc(p['nome'])}${_t(p['veterinario']).isEmpty ? '' : ' · veterinário ${_esc(p['veterinario'])}'}</div>
<div class="sub">D0 ${_br(p['inicio'])} · $animais animais · emitido em ${_br(hoje)} pelo Eito</div>
<div class="kpis"><div class="kpi dest"><span>Total</span><b>${_reais(total)}</b></div>
<div class="kpi dest"><span>Por animal</span><b>${animais > 0 ? _reais(total / animais) : '-'}</b></div>$resumo</div>
<table><tr><th>Item</th><th>Tipo</th><th class="n">Qtd.</th><th class="n">Valor unit.</th><th class="n">Total</th></tr>$linhas
<tr class="total"><td colspan="4">Total do orçamento</td><td class="n">${_reais(total)}</td></tr></table>
${semPreco > 0 ? '<div class="sub" style="margin-top:8px">$semPreco item(ns) a cotar: o total não inclui esses itens.</div>' : ''}
<div class="rod">Orçamento gerado pelo Eito. Itens "por animal" usam o número de animais do orçamento; no lançamento das despesas, vale o número de vacas inseminadas.</div>
</body></html>''';
}

// ---------- Planilha de custos ----------

String _chave(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const para = 'aaaaaeeeeiiiiooooouuuuc';
  final b = StringBuffer();
  for (final ch in s.trim().toLowerCase().split('')) {
    final i = de.indexOf(ch);
    b.write(i < 0 ? ch : para[i]);
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ');
}

const _colunasCustos = <String, List<String>>{
  'data': ['data', 'dia'],
  'fase': ['fase', 'etapa', 'manejo'],
  'tipo': ['tipo', 'categoria'],
  'descricao': ['descricao', 'item', 'produto', 'servico', 'despesa'],
  'qtd': ['qtd', 'qtd.', 'quantidade', 'qtde'],
  'valor': ['valor unit.', 'valor unitario', 'valor unit', 'preco', 'preco unitario', 'unitario', 'valor'],
  'total': ['total', 'valor total'],
  'por_animal': ['por animal', 'valor por animal'],
  'fornecedor': ['prestador/fornecedor', 'fornecedor/prestador', 'prestador / fornecedor', 'fornecedor', 'prestador',
    'fornecedor ou prestador', 'prestador de servico', 'loja', 'revenda', 'empresa'],
};

/// Acha o fornecedor no Cadastro de Fornecedores pelo nome (sem acento e sem
/// diferença de maiúsculas; também aceita nome que começa igual).
(String, int?) fornecedorDoCadastro(String nome) {
  final k = _chave(nome);
  if (k.isEmpty) return ('', null);
  final cadastro = contatosPara('Fornecedor');
  for (final exato in [true, false]) {
    for (final c in cadastro) {
      final n = _chave(_t(c['nome']));
      if (n.isEmpty) continue;
      if (exato ? n == k : (n.startsWith(k) || k.startsWith(n))) return (_t(c['nome']), _int(c['id']));
    }
  }
  return (nome.trim(), null);
}

String _tipoCusto(String s) {
  final k = _chave(s);
  if (k.startsWith('horm')) return 'Hormônios';
  if (k.startsWith('mater')) return 'Materiais';
  if (k.startsWith('seme')) return 'Sêmen';
  if (k.contains('desloc') || k.contains('frete') || k.contains('viagem')) return 'Deslocamento';
  if (k.contains('servi') || k.contains('veterin') || k.contains('mao de obra')) return 'Serviço veterinário';
  return 'Outros';
}

String _faseCusto(Reg p, String s) {
  final k = _chave(s).replaceAll(' ', '');
  final fases = fasesIatf(p);
  for (final f in fases) {
    if (_chave(f) == k) return f;
  }
  if (k.contains('iatf') || k == 'ia') return fases.length > 2 ? fases[fases.length - 3] : 'Geral';
  if (k.startsWith('dg') || k.contains('diagn')) return 'DG';
  final dia = RegExp(r'^d(\d+)').firstMatch(k);
  if (dia != null) return 'D${dia[1]}';
  return 'Geral';
}

/// Linhas da planilha de custos da IATF: itens lidos e avisos por linha.
(List<ItemCustoIatf>, List<String>) lerPlanilhaCustos(Reg p, List<List<String>> tab, {String? hoje}) {
  var h = 0;
  for (var i = 0; i < tab.length && i < 30; i++) {
    if (tab[i].any((c) => _colunasCustos['descricao']!.contains(_chave(c)))) {
      h = i;
      break;
    }
  }
  final mapa = <int, String>{};
  if (tab.isEmpty) return (const [], const ['A planilha está vazia.']);
  for (var i = 0; i < tab[h].length; i++) {
    final k = _chave(tab[h][i]);
    for (final e in _colunasCustos.entries) {
      if (e.value.contains(k) && !mapa.containsValue(e.key)) {
        mapa[i] = e.key;
        break;
      }
    }
  }
  if (!mapa.containsValue('descricao')) return (const [], const ['Não achei a coluna DESCRIÇÃO no cabeçalho.']);
  final itens = <ItemCustoIatf>[];
  final avisos = <String>[];
  for (var r = h + 1; r < tab.length; r++) {
    final cel = tab[r];
    final d = {for (final e in mapa.entries) e.value: e.key < cel.length ? cel[e.key].trim() : ''};
    final desc = d['descricao'] ?? '';
    if (desc.isEmpty || RegExp(r'^(sub)?total').hasMatch(_chave(desc))) continue;
    double? num(String? v) => (v ?? '').isEmpty ? null : double.tryParse(v!.replaceAll('R\$', '').replaceAll(' ', '').replaceAll(RegExp(r'\.(?=\d{3}(\D|$))'), '').replaceAll(',', '.'));
    final qtd = num(d['qtd']) ?? 1;
    var valor = num(d['valor']);
    final total = num(d['total']);
    if (valor == null && total != null && qtd > 0) valor = total / qtd;
    if (valor == null) avisos.add('Linha ${r + 1} (${desc.length > 30 ? desc.substring(0, 30) : desc}): sem valor, entra a cotar.');
    final porAnimal = RegExp(r'^(s|x|1)').hasMatch(_chave(d['por_animal'] ?? ''));
    var data = (d['data'] ?? '').trim();
    final m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{2,4})$').firstMatch(data);
    if (m != null) {
      final a = int.parse(m[3]!) < 100 ? 2000 + int.parse(m[3]!) : int.parse(m[3]!);
      data = '$a-${m[2]!.padLeft(2, '0')}-${m[1]!.padLeft(2, '0')}';
    } else if (!RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(data)) {
      data = '';
    }
    final (fornecedor, contatoId) = fornecedorDoCadastro(d['fornecedor'] ?? '');
    itens.add(ItemCustoIatf(
      fornecedor: fornecedor,
      contatoId: contatoId,
      fase: _faseCusto(p, d['fase'] ?? ''),
      tipo: _tipoCusto(d['tipo'] ?? desc),
      descricao: desc,
      qtd: qtd,
      valor: valor ?? 0,
      porAnimal: porAnimal,
      data: data.isEmpty ? hoje : data.substring(0, 10),
    ));
  }
  return (itens, avisos);
}

/// Despesas a partir dos itens da planilha: item por animal usa as vacas inseminadas.
List<ItemCustoIatf> comoDespesas(Reg p, List<ItemCustoIatf> itens) {
  final n = resultadoProtocolo(p).inseminadas;
  return [
    for (final i in itens)
      if (i.valor > 0)
        i.copia(qtd: i.porAnimal ? n.toDouble() : i.qtd),
  ];
}

// ---------- Orçamento e despesas em planilha ----------

/// Orçamento ou despesas do protocolo para baixar em Excel ou Calc, nas mesmas
/// colunas da planilha modelo (dá para editar e importar de volta).
TabelaPlanilha tabelaCustosIatf(Reg p, {required bool orcamento}) {
  final (animaisOrc, itensOrc) = orcamentoDo(p);
  final itens = orcamento ? itensOrc : despesasDo(p);
  final animais = orcamento ? animaisOrc : resultadoProtocolo(p).inseminadas;
  var soma = 0.0;
  final linhas = <List<Object?>>[
    for (final i in itens)
      () {
        final total = i.total(animais);
        soma += total;
        return <Object?>[
          _br(i.data), i.fase, i.tipo, i.descricao, i.fornecedor,
          i.porAnimal ? animais : i.qtd, i.valor, i.porAnimal ? 'SIM' : '', double.parse(total.toStringAsFixed(2)),
        ];
      }(),
  ];
  if (itens.isNotEmpty) linhas.add(['', '', '', 'TOTAL', '', '', '', '', double.parse(soma.toStringAsFixed(2))]);
  if (itens.isNotEmpty && animais > 0) {
    linhas.add(['', '', '', 'TOTAL POR ANIMAL ($animais)', '', '', '', '', double.parse((soma / animais).toStringAsFixed(2))]);
  }
  return TabelaPlanilha(
    aba: orcamento ? 'Orçamento' : 'Despesas',
    titulo: '${orcamento ? 'ORÇAMENTO' : 'DESPESAS'} DA IATF · ${_t(p['nome'])} · D0 ${_br(p['inicio'])}'
        '${animais > 0 ? ' · $animais animais' : ''} · EITO GESTÃO RURAL',
    cabecalho: const ['DATA', 'FASE', 'TIPO', 'DESCRIÇÃO', 'PRESTADOR/FORNECEDOR', 'QTD', 'VALOR UNIT.', 'POR ANIMAL', 'TOTAL'],
    larguras: const [11, 8, 18, 44, 24, 7, 12, 11, 12],
    linhas: linhas,
  );
}
