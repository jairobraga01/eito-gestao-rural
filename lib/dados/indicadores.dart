// Carência na venda, declaração de rebanho, escore de condição corporal (ECC),
// indicadores de cria e fluxo de caixa projetado da propriedade aberta.
import 'db.dart';
import 'dividas.dart' show dividas, parcelas;
import 'financeiro.dart' show gastosDaProducao;
import 'gestao.dart' show ajustesArroba;
import 'manejo.dart' show projetarAnimal, valorArroba;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);
String _dois(int n) => n.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year}-${_dois(d.month)}-${_dois(d.day)}';
/// Soma dias pelo calendário (sem fuso: o horário de verão não tira um dia).
String _somaDias(String iso, int dias) {
  final d = DateTime.parse(iso);
  return _iso(DateTime.utc(d.year, d.month, d.day + dias));
}

/// Idade em meses na data [em], ou null sem nascimento.
int? _meses(Reg a, String em) {
  final n = DateTime.tryParse(_dia(a['nascimento']));
  if (n == null) return null;
  final h = DateTime.parse(em);
  var m = (h.year - n.year) * 12 + h.month - n.month;
  if (h.day < n.day) m--;
  return m < 0 ? 0 : m;
}

Iterable<Reg> _animaisDaProp() => Db.registros('animais').where((a) => _int(a['propriedade_id']) == Db.pid);

// ---------- Carência ----------

class Carencia {
  Carencia(this.animal, this.produto, this.libera);
  final Reg animal;
  final String produto;

  /// Primeiro dia em que o animal pode ser vendido para abate (yyyy-mm-dd).
  final String libera;
}

/// Animais de [animalIds] que ainda estarão em carência na data [data].
/// Vale o produto com a carência mais longa de cada animal.
List<Carencia> emCarencia(Iterable<int> animalIds, String data) {
  final ids = animalIds.toSet();
  final pior = <int, Carencia>{};
  for (final s in Db.registros('sanidade')) {
    final id = _int(s['animal_id']);
    final dias = _int(s['carencia']) ?? 0;
    if (id == null || !ids.contains(id) || dias <= 0 || _dia(s['data']).length < 10) continue;
    final libera = _somaDias(_dia(s['data']), dias + 1);
    if (libera.compareTo(data) <= 0) continue;
    final a = Db.registro('animais', id);
    if (a == null) continue;
    if (pior[id] == null || libera.compareTo(pior[id]!.libera) > 0) pior[id] = Carencia(a, _t(s['produto']), libera);
  }
  // Remédio dado na fazenda de origem (anotado na compra).
  for (final id in ids) {
    final a = Db.registro('animais', id);
    final ate = _dia(a?['carencia_ate']);
    if (a == null || ate.length < 10) continue;
    final libera = _somaDias(ate, 1); // "até" inclui o dia
    if (libera.compareTo(data) <= 0) continue;
    if (pior[id] == null || libera.compareTo(pior[id]!.libera) > 0) pior[id] = Carencia(a, 'remédio na origem', libera);
  }
  return pior.values.toList()..sort((a, b) => a.libera.compareTo(b.libera));
}

// ---------- Declaração de rebanho (formato SIDAGO / Agrodefesa) ----------

/// Colunas do saldo do SIDAGO (Agrodefesa-GO): faixa de idade e sexo.
const colunasSidago = ['0-12M', '0-12F', '13-24M', '13-24F', '25-36M', '25-36F', '>36M', '>36F'];

/// Faixa pela idade em meses completos. Como no SIDAGO, quem completa 12
/// meses passa para 13-24 (e assim por diante).
String _faixaMeses(int meses) => meses < 12 ? '0-12' : (meses < 24 ? '13-24' : (meses < 36 ? '25-36' : '>36'));

/// Sem nascimento, a faixa vem da categoria.
String _faixaCategoria(Object? categoria) => switch (categoria) {
      'Bezerro' || 'Bezerra' => '0-12',
      'Garrote' || 'Novilha' => '13-24',
      _ => '>36',
    };

