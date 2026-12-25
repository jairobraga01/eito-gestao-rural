// Funcionários: cadastro, diárias trabalhadas, salários, adiantamentos e
// outros pagamentos. Cada pagamento vai para "Quanto custa cada cabeça" (Mão de obra).
// O peão, o veterinário e o zootecnista não veem esta parte (é financeiro).
//
// funcionarios: {nome, funcao, telefone, admissao, forma ('Mensal'|'Diária'), salario, diaria, ativo}
// pagamentos_func: {funcionario_id, data, tipo, dias, valor, obs, custo_id}
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

const formasPagamento = ['Mensal', 'Diária'];

/// Tipos de lançamento. "Diárias trabalhadas" registra o que se deve; os demais são pagamentos.
const tiposPagamento = ['Salário', 'Diárias pagas', 'Adiantamento', '13º salário', 'Férias', 'Bônus', 'Outro'];
const diariasTrabalhadas = 'Diárias trabalhadas';

List<Reg> funcionarios({bool soAtivos = false}) => [
      for (final f in Db.registros('funcionarios'))
        if (_int(f['propriedade_id']) == Db.pid && (!soAtivos || f['ativo'] != false)) f,
    ]..sort((a, b) => _t(a['nome']).toLowerCase().compareTo(_t(b['nome']).toLowerCase()));

List<Reg> lancamentosDe(int funcionarioId) => [
      for (final p in Db.registros('pagamentos_func'))
        if (_int(p['funcionario_id']) == funcionarioId) p,
    ]..sort((a, b) => _dia(b['data']).compareTo(_dia(a['data'])));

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
  for (final p in lancamentosDe(_int(f['id'])!)) {
    if (!_dia(p['data']).startsWith(mes)) continue;
    final v = _num(p['valor']) ?? 0;
    if (p['tipo'] == diariasTrabalhadas) {
      c.dias += _num(p['dias']) ?? 0;
      if (f['forma'] == 'Diária') c.devido += v;
      continue;
    }
    c.pago += v;
    if (p['tipo'] == 'Adiantamento') c.adiantado += v;
  }
  return c;
}

/// Total pago a todos no ano (folha da propriedade).
double folhaDoAno(int ano) {
  var t = 0.0;
  for (final p in Db.registros('pagamentos_func')) {
    if (_int(p['propriedade_id']) != Db.pid || p['tipo'] == diariasTrabalhadas) continue;
    if (_dia(p['data']).startsWith('$ano-')) t += _num(p['valor']) ?? 0;
  }
  return t;
}

Future<int> salvarFuncionario(Reg v, {int? id}) async {
  final dados = {...v, 'propriedade_id': Db.pid};
  if (id == null) return Db.inserir('funcionarios', {'ativo': true, ...dados});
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
