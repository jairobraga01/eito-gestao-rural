// Lista de despesas (ou receitas) colada do WhatsApp:
//
//   Lançamentos de Despesa em 22/12:
//   • Agro Modelo: adubo - R$ 3.812,00
//   • Maria Exemplo: Frete - R$ 500,00 (Pix feito em 20/12)
//
// O cabeçalho dá o tipo e a data das linhas de baixo; cada linha vira uma
// conta em Despesas e Receitas, com fornecedor, descrição e categoria.
import 'cadastro_participante.dart';
import 'caixa.dart' show categoriaRetirada;
import 'contas_extras.dart';
import 'db.dart';
import 'ficha_conta.dart';

/// "Lançamentos de Despesa em 22/12:": vale para as linhas seguintes.
class CabecalhoLista {
  const CabecalhoLista({required this.receita, this.data});
  final bool receita;

  /// aaaa-mm-dd; null quando o cabeçalho não traz a data.
  final String? data;
}

class ContaColada {
  ContaColada({
    required this.receita,
    required this.descricao,
    required this.valor,
    this.participante,
    this.data,
    this.dataObs,
    this.emAberto = false,
    this.tipoDoc = 3,
  });

  final bool receita;
  String? participante;
  final String descricao;
  final double valor;

  /// Data do cabeçalho da lista.
  final String? data;

  /// Data da observação: a do pagamento "(Pix feito em 20/12)" ou, em aberto,
  /// a do vencimento "(vence 10/01)".
  final String? dataObs;

  /// A observação diz que ainda não foi paga.
  final bool emAberto;

  /// Tipo de documento do LCDPR (3 = recibo, 1 = nota fiscal).
  final int tipoDoc;

  /// Escolha da pessoa na conferência; null = ainda não mexeu.
  bool? gadoEscolhido;

  /// Despesa do gado: entra também no custo do rebanho. Senão, é geral da
  /// fazenda. Sem escolha, vale a da última despesa com o mesmo fornecedor.
  bool get gado => !receita && (gadoEscolhido ?? ultimaFoiDoGado(participante ?? '') ?? false);
  set gado(bool v) {
    gadoEscolhido = v;
    ficha?.lotes = const []; // trocou na lista: vale para todo o gado ou para nenhum
  }

  /// O fornecedor já tem lançamento e a pessoa ainda não mudou a sugestão.
  bool get lembrada {
    if (categoria != null || gadoEscolhido != null || participante == null) return false;
    if (!receita) return ultimaFoiDoGado(participante!) != null;
    final ultimo = ultimoDo(participante!);
    return ultimo != null && ultimo['tipo'] == 'Receita';
  }

  /// Quem é no cadastro, ou a inclusão que vai junto com o lançamento.
  /// Os dois ficam null enquanto [buscarCadastro] não é chamado.
  Cadastrado? cadastrado;
  NovoCadastro? novoCadastro;

  /// Procura o participante no cadastro e passa a usar o nome de lá. Se não
  /// achar, sugere a inclusão.
  void buscarCadastro({String? documento, bool? empresa, bool exato = false}) {
    final p = participante;
    this.documento = documento ?? this.documento;
    cadastrado = p == null ? null : acharNoCadastro(p, documento: documento, exato: exato);
    if (cadastrado case final c?) participante = c.nome;
    novoCadastro = p == null || cadastrado != null ? null : sugerirCadastro(p, documento: documento, empresa: empresa, receita: receita, texto: descricao);
  }

  /// Escolhida na conferência; sem ela vale a sugerida.
  String? categoria;

  String get titulo => [if (participante != null) participante!, descricao].join(' · ');

  String get categoriaFinal =>
      categoria ??
      categoriaSugerida(descricao, receita: receita, participante: participante ?? '') ??
      (receita ? null : categoriaDeQuemRecebe(cadastrado, novoCadastro)) ??
      categoriasDe(receita).last;

  /// Preenchida quando a pessoa abre a ficha completa e corrige.
  FichaConta? ficha;

  /// CPF ou CNPJ lido no comprovante.
  String? documento;

