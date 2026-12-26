// Leitura do comprovante de Pix (ou TED) pela foto, print ou PDF: valor, data
// e quem recebeu. Cada banco usa um rótulo ("Favorecido", "Para", "Quem
// recebeu", "Dados do recebedor"...), com o dado na mesma linha ou na de baixo.
import '../util/util.dart' show semAcento;
import 'nota_compra.dart' show lerValor;

class ComprovantePix {
  const ComprovantePix({this.valor, this.participante = '', this.documento, this.empresa, this.data, this.descricao = 'Pix', this.recebido = false});
  final double? valor;

  /// A outra parte: quem recebeu o dinheiro ou, num Pix [recebido], quem pagou.
  /// Vazio quando não deu para ler, para nunca trocar um pelo outro.
  final String participante;

  /// CPF ou CNPJ do [participante], só quando aparece inteiro.
  final String? documento;

  /// true = CNPJ, false = CPF (mesmo escondido, "***.111.222-**"), null = não diz.
  final bool? empresa;

  /// aaaa-mm-dd.
  final String? data;

  /// Mensagem escrita no Pix; sem ela, "Pix" ou "TED".
  final String descricao;

  /// O dinheiro entrou ("Pix recebido"): é receita.
  final bool recebido;
}

final _ehPix = RegExp(r'\bPIX\b|\bTED\b|\bTRANSFERENCIA\b');
final _marca = RegExp(r'\bCOMPROVANTE\b|^\W*(?:PIX|TED|TRANSFERENCIA)\s+(?:ENVIAD|REALIZAD|EFETUAD|FEIT|CONCLUID|RECEBID)[OA]\b|'
    r'\bID (?:DA|DE) TRANSACAO\b|\bFAVORECIDO\b|\bDESTINATARIO\b|\bRECEBEDOR\b|\bQUEM RECEBEU\b', multiLine: true);
final _notaFiscal = RegExp(r'\bDANFE\b|\bCUPOM FISCAL\b|\bNFC-?E\b|\bDOCUMENTO AUXILIAR\b');
final _recebido = RegExp(r'\b(?:PIX|TED|TRANSFERENCIA)\s+RECEBID[OA]\b|\bVOCE RECEBEU\b');

const _fim = r'\b\s*[:\-–]?\s*';
final _quemRecebeu = RegExp(r'^(?:(?:DADOS|NOME)\s+D[EOA]\s+)?'
    r'(?:QUEM\s+(?:VAI\s+)?RECEBEU?|RECEBEDOR|FAVORECIDO|DESTINATARIO|BENEFICIARIO|DESTINO|'
    r'(?:(?:PIX|TED|TRANSFERENCIA|PAGAMENTO)\s+)?(?:PAGO|PAGA|ENVIAD[OA]|TRANSFERID[OA]|REALIZAD[OA]|FEIT[OA])\s+PARA|'
    r'VOCE\s+(?:PAGOU|ENVIOU|TRANSFERIU)\b.*\bPARA|PARA)'
    '$_fim');
final _quemPagou = RegExp(r'^(?:(?:DADOS|NOME)\s+D[EOA]\s+)?'
    r'(?:QUEM\s+(?:PAGOU|ENVIOU|TRANSFERIU)|PAGADOR|ORIGEM|REMETENTE|CLIENTE|SOLICITANTE|DEBITADO|DE)'
    '$_fim');
final _nome = RegExp('^(?:NOME(?:\\s+(?:COMPLETO|FANTASIA))?|RAZAO SOCIAL)$_fim');

/// Começo de linha que é outro campo do comprovante, nunca um nome.
final _outroCampo = RegExp(r'^(?:CPF|CNPJ|INSTITUICAO|BANCO|AGENCIA|AG|CONTA|CC|CHAVE|TIPO|VALOR|DATA|HORA|HORARIO|PIX|TED|ID|'
    r'AUTENTICACAO|FORMA|TARIFA|SALDO|MENSAGEM|DESCRICAO|IDENTIFICADOR|COMPROVANTE|TRANSFERENCIA|SOBRE|DADOS|NOME|ISPB|'
    // Rodapé: "Para mais informações", "Para sua segurança", "Para a conta".
    r'ACORDO|MAIS|MAIORES|QUALQUER|DUVIDAS?|SUA|SEU|A|O|AS|OS|CONSULTAR|FALAR|VERIFICAR|CONFERIR|OBTER|ATENDIMENTO|SAC|OUVIDORIA)\b');