/// Coluna do SIDAGO do animal (ex.: 13-24M) com a idade na data [data].
String faixaSidago(Reg a, String data) {
  final meses = _meses(a, data);
  final faixa = meses == null ? _faixaCategoria(a['categoria']) : _faixaMeses(meses);
  return '$faixa${a['sexo'] == 'M' ? 'M' : 'F'}';
}

class Declaracao {
  Declaracao(this.data);
  final String data;
  final saldo = {for (final c in colunasSidago) c: 0};

  /// Animais sem data de nascimento, contados pela categoria.
  final semNascimento = <Reg>[];
  int get total => saldo.values.fold(0, (s, v) => s + v);
}

/// Animais ativos da propriedade nas colunas do SIDAGO, com a idade na data [data].
Declaracao declaracaoRebanho(String data) {
  final d = Declaracao(data);
  for (final a in _animaisDaProp()) {
    if (a['status'] != 'Ativo') continue;
    if (_meses(a, data) == null) d.semNascimento.add(a);
    final col = faixaSidago(a, data);
    d.saldo[col] = d.saldo[col]! + 1;
  }
  return d;
}

/// Saldo do SIDAGO digitado pelo produtor, para conferir com o Eito. Cada
/// propriedade tem a sua inscrição: fica em config/sidago_<propriedade>.
/// O documento antigo (config/sidago, da conta inteira) vale até salvar o novo.
Reg? _sidago() => Db.registro('config', 'sidago_${Db.pid}') ?? Db.registro('config', 'sidago');

Map<String, int>? saldoSidago() {
  final c = _sidago();
  if (c == null) return null;
  return {for (final k in colunasSidago) k: _int(c[k]) ?? 0};
}

/// Data em que o saldo do SIDAGO foi digitado.
String? dataSaldoSidago() => _sidago()?['data'] as String?;

Future<void> salvarSaldoSidago(Map<String, int> saldo, String data) =>
    Db.salvarConfig('sidago_${Db.pid}', {...saldo, 'data': data});

/// Texto da declaração para copiar ou mandar ao escritório.
String textoDeclaracao(Declaracao d) {
  final nome = _t(Db.prop.value?['nome']);
  final data = d.data;
  final b = StringBuffer('Saldo do rebanho bovino${nome.isEmpty ? '' : ' – $nome'}\n'
      'Data: ${data.substring(8, 10)}/${data.substring(5, 7)}/${data.substring(0, 4)}\n\n');
  for (final c in colunasSidago) {
    b.writeln('$c: ${d.saldo[c]}');
  }
  b.write('Total: ${d.total}');
  return b.toString();
}

// ---------- Escore de condição corporal ----------

/// Notas de ECC na escala de 1 a 5, de meio em meio ponto.
const notasEcc = [1.0, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5, 5.0];

Future<int> lancarEcc(int animalId, String data, double ecc) =>
    Db.inserir('escores', {'animal_id': animalId, 'data': data, 'ecc': ecc});

List<Reg> escoresDoAnimal(int animalId) => [
      for (final e in Db.registros('escores'))
        if (_int(e['animal_id']) == animalId) e,
    ]..sort((a, b) => _dia(b['data']).compareTo(_dia(a['data'])));

/// Último ECC do animal até a data, se lançado nos [janela] dias antes dela.
double? eccEm(int animalId, String data, {int janela = 90}) {
  final inicio = _somaDias(data, -janela);
  for (final e in escoresDoAnimal(animalId)) {
    final d = _dia(e['data']);
    if (d.compareTo(data) > 0) continue;
    return d.compareTo(inicio) >= 0 ? _num(e['ecc']) : null;
  }
  return null;
}

const faixasEcc = ['Até 2,5', '3,0', '3,5 ou mais'];

String _faixaEcc(double ecc) => ecc <= 2.5 ? faixasEcc[0] : (ecc < 3.5 ? faixasEcc[1] : faixasEcc[2]);

