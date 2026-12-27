// Lançamento de despesas e receitas (ideias 61 a 90): contas que se repetem,
// parcelas, pagamento parcial com juros ou desconto, rateio entre lotes e
// fazendas, atividade, casa x fazenda, categorias próprias, fornecedor
// lembrado, categoria sugerida, vencimentos, filtros, boleto, comprovante
// do Pix, orçamento, vales, cartão de crédito, transferências e saldos,
// aprovação do dono, histórico, fechamento do mês, cobrança e calendário.
import 'cadastro_participante.dart' show acharNoCadastro;
import 'db.dart';
import 'dividas.dart' show dividas, saldoDevedor, quitada, proximaParcela;
import 'financeiro.dart';
import 'funcionarios.dart' show despesaDePrestador, servicoLimpeza, vinculoPrestador;
import 'resumo_periodo.dart' show nomesMeses;
import 'gestao.dart' show categoriasCusto;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _n(Object? v) => v is num ? v.toDouble() : 0;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _sem(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ';
  const pa = 'aaaaaeeeeiiiiooooouuuucAAAAAEEEEIIIIOOOOOUUUUC';
  final b = StringBuffer();
  for (final r in s.split('')) {
    final i = de.indexOf(r);
    b.write(i < 0 ? r : pa[i]);
  }
  return b.toString().toLowerCase();
}

double _arred(double v) => (v * 100).roundToDouble() / 100;

// ---------- Ajustes das contas (config_fin/contas_ajustes) ----------

Reg ajustesContas() => Db.configFin('contas_ajustes') ?? const {};

Future<void> salvarAjustesContas(Reg v) => Db.salvarConfig('contas_ajustes', {...ajustesContas(), ...v});

List<String> _lista(Object? v) => [for (final x in (v as List?) ?? const []) '$x'];

// ---------- 74. Categorias próprias ----------

/// Categorias da Receita ou da Despesa: as do Eito, as criadas pelo produtor
/// e "Outra" sempre no fim.
List<String> categoriasDe(bool receita) {
  final base = receita ? categoriasReceita : categoriasDespesa;
  final extras = _lista(ajustesContas()[receita ? 'cat_receita' : 'cat_despesa']).where((c) => !base.contains(c));
  return [...base.take(base.length - 1), ...extras, base.last];
}

Future<void> criarCategoria(bool receita, String nome) async {
  final n = nome.trim();
  if (n.isEmpty || categoriasDe(receita).contains(n)) return;
  final k = receita ? 'cat_receita' : 'cat_despesa';
  await salvarAjustesContas({k: [..._lista(ajustesContas()[k]), n]});
}

Future<void> apagarCategoria(bool receita, String nome) async {
  final k = receita ? 'cat_receita' : 'cat_despesa';
  await salvarAjustesContas({k: _lista(ajustesContas()[k]).where((c) => c != nome).toList()});
}

/// Cor e ícone (nome) dos botões grandes do lançamento rápido.
const iconesCategoria = <String, String>{
  'Compra de gado': 'boi',
  'Ração, sal e suplemento': 'racao',
  'Medicamentos e vacinas': 'remedio',
  'Sêmen e reprodução': 'semen',
  'Mão de obra': 'pessoas',
  'Prestador de Serviço': 'prestador',
  'Combustível e manutenção': 'bomba',
  'Pastagem e adubo': 'pasto',
  'Arrendamento pago': 'casa',
  'Frete': 'frete',
  categoriaCasa: 'moradia',
  'Impostos e taxas': 'imposto',
  'Investimento (máquinas, cercas, benfeitorias)': 'trator',
  'Vale / adiantamento': 'vale',
  'Venda de gado': 'boi',
  'Venda de leite': 'leite',
  'Venda de produtos': 'loja',
  'Arrendamento recebido': 'casa',
};

// ---------- 78. Atividade ----------

/// Na do gado se escolhe o lote; as outras são setores da fazenda.
const atividadeGado = 'Gado';
const atividades = ['Geral', atividadeGado, categoriaCasa, 'Funcionários', 'Máquinas', 'Pastagem', 'Administração'];

/// As fases que existiam antes de [atividadeGado]. Entendidas aqui, sem regravar nada.
const _fasesAntigas = {'Cria', 'Recria', 'Engorda', 'Leite'};

/// A atividade guardada na conta, com o nome de hoje.
String atividadeDa(Reg conta) {
  final a = _t(conta['atividade']);
  return a.isEmpty ? 'Geral' : (_fasesAntigas.contains(a) ? atividadeGado : a);
}

/// Contas divididas no custo do gado (de um lote ou de todos).
Set<int> contasNoGado() => {for (final x in Db.registros('custos')) ?_int(x['conta_id'])};

/// Receitas e despesas pagas do ano em cada atividade (só da fazenda).
Map<String, ({double receitas, double despesas})> resultadoPorAtividade(int ano) {
  final r = <String, ({double receitas, double despesas})>{};
  final noGado = contasNoGado();
  for (final c in contas(pagas: true, ano: ano, soFazenda: true)) {
    final a = noGado.contains(_int(c['id'])) ? atividadeGado : atividadeDa(c);
    final x = r[a] ?? (receitas: 0.0, despesas: 0.0);
    r[a] = c['tipo'] == 'Receita'
        ? (receitas: x.receitas + _n(c['valor']), despesas: x.despesas)
        : (receitas: x.receitas, despesas: x.despesas + _n(c['valor']));
  }
  return r;
}

// ---------- 62 e 63. Contas que se repetem e parcelas ----------

/// Soma [n] meses à data, mantendo o dia (31 vira o último dia do mês).
String somarMeses(String iso, int n) {
  final d = DateTime.parse(iso);
  final alvo = DateTime(d.year, d.month + n, 1);
  final ultimo = DateTime(alvo.year, alvo.month + 1, 0).day;
  final dia = d.day > ultimo ? ultimo : d.day;
  return DateTime(alvo.year, alvo.month, dia).toIso8601String().substring(0, 10);
}

/// As contas de uma série: [vezes] meses seguidos. Parcelar divide o valor
/// (a última leva os centavos que sobram) e põe "(1/3)" na descrição;
/// repetir lança o mesmo valor todo mês. Só a primeira pode vir paga.
List<Reg> montarSerie(Reg base, {required int vezes, required bool parcelar}) {
  final total = _n(base['valor']);
  final serie = 's${DateTime.now().microsecondsSinceEpoch}';
  final parte = _arred(total / vezes);
  final venc = _dia(base['vencimento']);
  final desc = _t(base['descricao']).isEmpty ? _t(base['categoria']) : _t(base['descricao']);
  return [
    for (var i = 0; i < vezes; i++)
      {
        ...base,
        'serie': serie,
        if (parcelar) ...{
          'valor': i == vezes - 1 ? _arred(total - parte * (vezes - 1)) : parte,
          'descricao': '$desc (${i + 1}/$vezes)',
          'parcela': i + 1,
          'parcelas': vezes,
        } else
          'recorrente': true,
        'vencimento': somarMeses(venc, i),
        if (i > 0) ...{'pago': false, 'pago_em': null},
      },
  ];
}

