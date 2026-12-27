// Funcionários e prestadores de serviço: cadastro, diárias trabalhadas, salários, adiantamentos e
// outros pagamentos. Cada pagamento vai para "Quanto custa cada cabeça" (Mão de obra).
// O peão, o veterinário e o zootecnista não veem esta parte (é financeiro).
//
// funcionarios: {nome, funcao, documento, vinculo ([vinculosFuncionario] ou [vinculoPrestador]), telefone, admissao, forma ('Mensal'|'Diária'), salario, diaria, ativo}
// Os dois ficam na mesma tabela, com telas e totais separados: assim quem muda
// de um para o outro não perde pagamento nem recibo.
// pagamentos_func: {funcionario_id, data, tipo, dias, valor, obs, custo_id}
//
// A despesa paga em "Mão de obra" ou "Vale / adiantamento" com o nome do
// funcionário também é pagamento dele. Ela não é copiada: é lida das contas,
// então alterar ou excluir a despesa já acerta a ficha dele.
import '../util/util.dart' show semAcento;
import 'db.dart';
import 'resumo_periodo.dart' show nomesMeses;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

const formasPagamento = ['Mensal', 'Diária'];

const vinculoCarteira = 'Carteira assinada', vinculoDiarista = 'Diarista', vinculoHorista = 'Horista', vinculoTarefeiro = 'Tarefeiro';
const vinculosFuncionario = [vinculoCarteira, vinculoDiarista, vinculoHorista, vinculoTarefeiro];

/// Quem presta serviço por conta própria não é funcionário: fica fora da
/// lista, da contagem e da folha. É também a categoria da despesa dele.
const vinculoPrestador = 'Prestador de Serviço';

/// Diarista que limpa a casa da fazenda. O que ela recebe sai em Contas Casa.
const servicoLimpeza = 'Diarista de limpeza';
const servicosPrestador = ['Fretista', 'Veterinário', 'Inseminador', 'Tratorista', 'Mecânico', 'Eletricista', 'Pedreiro', 'Cerqueiro', servicoLimpeza];

/// O cadastro antigo guardava 'Fixo' ou 'Temporário', e o prestador era uma
/// função do temporário. Ele é entendido aqui, sem regravar nada.
String vinculoDe(Reg f) {
  final v = f['vinculo'];
  if (v == vinculoPrestador || vinculosFuncionario.contains(v)) return v as String;
  if (v == 'Fixo' || v != 'Temporário' && f['forma'] != 'Diária') return vinculoCarteira;
  final funcao = semAcento(_t(f['funcao'])).trim();
  if (RegExp('prestador|fretista|freteiro|veterinari').hasMatch(funcao)) return vinculoPrestador;
  if (funcao.contains('horista')) return vinculoHorista;
  return funcao.contains('tarefeiro') ? vinculoTarefeiro : vinculoDiarista;
}

bool ehPrestador(Reg f) => vinculoDe(f) == vinculoPrestador;

/// "Diarista · Peão"; o que já está no vínculo não repete.
String vinculoEFuncao(Reg f) {
  final v = vinculoDe(f), funcao = _t(f['funcao']).trim();
  return funcao.isEmpty || semAcento(funcao) == semAcento(v) ? v : '$v · $funcao';
}

/// Tipos de lançamento. "Diárias trabalhadas" registra o que se deve; os demais são pagamentos.
const tiposPagamento = ['Salário', 'Diárias pagas', 'Adiantamento', '13º salário', 'Férias', 'Bônus', 'Outro'];
const tiposPagamentoPrestador = ['Serviço', 'Adiantamento', 'Outro'];
const diariasTrabalhadas = 'Diárias trabalhadas';

/// Como o que foi feito aparece na tela; no banco é sempre [diariasTrabalhadas].
String trabalhoDe(Reg f) => switch (vinculoDe(f)) {
      vinculoHorista => 'Horas trabalhadas',
      vinculoTarefeiro => 'Tarefas feitas',
      vinculoPrestador => 'Serviço feito',
      _ => diariasTrabalhadas,
    };