/// Prenhez dos serviços já diagnosticados pelo ECC da fêmea no dia do serviço:
/// faixa → (prenhes, diagnosticadas).
Map<String, (int, int)> prenhezPorEcc() {
  final r = {for (final f in faixasEcc) f: (0, 0)};
  for (final s in Db.registros('reproducoes')) {
    final d = s['diagnostico'];
    if (d != 'Prenhe' && d != 'Vazia') continue;
    final f = Db.registro('animais', s['femea_id']);
    if (f == null || _int(f['propriedade_id']) != Db.pid) continue;
    final ecc = eccEm(_int(f['id'])!, _dia(s['data']));
    if (ecc == null) continue;
    final k = _faixaEcc(ecc);
    final (p, n) = r[k]!;
    r[k] = (p + (d == 'Prenhe' ? 1 : 0), n + 1);
  }
  return r;
}

// ---------- Indicadores de cria ----------

class IndicadoresCria {
  IndicadoresCria(this.ano);
  final int ano;

  /// Fêmeas com 24 meses ou mais (ou categoria Vaca) no rebanho em 1º de janeiro.
  int matrizes = 0;
  int nascimentos = 0, mortesBezerros = 0, desmamados = 0;
  double kgDesmamados = 0;

  /// Mortes do ano (todas as idades) pela causa informada na saída.
  final mortesPorCausa = <String, int>{};

  double? _por(num v) => matrizes == 0 ? null : v / matrizes;
  double? get natalidade => _por(nascimentos);
  double? get taxaDesmame => _por(desmamados);
  double? get kgPorMatriz => _por(kgDesmamados);
  double? get pesoMedioDesmama => desmamados == 0 ? null : kgDesmamados / desmamados;
  double? get mortalidadeBezerros => nascimentos == 0 ? null : mortesBezerros / nascimentos;
}

IndicadoresCria indicadoresCria(int ano) {
  final r = IndicadoresCria(ano);
  final inicio = '$ano-01-01', fim = '$ano-12-31';
  bool dentro(Object? d) => _dia(d).compareTo(inicio) >= 0 && _dia(d).compareTo(fim) <= 0;
  final animais = {for (final a in _animaisDaProp()) _int(a['id']): a};
  String? saiuEm(Reg a) => a['saida_id'] == null ? null : _dia(Db.registro('saidas', a['saida_id'])?['data']);

  for (final a in animais.values) {
    final saida = saiuEm(a);
    if (a['sexo'] == 'F' && (saida == null || saida.compareTo(inicio) >= 0)) {
      final n = _dia(a['nascimento']);
      final nascida = n.isEmpty || n.compareTo(inicio) < 0;
      // Comprada depois de 1º de janeiro não era matriz do rebanho naquele ano.
      final entrou = _dia(Db.registro('entradas', a['entrada_id'])?['data']);
      final estava = entrou.isEmpty || entrou.compareTo(inicio) <= 0;
      final meses = _meses(a, inicio);
      if (nascida && estava && ((meses != null && meses >= 24) || (meses == null && ehVaca(a['categoria'])))) r.matrizes++;
    }
    if (nascidoNaFazenda(a) && dentro(a['nascimento'])) {
      r.nascimentos++;
      if (a['status'] == 'Morto' && saida != null) {
        final idade = _meses(a, saida);
        if (idade != null && idade < 12) r.mortesBezerros++;
      }
    }
  }
  final desmamas = <int?, double>{};
  for (final p in Db.registros('pesagens')) {
    final id = _int(p['animal_id']);
    if (p['evento'] != 'Desmama' || !animais.containsKey(id) || !dentro(p['data']) || p['peso'] is! num) continue;
    // Só o bezerro conta: a vaca pesada junto na desmama (eficiência vaca × bezerro) fica de fora.
    final idade = _meses(animais[id]!, _dia(p['data']));
    if (idade != null ? idade > 14 : !const ['Bezerro', 'Bezerra'].contains(animais[id]!['categoria'])) continue;
    desmamas[id] = (p['peso'] as num).toDouble(); // uma desmama por bezerro
  }
  r.desmamados = desmamas.length;
  r.kgDesmamados = desmamas.values.fold(0.0, (s, v) => s + v);

  for (final s in Db.registros('saidas')) {
    if (s['tipo'] != 'Morte' || _int(s['propriedade_id']) != Db.pid || !dentro(s['data'])) continue;
    final texto = _t(s['causa']).trim().isNotEmpty ? _t(s['causa']).trim() : _t(s['destino']).trim();
    final causa = texto.isEmpty ? 'Sem causa informada' : texto;
    final n = animais.values.where((a) => _int(a['saida_id']) == _int(s['id'])).length;
    r.mortesPorCausa[causa] = (r.mortesPorCausa[causa] ?? 0) + (n == 0 ? 1 : n);
  }
  return r;
}