  /// Linha digitável da guia, para pagar pelo app do banco.
  String? boleto;

  /// Conta em aberto que este pagamento quitou (só no extrato e no comprovante).
  Reg? aberta;

  /// Dar baixa em [aberta], em vez de lançar outra conta.
  bool darBaixa = false;

  /// Id em Despesas e Receitas, depois de lançada.
  int? idLancada;

  /// Esta conta com o que foi corrigido na ficha.
  ContaColada comFicha(FichaConta f) {
    final d = f.dados;
    final quem = d['participante'] as String?;
    final nova = ContaColada(
      receita: d['tipo'] == 'Receita',
      participante: quem,
      descricao: '${d['descricao'] ?? d['categoria']}',
      valor: (d['valor'] as num).toDouble(),
      data: d['vencimento'] as String,
      emAberto: d['pago'] != true,
      tipoDoc: d['tipo_doc'] as int,
    )
      ..categoria = d['categoria'] as String?
      ..gadoEscolhido = f.todoGado || f.lotes.isNotEmpty
      ..documento = d['participante_doc'] as String?
      ..cadastrado = f.cadastrado
      ..novoCadastro = f.novoCadastro
      ..aberta = aberta // corrigida na ficha: vai como conta nova
      ..ficha = f;
    return nova;
  }

  /// A ficha completa, com o que já se sabe preenchido.
  FichaConta paraFicha(String dataTela) {
    final f = ficha;
    final emLotes = gado && f != null && f.lotes.isNotEmpty;
    return FichaConta(
      dados: paraConta(dataTela),
      lotes: emLotes ? f.lotes : const [],
      todoGado: gado && !emLotes,
      pessoal: f?.pessoal ?? false,
      repetir: f?.repetir ?? 'uma',
      vezes: f?.vezes ?? 1,
      descontarVale: f?.descontarVale ?? false,
      cadastrado: cadastrado,
      novoCadastro: novoCadastro,
    );
  }

  /// Como fica em Despesas e Receitas. [dataTela] vale quando a lista não traz a data.
  Reg paraConta(String dataTela, {String? hoje}) {
    final dia = data ?? dataTela;
    final pagoEm = emAberto ? null : (dataObs ?? dia);
    final pago = pagoEm != null && pagoEm.compareTo(hoje ?? _iso(DateTime.now())) <= 0;
    // Retirada do produtor é sempre "da casa", como na ficha.
    final retirada = categoriaFinal == categoriaRetirada;
    final casa = {
      'pessoal': retirada || (ficha?.pessoal ?? false) ? true : null,
      'retirada': retirada ? true : null,
    };
    if (ficha case final f?) return {...f.dados, 'participante': participante, 'categoria': categoriaFinal, ...casa};
    // O que a ficha completa sozinha pelo fornecedor: CPF ou CNPJ e atividade.
    final ultimo = ultimoDo(participante ?? '');
    final doc = documento ?? cadastrado?.documento ?? ultimo?['participante_doc'];
    return {
      'tipo': receita ? 'Receita' : 'Despesa',
      'categoria': categoriaFinal,
      'descricao': descricao.trim().isEmpty ? null : descricao,
      'participante': participante,
      if ('${doc ?? ''}'.isNotEmpty) 'participante_doc': doc,
      if (ultimo?['atividade'] != null) 'atividade': ultimo!['atividade'],
      'valor': valor,
      'vencimento': emAberto ? (dataObs ?? dia) : dia,
      'pago': pago,
      'pago_em': pago ? pagoEm : null,
      'tipo_doc': tipoDoc,
      if (boleto != null) 'boleto': boleto,
      'conta_banco': 0,
      if (retirada) ...casa,
      if (lancamentoPrecisaAprovar) 'aprovar': true,
    };
  }
}

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

final _dataCurta = RegExp(r'(\d{1,2})/(\d{1,2})(?:/(\d{4}|\d{2}))?(?!\d)');