final _dinheiro = RegExp(r'(\d{1,3}(?:\.\d{3})+(?:,\d{2})?|\d+(?:,\d{2})?)(?![\d.,/\-]*\d)');
final _comCifrao = RegExp(r'R[\$S]\s*(\d{1,3}(?:\.\d{3})+(?:,\d{2})?|\d+(?:,\d{2})?)(?!\d)');
final _rotuloValor = RegExp(r'^(?:VALOR|QUANTIA)\b(?!.*\b(?:TARIFA|DESCONTO|JUROS|MULTA|LIMITE|SALDO)\b)');
final _naoEhValor = RegExp(r'\b(?:TARIFA|SALDO|LIMITE|DESCONTO|JUROS|MULTA)\b');

const _meses = ['JAN', 'FEV', 'MAR', 'ABR', 'MAI', 'JUN', 'JUL', 'AGO', 'SET', 'OUT', 'NOV', 'DEZ'];

String? _data(String t) {
  final n = RegExp(r'\b(\d{2})[/.](\d{2})[/.](\d{4}|\d{2})\b(?![/.\-]\d)').firstMatch(t);
  final m = RegExp('\\b(\\d{1,2})\\s*(?:DE\\s+|[/\\-.]\\s*)?(${_meses.join('|')})[A-Z]*\\.?\\s*(?:DE\\s+|[/\\-]\\s*)?(\\d{4})\\b').firstMatch(t);
  final (dia, mes, ano) = n != null
      ? (int.parse(n[1]!), int.parse(n[2]!), int.parse(n[3]!))
      : m != null
          ? (int.parse(m[1]!), _meses.indexOf(m[2]!) + 1, int.parse(m[3]!))
          : (0, 0, 0);
  final d = DateTime.utc(ano < 100 ? ano + 2000 : ano, mes, dia);
  if (dia == 0 || d.month != mes || d.day != dia) return null;
  return d.toIso8601String().substring(0, 10);
}

/// Nome limpo, ou vazio quando a linha não é um nome.
String _nomeLimpo(String s) {
  // "Loja Modelo - CNPJ 00.000..." e "Loja Modelo ***.111.222-**": fica só o nome.
  final t = s
      .replaceFirst(RegExp(r'\s*[-–|(]?\s*(?:\b(?:CPF|CNPJ)\b.*|[*•\d][*•\d.]{2,}[-/*•\d.]*.*)$', caseSensitive: false), '')
      .replaceAll(RegExp(r'^[\s:;,.\-–|]+|[\s:;,\-–|]+$'), '');
  final u = semAcento(t).toUpperCase();
  if (t.contains('@') || t.contains(r'R$') || _outroCampo.hasMatch(u)) return '';
  return RegExp(r'[A-Z]{3}').hasMatch(u) || RegExp(r'^[A-Z]{2} [A-Z]').hasMatch(u) ? t : '';
}

final _cnpj = RegExp(r'\d{2}\.?\d{3}\.?\d{3}/\d{4}-?\d{2}(?!\d)');
final _cpf = RegExp(r'(?<!\d)\d{3}\.\d{3}\.\d{3}-\d{2}(?!\d)');

/// Documento da pessoa: na linha do nome [i] ou logo abaixo, antes do quadro do [outro].
(String?, bool?) _documento(List<String> maiusculas, int i, RegExp outro) {
  for (var k = i; k < maiusculas.length && k <= i + 4; k++) {
    final u = maiusculas[k];
    if (k > i && outro.hasMatch(u)) break;
    if (_cnpj.firstMatch(u) case final m?) return (m[0], true);
    if (_cpf.firstMatch(u) case final m?) return (m[0], false);
    final temCpf = RegExp(r'\bCPF\b').hasMatch(u), temCnpj = RegExp(r'\bCNPJ\b').hasMatch(u);
    if (temCpf != temCnpj) return (null, temCnpj);
    if (RegExp(r'[*•]+\.?\d{3}\.?\d{3}').hasMatch(u)) return (null, false);
  }
  return (null, null);
}

