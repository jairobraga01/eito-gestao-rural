// Dia a dia da fazenda (melhorias gerais de dez/2026).
//
// diario: um lançamento por linha, com o campo 'tipo':
//   caderno     {data, texto}                         + foto opcional (fotos/{id})
//   recado      {data, texto, lidos: [{uid, nome, em}]}
//   ponto       {data, pessoa, pessoa_uid, entrada 'HH:mm', saida 'HH:mm'}
//   manutencao  {data, item, piquete_id, local, descricao, prazo, feito, feito_em} + foto
//   foto_pasto  {data, piquete_id, obs}                + foto (obrigatória)
//   sal         {data, piquete_id, produto, kg}
//   conferencia {data, piquete_id, esperados, lidos, faltaram: [brincos], a_mais: [brincos]}
// seguros (financeiro): {tipo, seguradora, apolice, bem, cobertura, premio, inicio, fim, telefone, obs}
//
// Bezerro enjeitado fica no próprio animal: enjeitado, enjeitado_desde,
// criacao ('Vaca ama', 'Mamadeira', 'Balde', 'Outra'), ama_id, enjeitado_obs.
import 'balanco_rebanho.dart' show fazendaNoDia, mudancasDeFazenda;
import 'db.dart';
import 'mapa.dart' show lotacaoPiquetes, pesoPorCategoria, kgPorUa;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.replaceAll(',', '.'));
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _dois(int n) => n.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_dois(d.month)}-${_dois(d.day)}';
String _hojeIso() => _iso(DateTime.now());
int _diasEntre(String de, String ate) {
  final a = DateTime.tryParse(de), b = DateTime.tryParse(ate);
  if (a == null || b == null) return 0;
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

String _somaDias(String iso, int dias) => _iso(DateTime.parse(iso).add(Duration(days: dias)));

// ---------- Genérico do diário ----------

/// Lançamentos do diário desta fazenda, do mais novo para o mais velho.
List<Reg> doDiario(String tipo) => [
      for (final r in Db.registros('diario'))
        if (r['tipo'] == tipo && _int(r['propriedade_id']) == Db.pid) r,
    ]..sort((a, b) {
        final c = _dia(b['data']).compareTo(_dia(a['data']));
        return c != 0 ? c : (_int(b['id']) ?? 0).compareTo(_int(a['id']) ?? 0);
      });

Future<int> salvarNoDiario(String tipo, Reg v, {int? id}) async {
  final dados = {...v, 'tipo': tipo, 'propriedade_id': Db.pid};
  if (id == null) return Db.inserir('diario', dados);
  await Db.atualizar('diario', id, dados);
  return id;
}

/// Apaga o lançamento. A foto dele fica enquanto ele estiver na Lixeira.
Future<void> apagarDoDiario(Reg r) => Db.excluir('diario', _int(r['id'])!);

String nomePiquete(Object? id) => _t(Db.registro('piquetes', id)?['nome']);

List<Reg> _ativos() => [
      for (final a in Db.registros('animais'))
        if (a['status'] == 'Ativo' && _int(a['propriedade_id']) == Db.pid) a,
    ];

// ---------- 1. Fazenda de exemplo ----------

const nomeFazendaExemplo = 'Fazenda Exemplo (pode apagar)';

Reg? fazendaExemplo() {
  for (final p in Db.registros('propriedades')) {
    if (p['exemplo'] == true) return p;
  }
  return null;
}

/// Cria uma fazenda com pastos, lotes, 40 animais, pesagens, vacinas, chuva,
/// um caderno e uma venda, para testar o app sem mexer na fazenda de verdade.
/// Abre a fazenda criada. Devolve o id.
Future<int> criarFazendaExemplo({DateTime? agora}) async {
  final ja = fazendaExemplo();
  if (ja != null) {
    await Db.selecionarPropriedade(_int(ja['id'])!);
    return _int(ja['id'])!;
  }
  final hoje = agora ?? DateTime.now();
  String dia(int atras) => _iso(hoje.subtract(Duration(days: atras)));
  await Db.salvarPropriedade({
    'nome': nomeFazendaExemplo,
    'exemplo': true,
    'cidade': 'Goianésia',
    'uf': 'GO',
    'area': 150,
  });
  final pid = Db.pid;
  final piquetes = <int>[];
  for (final (nome, area, cap) in [('Pasto da Sede', 30, 1.5), ('Pasto do Córrego', 45, 1.2), ('Pasto da Baixada', 25, 1.0)]) {
    piquetes.add(await Db.inserir('piquetes',
        {'propriedade_id': pid, 'nome': nome, 'area': area, 'capacidade': cap, 'capim': 'Braquiária'}));
  }
  final loteVacas = await Db.inserir('lotes', {'propriedade_id': pid, 'nome': 'Vacas de cria', 'ativo': true});
  final loteRecria = await Db.inserir('lotes', {'propriedade_id': pid, 'nome': 'Recria', 'ativo': true});
  final ids = <int>[];
  Future<int> animal(String brinco, String sexo, String categoria, int idadeDias, int piquete, int lote, {int? mae}) async {
    final id = await Db.inserir('animais', {
      'propriedade_id': pid,
      'brinco': brinco,
      'sexo': sexo,
      'categoria': categoria,
      'raca': 'Nelore',
      'nascimento': dia(idadeDias),
      'origem': mae == null ? 'Compra' : 'Nascimento',
      if (mae != null) 'mae_id': mae,
      'status': 'Ativo',
      'piquete_id': piquete,
      'lote_id': lote,
      'exemplo': true,
    });
    ids.add(id);
    return id;
  }

  final vacas = <int>[];
  for (var i = 1; i <= 16; i++) {
    vacas.add(await animal('${100 + i}', 'F', 'Vaca', 1500 + i * 30, piquetes[0], loteVacas));
  }
  await animal('200', 'M', 'Touro', 1800, piquetes[0], loteVacas);
  for (var i = 1; i <= 10; i++) {
    await animal('${300 + i}', i.isEven ? 'F' : 'M', i.isEven ? 'Bezerra' : 'Bezerro', 120 + i * 10, piquetes[0], loteVacas,
        mae: vacas[i]);
  }
  final garrotes = <int>[];
  for (var i = 1; i <= 13; i++) {
    garrotes.add(await animal('${400 + i}', 'M', 'Garrote', 500 + i * 8, i <= 8 ? piquetes[1] : piquetes[2], loteRecria));
  }
  // Duas pesagens de cada um (90 dias de diferença).
  final pesagens = <Reg>[];
  for (final id in ids) {
    final a = Db.registro('animais', id)!;
    final base = pesoPorCategoria[a['categoria']] ?? 300;
    final ganho = a['categoria'] == 'Vaca' || a['categoria'] == 'Touro' ? 8.0 : 45.0;
    pesagens.add({'animal_id': id, 'data': dia(100), 'peso': base - ganho + (id % 7)});
    pesagens.add({'animal_id': id, 'data': dia(10), 'peso': base + (id % 7)});
  }
  await Db.lancarPesagens(pesagens);
  await Db.lancarSanidade(ids, {'data': dia(60), 'tipo': 'Vacinação', 'produto': 'Clostridiose', 'dose': '5 ml'});
  for (final (atras, mm) in [(3, 18.0), (9, 32.0), (15, 12.5), (21, 40.0)]) {
    await Db.inserir('chuvas', {'propriedade_id': pid, 'data': dia(atras), 'mm': mm});
  }
  await salvarNoDiario('caderno', {'data': dia(1), 'texto': 'Exemplo: choveu bem à tarde. A cerca do Pasto do Córrego caiu perto da porteira.'});
  await salvarNoDiario('manutencao', {
    'data': dia(1),
    'item': 'Cerca',
    'piquete_id': piquetes[1],
    'descricao': 'Exemplo: 3 lances de arame caídos perto da porteira',
    'prazo': dia(-5),
    'feito': false,
  });
  await salvarNoDiario('sal', {'data': dia(14), 'piquete_id': piquetes[1], 'produto': 'Sal mineral', 'kg': 6});
  await salvarNoDiario('sal', {'data': dia(0), 'piquete_id': piquetes[1], 'produto': 'Sal mineral', 'kg': 6});
  await Db.registrarSaida({
    'tipo': 'Venda',
    'data': dia(30),
    'destino': 'Comprador de exemplo',
    'valor_total': 3 * 3200.0,
    'finalidade': 'Recria',
  }, garrotes.take(3).toList());
  return pid;
}

/// Apaga a fazenda de exemplo (com tudo o que é dela).
Future<bool> apagarFazendaExemplo() async {
  final p = fazendaExemplo();
  if (p == null) return false;
  final id = _int(p['id'])!;
  // O que fica no diário vai junto.
  for (final r in Db.registros('diario').where((r) => _int(r['propriedade_id']) == id).toList()) {
    await Db.excluir('diario', _int(r['id'])!, lixeira: false);
  }
  await Db.excluirPropriedade(id);
  return true;
}

// ---------- 3. Conferir o rebanho no pasto ----------

class Conferencia {
  Conferencia(this.esperados, this.lidos);

  /// Animais ativos que deviam estar no pasto.
  final List<Reg> esperados;

  /// Animais lidos (brinco ou chip), na ordem da leitura.
  final List<Reg> lidos;

  Set<Object?> get _idsLidos => {for (final a in lidos) a['id']};
  Set<Object?> get _idsEsperados => {for (final a in esperados) a['id']};

  List<Reg> get faltaram => [for (final a in esperados) if (!_idsLidos.contains(a['id'])) a];
  List<Reg> get aMais => [for (final a in lidos) if (!_idsEsperados.contains(a['id'])) a];
  int get conferidos => lidos.length - aMais.length;
}

List<Reg> esperadosNoPiquete(int piqueteId) => [
      for (final a in _ativos())
        if (_int(a['piquete_id']) == piqueteId) a,
    ]..sort((a, b) => Db.compararBrinco(a['brinco'], b['brinco']));

Future<void> salvarConferencia(int piqueteId, Conferencia c, {String? data}) => salvarNoDiario('conferencia', {
      'data': data ?? _hojeIso(),
      'piquete_id': piqueteId,
      'esperados': c.esperados.length,
      'lidos': c.lidos.length,
      'faltaram': [for (final a in c.faltaram) _t(a['brinco'])],
      'a_mais': [for (final a in c.aMais) _t(a['brinco'])],
    });

// ---------- 4. Sal e proteinado por cabeça ----------

/// Produtos do cocho e a faixa comum de consumo (gramas por cabeça por dia).
/// É uma referência geral: o técnico ou a embalagem do produto mandam.
const faixasCocho = <String, (int, int)>{
  'Sal mineral': (50, 120),
  'Sal proteinado': (150, 1000),
  'Proteico-energético': (1000, 3000),
  'Ração': (1000, 6000),
};

class ConsumoCocho {
  ConsumoCocho(this.piqueteId, this.produto, this.de, this.ate, this.kg, this.cabecas);
  final int piqueteId;
  final String produto;

  /// Período entre duas reposições: o que foi posto em [de] durou até [ate].
  final String de, ate;
  final double kg;
  final int cabecas;

  int get dias => _diasEntre(de, ate);

  /// Gramas por cabeça por dia (null sem gado ou sem dias).
  double? get gramas => cabecas <= 0 || dias <= 0 ? null : kg * 1000 / cabecas / dias;

  /// 'baixo', 'alto' ou 'ok' pela faixa do produto (null sem faixa).
  String? get situacao {
    final f = faixasCocho[produto], g = gramas;
    if (f == null || g == null) return null;
    if (g < f.$1) return 'baixo';
    if (g > f.$2) return 'alto';
    return 'ok';
  }
}

/// Cabeças no pasto numa data (pelos movimentos; sem histórico, as de hoje).
int cabecasNoPiqueteEm(int piqueteId, String data) {
  var n = 0;
  // De qualquer fazenda: o transferido estava aqui antes de sair.
  for (final a in Db.registros('animais')) {
    final movs = (a['movimentos'] as List?) ?? const [];
    int? ondeEstava;
    var achou = false;
    var ultima = '';
    for (final m in movs) {
      if (m is! Map || !m.containsKey('piquete_id')) continue;
      final d = _dia(m['data']);
      if (d.compareTo(data) <= 0 && d.compareTo(ultima) >= 0) {
        ultima = d;
        ondeEstava = _int(m['piquete_id']);
        achou = true;
      }
    }
    if (!achou) {
      if (a['status'] != 'Ativo') continue;
      // Ainda não tinha nascido ou chegado.
      final chegou = _dia(Db.registro('entradas', a['entrada_id'])?['data']), nasceu = _dia(a['nascimento']);
      if (chegou.compareTo(data) > 0 || nasceu.compareTo(data) > 0) continue;
      final primeiro = movs.whereType<Map>().firstOrNull;
      if (primeiro == null) {
        ondeEstava = _int(a['piquete_id']);
      } else if (_dia(primeiro['data']) == _dia(a['criado_em'])) {
        ondeEstava = _int(primeiro['piquete_id']); // já estava lá quando foi cadastrado
      } else {
        continue; // o primeiro pasto dele foi depois
      }
    } else if (a['status'] != 'Ativo') {
      // Saiu do rebanho antes da data: não conta.
      final s = Db.registro('saidas', a['saida_id']);
      if (s != null && _dia(s['data']).compareTo(data) <= 0) continue;
    }
    if (ondeEstava == piqueteId) n++;
  }
  return n;
}

/// Consumo de cada reposição (do pasto e do produto), da mais nova para a mais velha.
List<ConsumoCocho> consumosCocho({int? piqueteId}) {
  final porChave = <(int, String), List<Reg>>{};
  for (final r in doDiario('sal')) {
    final p = _int(r['piquete_id']);
    if (p == null || (piqueteId != null && p != piqueteId)) continue;
    porChave.putIfAbsent((p, _t(r['produto'])), () => []).add(r);
  }
  final r = <ConsumoCocho>[];
  for (final e in porChave.entries) {
    // Duas reposições no mesmo dia somam.
    final porDia = <String, double>{};
    for (final x in e.value) {
      porDia[_dia(x['data'])] = (porDia[_dia(x['data'])] ?? 0) + (_num(x['kg']) ?? 0);
    }
    final dias = porDia.keys.toList()..sort();
    for (var i = 0; i + 1 < dias.length; i++) {
      r.add(ConsumoCocho(e.key.$1, e.key.$2, dias[i], dias[i + 1], porDia[dias[i]]!, cabecasNoPiqueteEm(e.key.$1, dias[i])));
    }
  }
  r.sort((a, b) => b.ate.compareTo(a.ate));
  return r;
}

/// O último consumo medido de cada pasto e produto.
List<ConsumoCocho> ultimosConsumos() {
  final vistos = <(int, String)>{};
  return [
    for (final c in consumosCocho())
      if (vistos.add((c.piqueteId, c.produto))) c,
  ];
}

// ---------- 5. Manutenção da fazenda ----------

const itensManutencao = ['Cerca', 'Bebedouro', 'Porteira', 'Curral', 'Cocho', 'Estrada', 'Ponte', 'Casa', 'Outro'];

List<Reg> manutencoes({bool? feitas}) => [
      for (final r in doDiario('manutencao'))
        if (feitas == null || (r['feito'] == true) == feitas) r,
    ]..sort((a, b) {
        // Abertas: o prazo mais perto primeiro (sem prazo no fim).
        final pa = _dia(a['prazo']), pb = _dia(b['prazo']);
        if (pa.isEmpty != pb.isEmpty) return pa.isEmpty ? 1 : -1;
        final c = pa.compareTo(pb);
        return c != 0 ? c : _dia(b['data']).compareTo(_dia(a['data']));
      });

bool manutencaoAtrasada(Reg r, String hoje) {
  final p = _dia(r['prazo']);
  return r['feito'] != true && p.length == 10 && p.compareTo(hoje) < 0;
}

Future<void> marcarManutencao(Reg r, bool feito, {String? data}) =>
    Db.atualizar('diario', _int(r['id'])!, {'feito': feito, 'feito_em': feito ? (data ?? _hojeIso()) : null});

// ---------- 6. Seguro rural ----------

const tiposSeguro = ['Gado', 'Máquinas', 'Sede e benfeitorias', 'Safra / pasto', 'Vida', 'Veículo', 'Outro'];

List<Reg> seguros() => [
      for (final s in Db.registros('seguros'))
        if (_int(s['propriedade_id']) == Db.pid) s,
    ]..sort((a, b) => _dia(a['fim']).compareTo(_dia(b['fim'])));

Future<int> salvarSeguro(Reg v, {int? id}) async {
  final dados = {...v, 'propriedade_id': Db.pid};
  if (id == null) return Db.inserir('seguros', dados);
  await Db.atualizar('seguros', id, dados);
  return id;
}

/// Dias até o seguro vencer (negativo = vencido; null sem data de fim).
int? diasParaVencer(Reg s, String hoje) {
  final f = _dia(s['fim']);
  return f.length == 10 ? _diasEntre(hoje, f) : null;
}

/// Seguros vencendo em [dias] dias ou já vencidos há até 30 dias.
List<Reg> segurosVencendo(String hoje, {int dias = 30}) => [
      for (final s in seguros())
        if (diasParaVencer(s, hoje) case final d? when d <= dias && d >= -30) s,
    ];

// ---------- 7. Fotos do pasto ----------

List<Reg> fotosDoPasto(int piqueteId) => [
      for (final r in doDiario('foto_pasto'))
        if (_int(r['piquete_id']) == piqueteId) r,
    ];

// ---------- 8. Ficha do animal pelo WhatsApp ----------

String _br(String iso) => iso.length == 10 ? '${iso.substring(8)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}' : iso;
String _kg(double v) => '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1).replaceAll('.', ',')} kg';

String _idade(String nasc, String hoje) {
  final d = _diasEntre(nasc, hoje);
  if (nasc.length != 10 || d < 0) return '';
  final meses = d ~/ 30;
  if (meses < 24) return '$meses meses';
  final anos = meses ~/ 12, resto = meses % 12;
  return resto == 0 ? '$anos anos' : '$anos anos e $resto meses';
}

/// Texto com os dados do animal, pronto para o WhatsApp do comprador ou do veterinário.
String textoFichaAnimal(Reg a, {String? hoje, String fazenda = ''}) {
  final h = hoje ?? _hojeIso();
  final id = _int(a['id']);
  final pes = [
    for (final p in Db.registros('pesagens'))
      if (_int(p['animal_id']) == id && _num(p['peso']) != null) p,
  ]..sort((x, y) => _dia(y['data']).compareTo(_dia(x['data'])));
  final vac = [
    for (final s in Db.registros('sanidade'))
      if (_int(s['animal_id']) == id) s,
  ]..sort((x, y) => _dia(y['data']).compareTo(_dia(x['data'])));
  final mae = Db.registro('animais', a['mae_id']);
  final l = <String>[
    '*Ficha do animal · brinco ${_t(a['brinco'])}*${_t(a['nome']).isEmpty ? '' : ' (${_t(a['nome'])})'}',
    if (fazenda.isNotEmpty) fazenda,
    '',
    [
      a['sexo'] == 'F' ? 'Fêmea' : (a['sexo'] == 'M' ? 'Macho' : ''),
      _t(a['categoria']),
      _t(a['raca']),
    ].where((x) => x.isNotEmpty).join(' · '),
    if (_dia(a['nascimento']).length == 10) 'Nascimento: ${_br(_dia(a['nascimento']))} (${_idade(_dia(a['nascimento']), h)})',
    if (_t(a['pelagem']).isNotEmpty) 'Pelagem: ${_t(a['pelagem'])}',
    if (_t(a['sisbov']).isNotEmpty) 'Número oficial: ${_t(a['sisbov'])}',
    if (mae != null) 'Mãe: brinco ${_t(mae['brinco'])}',
    if (_t(a['pai']).isNotEmpty) 'Pai: ${_t(a['pai'])}',
  ];
  if (pes.isNotEmpty) {
    final u = pes.first;
    l.add('');
    l.add('*Peso:* ${_kg(_num(u['peso'])!)} em ${_br(_dia(u['data']))}');
    if (pes.length >= 2) {
      final ant = pes[1];
      final dias = _diasEntre(_dia(ant['data']), _dia(u['data']));
      if (dias > 0) {
        final g = (_num(u['peso'])! - _num(ant['peso'])!) / dias;
        l.add('Ganho: ${g.toStringAsFixed(3).replaceAll('.', ',')} kg/dia');
      }
    }
    final antigas = pes.skip(1).take(3).map((p) => '${_br(_dia(p['data']))}: ${_kg(_num(p['peso'])!)}');
    if (antigas.isNotEmpty) l.add('Pesagens anteriores: ${antigas.join('; ')}');
  }
  if (vac.isNotEmpty) {
    l.add('');
    l.add('*Vacinas e remédios:*');
    for (final s in vac.take(6)) {
      l.add('• ${_br(_dia(s['data']))} · ${_t(s['produto'])}${_t(s['tipo']).isEmpty ? '' : ' (${_t(s['tipo'])})'}');
    }
  }
  if (a['status'] != 'Ativo') l.add('\nSituação: ${_t(a['status'])}');
  l.add('\nEnviado pelo Eito Gestão Rural');
  return l.join('\n');
}

// ---------- 9. Este ano x ano passado ----------

class LinhaComparacao {
  LinhaComparacao(this.rotulo, this.atual, this.anterior, {this.dinheiro = false, this.unidade = '', this.menorMelhor = false});
  final String rotulo;
  final double atual, anterior;
  final bool dinheiro;
  final String unidade;

  /// Mortes: subir é ruim.
  final bool menorMelhor;

  double? get variacao => anterior == 0 ? null : (atual - anterior) / anterior * 100;
}

/// Números do ano [ano] contra o ano anterior. No ano corrente, compara até o
/// mesmo dia do ano passado (de 1º/jan até [hoje]), para ser justo.
List<LinhaComparacao> compararAnos(int ano, {String? hoje}) {
  final h = hoje ?? _hojeIso();
  final corrente = h.startsWith('$ano');
  final ateDia = corrente ? h.substring(4) : '-12-31';
  bool noAno(Object? data, int y) {
    final d = _dia(data);
    return d.startsWith('$y-') && d.substring(4).compareTo(ateDia) <= 0;
  }

  final animais = [for (final a in Db.registros('animais')) if (_int(a['propriedade_id']) == Db.pid) a];
  final idsDaFazenda = {for (final a in animais) _int(a['id'])};
  double conta(int y, bool Function(Reg) f, Iterable<Reg> l) => l.where(f).length.toDouble();

  double nasc(int y) => conta(y, (a) => nascidoNaFazenda(a) && noAno(a['nascimento'], y), animais);
  final saidas = [for (final s in Db.registros('saidas')) if (_int(s['propriedade_id']) == Db.pid) s];
  double cabecas(int y, String tipo) => saidas
      .where((s) => s['tipo'] == tipo && noAno(s['data'], y))
      .fold(0.0, (t, s) => t + (_num(s['quantidade']) ?? 0));
  double receita(int y) =>
      saidas.where((s) => s['tipo'] == 'Venda' && noAno(s['data'], y)).fold(0.0, (t, s) => t + (_num(s['valor_total']) ?? 0));
  final entradas = [for (final e in Db.registros('entradas')) if (_int(e['propriedade_id']) == Db.pid) e];
  double compras(int y) =>
      entradas.where((e) => e['tipo'] == 'Compra' && noAno(e['data'], y)).fold(0.0, (t, e) => t + (_num(e['quantidade']) ?? 0));
  double pesoMedio(int y) {
    var soma = 0.0, n = 0;
    for (final p in Db.registros('pesagens')) {
      if (!idsDaFazenda.contains(_int(p['animal_id'])) || !noAno(p['data'], y)) continue;
      final v = _num(p['peso']);
      if (v == null) continue;
      soma += v;
      n++;
    }
    return n == 0 ? 0 : soma / n;
  }

  double chuva(int y) => Db.registros('chuvas')
      .where((c) => _int(c['propriedade_id']) == Db.pid && noAno(c['data'], y))
      .fold(0.0, (t, c) => t + (_num(c['mm']) ?? 0));
  double vacinas(int y) =>
      conta(y, (s) => idsDaFazenda.contains(_int(s['animal_id'])) && noAno(s['data'], y), Db.registros('sanidade'));

  final a = ano, b = ano - 1;
  return [
    LinhaComparacao('Nascimentos', nasc(a), nasc(b), unidade: 'cab.'),
    LinhaComparacao('Mortes', cabecas(a, 'Morte'), cabecas(b, 'Morte'), unidade: 'cab.', menorMelhor: true),
    LinhaComparacao('Vendidos', cabecas(a, 'Venda'), cabecas(b, 'Venda'), unidade: 'cab.'),
    LinhaComparacao('Dinheiro das vendas', receita(a), receita(b), dinheiro: true),
    LinhaComparacao('Comprados', compras(a), compras(b), unidade: 'cab.'),
    LinhaComparacao('Peso médio nas pesagens', pesoMedio(a), pesoMedio(b), unidade: 'kg'),
    LinhaComparacao('Chuva', chuva(a), chuva(b), unidade: 'mm'),
    LinhaComparacao('Vacinas e remédios aplicados', vacinas(a), vacinas(b), unidade: 'doses'),
  ];
}

// ---------- 10. Animais esquecidos ----------

class Esquecidos {
  Esquecidos(this.semPesar, this.semPasto, this.semVacina, this.semDados);
  final List<Reg> semPesar, semPasto, semVacina;

  /// Animal e o que falta nele (sexo, nascimento, raça, categoria).
  final List<(Reg, List<String>)> semDados;
  int get total => {for (final a in [...semPesar, ...semPasto, ...semVacina, ...semDados.map((x) => x.$1)]) a['id']}.length;
}

Esquecidos animaisEsquecidos({String? hoje, int diasSemPesar = 180, int diasSemVacina = 365}) {
  final h = hoje ?? _hojeIso();
  final ativos = _ativos()..sort((a, b) => Db.compararBrinco(a['brinco'], b['brinco']));
  final ultimaPesagem = <int?, String>{};
  for (final p in Db.registros('pesagens')) {
    final id = _int(p['animal_id']), d = _dia(p['data']);
    if (d.compareTo(ultimaPesagem[id] ?? '') > 0) ultimaPesagem[id] = d;
  }
  final ultimaVacina = <int?, String>{};
  for (final s in Db.registros('sanidade')) {
    final id = _int(s['animal_id']), d = _dia(s['data']);
    if (d.compareTo(ultimaVacina[id] ?? '') > 0) ultimaVacina[id] = d;
  }
  final temPastos = Db.registros('piquetes').any((q) => _int(q['propriedade_id']) == Db.pid);
  final limitePeso = _somaDias(h, -diasSemPesar), limiteVacina = _somaDias(h, -diasSemVacina);
  // Bezerro novo ainda não tem por que ter pesagem ou vacina.
  bool novo(Reg a, String limite) {
    final n = _dia(a['nascimento']);
    return n.length == 10 && n.compareTo(limite) > 0;
  }

  final semDados = <(Reg, List<String>)>[];
  for (final a in ativos) {
    final falta = [
      if (_t(a['sexo']).isEmpty) 'sexo',
      if (_dia(a['nascimento']).length != 10) 'nascimento',
      if (_t(a['raca']).isEmpty) 'raça',
      if (_t(a['categoria']).isEmpty) 'categoria',
    ];
    if (falta.isNotEmpty) semDados.add((a, falta));
  }
  return Esquecidos(
    [for (final a in ativos) if ((ultimaPesagem[_int(a['id'])] ?? '').compareTo(limitePeso) < 0 && !novo(a, limitePeso)) a],
    temPastos ? [for (final a in ativos) if (a['piquete_id'] == null) a] : const [],
    [for (final a in ativos) if ((ultimaVacina[_int(a['id'])] ?? '').compareTo(limiteVacina) < 0 && !novo(a, limiteVacina)) a],
    semDados,
  );
}

String? ultimaPesagemDe(Object? animalId) {
  String? u;
  for (final p in Db.registros('pesagens')) {
    if (_int(p['animal_id']) != _int(animalId)) continue;
    final d = _dia(p['data']);
    if (u == null || d.compareTo(u) > 0) u = d;
  }
  return u;
}

// ---------- 12. Ponto dos funcionários ----------

String _hora(DateTime d) => '${_dois(d.hour)}:${_dois(d.minute)}';

/// Marcação aberta (chegou e ainda não saiu) da pessoa no dia.
Reg? pontoAberto(String pessoa, String data) {
  for (final r in doDiario('ponto')) {
    if (r['pessoa'] == pessoa && _dia(r['data']) == data && _t(r['saida']).isEmpty) return r;
  }
  return null;
}

/// Turno mais longo que passa da meia-noite (minutos). Acima disso, a marcação
/// sem saída de ontem foi esquecida, não é o mesmo turno.
const _turnoDaNoite = 12 * 60;

/// Marcação aberta da pessoa agora: a de hoje ou a de ontem à noite.
Reg? pontoAbertoAgora(String pessoa, {DateTime? agora}) {
  final a = agora ?? DateTime.now();
  final hoje = pontoAberto(pessoa, _iso(a));
  if (hoje != null) return hoje;
  final ontem = pontoAberto(pessoa, _iso(DateTime(a.year, a.month, a.day - 1)));
  // Já passou da hora em que entrou ontem: são mais de 24 horas.
  if (ontem == null || _hora(a).compareTo(_t(ontem['entrada'])) >= 0) return null;
  return minutosDoPonto({...ontem, 'saida': _hora(a)}) <= _turnoDaNoite ? ontem : null;
}

/// Marca a chegada ou, se já chegou, a saída. Devolve 'entrada' ou 'saida'.
Future<String> baterPonto(String pessoa, {String? uid, DateTime? agora}) async {
  final a = agora ?? DateTime.now();
  final data = _iso(a);
  final aberto = pontoAbertoAgora(pessoa, agora: a);
  if (aberto != null) {
    await Db.atualizar('diario', _int(aberto['id'])!, {'saida': _hora(a)});
    return 'saida';
  }
  await salvarNoDiario('ponto', {'data': data, 'pessoa': pessoa, 'pessoa_uid': uid, 'entrada': _hora(a)});
  return 'entrada';
}

/// Minutos entre a entrada e a saída (0 se ainda aberto).
int minutosDoPonto(Reg r) {
  int? m(Object? h) {
    final p = _t(h).split(':');
    if (p.length != 2) return null;
    final x = int.tryParse(p[0]), y = int.tryParse(p[1]);
    return x == null || y == null ? null : x * 60 + y;
  }

  final e = m(r['entrada']), s = m(r['saida']);
  if (e == null || s == null) return 0;
  return s >= e ? s - e : s + 24 * 60 - e;
}

class ResumoPonto {
  ResumoPonto(this.pessoa);
  final String pessoa;
  final dias = <String>{};
  var minutos = 0;
  var abertos = 0;
}

/// Dias trabalhados e horas de cada pessoa no mês (aaaa-mm).
List<ResumoPonto> resumoPonto(String mes) {
  final r = <String, ResumoPonto>{};
  for (final x in doDiario('ponto')) {
    if (!_dia(x['data']).startsWith(mes)) continue;
    final p = r.putIfAbsent(_t(x['pessoa']), () => ResumoPonto(_t(x['pessoa'])));
    p.dias.add(_dia(x['data']));
    p.minutos += minutosDoPonto(x);
    if (_t(x['saida']).isEmpty) p.abertos++;
  }
  return r.values.toList()..sort((a, b) => a.pessoa.toLowerCase().compareTo(b.pessoa.toLowerCase()));
}

String horasEMinutos(int minutos) => '${minutos ~/ 60}h${_dois(minutos % 60)}';

/// Texto do mês para mandar pelo WhatsApp (ou guardar para o pagamento).
String textoPonto(String mes) {
  final l = ['*Ponto de ${mes.substring(5)}/${mes.substring(0, 4)}*', ''];
  for (final p in resumoPonto(mes)) {
    l.add('${p.pessoa}: ${p.dias.length} dia(s), ${horasEMinutos(p.minutos)}${p.abertos > 0 ? ' (${p.abertos} sem saída)' : ''}');
  }
  l.add('\nEnviado pelo Eito Gestão Rural');
  return l.join('\n');
}

// ---------- 13. Bezerro enjeitado ----------

const criacoesEnjeitado = ['Vaca ama', 'Mamadeira', 'Balde', 'Outra'];

List<Reg> enjeitados() => [
      for (final a in Db.registros('animais'))
        if (a['enjeitado'] == true && _int(a['propriedade_id']) == Db.pid) a,
    ]..sort((a, b) => _dia(b['enjeitado_desde']).compareTo(_dia(a['enjeitado_desde'])));

Future<void> marcarEnjeitado(int animalId, {required String desde, required String criacao, int? amaId, String? obs}) =>
    Db.atualizar('animais', animalId, {
      'enjeitado': true,
      'enjeitado_desde': desde,
      'criacao': criacao,
      'ama_id': criacao == 'Vaca ama' ? amaId : null,
      'enjeitado_obs': obs,
    });

Future<void> desmarcarEnjeitado(int animalId) => Db.atualizar('animais', animalId, {'enjeitado': false});

/// Peso de quando foi marcado (ou o primeiro depois), o último e o ganho por dia.
({double? inicio, double? atual, double? gmd}) pesoDoEnjeitado(Reg a) {
  final desde = _dia(a['enjeitado_desde']);
  final l = [
    for (final p in Db.registros('pesagens'))
      if (_int(p['animal_id']) == _int(a['id']) && _num(p['peso']) != null) p,
  ]..sort((x, y) => _dia(x['data']).compareTo(_dia(y['data'])));
  if (l.isEmpty) return (inicio: null, atual: null, gmd: null);
  final depois = l.where((p) => _dia(p['data']).compareTo(desde) >= 0).toList();
  final antes = l.where((p) => _dia(p['data']).compareTo(desde) < 0).toList();
  final ini = antes.isNotEmpty ? antes.last : (depois.isNotEmpty ? depois.first : null);
  final fim = l.last;
  final dias = ini == null ? 0 : _diasEntre(_dia(ini['data']), _dia(fim['data']));
  return (
    inicio: ini == null ? null : _num(ini['peso']),
    atual: _num(fim['peso']),
    gmd: dias <= 0 ? null : (_num(fim['peso'])! - _num(ini!['peso'])!) / dias,
  );
}

// ---------- 15. Quantos cabem para comprar ----------

/// Fases do gado para comprar: a média em arrobas vira peso vivo (30 kg por @).
const fasesDeCompra = [
  (nome: 'Bezerros(as)', arrobas: 7),
  (nome: 'Novilhas/ Garrotes', arrobas: 12),
  (nome: 'Vacas', arrobas: 14),
];

int pesoDaFase(int arrobas) => arrobas * 30;

class FolgaPasto {
  FolgaPasto(this.piquete, this.area, this.capacidade, this.uaAgora, this.capacidadePadrao);
  final Reg piquete;
  final double? area;
  final double capacidade;
  final double uaAgora;

  /// A capacidade não foi cadastrada no pasto: usou a que a pessoa informou.
  final bool capacidadePadrao;

  double get uaCabe => (area ?? 0) * capacidade;
  double get folgaUa => uaCabe - uaAgora;
}

/// Folga de cada pasto em UA. [capacidade]: UA/ha para os pastos sem capacidade cadastrada.
List<FolgaPasto> folgaDosPastos({double capacidade = 1.0}) {
  final r = <FolgaPasto>[];
  for (final l in lotacaoPiquetes().values) {
    final cad = l.capacidade;
    r.add(FolgaPasto(l.piquete, l.area, cad ?? capacidade, l.ua, cad == null));
  }
  r.sort((a, b) => b.folgaUa.compareTo(a.folgaUa));
  return r;
}

/// Quantas cabeças de [pesoMedio] kg cabem a mais (só nos pastos com folga e área).
int cabecasQueCabem(List<FolgaPasto> pastos, double pesoMedio) {
  return pesoMedio <= 0 ? 0 : _cabecasEm(folgaTotalUa(pastos), pesoMedio);
}

/// A sobra evita que o arredondamento da conta tire uma cabeça que cabe certinho.
int _cabecasEm(double ua, double pesoMedio) => (ua * kgPorUa / pesoMedio + 1e-6).floor();

/// UA livres somando os pastos com folga e área.
double folgaTotalUa(List<FolgaPasto> pastos) =>
    pastos.where((p) => p.area != null && p.folgaUa > 0).fold(0.0, (t, p) => t + p.folgaUa);

/// Compra com várias fases juntas (bezerros + novilhas + vacas) contra a folga dos pastos.
class CompraDeFases {
  CompraDeFases(this.cabecasPorFase, this.folgaUa);

  /// Cabeças de cada fase, na ordem de [fasesDeCompra].
  final List<int> cabecasPorFase;
  final double folgaUa;

  int get cabecas => cabecasPorFase.fold(0, (t, n) => t + n);
  double get kg => [for (final (i, n) in cabecasPorFase.indexed) n * pesoDaFase(fasesDeCompra[i].arrobas)].fold(0.0, (t, v) => t + v);
  double get ua => kg / kgPorUa;

  /// UA que ainda sobram depois da compra (negativo: passou da capacidade).
  double get sobraUa => folgaUa - ua;
  bool get cabe => sobraUa > -1e-6;

  /// Quantas cabeças a mais da fase [i] ainda cabem depois desta compra.
  int aindaCabem(int i) => sobraUa <= 0 ? 0 : _cabecasEm(sobraUa, pesoDaFase(fasesDeCompra[i].arrobas).toDouble());
}

// ---------- 18. Recado para a equipe ----------

bool recadoLido(Reg r, String uid) =>
    r['criado_por'] == uid || ((r['lidos'] as List?) ?? const []).any((x) => x is Map && x['uid'] == uid);

/// Recados dos últimos 30 dias que a pessoa ainda não marcou como lidos.
List<Reg> recadosNaoLidos(String uid, {String? hoje}) {
  final limite = _somaDias(hoje ?? _hojeIso(), -30);
  return [
    for (final r in doDiario('recado'))
      if (_dia(r['data']).compareTo(limite) >= 0 && !recadoLido(r, uid)) r,
  ];
}

Future<void> marcarRecadoLido(Reg r, String uid, String nome) =>
    Db.lista('diario', _int(r['id'])!, 'lidos', {'uid': uid, 'nome': nome, 'em': DateTime.now().toIso8601String()});

// ---------- 19. Quanto o gado vale hoje ----------

/// Peso de cada animal ativo em [data] (última pesagem até a data, ou o típico da categoria).
double _pesoEm(Reg a, String data, Map<int?, List<(String, double)>> pesagens) {
  final l = pesagens[_int(a['id'])];
  double? p;
  if (l != null) {
    for (final (d, v) in l) {
      if (d.compareTo(data) <= 0) p = v;
    }
  }
  return p ?? pesoPorCategoria[a['categoria']] ?? 300;
}

/// Estava no rebanho da fazenda na [data]?
bool _noRebanhoEm(Reg a, String data) {
  final e = Db.registro('entradas', a['entrada_id']);
  // Rebanho que já existia quando começou no app: vale desde o nascimento.
  final entrada = e == null || e['tipo'] == 'Rebanho existente' ? '' : _dia(e['data']);
  final chegou = [_dia(a['data_entrada']), entrada, _dia(a['nascimento']), _dia(a['criado_em'])].firstWhere((d) => d.length == 10, orElse: () => '');
  if (chegou.isNotEmpty && chegou.compareTo(data) > 0) return false;
  if (a['status'] == 'Ativo') return true;
  final s = Db.registro('saidas', a['saida_id']);
  return s != null && _dia(s['data']).compareTo(data) > 0;
}

class ValorRebanho {
  ValorRebanho(this.data, this.cabecas, this.kg, this.valor);
  final String data;
  final int cabecas;
  final double kg, valor;
  double get arrobas => kg / 30;
}

/// Valor do rebanho na [data]: peso vivo em arrobas (kg ÷ 30) × [precoArroba].
ValorRebanho valorDoRebanho(double precoArroba, {String? data}) {
  final d = data ?? _hojeIso();
  final pes = <int?, List<(String, double)>>{};
  for (final p in Db.registros('pesagens')) {
    final v = _num(p['peso']);
    if (v != null) pes.putIfAbsent(_int(p['animal_id']), () => []).add((_dia(p['data']), v));
  }
  for (final l in pes.values) {
    l.sort((a, b) => a.$1.compareTo(b.$1));
  }
  var n = 0;
  var kg = 0.0;
  final mudancas = mudancasDeFazenda();
  for (final a in Db.registros('animais')) {
    if (fazendaNoDia(a, mudancas[_int(a['id'])], d) != Db.pid || !_noRebanhoEm(a, d)) continue;
    n++;
    kg += _pesoEm(a, d, pes);
  }
  return ValorRebanho(d, n, kg, kg / 30 * precoArroba);
}

/// Valor no último dia de cada um dos [meses] meses (o mês atual vai até hoje),
/// sempre com o preço de hoje: mostra o quanto o rebanho cresceu em peso.
List<ValorRebanho> valorMesAMes(double precoArroba, {int meses = 12, String? hoje}) {
  final h = DateTime.parse(hoje ?? _hojeIso());
  return [
    for (var i = meses - 1; i >= 0; i--)
      valorDoRebanho(precoArroba,
          data: i == 0 ? _iso(h) : _iso(DateTime(h.year, h.month - i + 1, 1).subtract(const Duration(days: 1)))),
  ];
}

// ---------- 20. Conferir o caminhão no embarque ----------

/// Situação da contagem do embarque contra as cabeças da GTA.
String? situacaoGta(int lidos, int? naGta) {
  if (naGta == null || naGta <= 0) return null;
  if (lidos == naGta) return 'Bateu: $lidos de $naGta cabeças da GTA.';
  if (lidos < naGta) return 'Faltam ${naGta - lidos}: subiram $lidos de $naGta cabeças da GTA.';
  return 'Passou ${lidos - naGta}: subiram $lidos, mas a GTA tem $naGta cabeças.';
}