/// "22/12" ou "22/12/2026" → aaaa-mm-dd. Sem o ano, é a data mais próxima de
/// [ref] que não passe de um mês à frente ("28/12" colado em janeiro é do ano passado).
/// [futura]: vencimento, que é sempre de [ref] em diante.
String? _lerData(String texto, String ref, {bool futura = false}) {
  final m = _dataCurta.firstMatch(texto);
  if (m == null) return null;
  final dia = int.parse(m[1]!), mes = int.parse(m[2]!);
  final r = DateTime.parse(ref);
  var ano = m[3] == null ? r.year : int.parse(m[3]!);
  if (ano < 100) ano += 2000;
  if (m[3] == null) {
    final dias = DateTime.utc(ano, mes, dia).difference(DateTime.utc(r.year, r.month, r.day)).inDays;
    if (futura) {
      if (dias < 0) ano++;
    } else if (dias > 31) {
      ano--;
    } else if (dias < -334) {
      ano++;
    }
  }
  final d = DateTime.utc(ano, mes, dia);
  return d.month == mes && d.day == dia ? _iso(d) : null;
}

final _marcador = RegExp(r'^[\s•·▪◦●*\-–—]+');

final _cabecalho = RegExp(
    r'^(?:lan[çc]amentos?\s+(?:d[aeo]s?\s+)?)?(despesas?|gastos?|pagamentos?|receitas?|recebimentos?)'
    r'(?:\s+(?:em|de|do|no|dia)|\s*[-–:])*\s*(\d{1,2}/\d{1,2}(?:/(?:\d{4}|\d{2}))?)?\s*:?$',
    caseSensitive: false);

/// [ref] é a data da mensagem ou a de hoje, para achar o ano.
CabecalhoLista? lerCabecalhoLista(String linha, {required String ref}) {
  final m = _cabecalho.firstMatch(linha.replaceAll('*', '').replaceFirst(_marcador, '').trim());
  if (m == null) return null;
  return CabecalhoLista(
    receita: m[1]!.toLowerCase().startsWith('rece'),
    data: m[2] == null ? null : _lerData(m[2]!, ref),
  );
}

final _valor = RegExp(r'R\$\s*(\d{1,3}(?:\.\d{3})+|\d+)(?:[.,](\d{1,2}))?(?![\d.,]*\d)', caseSensitive: false);
final _obsFinal = RegExp(r'\(([^()]*)\)\s*$');
final _aberta = RegExp(r'a pagar|a receber|vence|falta|em aberto|n[ãa]o pag', caseSensitive: false);
final _paga = RegExp(r'\bpix\b|pag[oau]|receb|transfer', caseSensitive: false);

/// "Total: R$ 4.312,00" no fim da lista: soma, não é lançamento.
bool ehTotalDaLista(String linha) => RegExp(
        r'^(?:sub)?total(?:\s+(?:geral|do dia|d[ae]s? despesas?|d[ae]s? receitas?))?\s*[:=\-–]?\s*R\$\s*[\d.,]+$',
        caseSensitive: false)
    .hasMatch(linha.replaceAll('*', '').replaceFirst(_marcador, '').trim());

