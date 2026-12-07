// Extrato do banco (OFX): lê os lançamentos do arquivo que o internet banking
// gera e confere com as contas a pagar e receber do Eito — pelo valor e pela
// data (até 7 dias de diferença). O que bate é dado como pago; o que sobra
// pode virar lançamento novo, já pago. Cada lançamento do banco guarda o seu
// identificador (fitid), para não entrar duas vezes.
import 'db.dart';
import 'financeiro.dart' show salvarConta;

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
double _n(Object? v) => v is num ? v.toDouble() : 0;
String _t(Object? v) => v == null ? '' : '$v';
String _dia(Object? v) => _t(v).length >= 10 ? _t(v).substring(0, 10) : _t(v);

class TransacaoOfx {
  TransacaoOfx(this.fitid, this.data, this.valor, this.descricao);
  final String fitid;

  /// yyyy-mm-dd
  final String data;

  /// Positivo = entrou dinheiro; negativo = saiu.
  final double valor;
  final String descricao;
  bool get entrada => valor > 0;
}

String? _tag(String bloco, String tag) {
  final m = RegExp('<$tag>([^<\\r\\n]*)', caseSensitive: false).firstMatch(bloco);
  final v = m?.group(1)?.trim();
  return v == null || v.isEmpty ? null : v;
}

/// Lê o arquivo OFX (versão SGML 1.x ou XML 2.x).
List<TransacaoOfx> lerOfx(String texto) {
  final r = <TransacaoOfx>[];
  for (final m in RegExp(r'<STMTTRN>(.*?)(?=</STMTTRN>|<STMTTRN>|</BANKTRANLIST>)', caseSensitive: false, dotAll: true)
      .allMatches(texto)) {
    final b = m.group(1)!;
    final d = _tag(b, 'DTPOSTED');
    final v = _tag(b, 'TRNAMT');
    if (d == null || v == null || d.length < 8) continue;
    final valor = double.tryParse(v.replaceAll(',', '.'));
    if (valor == null || valor == 0) continue;
    final data = '${d.substring(0, 4)}-${d.substring(4, 6)}-${d.substring(6, 8)}';
    final desc = [_tag(b, 'NAME'), _tag(b, 'MEMO')].whereType<String>().toSet().join(' · ');
    r.add(TransacaoOfx(_tag(b, 'FITID') ?? '$data|$valor|$desc', data, valor, desc));
  }
  return r;
}

enum SituacaoOfx { jaImportada, bate, nova }

class ConciliacaoOfx {
  ConciliacaoOfx(this.transacao, this.situacao, this.conta);
  final TransacaoOfx transacao;
  final SituacaoOfx situacao;

  /// Conta do Eito que bate (situação "bate") ou a que já recebeu este lançamento.
  final Reg? conta;
}

int _dias(String a, String b) => DateTime.parse(a).difference(DateTime.parse(b)).inDays.abs();

/// Confere as transações com as contas da propriedade aberta.
List<ConciliacaoOfx> conciliar(List<TransacaoOfx> transacoes) {
  final contas = [
    for (final c in Db.registros('contas'))
      if (_int(c['propriedade_id']) == Db.pid) c,
  ];
  final porFitid = {for (final c in contas) if (_t(c['fitid']).isNotEmpty) _t(c['fitid']): c};
  final usadas = <Object?>{};
  final r = <ConciliacaoOfx>[];
  for (final t in transacoes) {
    final ja = porFitid[t.fitid];
    if (ja != null) {
      r.add(ConciliacaoOfx(t, SituacaoOfx.jaImportada, ja));
      continue;
    }
    Reg? melhor;
    var dist = 8;
    for (final c in contas) {
      if (usadas.contains(c['id']) || _t(c['fitid']).isNotEmpty) continue;
      if ((c['tipo'] == 'Receita') != t.entrada) continue;
      if ((_n(c['valor']) - t.valor.abs()).abs() > 0.009) continue;
      final ref = c['pago'] == true ? _dia(c['pago_em']) : _dia(c['vencimento']);
      if (ref.length != 10) continue;
      final d = _dias(ref, t.data);
      if (d < dist) {
        dist = d;
        melhor = c;
      }
    }
    if (melhor != null) {
      usadas.add(melhor['id']);
      r.add(ConciliacaoOfx(t, SituacaoOfx.bate, melhor));
    } else {
      r.add(ConciliacaoOfx(t, SituacaoOfx.nova, null));
    }
  }
  return r;
}

/// Dá a conta como paga na data do banco e guarda o identificador do lançamento.
/// [contaBanco] é o código da conta bancária do LCDPR de onde veio o extrato.
Future<void> confirmarConciliacao(ConciliacaoOfx c, {int? contaBanco}) => Db.atualizar('contas', _int(c.conta!['id'])!, {
      'pago': true,
      'pago_em': c.transacao.data,
      'fitid': c.transacao.fitid,
      if (contaBanco != null) 'conta_banco': contaBanco,
    });

/// Cria a conta (já paga) para um lançamento do banco que não estava no Eito.
Future<int> lancarDoExtrato(TransacaoOfx t, String categoria, {int? contaBanco}) => salvarConta({
      'tipo': t.entrada ? 'Receita' : 'Despesa',
      'categoria': categoria,
      'descricao': t.descricao.isEmpty ? 'Lançamento do extrato' : t.descricao,
      'valor': t.valor.abs(),
      'vencimento': t.data,
      'pago': true,
      'pago_em': t.data,
      'tipo_doc': 6,
      'fitid': t.fitid,
      if (contaBanco != null) 'conta_banco': contaBanco,
    });
