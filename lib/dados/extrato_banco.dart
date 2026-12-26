// Print ou PDF do extrato do banco, com um movimento em cada bloco:
//
//   Pix - Enviado -R$ 500,00 >
//   22/12 16:35 Maria Modelo
//
// Cada pagamento vira uma despesa e cada recebimento uma receita, com nome,
// data e valor. Saldo, resgate e aplicação são dinheiro da própria pessoa.
import '../util/util.dart' show semAcento;
import 'db.dart';
import 'financeiro.dart' show contas;
import 'lista_contas.dart';
import 'nota_compra.dart' show lerValor;

class ExtratoBanco {
  const ExtratoBanco({required this.contas, this.ilegiveis = 0, this.fora = const []});
  final List<ContaColada> contas;

  /// Movimentos com o valor mal lido na foto, que ficaram sem lançar.
  final int ilegiveis;

  /// Nomes dos movimentos que não são despesa nem receita ("Resgate Poupança").
  final List<String> fora;
}

final _cifrao = RegExp(r'([-–—+]?)\s*R[\$S]\s*([-–—+]?)\s*(\d[\d.,]*)?');
final _valorCerto = RegExp(r'^(?:\d{1,3}(?:\.\d{3})+|\d+),\d{2}$');
final _detalhe = RegExp(r'^\W*(\d{1,2})/(\d{1,2})(?:/(\d{4}|\d{2}))?(?!\d)\s*(?:\d{1,2}[:.h]\d{2})?\s*(.*)$');
const _meses = ['JANEIRO', 'FEVEREIRO', 'MARCO', 'ABRIL', 'MAIO', 'JUNHO', 'JULHO', 'AGOSTO', 'SETEMBRO', 'OUTUBRO', 'NOVEMBRO', 'DEZEMBRO'];
final _diaExtenso = RegExp('^\\W*(\\d{1,2})\\s+(?:DE\\s+)?(${_meses.join('|')})\\s+(?:DE\\s+)?(\\d{4})\\b');

/// Onde começa o nome do movimento: antes dele a foto traz o desenho do banco ("OX)").
final _movimento = RegExp(r'\b(?:PIX|TED|DOC|TRANSFERENCIA|TRANSF|PAGAMENTO|PAGTO|COMPRA|TARIFA|BOLETO|DEBITO|CREDITO|DEPOSITO|'
    r'SAQUE|RESGATE|APLICACAO|SALDO|POUPANCA|ESTORNO|DEVOLUCAO)\b');
final _proprio = RegExp(r'\b(?:SALDO|RESGATE|APLICACAO|POUPANCA|RENDE|INVESTIMENTO|SAQUE|ESTORNO|DEVOLUCAO|DEVOLVID[OA]|REJEITAD[OA]|LIMITE)\b');
final _entrou = RegExp(r'\b(?:RECEBID[OA]|RECEBIMENTO|DEPOSITO|CREDITO)\b');
final _saiu = RegExp(r'\b(?:ENVIAD[OA]|PAGAMENTO|PAGTO|COMPRA|TARIFA|BOLETO|DEBITO)\b');

String _semSeta(String s) => s.replaceAll(RegExp(r'[\s>›»]+$'), '').trim();

String? _iso(int ano, int mes, int dia) {
  final d = DateTime.utc(ano, mes, dia);
  return d.month == mes && d.day == dia ? d.toIso8601String().substring(0, 10) : null;
}

/// Null quando o texto não é um extrato. [hoje] (aaaa-mm-dd) dá o ano das datas curtas.
ExtratoBanco? lerExtratoBanco(String texto, {String? hoje}) {
  final h = DateTime.parse(hoje ?? DateTime.now().toIso8601String().substring(0, 10));
  final linhas = texto.split(RegExp(r'\r\n|\r|\n')).map((l) => l.trim()).toList();
  final maiusculas = [for (final l in linhas) semAcento(l).toUpperCase()];
  final contasLidas = <ContaColada>[];
  final fora = <String>[];
  var ilegiveis = 0, comDetalhe = 0;
  ({int ano, int mes, int dia})? titulo; // "21 DEZEMBRO DE 2026", vale para as linhas de baixo

  String? data(RegExpMatch? m) {
    final t = titulo;
    if (m == null) return t == null ? null : _iso(t.ano, t.mes, t.dia);
    final dia = int.parse(m[1]!), mes = int.parse(m[2]!);
    if (m[3] case final a?) return _iso(a.length == 2 ? 2000 + int.parse(a) : int.parse(a), mes, dia);
    // Sem o ano: o do título do dia; senão o último que já passou (com folga para agendados).
    if (t != null) return _iso(mes == 12 && t.mes == 1 ? t.ano - 1 : t.ano, mes, dia);
    final futuro = DateTime(h.year, mes, dia).difference(h).inDays > 31;
    return _iso(futuro ? h.year - 1 : h.year, mes, dia);
  }

  for (var i = 0; i < linhas.length; i++) {
    final u = maiusculas[i];
    if (_diaExtenso.firstMatch(u) case final d?) {
      titulo = (ano: int.parse(d[3]!), mes: _meses.indexOf(d[2]!) + 1, dia: int.parse(d[1]!));
      continue;
    }
    final valor = _cifrao.firstMatch(u);
    final mov = _movimento.firstMatch(u);
    if (valor == null || mov == null || mov.start >= valor.start) continue;

    // Data, hora e nome na linha de baixo; o nome comprido segue em mais uma.
    var k = i + 1;
    while (k < linhas.length && linhas[k].isEmpty) {
      k++;
    }
    final det = k < linhas.length && !maiusculas[k].contains(_cifrao) ? _detalhe.firstMatch(linhas[k]) : null;
    if (det != null) comDetalhe++;

    final nomeMov = linhas[i].substring(mov.start, valor.start).replaceAll(RegExp(r'[\s\-–—+]+$'), '');
    final movU = u.substring(mov.start, valor.start);
    if (_proprio.hasMatch(movU)) {
      if (!movU.startsWith('SALDO')) fora.add(nomeMov);
      continue;
    }
    final sinal = '${valor[1]}${valor[2]}';
    final receita = _entrou.hasMatch(movU) && !sinal.contains(RegExp('[-–—]'));
    if (!receita && !_saiu.hasMatch(movU) && !sinal.contains(RegExp('[-–—]'))) {
      fora.add(nomeMov);
      continue;
    }
    final numero = valor[3] ?? '';
    final v = _valorCerto.hasMatch(numero) ? lerValor(numero) : null;
    if (v == null || v <= 0) {
      ilegiveis++;
      continue;
    }
    var quem = det == null ? '' : _semSeta(det[4]!);
    if (quem.isNotEmpty && k + 1 < linhas.length) {
      final resto = maiusculas[k + 1];
      final continua = RegExp(r'^[A-Z][A-Z .&/\-]*[>›»\s]*$').hasMatch(resto) &&
          !_movimento.hasMatch(resto) &&
          !RegExp(r'^(?:CONTA|EXTRATO|HOJE|ONTEM)\b').hasMatch(resto);
      if (continua) quem = '$quem ${_semSeta(linhas[k + 1])}';
    }
    contasLidas.add(ContaColada(
      receita: receita,
      participante: quem.isEmpty ? null : quem,
      descricao: movU.startsWith('PIX') ? 'Pix' : nomeMov,
      valor: v,
      data: data(det),
    ));
  }
  final ehExtrato = comDetalhe >= 2 || (comDetalhe == 1 && maiusculas.any((l) => RegExp(r'\bEXTRATO\b').hasMatch(l)));
  return ehExtrato ? ExtratoBanco(contas: contasLidas, ilegiveis: ilegiveis, fora: fora) : null;
}