/// Funcionários e prestadores juntos, para achar alguém pelo nome.
List<Reg> pessoasDaFazenda({bool soAtivos = false}) => [
      for (final f in Db.registros('funcionarios'))
        if (_int(f['propriedade_id']) == Db.pid && (!soAtivos || f['ativo'] != false)) f,
    ]..sort((a, b) => _t(a['nome']).toLowerCase().compareTo(_t(b['nome']).toLowerCase()));

/// Carteira assinada, diarista, horista e tarefeiro.
List<Reg> funcionarios({bool soAtivos = false}) => [
      for (final f in pessoasDaFazenda(soAtivos: soAtivos))
        if (!ehPrestador(f)) f,
    ];

List<Reg> prestadores({bool soAtivos = false}) => [
      for (final f in pessoasDaFazenda(soAtivos: soAtivos))
        if (ehPrestador(f)) f,
    ];

/// O lançamento de pagamentos_func é de um prestador, então não é folha.
bool pagamentoDePrestador(Reg p) {
  final f = Db.registro('funcionarios', _int(p['funcionario_id']));
  return f != null && ehPrestador(f);
}

/// A despesa é de um prestador do cadastro, mesmo lançada antes em Mão de obra.
bool despesaDePrestador(Reg conta) {
  final nome = _nome(conta['participante']), doc = _digitos(conta['participante_doc']);
  if (nome.isEmpty && doc.isEmpty) return false;
  return Db.registros('funcionarios').any((f) =>
      (conta['propriedade_id'] == null || _int(f['propriedade_id']) == _int(conta['propriedade_id'])) &&
      (_nomesDe(f).contains(nome) || doc.length >= 11 && _digitos(f['documento']) == doc) &&
      ehPrestador(f));
}

/// Diárias e pagamentos do funcionário. Os que vêm de Despesas têm 'conta_id' no lugar do 'id'.
List<Reg> lancamentosDe(int funcionarioId) {
  final proprios = [
    for (final p in Db.registros('pagamentos_func'))
      if (_int(p['funcionario_id']) == funcionarioId) p,
  ];
  final f = Db.registro('funcionarios', funcionarioId);
  return [...proprios, if (f != null) ..._pagosEmDespesas(f, proprios)]
    ..sort((a, b) => _dia(b['data']).compareTo(_dia(a['data'])));
}

/// Os lançamentos de um mês (yyyy-mm; vazio quando falta a data).
class MesLancamentos {
  MesLancamentos(this.mes, this.itens);
  final String mes;
  final List<Reg> itens;

  String get nome => mes.isEmpty ? 'Sem data' : '${nomesMeses[int.parse(mes.substring(5, 7)) - 1]} de ${mes.substring(0, 4)}';
  double get pago => _soma(false);

  /// Diárias, horas, tarefas ou serviço anotados: o que se deve.
  double get trabalhado => _soma(true);

  double _soma(bool trabalho) => itens
      .where((p) => (p['tipo'] == diariasTrabalhadas) == trabalho)
      .fold(0, (s, p) => s + (_num(p['valor']) ?? 0));
}

/// [lancamentos] (de [lancamentosDe]) por mês, do mais novo para o mais antigo.
List<MesLancamentos> porMes(List<Reg> lancamentos) {
  final m = <String, List<Reg>>{};
  for (final p in lancamentos) {
    final d = _dia(p['data']);
    (m[DateTime.tryParse(d) == null ? '' : d.substring(0, 7)] ??= []).add(p);
  }
  return [for (final k in m.keys.toList()..sort((a, b) => b.compareTo(a))) MesLancamentos(k, m[k]!)];
}

const _categoriasDoFuncionario = {'Mão de obra', 'Vale / adiantamento', vinculoPrestador};
String _nome(Object? v) => semAcento(_t(v)).trim().replaceAll(RegExp(r'\s+'), ' ');
String _digitos(Object? v) => _t(v).replaceAll(RegExp(r'\D'), '');

Set<String> _nomesDe(Reg f) => {_nome(f['nome']), for (final n in (f['nomes_antigos'] as List?) ?? const []) _nome(n)}..remove('');

