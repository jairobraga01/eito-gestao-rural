// Funcionários: cadastro, diárias trabalhadas, salários, adiantamentos e
// outros pagamentos. Cada pagamento vai para "Quanto custa cada cabeça" (Mão de obra).
// O peão, o veterinário e o zootecnista não veem esta parte (é financeiro).
//
// funcionarios: {nome, funcao, documento, vinculo ('Temporário'|'Fixo'), telefone, admissao, forma ('Mensal'|'Diária'), salario, diaria, ativo}
// pagamentos_func: {funcionario_id, data, tipo, dias, valor, obs, custo_id}
//
// A despesa paga em "Mão de obra" ou "Vale / adiantamento" com o nome do
// funcionário também é pagamento dele. Ela não é copiada: é lida das contas,
// então alterar ou excluir a despesa já acerta a ficha dele.
import '../util/util.dart' show semAcento;
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

const formasPagamento = ['Mensal', 'Diária'];

/// Temporário: diarista, prestador de serviço... Fixo: contrato permanente.
const vinculoTemporario = 'Temporário', vinculoFixo = 'Fixo';
const funcoesTemporarias = ['Prestador de serviço', 'Diarista', 'Peão', 'Veterinário', 'Tratorista', 'Outro'];

/// Cadastro antigo não tem o vínculo: diarista é temporário.
String vinculoDe(Reg f) => switch (f['vinculo']) {
      vinculoTemporario => vinculoTemporario,
      vinculoFixo => vinculoFixo,
      _ => f['forma'] == 'Diária' ? vinculoTemporario : vinculoFixo,
    };

/// Tipos de lançamento. "Diárias trabalhadas" registra o que se deve; os demais são pagamentos.
const tiposPagamento = ['Salário', 'Diárias pagas', 'Adiantamento', '13º salário', 'Férias', 'Bônus', 'Outro'];
const diariasTrabalhadas = 'Diárias trabalhadas';

List<Reg> funcionarios({bool soAtivos = false}) => [
      for (final f in Db.registros('funcionarios'))
        if (_int(f['propriedade_id']) == Db.pid && (!soAtivos || f['ativo'] != false)) f,
    ]..sort((a, b) => _t(a['nome']).toLowerCase().compareTo(_t(b['nome']).toLowerCase()));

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

const _categoriasDoFuncionario = {'Mão de obra', 'Vale / adiantamento'};
String _nome(Object? v) => semAcento(_t(v)).trim().replaceAll(RegExp(r'\s+'), ' ');
String _digitos(Object? v) => _t(v).replaceAll(RegExp(r'\D'), '');

List<Reg> _pagosEmDespesas(Reg f, List<Reg> proprios) {
  final nomes = {_nome(f['nome']), for (final n in (f['nomes_antigos'] as List?) ?? const []) _nome(n)}..remove('');
  final cpf = _digitos(f['documento']);
  final contas = [
    for (final c in Db.registros('contas'))
      if (c['tipo'] != 'Receita' &&
          c['pago'] == true &&
          _categoriasDoFuncionario.contains(c['categoria']) &&
          _int(c['propriedade_id']) == _int(f['propriedade_id']) &&
          (nomes.contains(_nome(c['participante'])) || cpf.length == 11 && _digitos(c['participante_doc']) == cpf))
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
        'tipo': c['categoria'] == 'Mão de obra' ? 'Mão de obra' : 'Adiantamento',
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
  if (f['forma'] != 'Diária' && f['ativo'] != false) {
    // Desligado não acumula salário; admitido no meio do mês recebe os dias trabalhados.
    final salario = _num(f['salario']) ?? 0;
    final adm = _dia(f['admissao']);
    if (adm.length < 7 || adm.substring(0, 7).compareTo(mes) < 0) {
      c.devido = salario;
    } else if (adm.substring(0, 7) == mes && adm.length >= 10) {
      final a = DateTime.parse(adm);
      final diasMes = DateTime(a.year, a.month + 1, 0).day;
      c.devido = double.parse((salario * (diasMes - a.day + 1) / diasMes).toStringAsFixed(2));
    }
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
  return c;
}

/// Total pago a todos no ano (folha da propriedade).
double folhaDoAno(int ano) {
  var t = 0.0;
  final ids = {for (final f in funcionarios()) _int(f['id'])};
  final lancados = [
    for (final id in ids) ...lancamentosDe(id!),
    for (final p in Db.registros('pagamentos_func'))
      if (_int(p['propriedade_id']) == Db.pid && !ids.contains(_int(p['funcionario_id']))) p,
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

/// Lança diária trabalhada (só o que se deve) ou pagamento (vira custo de mão de obra).
Future<void> lancarPagamento(Reg f, Reg v) async {
  int? custo;
  final valor = _num(v['valor']);
  if (v['tipo'] != diariasTrabalhadas && valor != null && valor > 0 && Db.podeGravar('custos')) {
    custo = await Db.inserir('custos', {
      'pagamento': true,
      'propriedade_id': Db.pid,
      'categoria': 'Mão de obra',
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