Future<List<int>> lancarSerie(Reg base, {required int vezes, required bool parcelar}) async => [
      for (final v in montarSerie(base, vezes: vezes, parcelar: parcelar)) await salvarConta(registrarHistorico(null, v)),
    ];

/// Contas da mesma série que ainda não venceram (para apagar ou mudar juntas).
List<Reg> restoDaSerie(Reg c) => [
      for (final x in Db.registros('contas'))
        if (_t(c['serie']).isNotEmpty && x['serie'] == c['serie'] && x['id'] != c['id'] && x['pago'] != true &&
            _dia(x['vencimento']).compareTo(_dia(c['vencimento'])) > 0)
          x,
    ];

// ---------- 71 e 72. Juros, multa, desconto e pagamento parcial ----------

/// Dá baixa na conta pelo valor pago. Pago a mais: juros ou multa; a menos:
/// desconto ([restoAberto] false) ou pagamento parcial ([restoAberto] true,
/// o que falta vira outra conta em aberto com o mesmo vencimento).
Future<int?> pagarComAjuste(Reg c, {required double pago, required String data, bool restoAberto = false}) async {
  final previsto = _n(c['valor']);
  final id = _int(c['id'])!;
  if (restoAberto && pago < previsto) {
    final resto = _arred(previsto - pago);
    await Db.atualizar('contas', id, registrarHistorico(c, {
      'valor': _arred(pago),
      'valor_previsto': c['valor_previsto'] ?? previsto,
      'pago': true,
      'pago_em': data,
    }, acao: 'Pagamento parcial de ${_reais(pago)}'));
    final novo = {...c}..remove('id');
    final desc = _t(c['descricao']).isEmpty ? _t(c['categoria']) : _t(c['descricao']);
    final idResto = await salvarConta(registrarHistorico(null, {
      ...novo,
      'valor': resto,
      'pago': false,
      'pago_em': null,
      'descricao': desc.endsWith('(restante)') ? desc : '$desc (restante)',
      'parcial_de': id,
    }));
    await _ajustarCustos(id, previsto, pago, restoEm: idResto);
    return idResto;
  }
  final dif = _arred(pago - previsto);
  await Db.atualizar('contas', id, registrarHistorico(c, {
    'valor': _arred(pago),
    'pago': true,
    'pago_em': data,
    if (dif != 0) ...{'valor_previsto': c['valor_previsto'] ?? previsto, 'acrescimo': dif},
  }, acao: dif > 0 ? 'Pago com juros/multa de ${_reais(dif)}' : (dif < 0 ? 'Pago com desconto de ${_reais(-dif)}' : 'Pago')));
  if (dif != 0) await _ajustarCustos(id, previsto, pago);
  return null;
}

/// O custo do gado ligado à conta acompanha o valor pago. Com [restoEm], a
/// parte que ficou em aberto passa para a conta nova.
Future<void> _ajustarCustos(int contaId, double previsto, double pago, {int? restoEm}) async {
  if (previsto <= 0 || !Db.podeGravar('custos')) return;
  final ligados = [for (final c in Db.registros('custos')) if (_int(c['conta_id']) == contaId) c];
  for (final c in ligados) {
    final antes = _n(c['valor']), agora = _arred(antes * pago / previsto);
    await Db.atualizar('custos', _int(c['id'])!, {'valor': agora});
    if (restoEm != null) await Db.inserir('custos', {...c, 'valor': _arred(antes - agora), 'conta_id': restoEm}..remove('id'));
  }
}

// ---------- 65 e 77. Custo do gado e rateio ----------

String categoriaDoCusto(String categoriaConta) => switch (categoriaConta) {
      'Ração, sal e suplemento' => categoriasCusto[0],
      'Medicamentos e vacinas' || 'Sêmen e reprodução' => categoriasCusto[1],
      'Mão de obra' || 'Prestador de Serviço' || 'Vale / adiantamento' => categoriasCusto[2],
      'Pastagem e adubo' || 'Arrendamento pago' => categoriasCusto[3],
      'Combustível e manutenção' => categoriasCusto[4],
      _ => categoriasCusto[5],
    };

int _cabecasNoLote(int lote) => Db.registros('animais')
    .where((a) => _int(a['lote_id']) == lote && a['status'] == 'Ativo')
    .length;

/// Divide o valor entre os lotes pelas cabeças de cada um (igual quando
/// nenhum tem animais). A soma fecha no centavo.
Map<int, double> divisaoPorLote(double valor, List<int> lotes) {
  if (lotes.isEmpty) return {};
  final cab = {for (final l in lotes) l: _cabecasNoLote(l)};
  final total = cab.values.fold<int>(0, (s, v) => s + v);
  final r = <int, double>{};
  var soma = 0.0;
  for (final (i, l) in lotes.indexed) {
    final v = i == lotes.length - 1
        ? _arred(valor - soma)
        : _arred(total == 0 ? valor / lotes.length : valor * cab[l]! / total);
    r[l] = v;
    soma += v;
  }
  return r;
}

/// Põe a despesa no custo do gado: um custo por lote (rateado pelas cabeças),
/// ligado à conta. Assim entra no custo por animal sem lançar duas vezes
/// (o "Trazer do rebanho" pula custos que vieram de conta).
/// Com [todoGado], um custo só, sem lote, dividido por todo o rebanho da fazenda.
Future<void> ligarCustos(int contaId, Reg conta, List<int> lotes, {bool todoGado = false}) async {
  for (final c in [...Db.registros('custos')]) {
    if (_int(c['conta_id']) == contaId) await Db.excluir('custos', _int(c['id'])!);
  }
  if (_t(conta['origem']).startsWith('custo:')) return; // já nasceu de um custo
  if (conta['tipo'] == 'Receita' || (lotes.isEmpty && !todoGado)) return;
  final data = _dia(conta['pago_em']).length == 10 ? _dia(conta['pago_em']) : _dia(conta['vencimento']);
  final partes = todoGado ? <int?, double>{null: _n(conta['valor'])} : divisaoPorLote(_n(conta['valor']), lotes);
  for (final MapEntry(key: lote, value: v) in partes.entries) {
    await Db.inserir('custos', {
      'propriedade_id': conta['propriedade_id'] ?? Db.pid,
      'lote_id': lote,
      'valor': v,
      'data': data,
      'categoria': categoriaDoCusto(_t(conta['categoria'])),
      'descricao': _t(conta['descricao']).isEmpty ? _t(conta['categoria']) : _t(conta['descricao']),
      'conta_id': contaId,
    });
  }
}

/// Divide a conta entre as fazendas, pelas cabeças ativas ou pela área de
/// pasto de cada uma.
Map<int, double> divisaoPorFazenda(double valor, List<int> fazendas, {bool porArea = false}) {
  final peso = <int, double>{};
  for (final f in fazendas) {
    peso[f] = porArea
        ? _n(Db.registro('propriedades', f)?['area_pastagem'])
        : Db.registros('animais').where((a) => _int(a['propriedade_id']) == f && a['status'] == 'Ativo').length.toDouble();
  }
  final total = peso.values.fold<double>(0, (s, v) => s + v);
  final r = <int, double>{};
  var soma = 0.0;
  for (final (i, f) in fazendas.indexed) {
    final v = i == fazendas.length - 1
        ? _arred(valor - soma)
        : _arred(total == 0 ? valor / fazendas.length : valor * peso[f]! / total);
    r[f] = v;
    soma += v;
  }
  return r;
}

