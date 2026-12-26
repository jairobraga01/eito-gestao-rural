// Liga o nome lido num comprovante, extrato ou recibo ao cadastro da fazenda:
// acha o fornecedor ou o funcionário que já existe ou prepara a inclusão, com
// empresa entrando como fornecedor e pessoa como funcionário ou prestador de
// serviço. Quem paga uma
// receita entra como comprador.
import '../util/util.dart' show semAcento;
import 'contatos.dart' show contatos;
import 'contas_extras.dart' show textoDeCasa, textoDeLimpeza;
import 'db.dart';
import 'financeiro.dart' show categoriaCasa;
import 'funcionarios.dart';

const cadFornecedor = 'Fornecedor', cadComprador = 'Comprador', cadFuncionario = 'Funcionário', cadPrestador = vinculoPrestador;
const tiposCadastro = [cadFornecedor, cadComprador, cadFuncionario, cadPrestador];

/// Categoria da despesa quando o texto não diz outra coisa.
String? _categoriaDe(String tipo, String? funcao) => switch (tipo) {
      cadFuncionario => 'Mão de obra',
      cadPrestador => switch (funcao) {
          'Fretista' => 'Frete',
          servicoLimpeza => categoriaCasa,
          _ => vinculoPrestador,
        },
      _ => null,
    };

/// A categoria de quem recebe: a do cadastro ou a da inclusão escolhida.
String? categoriaDeQuemRecebe(Cadastrado? cadastrado, NovoCadastro? novo) =>
    cadastrado?.categoria ?? (novo != null && novo.incluir ? _categoriaDe(novo.tipo, novo.funcao) : null);

class Cadastrado {
  const Cadastrado(this.nome, this.tipo, [this.documento, this.funcao]);

  /// Como está escrito no cadastro.
  final String nome;

  /// Um dos [tiposCadastro].
  final String tipo;

  /// CPF ou CNPJ do cadastro.
  final String? documento;

  /// Serviço do prestador (fretista...).
  final String? funcao;

  String? get categoria => _categoriaDe(tipo, funcao);
}

/// Quem ainda não está no cadastro e entra junto com o lançamento.
class NovoCadastro {
  NovoCadastro({this.tipo = cadFornecedor, this.documento});

  bool incluir = true;

  /// Um dos [tiposCadastro]. Comprador é o participante de uma receita.
  String tipo;

  /// Vale para o funcionário.
  String vinculo = vinculoDiarista;

  /// O serviço do prestador, se a pessoa disser.
  String? funcao;

  /// CPF ou CNPJ completo, quando o comprovante mostra.
  String? documento;
}

String _chave(Object? s) =>
    semAcento('${s ?? ''}').replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
String _digitos(Object? s) => '${s ?? ''}'.replaceAll(RegExp(r'\D'), '');

/// Procura pelo CPF/CNPJ, depois pelo nome igual e por fim pelo nome cortado
/// pelo banco ("Loja Modelo Produtos Agr"), se só um cadastro servir.
/// [exato]: nome digitado, que ainda pode estar pela metade.
Cadastrado? acharNoCadastro(String nome, {String? documento, bool exato = false}) {
  final todos = <(Reg, String)>[
    for (final c in contatos()) (c, c['tipo'] == 'Comprador' ? 'Comprador' : 'Fornecedor'),
    for (final f in pessoasDaFazenda()) (f, ehPrestador(f) ? cadPrestador : cadFuncionario),
  ];
  Cadastrado feito((Reg, String) x) => Cadastrado('${x.$1['nome'] ?? ''}'.trim(), x.$2, x.$1['documento'] as String?,
      x.$2 == cadPrestador ? x.$1['funcao'] as String? : null);
  final doc = _digitos(documento), k = _chave(nome);
  if (doc.length >= 11) {
    for (final x in todos) {
      if (_digitos(x.$1['documento']) == doc) return feito(x);
    }
  }
  if (k.isEmpty) return null;
  final parecidos = <(Reg, String)>[];
  for (final x in todos) {
    final n = _chave(x.$1['nome']);
    if (n == k) return feito(x);
    // Só com nome e sobrenome: "Maria" não é "Maria Modelo".
    final (menor, maior) = n.length < k.length ? (n, k) : (k, n);
    if (menor.contains(' ') && maior.startsWith(menor)) parecidos.add(x);
  }
  return !exato && parecidos.length == 1 ? feito(parecidos.single) : null;
}