// ---------- Fluxo de caixa projetado ----------

class MesCaixa {
  MesCaixa(this.mes);

  /// yyyy-mm
  final String mes;
  double vendas = 0, parcelas = 0, custos = 0;
  int cabecas = 0;
  double get saldo => vendas - parcelas - custos;
}

class FluxoCaixa {
  FluxoCaixa(this.meses, this.custoMensal, this.semArroba);
  final List<MesCaixa> meses;

  /// Média mensal dos custos lançados nos 3 meses completos anteriores.
  final double custoMensal;

  /// Sem preço da arroba na projeção de abate as vendas não entram.
  final bool semArroba;
}

/// Próximos [quantos] meses a partir de [hoje]: vendas pela projeção de abate
/// (peso alvo × arroba salvos), parcelas de dívidas em aberto (as vencidas
/// entram no primeiro mês) e a média dos custos recentes.
FluxoCaixa fluxoCaixa(String hoje, {int quantos = 6, bool todasPropriedades = false}) {
  final h = DateTime.parse(hoje);
  final meses = [
    for (var i = 0; i < quantos; i++) MesCaixa('${DateTime(h.year, h.month + i).year}-${_dois(DateTime(h.year, h.month + i).month)}'),
  ];
  final porMes = {for (final m in meses) m.mes: m};
  MesCaixa? mesDe(String iso) {
    if (iso.length < 7) return null;
    final k = iso.substring(0, 7);
    if (k.compareTo(meses.first.mes) < 0) return meses.first;
    return porMes[k];
  }

  // Custos: média dos 3 meses completos antes deste.
  final de = _iso(DateTime(h.year, h.month - 3, 1)), ate = _iso(DateTime(h.year, h.month, 0));
  var soma = 0.0;
  for (final g in gastosDaProducao(de, ate, todasPropriedades: todasPropriedades)) {
    soma += g.valor;
  }
  final custoMensal = soma / 3;
  for (final m in meses) {
    m.custos = custoMensal;
  }

  for (final d in dividas(todasPropriedades: todasPropriedades)) {
    for (final p in parcelas(d)) {
      if (p['pago'] == true) continue;
      final m = mesDe(_dia(p['vencimento']));
      m?.parcelas += _num(p['valor']) ?? 0;
    }
  }

  final (rend, arroba) = ajustesArroba();
  final alvo = _num(Db.registro('config', 'abate')?['alvo']) ?? 540;
  if (arroba != null) {
    final pesagens = <int?, List<Reg>>{};
    for (final p in Db.registros('pesagens')) {
      pesagens.putIfAbsent(_int(p['animal_id']), () => []).add(p);
    }
    for (final a in todasPropriedades ? Db.registros('animais') : _animaisDaProp()) {
      // Só o gado de engorda vira venda: vacas, novilhas e touros ficam.
      if (a['status'] != 'Ativo' || a['sexo'] != 'M' || a['categoria'] == 'Touro') continue;
      final pr = projetarAnimal(a, pesagens[_int(a['id'])] ?? const [], alvo, hoje: hoje);
      if (pr?.dias == null) continue;
      final m = mesDe(_somaDias(hoje, pr!.dias!));
      if (m == null) continue;
      m.vendas += valorArroba(pr.dias == 0 && pr.peso > alvo ? pr.peso : alvo, rend, arroba);
      m.cabecas++;
    }
  }
  return FluxoCaixa(meses, custoMensal, arroba == null);
}