Future<void> ratearEntreFazendas(Reg conta, List<int> fazendas, {bool porArea = false}) async {
  final id = _int(conta['id'])!;
  final dono = _int(conta['propriedade_id']) ?? Db.pid;
  final total = _n(conta['valor']);
  // Fazenda sem gado (ou sem área) não leva parte nenhuma.
  final partes = divisaoPorFazenda(total, fazendas, porArea: porArea)..removeWhere((_, v) => v <= 0);
  if (partes.isEmpty) return;
  final grupo = 'r$id';
  final origem = _t(conta['origem']);
  final custos = [
    if (Db.podeGravar('custos'))
      for (final c in Db.registros('custos'))
        if (_int(c['conta_id']) == id || origem == 'custo:${c['id']}') c,
  ];
  // Sem a dona entre as escolhidas, a conta original muda para a primeira
  // fazenda: se ficasse inteira na dona, a despesa contaria em dobro.
  final fica = partes.containsKey(dono) ? dono : partes.keys.first;
  for (final MapEntry(key: f, value: v) in partes.entries) {
    if (f == fica) {
      await Db.atualizar('contas', id, registrarHistorico(conta, {
        'propriedade_id': f,
        'valor': v,
        'rateio': grupo,
        // A parte não volta ao valor cheio da venda ou compra.
        if (conta['auto'] == true) 'auto': false,
      }, acao: 'Rateada entre ${partes.length} fazendas (${porArea ? 'por área' : 'por cabeça'})'));
      for (final c in custos) {
        await Db.atualizar('custos', _int(c['id'])!, {
          'valor': _arred(_n(c['valor']) * v / total),
          if (f != dono) ...{'propriedade_id': f, 'lote_id': null},
        });
      }
    } else {
      final nova = {
        ...conta,
        'propriedade_id': f,
        'valor': v,
        'rateio': grupo,
        if (conta['auto'] == true) 'auto': false,
        if (origem.startsWith('custo:')) 'origem': null, // o custo é da outra parte
      }..remove('id');
      final novoId = await Db.inserir('contas', registrarHistorico(null, nova));
      if (custos.isNotEmpty) await ligarCustos(novoId, nova, const [], todoGado: true);
    }
  }
}

// ---------- 66 e 79. Fornecedor lembrado e categoria sugerida ----------

List<String> participantesConhecidos() {
  final vistos = <String, String>{};
  for (final c in Db.registros('contas')) {
    final p = _t(c['participante']).trim();
    if (p.isNotEmpty) vistos[_sem(p)] = p;
  }
  for (final c in Db.registros('contatos')) {
    final p = _t(c['nome']).trim();
    if (p.isNotEmpty) vistos.putIfAbsent(_sem(p), () => p);
  }
  for (final f in Db.registros('funcionarios')) {
    final p = _t(f['nome']).trim();
    if (p.isNotEmpty && f['ativo'] != false) vistos.putIfAbsent(_sem(p), () => p);
  }
  return vistos.values.toList()..sort();
}

/// O último lançamento com esse fornecedor ou comprador: categoria, CPF/CNPJ,
/// valor e atividade, para completar o formulário.
Reg? ultimoDo(String participante) {
  final p = _sem(participante.trim());
  if (p.isEmpty) return null;
  Reg? ultimo;
  for (final c in Db.registros('contas')) {
    if (_sem(_t(c['participante']).trim()) != p) continue;
    if (ultimo == null || _dia(c['vencimento']).compareTo(_dia(ultimo['vencimento'])) >= 0) ultimo = c;
  }
  if (ultimo != null) return ultimo;
  for (final c in Db.registros('contatos')) {
    if (_sem(_t(c['nome']).trim()) == p) return {'participante_doc': c['documento']};
  }
  return null;
}

/// A última despesa com esse fornecedor entrou no custo do gado? Null quando
/// ainda não há despesa com ele.
bool? ultimaFoiDoGado(String participante) {
  final p = _sem(participante.trim());
  if (p.isEmpty) return null;
  Reg? ultima;
  for (final c in Db.registros('contas')) {
    if (c['tipo'] == 'Receita' || _sem(_t(c['participante']).trim()) != p) continue;
    if (ultima == null || _dia(c['vencimento']).compareTo(_dia(ultima['vencimento'])) >= 0) ultima = c;
  }
  if (ultima == null) return null;
  if (_t(ultima['origem']).startsWith('custo:')) return true; // já nasceu de um custo do gado
  final id = _int(ultima['id']);
  return Db.registros('custos').any((x) => _int(x['conta_id']) == id);
}

const _palavras = <String, List<String>>{
  'Frete': ['frete', 'fretista', 'carreto'],
  'Ração, sal e suplemento': ['racao', 'sal ', 'sal mineral', 'mineral', 'suplemento', 'proteinado', 'milho', 'farelo', 'soja', 'nucleo', 'ureia'],
  'Medicamentos e vacinas': ['vacina', 'vermifugo', 'ivermectina', 'remedio', 'medicamento', 'antibiotico', 'veterin', 'carrapat', 'brucelose', 'aftosa'],
  'Sêmen e reprodução': ['semen', 'iatf', 'implante', 'protocolo', 'inseminacao', 'touro'],
  'Mão de obra': ['salario', 'diaria', 'diarista', 'vaqueiro', 'peao', 'funcionario', 'inss', 'fgts', '13o', 'ferias', 'empreita'],
  'Prestador de Serviço': ['prestador', 'prestacao de servico'],
  'Combustível e manutenção': ['diesel', 'gasolina', 'combustivel', 'oleo', 'pneu', 'oficina', 'peca', 'mecanico', 'trator', 'conserto'],
  'Pastagem e adubo': ['adubo', 'adudo', 'fertiliz', 'calcario', 'semente', 'capim', 'herbicida', 'roçada', 'rocada', 'gesso', 'npk'],
  'Arrendamento pago': ['arrendamento', 'aluguel de pasto', 'pastoreio'],
  'Impostos e taxas': ['itr', 'imposto', 'taxa', 'funrural', 'gta', 'ccir', 'car ', 'tarifa', 'iof'],
  'Investimento (máquinas, cercas, benfeitorias)': ['cerca', 'arame', 'mourao', 'curral', 'bebedouro', 'cocho', 'maquina', 'balanca', 'galpao'],
  'Venda de gado': ['venda de gado', 'boi', 'novilha', 'bezerro', 'garrote', 'vaca', 'frigorifico'],
  'Venda de leite': ['leite', 'laticinio', 'cooperativa'],
  'Arrendamento recebido': ['arrendamento'],
};

/// O que se paga na casa da fazenda: um toque preenche a descrição.
const itensDaCasa = ['Energia', 'Internet', 'Água', 'Gás de cozinha', 'Telefone', servicoLimpeza, 'Conserto da casa'];