List<Reg> _pagosEmDespesas(Reg f, List<Reg> proprios) {
  final nomes = _nomesDe(f), prestador = ehPrestador(f);
  final cpf = _digitos(f['documento']);
  final contas = [
    for (final c in Db.registros('contas'))
      if (c['tipo'] != 'Receita' &&
          c['pago'] == true &&
          // Do prestador vale toda despesa: a do fretista pode estar em Frete.
          (prestador || _categoriasDoFuncionario.contains(c['categoria'])) &&
          _int(c['propriedade_id']) == _int(f['propriedade_id']) &&
          (nomes.contains(_nome(c['participante'])) || (cpf.length == 11 || prestador && cpf.length == 14) && _digitos(c['participante_doc']) == cpf))
        c,
  ];
  // O pagamento lançado na ficha dele já gera a própria despesa: conta uma vez só.
  final semDespesa = [for (final p in proprios) if (p['tipo'] != diariasTrabalhadas) p];
  contas.removeWhere((c) {
    final antes = semDespesa.length;
    semDespesa.removeWhere((p) => p['custo_id'] != null && c['origem'] == 'custo:${p['custo_id']}');
    return semDespesa.length < antes;
  });
  // Lançado nos dois lugares, com o mesmo dia e valor.
  contas.removeWhere((c) {
    final i = semDespesa.indexWhere((p) => _dia(p['data']) == _pagoEm(c) && _num(p['valor']) == _num(c['valor']));
    if (i >= 0) semDespesa.removeAt(i);
    return i >= 0;
  });
  return [
    for (final c in contas)
      {
        'conta_id': c['id'],
        'funcionario_id': f['id'],
        'propriedade_id': c['propriedade_id'],
        'data': _pagoEm(c),
        'tipo': switch (c['categoria']) {
          'Vale / adiantamento' => 'Adiantamento',
          'Mão de obra' || vinculoPrestador => prestador ? 'Serviço' : 'Mão de obra',
          final outra => outra,
        },
        'valor': c['valor'],
        'obs': c['descricao'],
      },
  ];
}

String _pagoEm(Reg c) => _dia(c['pago_em']).length == 10 ? _dia(c['pago_em']) : _dia(c['vencimento']);

class MesFuncionario {
  MesFuncionario(this.funcionario, this.mes);
  final Reg funcionario;

  /// yyyy-mm
  final String mes;
  double devido = 0, pago = 0, adiantado = 0;
  double dias = 0;
  double get saldo => devido - pago;
}

/// Conta do mês: o que se deve (salário mensal ou diárias trabalhadas) e o que foi pago.
MesFuncionario contaDoMes(Reg f, String mes) {
  final c = MesFuncionario(f, mes);
  // Desligado sem a data de saída (cadastro antigo): vale até o último pagamento.
  final semData = f['ativo'] == false && _dia(f['desligado_em']).length < 10;
  final saida = f['ativo'] != false ? '' : (semData ? _ultimoPagamento(f) : _dia(f['desligado_em']));
  if (f['forma'] != 'Diária') {
    // Admitido ou desligado no meio do mês recebe os dias trabalhados.
    final salario = _num(f['salario']) ?? 0;
    final diasMes = DateTime(int.parse(mes.substring(0, 4)), int.parse(mes.substring(5, 7)) + 1, 0).day;
    final adm = _dia(f['admissao']);
    var de = 1, ate = diasMes;
    if (adm.length >= 7) {
      final x = adm.substring(0, 7).compareTo(mes);
      if (x > 0) de = diasMes + 1;
      if (x == 0) de = adm.length >= 10 ? int.parse(adm.substring(8, 10)) : diasMes + 1;
    }
    if (f['ativo'] == false) {
      final x = saida.isEmpty ? -1 : saida.substring(0, 7).compareTo(mes);
      if (x < 0) ate = 0;
      if (x == 0) ate = semData ? 0 : int.parse(saida.substring(8, 10));
    }
    final dias = ate - de + 1;
    if (dias > 0) c.devido = dias == diasMes ? salario : double.parse((salario * dias / diasMes).toStringAsFixed(2));
  }
  var anotadas = false;
  for (final p in lancamentosDe(_int(f['id'])!)) {
    if (!_dia(p['data']).startsWith(mes)) continue;
    final v = _num(p['valor']) ?? 0;
    if (p['tipo'] == diariasTrabalhadas) {
      anotadas = true;
      c.dias += _num(p['dias']) ?? 0;
      if (f['forma'] == 'Diária') c.devido += v;
      continue;
    }
    c.pago += v;
    if (p['tipo'] == 'Adiantamento') c.adiantado += v;
  }
  // Diarista sem diárias anotadas no mês: o que foi pago é o serviço feito, não adiantamento.
  if (f['forma'] == 'Diária' && !anotadas) c.devido = c.pago - c.adiantado;
  // Sem a data de saída, no último mês o devido é o que foi pago.
  if (f['forma'] != 'Diária' && semData && saida.startsWith(mes)) c.devido = c.pago;
  return c;
}