/// Pagamento do banco que já está em Despesas e Receitas: mesmo valor, até 3
/// dias de diferença e nome parecido (o banco corta e completa os nomes:
/// "Loja Modelo" e "Loja Modelo Produtos Agr"). A descrição "Pix" não serve
/// para comparar, porque é igual em todos.
bool pagamentoJaLancado(ContaColada c, String dataTela) => _parecidas(c, dataTela, 3).isNotEmpty;

/// A conta em aberto que este pagamento quitou, para dar baixa em vez de lançar
/// de novo. Com o mesmo nome vale até um mês de diferença do vencimento (conta
/// paga atrasada ou adiantada); sem nome para comparar, 3 dias. [usadas]: contas
/// já escolhidas por outro movimento do mesmo extrato.
Reg? contaAbertaDoPagamento(ContaColada c, String dataTela, {Set<Object?> usadas = const {}}) {
  if (c.paraConta(dataTela)['pago'] != true) return null;
  final perto = _parecidas(c, dataTela, 3);
  // Este pagamento já está lançado como pago.
  if (perto.any((p) => p.conta['pago'] == true)) return null;
  final abertas = [
    for (final p in _parecidas(c, dataTela, 31))
      if (p.conta['pago'] != true &&
          '${p.conta['cartao'] ?? ''}'.isEmpty &&
          !usadas.contains(p.conta['id']) &&
          (p.mesmoNome || p.dias <= 3))
        p,
  ]..sort((a, b) => a.mesmoNome != b.mesmoNome ? (a.mesmoNome ? -1 : 1) : a.dias.compareTo(b.dias));
  return abertas.firstOrNull?.conta;
}

/// Deixa pronta a baixa de cada conta em aberto que os movimentos quitaram.
void acharContasAbertas(Iterable<ContaColada> movimentos, String dataTela) {
  final usadas = <Object?>{};
  for (final c in movimentos) {
    c.aberta = contaAbertaDoPagamento(c, dataTela, usadas: usadas);
    c.darBaixa = c.aberta != null;
    if (c.aberta case final a?) usadas.add(a['id']);
  }
}

/// Contas de mesmo tipo e valor, com nome que não contradiz, até [ate] dias de diferença.
List<({Reg conta, int dias, bool mesmoNome})> _parecidas(ContaColada c, String dataTela, int ate) {
  final nova = c.paraConta(dataTela);
  final dia = DateTime.tryParse('${nova['pago_em'] ?? nova['vencimento']}');
  if (dia == null) return const [];
  String primeira(Object? nome) => RegExp('[a-z0-9]{3,}').firstMatch(semAcento('${nome ?? ''}'))?[0] ?? '';
  final quem = primeira(c.participante);
  final r = <({Reg conta, int dias, bool mesmoNome})>[];
  for (final x in contas()) {
    if (x['tipo'] != nova['tipo'] || (((x['valor'] as num?) ?? 0) - c.valor).abs() > 0.004) continue;
    final outro = primeira(x['participante']);
    if (quem.isNotEmpty && outro.isNotEmpty && quem != outro) continue;
    final d = DateTime.tryParse('${(x['pago'] == true ? x['pago_em'] : null) ?? x['vencimento'] ?? ''}');
    final dias = d?.difference(dia).inDays.abs();
    if (dias != null && dias <= ate) r.add((conta: x, dias: dias, mesmoNome: quem.isNotEmpty && quem == outro));
  }
  return r;
}
