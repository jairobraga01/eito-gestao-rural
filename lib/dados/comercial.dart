// Venda e embarque do gado: lista de embarque no curral, escala do
// frigorífico com checklist em 3 etapas, trava de preço (a termo e B3),
// comparação de frigoríficos, simulação de propostas, lotação do caminhão,
// quebra esperada, conta da reposição, dinheiro parado, garantia de peso na
// compra, habilitações do animal, GTAs e dados para a nota.
//
// Tabelas: escalas {data, frigorifico, cabecas, lote_id, obs, checklist{}}
//          travas {tipo 'termo'|'b3', data, entrega, comprador, cabecas,
//                  arrobas, preco, contratos, obs, encerrada}
// Campos: animais.habilitacoes [..]; entradas.peso_garantido (kg/cab) e
//         preco_garantia (R$/kg); saidas.leilao, comissao_leilao_pct;
//         abates.hematomas, hematomas_kg, condenado_kg, condenado_motivo,
//         distancia_km, caminhao.
import 'db.dart';
import 'gestao.dart' show ajustesArroba;
import 'indicadores.dart' show emCarencia;
import 'manejo.dart' show valorArroba;
import 'negocio.dart' show ContaVenda, ajustesNegocio, diasNaFazenda;
import 'pnib.dart' show semNumeroParaSair;
import 'romaneio.dart' show ResultadoAbate;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _br(String iso) => iso.length < 10 ? iso : '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
String _esc(Object? v) =>
    '${v ?? ''}'.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
String _somaDias(String iso, int dias) {
  final d = DateTime.parse(iso);
  final r = DateTime(d.year, d.month, d.day + dias);
  return '${r.year}-${r.month.toString().padLeft(2, '0')}-${r.day.toString().padLeft(2, '0')}';
}