/// Data do último pagamento, ou '' se não houve.
String _ultimoPagamento(Reg f) => [
      for (final p in lancamentosDe(_int(f['id'])!))
        if (p['tipo'] != diariasTrabalhadas && _dia(p['data']).length == 10) _dia(p['data']),
    ].fold('', (a, b) => b.compareTo(a) > 0 ? b : a);

/// Total pago aos prestadores no ano.
double pagoPrestadoresNoAno(int ano) => prestadores().fold(0, (s, f) => s + pagoNoAno(f, ano));

double pagoNoAno(Reg f, int ano) => lancamentosDe(_int(f['id'])!)
    .where((p) => p['tipo'] != diariasTrabalhadas && _dia(p['data']).startsWith('$ano-'))
    .fold(0, (s, p) => s + (_num(p['valor']) ?? 0));

/// Total pago aos funcionários no ano (folha da propriedade).
double folhaDoAno(int ano) {
  var t = 0.0;
  final ids = {for (final f in funcionarios()) _int(f['id'])};
  final lancados = [
    for (final id in ids) ...lancamentosDe(id!),
    for (final p in Db.registros('pagamentos_func'))
      if (_int(p['propriedade_id']) == Db.pid && !ids.contains(_int(p['funcionario_id'])) && !pagamentoDePrestador(p)) p,
  ];
  for (final p in lancados) {
    if (p['tipo'] != diariasTrabalhadas && _dia(p['data']).startsWith('$ano-')) t += _num(p['valor']) ?? 0;
  }
  return t;
}

Future<int> salvarFuncionario(Reg v, {int? id}) async {
  final dados = {...v, 'propriedade_id': Db.pid};
  if (id == null) return Db.inserir('funcionarios', {'ativo': true, ...dados});
  // As despesas guardam o nome da época: o antigo continua valendo.
  final antes = Db.registro('funcionarios', id);
  if (_nome(antes?['nome']) != _nome(dados['nome']) && _nome(antes?['nome']).isNotEmpty) {
    dados['nomes_antigos'] = [...(antes?['nomes_antigos'] as List?) ?? const [], antes!['nome']];
  }
  await Db.atualizar('funcionarios', id, dados);
  return id;
}

/// Lança diária trabalhada (só o que se deve) ou pagamento (vira custo de mão de obra;
/// a despesa do prestador sai na categoria dele).
Future<void> lancarPagamento(Reg f, Reg v) async {
  int? custo;
  final valor = _num(v['valor']);
  if (v['tipo'] != diariasTrabalhadas && valor != null && valor > 0 && Db.podeGravar('custos')) {
    custo = await Db.inserir('custos', {
      'pagamento': true,
      'propriedade_id': Db.pid,
      'categoria': 'Mão de obra',
      if (ehPrestador(f)) 'categoria_conta': vinculoPrestador,
      'participante': f['nome'],
      'descricao': '${v['tipo']} · ${f['nome']}',
      'valor': valor,
      'data': v['data'],
    });
  }
  await Db.inserir('pagamentos_func', {...v, 'funcionario_id': f['id'], 'propriedade_id': Db.pid, 'custo_id': custo});
}

Future<void> excluirPagamento(Reg p) async {
  final c = _int(p['custo_id']);
  if (c != null && Db.registro('custos', c) != null) await Db.excluir('custos', c);
  await Db.excluir('pagamentos_func', _int(p['id'])!);
}
