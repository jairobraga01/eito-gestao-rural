// Máquinas e veículos: horímetro (ou km), abastecimentos, trocas de óleo,
// revisões e consertos. Avisa quando a troca de óleo ou a revisão estão
// perto pelo horímetro e lança o gasto em "Quanto custa cada cabeça"
// (Combustível e máquinas) para quem pode lançar custos.
//
// maquinas: {nome, tipo, unidade ('h' ou 'km'), intervalo_oleo, intervalo_revisao}
// manutencoes: {maquina_id, data, tipo, horimetro, litros, valor, obs, custo_id}
import 'db.dart';

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double? _num(Object? v) => v is num ? v.toDouble() : null;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

const tiposMaquina = ['Trator', 'Caminhonete', 'Moto', 'Caminhão', 'Implemento', 'Gerador', 'Outro'];
const tiposManutencao = ['Abastecimento', 'Troca de óleo', 'Revisão', 'Conserto', 'Peças', 'Outro'];

List<Reg> maquinas() => [
      for (final m in Db.registros('maquinas'))
        if (_int(m['propriedade_id']) == Db.pid) m,
    ]..sort((a, b) => _t(a['nome']).toLowerCase().compareTo(_t(b['nome']).toLowerCase()));

List<Reg> manutencoesDa(int maquinaId) => [
      for (final x in Db.registros('manutencoes'))
        if (_int(x['maquina_id']) == maquinaId) x,
    ]..sort((a, b) {
        final c = _dia(b['data']).compareTo(_dia(a['data']));
        return c != 0 ? c : (_num(b['horimetro']) ?? 0).compareTo(_num(a['horimetro']) ?? 0);
      });

class SituacaoMaquina {
  SituacaoMaquina(this.maquina, this.horimetro, this.faltaOleo, this.faltaRevisao, this.gastoAno, this.litrosAno, this.consumo);
  final Reg maquina;
  final double? horimetro;

  /// Horas (ou km) até a próxima troca de óleo / revisão (negativo = passou).
  final double? faltaOleo, faltaRevisao;
  final double gastoAno, litrosAno;

  /// Litros por hora (ou km por litro, para quem marca km) no ano.
  final double? consumo;

  String get unidade => _t(maquina['unidade']).isEmpty ? 'h' : _t(maquina['unidade']);

  /// Precisa de atenção: falta menos de 10% do intervalo.
  bool get alerta {
    bool perto(double? falta, Object? intervalo) {
      final i = _num(intervalo);
      return falta != null && i != null && falta <= i * 0.1;
    }

    return perto(faltaOleo, maquina['intervalo_oleo']) || perto(faltaRevisao, maquina['intervalo_revisao']);
  }
}

SituacaoMaquina situacaoMaquina(Reg m, String hoje) {
  final l = manutencoesDa(_int(m['id'])!);
  double? hor;
  for (final x in l) {
    final h = _num(x['horimetro']);
    if (h != null && (hor == null || h > hor)) hor = h;
  }
  final atual = hor;
  double? ultima(String tipo) {
    double? u;
    for (final x in l) {
      final h = _num(x['horimetro']);
      if (x['tipo'] == tipo && h != null && (u == null || h > u)) u = h;
    }
    return u;
  }

  double? menorHorimetro() {
    double? u;
    for (final x in l) {
      final h = _num(x['horimetro']);
      if (h != null && (u == null || h < u)) u = h;
    }
    return u;
  }

  double? falta(String tipo, Object? intervalo) {
    final i = _num(intervalo);
    if (i == null || i <= 0 || atual == null) return null;
    // Sem troca nem horímetro inicial: conta do primeiro horímetro lançado
    // (máquina usada não começa do zero).
    final u = ultima(tipo) ?? _num(m['horimetro_inicial']) ?? menorHorimetro();
    if (u == null) return null;
    return u + i - atual;
  }

  final ano = hoje.substring(0, 4);
  var gasto = 0.0, litros = 0.0;
  double? h0, h1;
  for (final x in l) {
    if (!_dia(x['data']).startsWith(ano)) continue;
    gasto += _num(x['valor']) ?? 0;
    final h = _num(x['horimetro']);
    if (h != null) {
      h0 = h0 == null || h < h0 ? h : h0;
      h1 = h1 == null || h > h1 ? h : h1;
    }
    if (x['tipo'] == 'Abastecimento') litros += _num(x['litros']) ?? 0;
  }
  final uso = h0 == null || h1 == null ? 0.0 : h1 - h0;
  final unidade = _t(m['unidade']).isEmpty ? 'h' : _t(m['unidade']);
  final consumo = uso <= 0 || litros <= 0 ? null : (unidade == 'km' ? uso / litros : litros / uso);
  return SituacaoMaquina(m, atual, falta('Troca de óleo', m['intervalo_oleo']), falta('Revisão', m['intervalo_revisao']),
      gasto, litros, consumo);
}

Future<int> salvarMaquina(Reg v, {int? id}) async {
  final dados = {...v, 'propriedade_id': Db.pid};
  if (id == null) return Db.inserir('maquinas', dados);
  await Db.atualizar('maquinas', id, dados);
  return id;
}

/// Lança a manutenção e, com valor, o custo em "Combustível e máquinas".
Future<void> lancarManutencao(Reg maquina, Reg v) async {
  final valor = _num(v['valor']);
  int? custo;
  if (valor != null && valor > 0 && Db.podeGravar('custos')) {
    custo = await Db.inserir('custos', {
      'pagamento': true,
      'propriedade_id': Db.pid,
      'categoria': 'Combustível e máquinas',
      'descricao': '${v['tipo']} · ${maquina['nome']}',
      'valor': valor,
      'data': v['data'],
    });
  }
  await Db.inserir('manutencoes', {...v, 'maquina_id': maquina['id'], 'propriedade_id': Db.pid, 'custo_id': custo});
}

/// Cria o custo de um lançamento que entrou sem ele (feito por quem não grava custos).
Future<void> levarParaCustos(Reg maquina, Reg x) async {
  final valor = _num(x['valor']);
  if (valor == null || valor <= 0 || x['custo_id'] != null || !Db.podeGravar('custos')) return;
  final custo = await Db.inserir('custos', {
    'pagamento': true,
    'propriedade_id': Db.pid,
    'categoria': 'Combustível e máquinas',
    'descricao': '${x['tipo']} · ${maquina['nome']}',
    'valor': valor,
    'data': x['data'],
  });
  await Db.atualizar('manutencoes', _int(x['id'])!, {'custo_id': custo});
}

Future<void> excluirManutencao(Reg x) async {
  final c = _int(x['custo_id']);
  if (c != null && Db.registro('custos', c) != null && Db.podeGravar('custos')) await Db.excluir('custos', c);
  await Db.excluir('manutencoes', _int(x['id'])!);
}
