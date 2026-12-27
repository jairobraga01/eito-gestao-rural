// Dívidas da propriedade (parcelas) e ônus reais (garantias sobre os bens).
import 'contas_extras.dart' show noMesFechado;
import 'db.dart';
import 'financeiro.dart' show contaParecida;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _n(Object? v) => v is num ? v.toDouble() : 0;
String _t(Object? v) => v == null ? '' : '$v';

const tiposDivida = ['Custeio', 'Investimento', 'Comercialização', 'Empréstimo', 'Fornecedor', 'Arrendamento', 'Outra'];
const tiposOnus = ['Nenhum', 'Hipoteca', 'Alienação fiduciária', 'Penhor rural', 'Penhor pecuário', 'Penhor de safra', 'Aval/fiança', 'Outro'];

/// Dívidas da propriedade aberta ([todasPropriedades]: de todas, como no dossiê de crédito).
List<Reg> dividas({bool todasPropriedades = false}) => [
      for (final d in Db.registros('dividas'))
        if (todasPropriedades || _int(d['propriedade_id']) == Db.pid) d,
    ]..sort((a, b) {
        final q = (quitada(a) ? 1 : 0).compareTo(quitada(b) ? 1 : 0);
        return q != 0 ? q : _t(proximaParcela(a)?['vencimento']).compareTo(_t(proximaParcela(b)?['vencimento']));
      });

List<Map<String, Object?>> parcelas(Reg d) => [
      for (final p in (d['parcelas'] as List?) ?? const []) Map<String, Object?>.from(p as Map),
    ];

/// Parcelas iguais a cada [intervaloMeses], a partir do primeiro vencimento.
List<Map<String, Object?>> gerarParcelas(double total, int quantidade, String primeiro, {int intervaloMeses = 12}) {
  if (quantidade <= 0) return [];
  final base = DateTime.parse(primeiro);
  // Em centavos inteiros: com double, 1.009,80 em 10 dava 9 × 100,97 + 101,07.
  final centavos = (total * 100).round();
  final cada = centavos ~/ quantidade;
  final valor = cada / 100;
  return [
    for (var i = 0; i < quantidade; i++)
      {
        'vencimento': _iso(_somaMeses(base, i * intervaloMeses)),
        // A última leva os centavos que sobram.
        'valor': i == quantidade - 1 ? (centavos - cada * (quantidade - 1)) / 100 : valor,
        'pago': false,
      },
  ];
}

DateTime _somaMeses(DateTime d, int meses) {
  final m = d.month - 1 + meses;
  final ano = d.year + m ~/ 12, mes = m % 12 + 1;
  final ultimo = DateTime(ano, mes + 1, 0).day;
  return DateTime(ano, mes, d.day > ultimo ? ultimo : d.day);
}

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

double saldoDevedor(Reg d) => parcelas(d).where((p) => p['pago'] != true).fold(0, (s, p) => s + _n(p['valor']));
double totalPago(Reg d) => parcelas(d).where((p) => p['pago'] == true).fold(0, (s, p) => s + _n(p['valor']));
bool quitada(Reg d) => parcelas(d).isNotEmpty && parcelas(d).every((p) => p['pago'] == true);
Map<String, Object?>? proximaParcela(Reg d) {
  final abertas = parcelas(d).where((p) => p['pago'] != true).toList()
    ..sort((a, b) => _t(a['vencimento']).compareTo(_t(b['vencimento'])));
  return abertas.firstOrNull;
}

/// Ônus ainda valendo: dívida com garantia que não foi quitada nem baixada.
bool onusAtivo(Reg d) {
  final tipo = _t(d['onus']);
  return tipo.isNotEmpty && tipo != 'Nenhum' && !quitada(d) && d['onus_baixado'] != true;
}

class ParcelaAberta {
  ParcelaAberta(this.divida, this.indice, this.vencimento, this.valor);
  final Reg divida;
  final int indice;
  final String vencimento;
  final double valor;
}

/// Parcelas em aberto vencidas ou vencendo até [dias] dias depois de [hoje].
List<ParcelaAberta> parcelasAVencer(String hoje, {int dias = 90, bool todasPropriedades = false}) {
  final limite = _iso(DateTime.parse(hoje).add(Duration(days: dias)));
  final r = <ParcelaAberta>[];
  for (final d in dividas(todasPropriedades: todasPropriedades)) {
    final ps = parcelas(d);
    for (var i = 0; i < ps.length; i++) {
      final v = _t(ps[i]['vencimento']);
      if (ps[i]['pago'] != true && v.isNotEmpty && v.compareTo(limite) <= 0) r.add(ParcelaAberta(d, i, v, _n(ps[i]['valor'])));
    }
  }
  return r..sort((a, b) => a.vencimento.compareTo(b.vencimento));
}

// ---------- Parcela paga no Saldo em Caixa ----------

