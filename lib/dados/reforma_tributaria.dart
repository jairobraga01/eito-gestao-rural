// Painel da Reforma Tributária (IBS e CBS): o faturamento dos últimos 12
// meses perto do limite de R$ 3,6 milhões (acima dele o produtor pessoa
// física é contribuinte do IBS/CBS a partir de 2027; abaixo dele pode ficar
// fora, dispensado do CNPJ até 31/12/2028 — Ato Conjunto RFB/CGIBS nº 8/2026) e quanto das despesas tem nota fiscal — só o que
// vem com nota pode gerar crédito. Não calcula o imposto: as alíquotas ainda
// dependem de regulamentação.
import 'contas_extras.dart' show textoDeLimpeza;
import 'db.dart';
import 'financeiro.dart' show categoriaCasa, relatorioFinanceiro;

double _n(Object? v) => v is num ? v.toDouble() : 0;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

const limiteProdutorRural = 3600000.0;

class PainelReforma {
  PainelReforma(this.faturamento12m, this.despesasComNota, this.despesasSemNota, this.semNota);
  final double faturamento12m, despesasComNota, despesasSemNota;

  /// Maiores despesas sem nota (para pedir a nota ao fornecedor).
  final List<Reg> semNota;

  double get percentualLimite => faturamento12m / limiteProdutorRural;
  double get totalDespesas => despesasComNota + despesasSemNota;
  double? get percentualComNota => totalDespesas <= 0 ? null : despesasComNota / totalDespesas;
}

String _dataMov(Reg m) {
  for (final k in ['pago_em', 'data', 'vencimento']) {
    final d = _dia(m[k]);
    if (d.length == 10) return d;
  }
  return '';
}

/// Receitas e despesas dos últimos 12 meses (todas as propriedades da conta).
PainelReforma painelReforma(String hoje) {
  final ano = int.parse(hoje.substring(0, 4));
  final de = DateTime.parse(hoje).subtract(const Duration(days: 365)).toIso8601String().substring(0, 10);
  final movs = [
    ...relatorioFinanceiro(ano - 1, todasPropriedades: true, fiscal: true).movimentos,
    ...relatorioFinanceiro(ano, todasPropriedades: true, fiscal: true).movimentos,
  ];
  var fat = 0.0, com = 0.0, sem = 0.0;
  final semNota = <Reg>[];
  for (final m in movs) {
    final d = _dataMov(m);
    if (d.compareTo(de) < 0 || d.compareTo(hoje) > 0) continue;
    final v = _n(m['valor']);
    if (m['tipo'] == 'Receita') {
      fat += v;
      continue;
    }
    // Mão de obra (folha) não gera crédito nem pede nota.
    if (m['categoria'] == 'Mão de obra') continue;
    // Só com o número da nota: custo trazido do rebanho e descontos da venda não têm nota.
    final nota = (m['tipo_doc'] ?? 1) == 1 && _t(m['num_doc']).trim().isNotEmpty;
    // Prestador pessoa física não dá nota; com nota (MEI ou empresa), conta.
    if (!nota && m['categoria'] == 'Prestador de Serviço') continue;
    if (!nota && m['categoria'] == categoriaCasa && textoDeLimpeza(_t(m['descricao']))) continue;
    if (nota) {
      com += v;
    } else {
      sem += v;
      semNota.add(m);
    }
  }
  semNota.sort((a, b) => _n(b['valor']).compareTo(_n(a['valor'])));
  return PainelReforma(fat, com, sem, semNota.take(20).toList());
}