int _diasEntre(String de, String ate) {
  final a = DateTime.tryParse(de), b = DateTime.tryParse(ate);
  if (a == null || b == null) return 0;
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

// ---------- 40. Habilitações do animal ----------

const habilitacoes = ['Lista Trace', 'Novilho Precoce', 'China', 'Bopriva', 'Cota Hilton'];

Set<String> habilitacoesDo(Reg a) => {for (final h in (a['habilitacoes'] as List?) ?? const []) '$h'};

/// Liga ou desliga a habilitação [h] nos animais: os de [ids] ficam com ela,
/// os de [tirar] perdem.
Future<void> marcarHabilitacao(String h, Iterable<int> ids, {Iterable<int> tirar = const []}) async {
  final por = ids.toSet(), sem = tirar.toSet();
  for (final id in {...por, ...sem}) {
    final a = Db.registro('animais', id);
    if (a == null) continue;
    final atual = habilitacoesDo(a);
    final novo = por.contains(id) ? ({...atual, h}) : (atual..remove(h));
    if (novo.length == habilitacoesDo(a).length && novo.containsAll(habilitacoesDo(a))) continue;
    await Db.atualizar('animais', id, {'habilitacoes': [...novo]..sort()});
  }
}

// ---------- 27. Lista de embarque no curral ----------

class SituacaoEmbarque {
  SituacaoEmbarque(this.animal, this.bloqueios);
  final Reg animal;

  /// Motivos que impedem o embarque hoje (vazio = pode embarcar).
  final List<String> bloqueios;
  bool get pode => bloqueios.isEmpty;
}

/// Pode embarcar na [data]? Confere situação, carência (para abate),
/// quarentena, número oficial do PNIB e as habilitações [exigir].
SituacaoEmbarque situacaoEmbarque(Reg a, String data, {bool abate = true, Set<String> exigir = const {}}) {
  final b = <String>[];
  final id = _int(a['id'])!;
  if (a['status'] != 'Ativo') b.add('Não está no rebanho (${_t(a['status'])})');
  if (_int(a['propriedade_id']) != Db.pid) b.add('É de outra fazenda');
  if (abate) {
    for (final c in emCarencia([id], data)) {
      b.add('Carência de ${c.produto} até ${_br(_somaDias(c.libera, -1))}');
    }
  }
  final q = _dia(a['quarentena_ate']);
  if (q.length == 10 && q.compareTo(data) >= 0) b.add('Em quarentena até ${_br(q)}');
  for (final (_, motivo) in semNumeroParaSair([id], data, 'Venda')) {
    b.add('Sem número oficial do PNIB ($motivo)');
  }
  final tem = habilitacoesDo(a);
  for (final h in exigir) {
    if (!tem.contains(h)) b.add('Sem habilitação $h');
  }
  return SituacaoEmbarque(a, b);
}

/// Animal da fazenda aberta pelo brinco (ou chip/SISBOV), do jeito que o
/// bastão ou o teclado mandam.
Reg? animalPeloBrinco(String lido) {
  final k = Db.codigoBrinco(lido);
  if (k.isEmpty) return null;
  Reg? achado;
  for (final a in Db.registros('animais')) {
    if (_int(a['propriedade_id']) != Db.pid) continue;
    final chaves = {
      Db.codigoBrinco(_t(a['brinco'])),
      if (_t(a['rfid']).isNotEmpty) Db.codigoBrinco(_t(a['rfid'])),
      if (_t(a['sisbov']).isNotEmpty) Db.codigoBrinco(_t(a['sisbov'])),
    };
    if (!chaves.contains(k)) continue;
    if (a['status'] == 'Ativo') return a;
    achado ??= a;
  }
  return achado;
}

// ---------- 32 e 39. Escala do frigorífico e checklist de embarque ----------

typedef ItemChecklist = (String chave, String texto);

const checklistEmbarque = <(String etapa, List<ItemChecklist> itens)>[
  ('Véspera', [
    ('apto', 'Lote apto: sem carência, sem quarentena e com identificação'),
    ('idade', 'Idade e sexo conferidos para a GTA e a nota'),
    ('gta', 'GTA e nota fiscal emitidas'),
    ('contador', 'Contador avisado da venda'),
    ('caminhao', 'Caminhões e horário combinados'),
  ]),
  ('Dia do embarque', [
    ('jejum', 'Jejum começou no horário (anotar a hora)'),
    ('pesagem', 'Pesagem de saída feita'),
    ('compartimentos', 'Animais por compartimento conferidos'),
    ('minuta', 'Foto da minuta assinada pelo motorista'),
  ]),
  ('Dia do abate', [
    ('aparte', 'Aparte e hematomas conferidos no frigorífico'),
    ('romaneio', 'Romaneio lançado no Eito'),
  ]),
];

int get totalItensChecklist => checklistEmbarque.fold(0, (s, e) => s + e.$2.length);

Map<String, bool> checklistDe(Reg escala) => {
      for (final e in ((escala['checklist'] as Map?) ?? const {}).entries) '${e.key}': e.value == true,
    };

int feitosChecklist(Reg escala) => checklistDe(escala).values.where((v) => v).length;

List<Reg> escalas() => [
      for (final e in Db.registros('escalas'))
        if (_int(e['propriedade_id']) == Db.pid) e,
    ]..sort((a, b) => _dia(a['data']).compareTo(_dia(b['data'])));

/// Escalas de abate dos próximos [dias] dias (para separar o lote).
List<Reg> escalasProximas(String hoje, {int dias = 3}) {
  final ate = _somaDias(hoje, dias);
  return [
    for (final e in escalas())
      if (_dia(e['data']).compareTo(hoje) >= 0 && _dia(e['data']).compareTo(ate) <= 0 && e['saida_id'] == null) e,
  ];
}

Future<int> salvarEscala(Reg v, {int? id}) async {
  final d = {...v, 'propriedade_id': Db.pid};
  if (id == null) return Db.inserir('escalas', d);
  await Db.atualizar('escalas', id, d);
  return id;
}

Future<void> marcarChecklist(Reg escala, String chave, bool feito) =>
    Db.atualizar('escalas', _int(escala['id'])!, {'checklist': {...checklistDe(escala), chave: feito}});

// ---------- 29 e 30. Trava de preço: venda a termo e B3 ----------

/// Arrobas de um contrato futuro de boi gordo na B3 (BGI).
const arrobasPorContratoB3 = 330;

class ResultadoTrava {
  ResultadoTrava(this.trava, this.arrobas, this.preco, this.arrobaHoje);
  final Reg trava;
  final double arrobas, preco;
  final double? arrobaHoje;
  bool get b3 => trava['tipo'] == 'b3';

  /// Quanto a trava rende a mais (positivo) ou a menos (negativo) que vender
  /// pela arroba de hoje. Na B3, a posição vendida ganha quando a arroba cai.
  double? get ganho => arrobaHoje == null ? null : (preco - arrobaHoje!) * arrobas;
  double get valorTravado => preco * arrobas;
  int? diasParaEntrega(String hoje) {
    final e = _dia(trava['entrega']);
    return e.length == 10 ? _diasEntre(hoje, e) : null;
  }
}

ResultadoTrava resultadoTrava(Reg t, {double? arrobaHoje}) {
  final preco = _num(t['preco']) ?? 0;
  final double arrobas;
  if (t['tipo'] == 'b3') {
    arrobas = (_num(t['contratos']) ?? 0) * arrobasPorContratoB3;
  } else {
    final (rend, _) = ajustesArroba();
    final peso = _num(t['peso_medio']);
    arrobas = _num(t['arrobas']) ?? (peso == null ? 0 : (_num(t['cabecas']) ?? 0) * peso * rend / 15);
  }
  return ResultadoTrava(t, arrobas, preco, arrobaHoje ?? ajustesArroba().$2);
}

List<Reg> travas() => [
      for (final t in Db.registros('travas'))
        if (_int(t['propriedade_id']) == Db.pid) t,
    ]..sort((a, b) => _dia(a['entrega']).compareTo(_dia(b['entrega'])));

Future<int> salvarTrava(Reg v, {int? id}) async {
  final d = {...v, 'propriedade_id': Db.pid};
  if (id == null) return Db.inserir('travas', d);
  await Db.atualizar('travas', id, d);
  return id;
}

// ---------- 33, 34, 43, 47. Comparar frigoríficos ----------

class ContaFrigorifico {
  ContaFrigorifico(this.nome);
  final String nome;
  int abates = 0, cabecas = 0, hematomas = 0;
  double arrobas = 0, valor = 0, bonus = 0, descontos = 0, condenadoKg = 0, condenadoValor = 0;
  double _rendPeso = 0, _vivo = 0;
  final _prazos = <int>[];
  final _quebras = <double>[];

  double? get precoMedio => arrobas <= 0 ? null : valor / arrobas;
  double? get rendimento => _vivo <= 0 ? null : _rendPeso / _vivo;
  double? get prazoMedio => _prazos.isEmpty ? null : _prazos.reduce((a, b) => a + b) / _prazos.length;
  double? get quebraMedia => _quebras.isEmpty ? null : _quebras.reduce((a, b) => a + b) / _quebras.length;
  double get bonusPorCabeca => cabecas == 0 ? 0 : (bonus - descontos) / cabecas;
  double get hematomasPct => cabecas == 0 ? 0 : hematomas / cabecas * 100;
}

String _chaveNome(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Uma linha por frigorífico, pelos romaneios lançados: preço médio da
/// arroba, rendimento, bônus e descontos, prazo de pagamento, quebra,
/// hematomas e condenações. Melhor preço primeiro.
List<ContaFrigorifico> compararFrigorificos() {
  final contas = <String, ContaFrigorifico>{};
  for (final r in Db.registros('abates')) {
    if (_int(r['propriedade_id']) != Db.pid) continue;
    final s = Db.registro('saidas', r['saida_id']);
    final nome = _t(r['frigorifico']).trim().isNotEmpty ? _t(r['frigorifico']).trim() : _t(s?['destino']).trim();
    if (nome.isEmpty) continue;
    final c = contas.putIfAbsent(_chaveNome(nome), () => ContaFrigorifico(nome));
    final res = ResultadoAbate(r);
    c.abates++;
    c.cabecas += res.cabecas;
    if (res.valor != null && res.arrobas > 0) {
      c.arrobas += res.arrobas;
      c.valor += res.valor!;
    }
    c.bonus += _num(r['bonus']) ?? 0;
    c.descontos += _num(r['descontos']) ?? 0;
    c.hematomas += _int(r['hematomas']) ?? 0;
    final ck = _num(r['condenado_kg']) ?? 0;
    c.condenadoKg += ck;
    c.condenadoValor += ck / 15 * (_num(r['preco_arroba']) ?? 0);
    final rd = res.rendimento;
    if (rd != null && res.pesoVivo > 0) {
      c._rendPeso += rd * res.pesoVivo;
      c._vivo += res.pesoVivo;
    }
    if (s != null) {
      if (s['quebra_pct'] is num) c._quebras.add((s['quebra_pct'] as num).toDouble());
      final venc = [
        for (final p in Db.registros('contas'))
          if (p['origem'] == 'saida:${s['id']}' && _dia(p['vencimento']).length == 10) _dia(p['vencimento']),
      ];
      if (venc.isNotEmpty && _dia(s['data']).length == 10) {
        c._prazos.add(venc.map((v) => _diasEntre(_dia(s['data']), v)).reduce((a, b) => a + b) ~/ venc.length);
      } else if (_dia(s['data']).length == 10) {
        c._prazos.add(0); // à vista
      }
    }
  }
  return contas.values.toList()..sort((a, b) => (b.precoMedio ?? 0).compareTo(a.precoMedio ?? 0));
}

// ---------- 42. Quebra esperada pela distância ----------

/// Quebra de peso esperada no transporte (%), pela distância em km.
(double min, double max) quebraEsperada(double km) {
  if (km <= 100) return (2, 4);
  if (km <= 300) return (3, 6);
  return (4, 8);
}

/// "dentro", "acima" ou "abaixo" do esperado para a distância.
String comparaQuebra(double quebraPct, double km) {
  final (mi, ma) = quebraEsperada(km);
  return quebraPct > ma ? 'acima' : (quebraPct < mi ? 'abaixo' : 'dentro');
}

// ---------- 41. Lotação do caminhão ----------

typedef Veiculo = ({String nome, int boisGordos});

/// Referência de boi gordo de 500 kg por veículo (confirmar com o transportador).
const veiculos = <Veiculo>[
  (nome: 'Truck (boiadeiro)', boisGordos: 17),
  (nome: 'Carreta 1 andar', boisGordos: 24),
  (nome: 'Romeu e Julieta', boisGordos: 30),
  (nome: 'Carreta 2 andares', boisGordos: 37),
];

class Lotacao {
  Lotacao(this.veiculo, this.porViagem, this.viagens, this.frete, this.cabecas, this.arrobas);
  final Veiculo veiculo;
  final int porViagem, viagens, cabecas;
  final double frete, arrobas;
  double get fretePorCabeca => cabecas == 0 ? 0 : frete / cabecas;
  double? get fretePorArroba => arrobas <= 0 ? null : frete / arrobas;
}

/// Quantos animais de [pesoMedio] kg cabem por viagem em cada veículo, as
/// viagens para [cabecas] e o frete por cabeça e por arroba.
Lotacao lotacao(Veiculo v, {required double pesoMedio, required int cabecas, double fretePorViagem = 0, double? rendimento}) {
  final por = pesoMedio <= 0 ? v.boisGordos : (v.boisGordos * 500 / pesoMedio).floor().clamp(1, v.boisGordos * 4);
  final viagens = cabecas <= 0 ? 0 : (cabecas / por).ceil();
  final rend = rendimento ?? ajustesArroba().$1;
  return Lotacao(v, por, viagens, viagens * fretePorViagem, cabecas, cabecas * pesoMedio * rend / 15);
}

// ---------- 35. Simular propostas de venda ----------

class Proposta {
  Proposta({required this.nome, required this.modo, required this.preco, this.rendimentoPct = 52, this.frete = 0, this.outros = 0, this.prazoDias = 0});
  final String nome;

  /// 'arroba' (carcaça), 'kg' (peso vivo) ou 'cabeca'.
  final String modo;
  final double preco, rendimentoPct, frete, outros;
  final int prazoDias;

  ContaVenda conta({required int cabecas, required double pesoTotal, required double funruralPct}) => ContaVenda(
        cabecas: cabecas,
        porArroba: modo == 'arroba',
        preco: modo == 'kg' ? (cabecas == 0 ? 0 : pesoTotal / cabecas * preco) : preco,
        pesoTotal: pesoTotal,
        rendimentoPct: modo == 'arroba' ? rendimentoPct : 100,
        funruralPct: funruralPct,
        frete: frete,
        outros: outros,
      );

  /// Líquido trazido para hoje: o prazo custa a taxa do dinheiro parado.
  double liquidoHoje({required int cabecas, required double pesoTotal, required double funruralPct, double? taxaMesPct}) {
    final l = conta(cabecas: cabecas, pesoTotal: pesoTotal, funruralPct: funruralPct).liquido;
    final t = (taxaMesPct ?? taxaDinheiroParado()) / 100;
    return prazoDias <= 0 ? l : l / (1 + t * prazoDias / 30);
  }
}

// ---------- 45. Dinheiro parado no gado ----------

/// Rendimento ao mês (%) que o dinheiro teria aplicado (padrão 1%, perto do CDI).
double taxaDinheiroParado() => _num(ajustesNegocio()['taxa_mes_pct']) ?? 1.0;

/// Quanto [capital] renderia em [dias] dias aplicado a [taxaMesPct] ao mês.
double custoOportunidade(double capital, int dias, {double? taxaMesPct}) =>
    capital * (taxaMesPct ?? taxaDinheiroParado()) / 100 * dias / 30;

/// Dinheiro parado nos animais de uma venda: a compra de cada um rendendo
/// na aplicação do dia da entrada até a venda.
double oportunidadeDaVenda(Reg saida, {double? taxaMesPct}) {
  var r = 0.0;
  final data = _dia(saida['data']);
  for (final a in Db.registros('animais')) {
    if (_int(a['saida_id']) != _int(saida['id'])) continue;
    final e = Db.registro('entradas', a['entrada_id']);
    final q = _int(e?['quantidade']) ?? 0;
    final compra = e != null && e['tipo'] == 'Compra' && q > 0 ? (_num(e['valor_total']) ?? 0) / q : (_num(a['valor_entrada']) ?? 0);
    if (compra <= 0) continue;
    r += custoOportunidade(compra, diasNaFazenda(a, data), taxaMesPct: taxaMesPct);
  }
  return r;
}

// ---------- 44. Conta da reposição ----------

class CenarioReposicao {
  CenarioReposicao(this.nome, this.arroba, this.receita, this.margem, this.margemAposAplicacao);
  final String nome;
  final double arroba, receita, margem, margemAposAplicacao;
}

class ContaReposicao {
  ContaReposicao({
    required this.pesoCompra,
    required this.precoKg,
    this.freteCab = 0,
    this.comissaoPct = 0,
    this.mortalidadePct = 1,
    this.diasAdaptacao = 15,
    required this.gmd,
    required this.dias,
    this.custoDia = 0,
    this.rendimentoPct = 52,
    required this.arrobaMedia,
    this.variacaoPct = 10,
    this.taxaMesPct,
  });
  final double pesoCompra, precoKg, freteCab, comissaoPct, mortalidadePct, gmd, custoDia, rendimentoPct, arrobaMedia, variacaoPct;
  final int diasAdaptacao, dias;
  final double? taxaMesPct;

  double get compra => pesoCompra * precoKg * (1 + comissaoPct / 100) + freteCab;

  /// Custo do kg comprado, com comissão e frete.
  double get custoKg => pesoCompra <= 0 ? 0 : compra / pesoCompra;

  /// Na adaptação o animal não ganha peso.
  double get pesoVenda => pesoCompra + gmd * (dias - diasAdaptacao).clamp(0, dias);
  double get custoTotal => compra + custoDia * dias;
  double get aplicacao => custoOportunidade(compra, dias, taxaMesPct: taxaMesPct);

  /// Arroba de venda que paga tudo (com a mortalidade esperada).
  double get arrobaEmpate {
    final arrobas = pesoVenda * rendimentoPct / 100 / 15 * (1 - mortalidadePct / 100);
    return arrobas <= 0 ? 0 : custoTotal / arrobas;
  }

  List<CenarioReposicao> get cenarios => [
        for (final (n, f) in [('Ruim', -variacaoPct), ('Médio', 0.0), ('Bom', variacaoPct)])
          () {
            final arroba = arrobaMedia * (1 + f / 100);
            final receita = valorArroba(pesoVenda, rendimentoPct / 100, arroba) * (1 - mortalidadePct / 100);
            final margem = receita - custoTotal;
            return CenarioReposicao(n, arroba, receita, margem, margem - aplicacao);
          }(),
      ];
}

// ---------- 37. Compra com garantia de peso ----------

class GarantiaPeso {
  GarantiaPeso(this.cabecas, this.garantido, this.chegou, this.precoKg);
  final int cabecas;
  final double garantido, chegou;
  final double? precoKg;

  /// Diferença total em kg (negativa = chegou mais leve que o combinado).
  double get diferencaKg => (chegou - garantido) * cabecas;

  /// Valor a acertar: negativo = cobrar do vendedor; positivo = pagar a mais.
  double? get acerto => precoKg == null ? null : diferencaKg * precoKg!;
}

GarantiaPeso? garantiaDePeso(Reg entrada) {
  final g = _num(entrada['peso_garantido']);
  final q = _int(entrada['quantidade']) ?? 0;
  final p = _num(entrada['peso_total']);
  if (g == null || g <= 0 || q <= 0 || p == null || p <= 0) return null;
  var preco = _num(entrada['preco_garantia']);
  final v = _num(entrada['valor_total']);
  if (preco == null && v != null) preco = v / (g * q); // pelo valor pago sobre o peso combinado
  return GarantiaPeso(q, g, p / q, preco);
}

// ---------- 38. GTAs ----------

class GtaFeita {
  GtaFeita(this.data, this.numero, this.tipo, this.cabecas, this.saidaId, this.entradaId);
  final String data, numero, tipo;
  final int cabecas;
  final int? saidaId, entradaId;
}

/// Link oficial para entrar no SIDAGO (Agrodefesa-GO) e emitir a GTA.
const linkSidago = 'https://goias.gov.br/agrodefesa/acesso-ao-sidago/';

/// GTAs lançadas nas vendas e compras, mais nova primeiro.
List<GtaFeita> gtasDaFazenda() {
  final r = <GtaFeita>[];
  for (final s in Db.registros('saidas')) {
    if (_int(s['propriedade_id']) != Db.pid || _t(s['gta']).trim().isEmpty) continue;
    r.add(GtaFeita(_dia(s['data']), _t(s['gta']).trim(), _t(s['tipo']), _int(s['quantidade']) ?? 0, _int(s['id']), null));
  }
  for (final e in Db.registros('entradas')) {
    if (_int(e['propriedade_id']) != Db.pid || _t(e['gta']).trim().isEmpty) continue;
    r.add(GtaFeita(_dia(e['data']), _t(e['gta']).trim(), _t(e['tipo']), _int(e['quantidade']) ?? 0, null, _int(e['id'])));
  }
  return r..sort((a, b) => b.data.compareTo(a.data));
}

// ---------- 36. Dossiê para o comprador ----------

/// Página para imprimir/PDF com a origem, as vacinas e as pesagens de cada
/// animal da venda.
String htmlDossieVenda(Reg saida, {String fazenda = ''}) {
  final id = _int(saida['id']);
  final animais = [
    for (final a in Db.registros('animais'))
      if (_int(a['saida_id']) == id) a,
  ]..sort((a, b) => Db.compararBrinco(a['brinco'], b['brinco']));
  final b = StringBuffer()
    ..write('<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><title>Dossiê dos animais</title>'
        '<style>body{font-family:Arial,sans-serif;margin:24px;color:#222}h1{font-size:20px}h2{font-size:15px;margin:18px 0 4px}'
        'table{border-collapse:collapse;width:100%;font-size:12px}td,th{border:1px solid #bbb;padding:4px;text-align:left}'
        '.c{color:#555;font-size:12px}</style></head><body>')
    ..write('<h1>Dossiê dos animais · venda de ${_esc(_br(_dia(saida['data'])))}</h1>')
    ..write('<p class="c">${_esc(fazenda)}${_t(saida['destino']).isEmpty ? '' : ' · comprador: ${_esc(saida['destino'])}'}'
        '${_t(saida['gta']).isEmpty ? '' : ' · GTA ${_esc(saida['gta'])}'} · ${animais.length} cabeça(s)</p>');
  for (final a in animais) {
    final aid = _int(a['id']);
    final e = Db.registro('entradas', a['entrada_id']);
    final vac = [
      for (final s in Db.registros('sanidade'))
        if (_int(s['animal_id']) == aid) s,
    ]..sort((x, y) => _dia(x['data']).compareTo(_dia(y['data'])));
    final pes = [
      for (final p in Db.registros('pesagens'))
        if (_int(p['animal_id']) == aid && p['peso'] is num) p,
    ]..sort((x, y) => _dia(x['data']).compareTo(_dia(y['data'])));
    b.write('<h2>Brinco ${_esc(a['brinco'])}${_t(a['nome']).isEmpty ? '' : ' · ${_esc(a['nome'])}'}</h2><p class="c">');
    b.write([
      if (_t(a['sexo']).isNotEmpty) _t(a['sexo']) == 'M' ? 'Macho' : 'Fêmea',
      if (_t(a['raca']).isNotEmpty) _t(a['raca']),
      if (_dia(a['nascimento']).length == 10) 'nascido em ${_br(_dia(a['nascimento']))}',
      if (_t(a['sisbov']).isNotEmpty) 'PNIB ${_t(a['sisbov'])}',
      if (e != null) 'origem: ${_t(e['tipo'])}${_t(e['origem']).isEmpty ? '' : ' de ${_t(e['origem'])}'} em ${_br(_dia(e['data']))}'
      else if (a['origem'] == 'Compra')
        'comprado${_dia(a['data_entrada']).length == 10 ? ' em ${_br(_dia(a['data_entrada']))}' : ''}'
      else if (a['origem'] == 'Nascimento' || a['mae_id'] != null) 'nascido na fazenda',
      if (habilitacoesDo(a).isNotEmpty) 'habilitações: ${habilitacoesDo(a).join(', ')}',
    ].map(_esc).join(' · '));
    b.write('</p>');
    if (vac.isNotEmpty) {
      b.write('<table><tr><th>Data</th><th>Vacina ou remédio</th></tr>');
      for (final s in vac) {
        b.write('<tr><td>${_esc(_br(_dia(s['data'])))}</td><td>${_esc(s['produto'])}</td></tr>');
      }
      b.write('</table>');
    }
    if (pes.isNotEmpty) {
      b.write('<p class="c">Pesagens: ${pes.map((p) => '${_br(_dia(p['data']))} ${(p['peso'] as num).toStringAsFixed(0)} kg').map(_esc).join(' · ')}</p>');
    }
  }
  b.write('<p class="c">Gerado pelo Eito Gestão Rural.</p></body></html>');
  return b.toString();
}

// ---------- 46. Dados para a nota fiscal ----------

/// Texto com o que o emissor da nota (ou o contador) precisa para emitir a
/// nota do produtor da venda. O Eito ainda não emite a NF-e direto: isso
/// exige certificado digital e credenciamento na Sefaz.
String textoDadosNota(Reg saida, {String produtor = '', String fazenda = ''}) {
  final id = _int(saida['id']);
  final animais = [for (final a in Db.registros('animais')) if (_int(a['saida_id']) == id) a];
  final machos = animais.where((a) => a['sexo'] == 'M').length;
  final peso = _num(saida['peso_total']);
  final linhas = [
    'Dados para a nota fiscal da venda de gado',
    if (produtor.isNotEmpty) 'Produtor: $produtor',
    if (fazenda.isNotEmpty) 'Fazenda: $fazenda',
    'Data: ${_br(_dia(saida['data']))}',
    if (_t(saida['destino']).isNotEmpty) 'Comprador: ${_t(saida['destino'])}',
    'Cabeças: ${_int(saida['quantidade']) ?? animais.length} ($machos machos, ${animais.length - machos} fêmeas)',
    if (peso != null) 'Peso total: ${peso.toStringAsFixed(0)} kg',
    if (_num(saida['bruto']) != null) 'Valor bruto: R\$ ${_num(saida['bruto'])!.toStringAsFixed(2)}',
    if (_num(saida['funrural']) != null) 'Funrural: R\$ ${_num(saida['funrural'])!.toStringAsFixed(2)}',
    if (_num(saida['valor_total']) != null) 'Valor líquido: R\$ ${_num(saida['valor_total'])!.toStringAsFixed(2)}',
    if (_t(saida['gta']).isNotEmpty) 'GTA: ${_t(saida['gta'])}',
    if (_t(saida['finalidade']).isNotEmpty) 'Finalidade: ${_t(saida['finalidade'])}',
    if (animais.isNotEmpty) 'Brincos: ${animais.map((a) => _t(a['brinco'])).join(', ')}',
  ];
  return linhas.join('\n');
}