/// Categoria da parcela paga nas despesas. Sai do caixa e do resultado, mas
/// fica fora do LCDPR e do Imposto de Renda: pagar o empréstimo não é despesa
/// da atividade rural (só os juros são; quem separa é o contador).
const categoriaFinanciamento = 'Parcela de financiamento';

/// Liga a despesa à parcela: o vencimento não muda quando as que faltam são
/// geradas de novo, a posição muda.
/// Duas parcelas no mesmo dia: a segunda leva ":2" no fim, a terceira ":3".
List<(String origem, Map<String, Object?> parcela)> _comOrigem(Object? dividaId, List<Map<String, Object?>> ps) {
  final vezes = <String, int>{};
  return [
    for (final p in ps)
      () {
        final v = _t(p['vencimento']), n = vezes[v] = (vezes[v] ?? 0) + 1;
        return ('divida:$dividaId:$v${n == 1 ? '' : ':$n'}', p);
      }(),
  ];
}

/// A despesa paga de uma parcela, no formato das contas.
Reg contaDaParcela(Reg d, Map<String, Object?> p, String origem) {
  final credor = _t(d['credor']);
  return {
    'propriedade_id': d['propriedade_id'],
    'tipo': 'Despesa',
    'categoria': categoriaFinanciamento,
    'descricao': 'Parcela de ${_t(d['tipo']).isEmpty ? 'dívida' : _t(d['tipo']).toLowerCase()}${credor.isEmpty ? '' : ' · $credor'}',
    'participante': credor.isEmpty ? null : credor,
    'num_doc': d['contrato'],
    'valor': _n(p['valor']),
    'vencimento': _t(p['vencimento']),
    'pago': true,
    'pago_em': _t(p['pago_em']).isEmpty ? _t(p['vencimento']) : _t(p['pago_em']),
    'tipo_doc': 6,
    'origem': origem,
  };
}

/// Parcelas pagas da fazenda aberta que não saíram do caixa: as pagas antes de
/// o app fazer isso, as que parecem repetidas e as de mês fechado.
List<Reg> parcelasForaDoCaixa() {
  final ja = {for (final c in Db.registros('contas')) _t(c['origem'])};
  return [
    for (final d in dividas())
      for (final (o, p) in _comOrigem(d['id'], parcelas(d)))
        if (p['pago'] == true && p['fora_caixa'] != true && _n(p['valor']) > 0 && !ja.contains(o)) contaDaParcela(d, p, o),
  ];
}

/// O produtor disse que a parcela já está lançada de outro jeito.
Future<void> parcelaJaLancada(String origem) async {
  final d = Db.registro('dividas', int.tryParse(origem.split(':').elementAtOrNull(1) ?? ''));
  if (d == null) return;
  await Db.atualizar('dividas', _int(d['id'])!, {
    'parcelas': [for (final (o, p) in _comOrigem(d['id'], parcelas(d))) o == origem ? {...p, 'fora_caixa': true} : p],
  });
}

/// Depois de mudar as parcelas de uma dívida ([antes] = como estavam): a que
/// foi paga agora sai do caixa, a desmarcada volta. A que parece já lançada à
/// mão ou cai em mês fechado espera em "Pagamentos para conferir".
Future<void> acertarParcelasNoCaixa(int dividaId, List<Map<String, Object?>> antes) async {
  final d = Db.registro('dividas', dividaId);
  if (d == null || !Db.podeGravar('contas')) return;
  final velhas = {for (final (o, p) in _comOrigem(d['id'], antes)) o: p};
  final lancadas = {for (final c in Db.registros('contas')) if (_t(c['origem']).startsWith('divida:$dividaId:')) _t(c['origem']): c};
  for (final (o, p) in _comOrigem(d['id'], parcelas(d))) {
    final conta = lancadas[o];
    if (p['pago'] != true) {
      if (conta != null) await Db.excluir('contas', _int(conta['id'])!, lixeira: false);
      continue;
    }
    final nova = contaDaParcela(d, p, o);
    if (conta != null) {
      if (conta['pago_em'] != nova['pago_em']) await Db.atualizar('contas', _int(conta['id'])!, {'pago': true, 'pago_em': nova['pago_em']});
    } else if (velhas[o]?['pago'] != true && p['fora_caixa'] != true && contaParecida(nova) == null && !noMesFechado(_t(nova['pago_em']))) {
      await Db.inserir('contas', nova);
    }
  }
}

/// Marca ou desmarca o pagamento de uma parcela. A paga sai do Saldo em Caixa.
Future<void> pagarParcela(Reg divida, int indice, bool pago, {String? data}) async {
  final antes = parcelas(divida), ps = parcelas(divida);
  if (indice < 0 || indice >= ps.length) return;
  ps[indice] = {...ps[indice], 'pago': pago, 'pago_em': pago ? data : null}..remove('fora_caixa');
  final id = _int(divida['id'])!;
  await Db.atualizar('dividas', id, {'parcelas': ps});
  await acertarParcelasNoCaixa(id, antes);
}