/// Nome que vem no rótulo [alvo], e a linha em que está. [outro] é o rótulo da outra parte.
(String, int) _pessoa(List<String> linhas, List<String> maiusculas, {required RegExp alvo, required RegExp outro}) {
  var esperando = false; // o nome vem na próxima linha
  var noQuadro = false; // dentro do quadro da pessoa
  for (var i = 0; i < linhas.length; i++) {
    final u = maiusculas[i];
    final rotulo = alvo.firstMatch(u);
    if (rotulo != null) {
      var resto = linhas[i].substring(rotulo.end);
      final n = _nome.firstMatch(u.substring(rotulo.end));
      if (n != null) resto = resto.substring(n.end);
      final achado = _nomeLimpo(resto);
      if (achado.isNotEmpty) return (achado, i);
      if (resto.trim().isEmpty) esperando = noQuadro = true;
      continue;
    }
    if (outro.hasMatch(u)) {
      esperando = noQuadro = false;
      continue;
    }
    if (!noQuadro) continue;
    final n = _nome.firstMatch(u);
    if (n != null) {
      final achado = _nomeLimpo(linhas[i].substring(n.end));
      if (achado.isNotEmpty) return (achado, i);
      esperando = true;
    } else if (_outroCampo.hasMatch(u)) {
      esperando = false;
    } else if (esperando) {
      final achado = _nomeLimpo(linhas[i]);
      if (achado.isNotEmpty) return (achado, i);
    }
  }
  return ('', -1);
}

double? _valor(List<String> maiusculas) {
  double? ler(RegExp r, String l) {
    final v = lerValor(r.firstMatch(l)?[1] ?? '');
    return v != null && v > 0 ? v : null;
  }

  for (var i = 0; i < maiusculas.length; i++) {
    if (!_rotuloValor.hasMatch(maiusculas[i])) continue;
    final v = ler(_comCifrao, maiusculas[i]) ?? ler(_dinheiro, maiusculas[i]);
    if (v != null) return v;
    // Valor na linha de baixo: só ele, para não pegar data nem conta.
    if (i + 1 < maiusculas.length && RegExp(r'^(?:R[\$S]\s*)?[\d.,]+$').hasMatch(maiusculas[i + 1])) {
      final w = ler(_dinheiro, maiusculas[i + 1]);
      if (w != null) return w;
    }
  }
  for (final l in maiusculas) {
    if (_naoEhValor.hasMatch(l)) continue;
    final v = ler(_comCifrao, l);
    if (v != null) return v;
  }
  return null;
}

/// Null quando o texto não é um comprovante de Pix ou TED.
ComprovantePix? lerComprovantePix(String texto) {
  final linhas = texto.split(RegExp(r'[\r\n]+')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final maiusculas = [for (final l in linhas) semAcento(l).toUpperCase()];
  final tudo = maiusculas.join('\n');
  if (!_ehPix.hasMatch(tudo) || !_marca.hasMatch(tudo) || _notaFiscal.hasMatch(tudo)) return null;
  final recebido = _recebido.hasMatch(tudo);
  final (alvo, outro) = recebido ? (_quemPagou, _quemRecebeu) : (_quemRecebeu, _quemPagou);
  final (quem, linha) = _pessoa(linhas, maiusculas, alvo: alvo, outro: outro);
  final (documento, empresa) = quem.isEmpty ? (null, null) : _documento(maiusculas, linha, outro);

  var mensagem = '';
  final m = RegExp(r'^(?:MENSAGEM|DESCRICAO)\b\s*[:\-–]?\s*');
  for (var i = 0; i < linhas.length && mensagem.isEmpty; i++) {
    final r = m.firstMatch(maiusculas[i]);
    if (r != null) mensagem = _nomeLimpo(linhas[i].substring(r.end));
  }
  return ComprovantePix(
    valor: _valor(maiusculas),
    participante: quem,
    documento: documento,
    empresa: empresa,
    data: _data(tudo),
    descricao: mensagem.isNotEmpty ? mensagem : (RegExp(r'\bPIX\b').hasMatch(tudo) ? 'Pix' : 'TED'),
    recebido: recebido,
  );
}