final _casa = RegExp(r'\b(?:contas? (?:da )?casa|energia|luz|internet|wi-?fi|telefone|conta de agua|gas|botijao|'
    r'(?:conserto|reforma|material de limpeza) (?:da|na|para a) casa)\b');
final _limpeza = RegExp(r'\bfaxin|\blimpeza (?:da|de|na) casa\b|\bdiarista (?:da casa|de limpeza)\b(?! d)|\bempregada domestica\b');
// Energia da cerca, do curral ou do poço é da lida, não da casa.
final _daLida = RegExp(r'\b(?:cercas?|curral|poco|pivo|bomba|irrigacao|ordenha|cocho|galpao|fretes?)\b');

/// A descrição fala da limpeza da casa.
bool textoDeLimpeza(String texto) => _limpeza.hasMatch(_sem(texto));

/// A descrição é de uma conta da casa da fazenda.
bool textoDeCasa(String texto) {
  final t = _sem(texto).trim();
  return _limpeza.hasMatch(t) || t == 'agua' || _casa.hasMatch(t) && !_daLida.hasMatch(t);
}

/// Categoria provável pelo texto: primeiro o que o produtor já lançou com
/// essa palavra ou esse fornecedor, depois palavras conhecidas.
String? categoriaSugerida(String texto, {required bool receita, String participante = ''}) {
  final c = _categoriaSugerida(texto, receita: receita, participante: participante);
  return c == null ? null : categoriaDoParticipante(c, participante);
}

/// O que estava em Mão de obra passa a Prestador de Serviço quando é ele quem recebe.
String categoriaDoParticipante(String categoria, String participante) =>
    categoria == 'Mão de obra' && despesaDePrestador({'participante': participante, 'propriedade_id': Db.pid})
        ? vinculoPrestador
        : categoria;