/// Lê uma linha da lista. Null quando não há um valor único em R$: com dois
/// valores não dá para saber qual é o certo.
ContaColada? lerItemLista(String linha, CabecalhoLista cab, {required String ref}) {
  var texto = linha.replaceAll('*', '').replaceFirst(_marcador, '').trim();
  String? obs;
  final o = _obsFinal.firstMatch(texto);
  if (o != null) {
    obs = o[1]!.trim();
    texto = texto.substring(0, o.start).trim();
  }
  if (RegExp(r'R\$').allMatches(texto).length != 1) return null;
  final m = _valor.firstMatch(texto);
  if (m == null) return null;
  final valor = double.parse('${m[1]!.replaceAll('.', '')}.${m[2] ?? '0'}');
  if (valor <= 0) return null;

  String limpo(String s) => s.replaceAll(RegExp(r'^[\s\-–—:,;.]+|[\s\-–—:,;]+$'), '');
  final antes = limpo(texto.substring(0, m.start)), depois = limpo(texto.substring(m.end));
  // "R$ 500,00 - Frete" também serve; com texto dos dois lados, o fim é observação.
  final corpo = antes.isEmpty ? depois : antes;
  if (antes.isNotEmpty && depois.isNotEmpty) obs = [depois, if (obs != null) obs].join('; ');
  if (corpo.isEmpty) return null;

  final dois = corpo.indexOf(':');
  var quem = dois < 0 ? '' : limpo(corpo.substring(0, dois));
  if (_tipoSolto.hasMatch(quem)) quem = ''; // "Despesa: frete - R$ 500,00"
  final oQue = limpo(dois < 0 ? corpo : corpo.substring(dois + 1));
  final desc = oQue.isEmpty ? quem : oQue;
  final emAberto = obs != null && _aberta.hasMatch(obs);
  return ContaColada(
    receita: cab.receita,
    participante: quem.isEmpty ? null : quem,
    descricao: '${desc[0].toUpperCase()}${desc.substring(1)}${obs == null || obs.isEmpty ? '' : ' ($obs)'}',
    valor: valor,
    data: cab.data,
    dataObs: obs != null && (emAberto || _paga.hasMatch(obs)) ? _lerData(obs, cab.data ?? ref, futura: emAberto) : null,
    emAberto: emAberto,
  );
}

final _tipoSolto = RegExp(r'^(despesa|gasto|receita)$', caseSensitive: false);
final _entrouDinheiro = RegExp(r'^\W*receita\b|\b(venda|vendi|vendemos|recebi|recebemos|recebimento)\b', caseSensitive: false);

/// "Maria: frete - R$ 500,00" sem o cabeçalho da lista. Só vale com fornecedor,
/// marcador ou traço antes do valor, e o valor no fim: conversa com um preço no
/// meio não é lançamento. [data] é a da mensagem.
ContaColada? lerItemSolto(String linha, {String? data, required String ref}) {
  final texto = linha.replaceAll('*', '').trim();
  final forma = RegExp(r'^(?:[•·▪◦●\-–—]\s*.+|[^:]+:\s*[^\s:].*|.+\s[-–—]\s*)R\$\s*[\d.,]+\s*(?:\([^()]*\))?\s*\.?$', caseSensitive: false);
  if (!forma.hasMatch(texto) || ehTotalDaLista(texto)) return null;
  if (RegExp(r'^\W*brinco\b', caseSensitive: false).hasMatch(texto)) return null;
  return lerItemLista(texto, CabecalhoLista(receita: _entrouDinheiro.hasMatch(texto), data: data), ref: ref);
}

/// Busca todas no cadastro. A mesma pessoa em duas linhas é uma inclusão só.
void buscarCadastros(Iterable<ContaColada> contas) {
  final novos = <String, NovoCadastro>{};
  for (final c in contas) {
    c.buscarCadastro();
    if (c.novoCadastro case final novo?) {
      c.novoCadastro = novos.putIfAbsent('${c.receita}|${c.participante!.toLowerCase()}', () => novo);
    }
  }
}

/// Grava em Despesas e Receitas. Lança [StateError] com o motivo quando não pode.
Future<void> lancarContaColada(ContaColada c, String dataTela) async {
  if (!Db.podeGravar('contas')) {
    throw StateError('Seu acesso não lança despesas. Peça ao dono ou ao gerente.');
  }
  final ficha = c.paraFicha(dataTela), v = ficha.dados;
  if (noMesFechado('${v['pago_em'] ?? v['vencimento']}')) {
    throw StateError('A data cai num mês já fechado. Reabra o mês para lançar.');
  }
  if (c.darBaixa) {
    // Pode ter sido paga ou excluída depois que a tela abriu.
    final aberta = Db.registro('contas', (c.aberta?['id'] as num?)?.toInt());
    if (aberta == null || aberta['pago'] == true) {
      throw StateError('Esta conta não está mais em aberto. Escolha "Lançar como nova".');
    }
    await pagarVarias([aberta], '${v['pago_em'] ?? v['vencimento']}');
    c.idLancada = aberta['id'] as int;
    return;
  }
  c.idLancada = (await ficha.gravar()).first;
}