final _empresa = RegExp(r'\b(?:ltda|epp|eireli|mei|cia|agro\w*|comerci\w*|com|ind|industria\w*|insumos?|lojas?|posto|auto|pecas|casa|'
    r'mercad\w*|supermercad\w*|farmacia|drogaria|coop\w*|cereal\w*|fertiliz\w*|adubos?|racoes|sementes|veterinaria|clinica|'
    r'transportes?|transportadora|servicos|oficina|materiais|constru\w*|distribuidora|produtos|banco|energia|telecom\w*|'
    r'restaurante|combustive\w*|laticinios?|frigorifico|implementos|maquinas|tratores|prefeitura|sindicato|associacao|'
    r'cartorio|leiloes|genetica|nutricao|fazenda|grupo)\b|\bme$|\bs\s?/\s?a\b|\bs\.\s?a\b');

/// Pessoa jurídica pelo documento; sem ele, pelo nome.
bool pareceEmpresa(String nome, {String? documento}) => switch (_digitos(documento).length) {
      14 => true,
      11 => false,
      _ => _empresa.hasMatch(semAcento(nome).trim()),
    };

/// O serviço que o texto indica; '' é prestador sem dizer de quê, null não diz nada.
String? _servicoNoTexto(String texto) {
  final t = semAcento(texto);
  if (RegExp(r'\b(?:fretes?|fretista|freteiro|carreto)\b').hasMatch(t)) return 'Fretista';
  if (textoDeLimpeza(texto)) return servicoLimpeza;
  if (RegExp(r'\bveterinari').hasMatch(t)) return 'Veterinário';
  return RegExp(r'\bprestador|prestacao de servico').hasMatch(t) ? '' : null;
}

/// A inclusão sugerida, ou null quando o acesso não permite cadastrar.
/// [empresa]: o comprovante diz se é CNPJ ou CPF, mesmo sem o número inteiro.
/// [texto]: a descrição, que pode dizer que é um prestador ("frete do sal").
NovoCadastro? sugerirCadastro(String nome, {String? documento, bool? empresa, bool receita = false, String texto = ''}) {
  if (_chave(nome).isEmpty || !Db.podeGravar('contatos') || !Db.podeGravar('funcionarios')) return null;
  if (receita) return NovoCadastro(tipo: cadComprador, documento: documento);
  final juridica = empresa ?? pareceEmpresa(nome, documento: documento);
  if (juridica) return NovoCadastro(documento: documento);
  final servico = _servicoNoTexto(texto);
  // Energia, internet...: quem recebe é a companhia, mesmo com nome curto.
  if (servico == null && textoDeCasa(texto)) return NovoCadastro(documento: documento);
  return NovoCadastro(tipo: servico == null ? cadFuncionario : cadPrestador, documento: documento)
    ..funcao = servico == '' ? null : servico;
}

/// Inclui quem ainda não está no cadastro. O mesmo nome duas vezes no extrato entra uma só.
Future<void> incluirNoCadastro(String nome, NovoCadastro n) async {
  if (!n.incluir || acharNoCadastro(nome, documento: n.documento, exato: true) != null) return;
  if (n.tipo == cadFuncionario || n.tipo == cadPrestador) {
    final prestador = n.tipo == cadPrestador;
    await salvarFuncionario({
      'nome': nome.trim(),
      'documento': n.documento,
      'vinculo': prestador ? vinculoPrestador : n.vinculo,
      'funcao': prestador ? n.funcao : null,
      'forma': !prestador && n.vinculo == vinculoCarteira ? 'Mensal' : 'Diária',
    });
  } else {
    await Db.inserir('contatos', {
      'nome': nome.trim(),
      'tipo': n.tipo,
      'documento': n.documento,
      'propriedade_id': Db.pid,
    });
  }
}