String? _categoriaSugerida(String texto, {required bool receita, required String participante}) {
  final cats = categoriasDe(receita);
  final ult = ultimoDo(participante);
  // "Outra" não diz nada: segue procurando.
  if (ult != null && ult['categoria'] != cats.last && cats.contains(ult['categoria'])) return _t(ult['categoria']);
  final t = ' ${_sem(texto)} ';
  if (t.trim().isEmpty) return null;
  // Histórico: a primeira palavra de 4+ letras igual na descrição.
  final palavras = t.split(RegExp(r'[^a-z0-9]+')).where((w) => w.length >= 4).toSet();
  final conta = <String, int>{};
  for (final c in Db.registros('contas')) {
    if ((c['tipo'] == 'Receita') != receita || c['categoria'] == cats.last || !cats.contains(c['categoria'])) continue;
    final d = _sem('${c['descricao'] ?? ''} ${c['participante'] ?? ''}');
    if (palavras.any((w) => d.contains(w))) conta[_t(c['categoria'])] = (conta[_t(c['categoria'])] ?? 0) + 1;
  }
  if (conta.isNotEmpty) return (conta.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
  if (!receita && textoDeCasa(texto)) return categoriaCasa;
  for (final MapEntry(key: cat, value: ps) in _palavras.entries) {
    if (cats.contains(cat) && ps.any((p) => t.contains(p))) return cat;
  }
  return null;
}

// ---------- 68. Vencimentos ----------

class Vencimentos {
  final atrasadas = <Reg>[], hoje = <Reg>[], amanha = <Reg>[];
  int get total => atrasadas.length + hoje.length + amanha.length;
}

Vencimentos vencimentos(String hoje) {
  final r = Vencimentos();
  final amanha = DateTime.parse(hoje).add(const Duration(days: 1)).toIso8601String().substring(0, 10);
  for (final c in contas(pagas: false)) {
    final v = _dia(c['vencimento']);
    if (v.compareTo(hoje) < 0) {
      r.atrasadas.add(c);
    } else if (v == hoje) {
      r.hoje.add(c);
    } else if (v == amanha) {
      r.amanha.add(c);
    }
  }
  return r;
}

// ---------- 70. Busca e filtros ----------

List<Reg> filtrarContas(Iterable<Reg> lista, {String texto = '', String? categoria, String? de, String? ate, String? atividade, bool? pessoal}) {
  final t = _sem(texto.trim());
  return [
    for (final c in lista)
      if ((t.isEmpty ||
              _sem('${c['descricao'] ?? ''} ${c['participante'] ?? ''} ${c['categoria'] ?? ''} ${c['num_doc'] ?? ''}')
                  .contains(t) ||
              _t(c['valor']).contains(t)) &&
          (categoria == null || c['categoria'] == categoria) &&
          (atividade == null || atividadeDa(c) == atividade) &&
          (pessoal == null || (c['pessoal'] == true) == pessoal) &&
          (de == null || _dataDa(c).compareTo(de) >= 0) &&
          (ate == null || _dataDa(c).compareTo(ate) <= 0))
        c,
  ];
}

String _dataDa(Reg c) => c['pago'] == true ? _dia(c['pago_em']) : _dia(c['vencimento']);

double somaContas(Iterable<Reg> l) => l.fold(0.0, (s, c) => s + (c['tipo'] == 'Receita' ? 1 : -1) * _n(c['valor']));

// ---------- 75. Boleto ----------

class Boleto {
  Boleto(this.codigo, this.valor, this.vencimento);
  final String codigo;
  final double? valor;
  final String? vencimento;
}

/// Data do fator de vencimento: a contagem recomeçou em 22/02/2025 (fator
/// 1000); antes valia 07/10/1997 + fator. Escolhe a data mais perto de [hoje].
String? dataDoFator(int fator, {DateTime? hoje}) {
  if (fator == 0) return null;
  final h = hoje ?? DateTime.now();
  final velho = DateTime.utc(1997, 10, 7).add(Duration(days: fator));
  final novo = DateTime.utc(2025, 2, 22).add(Duration(days: fator - 1000));
  final d = (velho.difference(h).inDays.abs() < novo.difference(h).inDays.abs()) ? velho : novo;
  return d.toIso8601String().substring(0, 10);
}

/// Lê a linha digitável (47 números) ou o código de barras (44) do boleto
/// bancário; contas de consumo (48, começam com 8) só têm o valor.
Boleto? lerBoleto(String texto, {DateTime? hoje}) {
  final d = texto.replaceAll(RegExp(r'\D'), '');
  if (d.length == 47) {
    final fator = int.parse(d.substring(33, 37));
    final valor = int.parse(d.substring(37, 47)) / 100;
    return Boleto(d, valor > 0 ? valor : null, dataDoFator(fator, hoje: hoje));
  }
  if (d.length == 44 && !d.startsWith('8')) {
    final fator = int.parse(d.substring(5, 9));
    final valor = int.parse(d.substring(9, 19)) / 100;
    return Boleto(d, valor > 0 ? valor : null, dataDoFator(fator, hoje: hoje));
  }
  if ((d.length == 48 || d.length == 44) && d.startsWith('8')) {
    // Arrecadação: sem os dígitos verificadores de cada bloco na linha de 48.
    final barras = d.length == 48 ? [for (var i = 0; i < 4; i++) d.substring(i * 12, i * 12 + 11)].join() : d;
    final valor = int.parse(barras.substring(4, 15)) / 100;
    return Boleto(d, valor > 0 ? valor : null, null);
  }
  return null;
}

// ---------- 76. Comprovante do Pix ----------

class Comprovante {
  Comprovante(this.valor, this.data, this.nome);
  final double? valor;
  final String? data, nome;
}

double? _valorBr(String s) => double.tryParse(s.replaceAll('.', '').replaceAll(',', '.'));

/// Valor, data e nome de quem recebeu, do texto do comprovante (PDF ou foto).
Comprovante lerComprovante(String texto) {
  final t = texto.replaceAll('\r', '');
  final valor = RegExp(r'R\$\s*([\d.]+,\d{2})').firstMatch(t)?.group(1);
  final data = RegExp(r'(\d{2})/(\d{2})/(\d{4})').firstMatch(t);
  String? nome;
  final linhas = t.split('\n').map((l) => l.trim()).toList();
  for (var i = 0; i < linhas.length; i++) {
    final l = _sem(linhas[i]);
    if (RegExp(r'^(para|destino|recebedor|favorecido|quem recebeu|destinatario)\b').hasMatch(l)) {
      final resto = linhas[i].replaceFirst(RegExp(r'^[^:]*:?\s*', caseSensitive: false), '').trim();
      final candidato = resto.length > 2 && !RegExp(r'^(para|destino|recebedor|favorecido)', caseSensitive: false).hasMatch(resto)
          ? resto
          : (i + 1 < linhas.length ? linhas[i + 1] : '');
      if (candidato.isNotEmpty) {
        nome = candidato.replaceFirst(RegExp(r'^nome:?\s*', caseSensitive: false), '').trim();
        break;
      }
    }
  }
  return Comprovante(valor == null ? null : _valorBr(valor),
      data == null ? null : '${data.group(3)}-${data.group(2)}-${data.group(1)}', nome);
}

/// A conta em aberto que o comprovante paga: mesmo valor; desempata pelo nome
/// e pelo vencimento mais perto.
Reg? contaDoComprovante(Comprovante c) {
  if (c.valor == null) return null;
  var cands = [for (final x in contas(pagas: false)) if ((_n(x['valor']) - c.valor!).abs() < 0.01) x];
  if (cands.isEmpty) return null;
  if (c.nome != null) {
    final n = _sem(c.nome!);
    final porNome = cands.where((x) {
      final p = _sem(_t(x['participante']));
      return p.isNotEmpty && (n.contains(p) || p.contains(n.split(' ').first));
    }).toList();
    if (porNome.isNotEmpty) cands = porNome;
  }
  // Sem data no comprovante, a que vence primeiro.
  final d = DateTime.tryParse(c.data ?? '');
  int longe(Reg x) {
    final v = DateTime.tryParse(_dia(x['vencimento']));
    return d == null || v == null ? 1 << 30 : v.difference(d).inDays.abs();
  }

  cands.sort((a, b) {
    final r = longe(a).compareTo(longe(b));
    return r != 0 ? r : _dia(a['vencimento']).compareTo(_dia(b['vencimento']));
  });
  return cands.first;
}

// ---------- 80. Orçamento do mês ----------

Map<String, double> orcamento() => {
      for (final MapEntry(:key, :value) in ((ajustesContas()['orcamento'] as Map?) ?? const {}).entries)
        if (value is num && value > 0) '$key': value.toDouble(),
    };

Future<void> salvarOrcamento(Map<String, double> o) => salvarAjustesContas({'orcamento': o});

class LinhaOrcamento {
  LinhaOrcamento(this.categoria, this.limite, this.gasto);
  final String categoria;
  final double limite, gasto;
  double get pct => limite <= 0 ? 0 : gasto / limite * 100;
  bool get passou => gasto > limite;
}

/// Gasto de cada categoria com orçamento no mês ('AAAA-MM'): pagas no mês e
/// em aberto que vencem nele.
List<LinhaOrcamento> orcamentoDoMes(String mes) {
  final o = orcamento();
  final gasto = <String, double>{};
  for (final c in contas(receita: false)) {
    if (c['pessoal'] == true || !_dataDa(c).startsWith(mes)) continue;
    gasto[_t(c['categoria'])] = (gasto[_t(c['categoria'])] ?? 0) + _n(c['valor']);
  }
  return [for (final MapEntry(:key, :value) in o.entries) LinhaOrcamento(key, value, gasto[key] ?? 0)]
    ..sort((a, b) => b.pct.compareTo(a.pct));
}

// ---------- 81. Vale do funcionário ----------

List<Reg> valesAbertos(String participante) {
  final p = _sem(participante.trim());
  if (p.isEmpty) return const [];
  return [
    for (final c in Db.registros('contas'))
      if (_int(c['propriedade_id']) == Db.pid && c['categoria'] == 'Vale / adiantamento' &&
          c['vale_descontado'] != true && _sem(_t(c['participante']).trim()) == p)
        c,
  ];
}

/// Quanto do vale ainda falta descontar.
double saldoVale(Reg vale) => _arred(_n(vale['valor']) -
    [for (final d in (vale['descontos'] as List?) ?? const []) if (d is Map) _n(d['valor'])].fold(0.0, (s, v) => s + v));

double somaDosVales(Iterable<Reg> vales) => _arred(vales.fold(0.0, (s, v) => s + saldoVale(v)));

/// Desconta os vales no pagamento [contaId], do mais antigo para o mais novo,
/// até o valor [ate]. O que passar continua aberto para o próximo pagamento.
/// Excluir o pagamento devolve os vales (ver Db.excluir).
Future<void> descontarVales(List<Reg> vales, int contaId, {double? ate}) async {
  var falta = ate ?? somaDosVales(vales);
  for (final v in [...vales]..sort((a, b) => _dataDa(a).compareTo(_dataDa(b)))) {
    final saldo = saldoVale(v), usa = _arred(saldo < falta ? saldo : falta);
    if (usa <= 0) continue;
    falta = _arred(falta - usa);
    await Db.atualizar('contas', _int(v['id'])!, {
      'descontos': [...(v['descontos'] as List?) ?? const [], {'conta': contaId, 'valor': usa}],
      'vale_descontado': usa >= saldo,
      'descontado_em': contaId,
    });
  }
}

// ---------- 82. Cartão de crédito ----------

List<Reg> cartoes() => [for (final c in (ajustesContas()['cartoes'] as List?) ?? const []) Map<String, Object?>.from(c as Map)];

Future<void> salvarCartoes(List<Reg> l) => salvarAjustesContas({'cartoes': l});

/// Vencimento da fatura em que cai uma compra no cartão: a compra depois do
/// dia de fechamento vai para a fatura seguinte.
String vencimentoNoCartao(Reg cartao, String compra) {
  final d = DateTime.parse(compra);
  final fecha = _int(cartao['fecha']) ?? 1, vence = _int(cartao['vence']) ?? 10;
  var mes = DateTime(d.year, d.month + (d.day >= fecha ? 1 : 0), 1);
  if (vence <= fecha) mes = DateTime(mes.year, mes.month + 1, 1);
  final ultimo = DateTime(mes.year, mes.month + 1, 0).day;
  return DateTime(mes.year, mes.month, vence > ultimo ? ultimo : vence).toIso8601String().substring(0, 10);
}

class Fatura {
  Fatura(this.cartao, this.vencimento);
  final String cartao, vencimento;
  final compras = <Reg>[];
  double get total => compras.fold(0, (s, c) => s + _n(c['valor']));
}

/// Faturas em aberto: as compras no cartão juntas por cartão e vencimento.
List<Fatura> faturas() {
  final m = <String, Fatura>{};
  for (final c in contas(pagas: false)) {
    final k = _t(c['cartao']);
    if (k.isEmpty) continue;
    m.putIfAbsent('$k|${_dia(c['vencimento'])}', () => Fatura(k, _dia(c['vencimento']))).compras.add(c);
  }
  return m.values.toList()..sort((a, b) => a.vencimento.compareTo(b.vencimento));
}

// ---------- 69. Pagar várias de uma vez ----------

Future<void> pagarVarias(Iterable<Reg> lista, String data) async {
  for (final c in lista) {
    await Db.atualizar('contas', _int(c['id'])!, registrarHistorico(c, {'pago': true, 'pago_em': data}, acao: 'Pago'));
  }
}

/// Como cada registro estava antes de uma mudança em várias contas.
typedef ComoEstava = List<(String tabela, int id, Reg valores)>;

/// Dá baixa em [lista] na [data] e devolve como estava, para o "Desfazer".
Future<ComoEstava> darBaixaComVolta(Iterable<Reg> lista, String data) async {
  final antes = <(String, int, Reg)>[
    for (final c in lista) ('contas', _int(c['id'])!, {for (final k in const ['pago', 'pago_em', 'historico']) k: c[k]}),
  ];
  await pagarVarias(lista, data);
  return antes;
}

Future<void> voltarComoEstava(ComoEstava antes) async {
  for (final (tabela, id, valores) in antes) {
    await Db.atualizar(tabela, id, valores);
  }
}

/// Troca o [nome] e a [categoria] (null = não mexe) de várias contas. Mês
/// fechado fica de fora. O nome do que veio de outra tela (gado, funcionário,
/// máquina) é trocado lá: aqui muda só a categoria.
Future<({int mudou, int fechadas, int nomeDeOutraTela, ComoEstava antes})> arrumarContas(Iterable<Reg> lista,
    {String? nome, String? categoria}) async {
  final cadastrado = nome == null ? null : acharNoCadastro(nome, exato: true);
  final novoNome = cadastrado?.nome ?? nome?.trim();
  final doc = cadastrado?.documento ?? (novoNome == null ? null : ultimoDo(novoNome)?['participante_doc']);
  var fechadas = 0, outraTela = 0, mudou = 0;
  final antes = <(String, int, Reg)>[];
  for (final c in lista.toList()) {
    if (contaTravada(c)) {
      fechadas++;
      continue;
    }
    final trocaNome = novoNome != null && novoNome != _t(c['participante']);
    if (trocaNome && c['auto'] == true) outraTela++;
    final v = <String, Object?>{
      if (trocaNome && c['auto'] != true) ...{'participante': novoNome, 'participante_doc': doc},
      if (categoria != null && categoria != c['categoria']) 'categoria': categoria,
    };
    if (v.isEmpty) continue;
    final id = _int(c['id'])!;
    antes.add(('contas', id, {for (final k in [...v.keys, 'historico']) k: c[k]}));
    await Db.atualizar('contas', id, registrarHistorico(c, v, acao: 'Alterada: ${[
      if (v.containsKey('participante')) 'nome',
      if (v.containsKey('categoria')) 'categoria',
    ].join(' e ')}'));
    if (v.containsKey('categoria')) {
      // O custo do gado ligado à conta acompanha a categoria.
      for (final x in [...Db.registros('custos').where((x) => _int(x['conta_id']) == id)]) {
        antes.add(('custos', _int(x['id'])!, {'categoria': x['categoria']}));
        await Db.atualizar('custos', _int(x['id'])!, {'categoria': categoriaDoCusto(categoria!)});
      }
    }
    mudou++;
  }
  return (mudou: mudou, fechadas: fechadas, nomeDeOutraTela: outraTela, antes: antes);
}

// ---------- 83 e 84. Transferências e saldos ----------

List<Reg> _todasTransferencias() =>
    [for (final t in (ajustesContas()['transferencias'] as List?) ?? const []) Map<String, Object?>.from(t as Map)];

/// Transferências desta fazenda (cada fazenda tem o seu caixa).
List<Reg> transferencias() => [
      for (final t in _todasTransferencias())
        if (t['propriedade_id'] == null || _int(t['propriedade_id']) == Db.pid) t,
    ]..sort((a, b) => _dia(b['data']).compareTo(_dia(a['data'])));

/// Passa dinheiro de uma conta para outra (0 = caixa em dinheiro). Não é
/// despesa nem receita: não entra no resultado nem no LCDPR.
Future<void> transferir({required int de, required int para, required double valor, required String data, String? obs}) =>
    salvarAjustesContas({
      'transferencias': [
        ..._todasTransferencias(),
        {
          'id': DateTime.now().microsecondsSinceEpoch, 'de': de, 'para': para, 'valor': _arred(valor), 'data': data,
          'propriedade_id': Db.pid, if (obs != null) 'obs': obs,
        },
      ],
    });

Future<void> apagarTransferencia(Object id) =>
    salvarAjustesContas({'transferencias': _todasTransferencias().where((t) => t['id'] != id).toList()});

/// Saldo inicial de cada conta desta fazenda (chave "fazenda:conta"). A chave
/// antiga, sem fazenda, só vale quando há uma fazenda só.
Map<String, double> saldosIniciais({int? pid}) {
  final p = pid ?? Db.pid;
  final tudo = (ajustesContas()['saldo_inicial'] as Map?) ?? const {};
  final umaSo = Db.registros('propriedades').length <= 1;
  final r = <String, double>{};
  for (final MapEntry(:key, :value) in tudo.entries) {
    if (value is! num) continue;
    final k = '$key';
    if (!k.contains(':') && umaSo) r.putIfAbsent(k, () => value.toDouble());
    if (k.startsWith('$p:')) r[k.substring(k.indexOf(':') + 1)] = value.toDouble();
  }
  return r;
}

Future<void> salvarSaldoInicial(int conta, double valor) => salvarAjustesContas({
      'saldo_inicial': {...((ajustesContas()['saldo_inicial'] as Map?) ?? const {}), '${Db.pid}:$conta': valor},
    });

/// Nome de cada conta de dinheiro: 0 = caixa, depois as contas do LCDPR.
Map<int, String> contasDeDinheiro() => {
      0: 'Caixa (dinheiro)',
      for (final b in contasBancarias()) _int(b['codigo'])!: '${b['nome_banco']} · c/c ${b['numero']}',
    };

/// Saldo de hoje de cada conta desta fazenda: saldo inicial + recebido − pago ± transferências.
Map<int, double> saldos() {
  final ini = saldosIniciais();
  final r = {for (final k in contasDeDinheiro().keys) k: ini['$k'] ?? 0.0};
  for (final c in contas(pagas: true)) {
    if (c['aprovar'] == true) continue;
    final k = _int(c['conta_banco']) ?? 0;
    r[k] = (r[k] ?? 0) + (c['tipo'] == 'Receita' ? 1 : -1) * _n(c['valor']);
  }
  for (final t in transferencias()) {
    final de = _int(t['de']) ?? 0, para = _int(t['para']) ?? 0;
    r[de] = (r[de] ?? 0) - _n(t['valor']);
    r[para] = (r[para] ?? 0) + _n(t['valor']);
  }
  return r;
}

/// Saldo em Caixa desta fazenda: dinheiro em mãos e contas do banco.
double saldoEmCaixa() => saldos().values.fold(0.0, (a, b) => a + b);

/// O que entrou e saiu do caixa no mês (aaaa-mm), sem transferências.
({double entrou, double saiu}) movimentoDoMes(String mes) {
  var e = 0.0, s = 0.0;
  for (final c in contas(pagas: true)) {
    if (c['aprovar'] == true || !_dia(c['pago_em']).startsWith(mes)) continue;
    if (c['tipo'] == 'Receita') {
      e += _n(c['valor']);
    } else {
      s += _n(c['valor']);
    }
  }
  return (entrou: e, saiu: s);
}

/// Um mês do Saldo em Caixa: o que entrou, saiu e o saldo no fim dele.
class MesDoCaixa {
  MesDoCaixa(this.mes);

  /// aaaa-mm; vazio para o que foi pago sem data.
  final String mes;
  double entrou = 0, saiu = 0, saldoFim = 0;

  /// Contas pagas e recebidas (mais novas primeiro), com o saldo depois de cada uma.
  List<(Reg, double)> lancamentos = [];

  /// "Dezembro de 2026".
  String get nome => _nomeDoMes(mes);
}

String _nomeDoMes(String mes) =>
    mes.length < 7 ? 'Sem data' : '${nomesMeses[int.parse(mes.substring(5, 7)) - 1]} de ${mes.substring(0, 4)}';

/// As contas de um mês nas listas de Despesas e de Receitas.
class MesDeContas {
  MesDeContas(this.mes);

  /// aaaa-mm; vazio quando falta a data.
  final String mes;
  final List<Reg> contas = [];
  String get nome => _nomeDoMes(mes);
  double get total => contas.fold(0.0, (s, c) => s + _n(c['valor']));

  /// Total de cada categoria, da maior para a menor.
  List<(String, double)> get categorias {
    final r = <String, double>{};
    for (final c in contas) {
      final k = _t(c['categoria']).isEmpty ? 'Sem categoria' : _t(c['categoria']);
      r[k] = _arred((r[k] ?? 0) + _n(c['valor']));
    }
    return [for (final e in r.entries) (e.key, e.value)]..sort((a, b) => b.$2.compareTo(a.$2));
  }
}

/// O mês contra o [anterior], numa frase. Null sem mês anterior com valor. No
/// mês de [hoje], que ainda não acabou, mostra só quanto deu o anterior.
String? comparadoComAnterior(MesDeContas m, MesDeContas? anterior, String hoje) {
  if (anterior == null || anterior.total <= 0) return null;
  final nome = anterior.nome.split(' ').first.toLowerCase();
  if (hoje.startsWith(m.mes)) return 'Em $nome inteiro: ${_reais(anterior.total)}';
  final dif = _arred(m.total - anterior.total);
  if (dif == 0) return 'Igual a $nome';
  return '${_reais(dif.abs())} a ${dif > 0 ? 'mais' : 'menos'} que em $nome (${_reais(anterior.total)})';
}

/// Resumo do mês para mandar no WhatsApp: total, categorias e a comparação.
String textoDoMes(MesDeContas m, {required bool receita, required String fazenda, required String hoje, MesDeContas? anterior}) => [
      '*${receita ? 'Receitas' : 'Despesas'} de ${m.nome}${hoje.startsWith(m.mes) ? ' (até hoje)' : ''}*',
      if (fazenda.isNotEmpty) fazenda,
      '',
      '*${receita ? 'Recebido' : 'Pago'}: ${_reais(m.total)}*',
      for (final (nome, valor) in m.categorias) '• $nome: ${_reais(valor)}',
      if (comparadoComAnterior(m, anterior, hoje) case final x?) ...['', x],
    ].join('\n');

/// [lista] separada por mês, na ordem em que veio: as pagas pelo dia do
/// pagamento, as em aberto pelo vencimento.
List<MesDeContas> contasPorMes(List<Reg> lista) {
  final r = <String, MesDeContas>{};
  for (final c in lista) {
    final dia = _dia(c['pago'] == true ? c['pago_em'] : c['vencimento']);
    final mes = dia.length < 7 ? '' : dia.substring(0, 7);
    (r[mes] ??= MesDeContas(mes)).contas.add(c);
  }
  return r.values.toList();
}

/// Contas pagas e recebidas separadas por mês, do mais novo para o mais antigo.
/// Transferências não mudam o total, por isso não aparecem.
List<MesDoCaixa> caixaPorMes() {
  var saldo = saldosIniciais().values.fold(0.0, (a, b) => a + b);
  final r = <MesDoCaixa>[];
  for (final c in contas(pagas: true)) {
    if (c['aprovar'] == true) continue;
    final dia = _dia(c['pago_em']), v = _n(c['valor']);
    final mes = dia.length < 7 ? '' : dia.substring(0, 7);
    if (r.isEmpty || r.last.mes != mes) r.add(MesDoCaixa(mes));
    final m = r.last;
    if (c['tipo'] == 'Receita') {
      m.entrou += v;
      saldo += v;
    } else {
      m.saiu += v;
      saldo -= v;
    }
    m.saldoFim = saldo;
    m.lancamentos.add((c, saldo));
  }
  for (final m in r) {
    m.lancamentos = m.lancamentos.reversed.toList();
  }
  return r.reversed.toList();
}

// ---------- 85. Aprovação do dono ----------

/// Gerente e contador lançam; a conta espera o dono aprovar.
bool get lancamentoPrecisaAprovar => !Db.ehDono;

List<Reg> contasParaAprovar() => [for (final c in contas()) if (c['aprovar'] == true) c];

Future<void> aprovarConta(Reg c) =>
    Db.atualizar('contas', _int(c['id'])!, registrarHistorico(c, {'aprovar': false}, acao: 'Aprovada pelo dono'));

// ---------- 86. Histórico ----------

String _reais(double v) {
  final partes = v.abs().toStringAsFixed(2).split('.');
  final inteiro = partes[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${v < 0 ? '-' : ''}R\$ $inteiro,${partes[1]}';
}

/// Acrescenta ao histórico da conta quem fez o quê e quando.
Reg registrarHistorico(Reg? atual, Reg novo, {String? acao}) {
  final quem = Db.autor?.nome ?? 'Você';
  final agora = DateTime.now().toIso8601String().substring(0, 16);
  String o;
  if (acao != null) {
    o = acao;
  } else if (atual == null) {
    o = 'Lançada (${_reais(_n(novo['valor']))})';
  } else {
    final mud = <String>[
      if (novo.containsKey('valor') && _n(novo['valor']) != _n(atual['valor']))
        'valor ${_reais(_n(atual['valor']))} → ${_reais(_n(novo['valor']))}',
      if (novo.containsKey('vencimento') && _dia(novo['vencimento']) != _dia(atual['vencimento'])) 'vencimento',
      if (novo.containsKey('categoria') && novo['categoria'] != atual['categoria']) 'categoria',
      if (novo.containsKey('pago') && novo['pago'] != atual['pago']) novo['pago'] == true ? 'paga' : 'voltou a aberto',
    ];
    o = mud.isEmpty ? 'Alterada' : 'Alterada: ${mud.join(', ')}';
  }
  final h = [for (final x in (atual?['historico'] as List?) ?? const []) x];
  return {
    ...novo,
    'historico': [...h, {'em': agora, 'por': quem, 'o': o}].reversed.take(30).toList().reversed.toList(),
  };
}

// ---------- 87. Fechar o mês ----------

/// Último mês fechado ('AAAA-MM'), ou null.
String? mesFechadoAte() {
  final m = _t(ajustesContas()['fechado_ate']);
  return m.length == 7 ? m : null;
}

bool noMesFechado(String dia) {
  final f = mesFechadoAte();
  return f != null && dia.length >= 7 && dia.substring(0, 7).compareTo(f) <= 0;
}

/// A conta está num mês já fechado (pela data de pagamento ou vencimento)?
bool contaTravada(Reg? c) => c != null && noMesFechado(_dataDa(c));

Future<void> fecharMes(String? mes) => salvarAjustesContas({'fechado_ate': mes});

// ---------- 89. Cobrança pelo WhatsApp ----------

String? telefoneDe(String participante) {
  final p = _sem(participante.trim());
  if (p.isEmpty) return null;
  for (final c in Db.registros('contatos')) {
    if (_sem(_t(c['nome']).trim()) == p) {
      final f = _t(c['telefone']).replaceAll(RegExp(r'\D'), '');
      if (f.length >= 10) return f.startsWith('55') ? f : '55$f';
    }
  }
  return null;
}

String textoCobranca(Reg c, {String fazenda = '', String? hoje}) {
  final h = hoje ?? DateTime.now().toIso8601String().substring(0, 10);
  final venc = _dia(c['vencimento']);
  final br = venc.length == 10 ? '${venc.substring(8)}/${venc.substring(5, 7)}/${venc.substring(0, 4)}' : venc;
  final desc = _t(c['descricao']).isEmpty ? _t(c['categoria']) : _t(c['descricao']);
  final nome = _t(c['participante']).split(' ').first;
  return [
    'Olá${nome.isEmpty ? '' : ', $nome'}! Tudo bem?',
    '',
    venc.compareTo(h) < 0
        ? 'Passando para lembrar que a conta de ${_reais(_n(c['valor']))} ($desc) venceu em $br.'
        : 'Passando para lembrar da conta de ${_reais(_n(c['valor']))} ($desc), com vencimento em $br.',
    'Se já pagou, desconsidere e me mande o comprovante, por favor.',
    if (fazenda.isNotEmpty) ...['', fazenda],
  ].join('\n');
}

// ---------- 90. Calendário das contas ----------

class DiaContas {
  final contas = <Reg>[];
  double get entra => contas.where((c) => c['tipo'] == 'Receita').fold(0, (s, c) => s + _n(c['valor']));
  double get sai => contas.where((c) => c['tipo'] != 'Receita').fold(0, (s, c) => s + _n(c['valor']));
}

/// As contas do mês ('AAAA-MM') em cada dia: em aberto pelo vencimento e
/// pagas pela data do pagamento.
Map<int, DiaContas> calendarioDoMes(String mes) {
  final r = <int, DiaContas>{};
  for (final c in contas()) {
    final d = _dataDa(c);
    if (!d.startsWith(mes)) continue;
    r.putIfAbsent(int.parse(d.substring(8, 10)), DiaContas.new).contas.add(c);
  }
  return r;
}

// ---------- Resumo de dívidas e créditos ----------

/// Quanto a fazenda deve e tem a receber: contas em aberto (sem as da casa e
/// as que esperam aprovação) e saldo das dívidas e financiamentos.
class ResumoContas {
  double aPagar = 0, aReceber = 0, atrasadoPagar = 0, atrasadoReceber = 0, pagar30 = 0, receber30 = 0, dividas = 0;
  int nAtrasadoPagar = 0, nAtrasadoReceber = 0, nDividas = 0;
  String? proximaDivida;
  final proximas = <Reg>[];
  var devo = <(String, double)>[], meDevem = <(String, double)>[];

  /// Créditos menos tudo que se deve (contas e dívidas).
  double get saldo => aReceber - aPagar - dividas;
}

ResumoContas resumoContas(String hoje) {
  final r = ResumoContas();
  final em30 = DateTime.parse(hoje).add(const Duration(days: 30)).toIso8601String().substring(0, 10);
  final devo = <String, double>{}, meDevem = <String, double>{};
  final abertas = contas(pagas: false, soFazenda: true)..sort((a, b) => _dia(a['vencimento']).compareTo(_dia(b['vencimento'])));
  for (final c in abertas) {
    final v = _n(c['valor']);
    final receita = c['tipo'] == 'Receita';
    final venc = _dia(c['vencimento']);
    final quem = _t(c['participante']).trim().isEmpty ? 'Sem nome' : _t(c['participante']).trim();
    if (receita) {
      r.aReceber += v;
      meDevem[quem] = (meDevem[quem] ?? 0) + v;
    } else {
      r.aPagar += v;
      devo[quem] = (devo[quem] ?? 0) + v;
    }
    if (venc.compareTo(hoje) < 0) {
      if (receita) {
        r.atrasadoReceber += v;
        r.nAtrasadoReceber++;
      } else {
        r.atrasadoPagar += v;
        r.nAtrasadoPagar++;
      }
    } else if (venc.compareTo(em30) <= 0) {
      if (receita) {
        r.receber30 += v;
      } else {
        r.pagar30 += v;
      }
    }
    if (r.proximas.length < 8) r.proximas.add(c);
  }
  List<(String, double)> ordem(Map<String, double> m) =>
      ([for (final e in m.entries) (e.key, e.value)]..sort((a, b) => b.$2.compareTo(a.$2))).take(5).toList();
  r.devo = ordem(devo);
  r.meDevem = ordem(meDevem);
  for (final d in dividas()) {
    if (quitada(d)) continue;
    r.dividas += saldoDevedor(d);
    r.nDividas++;
    final p = _t(proximaParcela(d)?['vencimento']);
    if (p.isNotEmpty && (r.proximaDivida == null || p.compareTo(r.proximaDivida!) < 0)) r.proximaDivida = p;
  }
  return r;
}
