// Liga o nome lido num comprovante, extrato ou recibo ao cadastro da fazenda:
// acha o fornecedor ou o funcionário que já existe ou prepara a inclusão, com
// empresa entrando como fornecedor e pessoa como funcionário. Quem paga uma
// receita entra como comprador.
import '../util/util.dart' show semAcento;
import 'contatos.dart' show contatos;
import 'db.dart';
import 'funcionarios.dart';

class Cadastrado {
  const Cadastrado(this.nome, this.tipo, [this.documento]);

  /// Como está escrito no cadastro.
  final String nome;

  /// 'Fornecedor', 'Comprador' ou 'Funcionário'.
  final String tipo;

  /// CPF ou CNPJ do cadastro.
  final String? documento;
}

/// Quem ainda não está no cadastro e entra junto com o lançamento.
class NovoCadastro {
  NovoCadastro({this.funcionario = false, this.comprador = false, this.documento});

  bool incluir = true;

  /// Participante de uma receita.
  final bool comprador;
  bool funcionario;

  /// Funcionário com contrato permanente; senão, é temporário.
  bool fixo = false;

  /// Vale para o temporário.
  String funcao = funcoesTemporarias.first;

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
    for (final f in funcionarios()) (f, 'Funcionário'),
  ];
  Cadastrado feito((Reg, String) x) => Cadastrado('${x.$1['nome'] ?? ''}'.trim(), x.$2, x.$1['documento'] as String?);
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

/// A inclusão sugerida, ou null quando o acesso não permite cadastrar.
/// [empresa]: o comprovante diz se é CNPJ ou CPF, mesmo sem o número inteiro.
NovoCadastro? sugerirCadastro(String nome, {String? documento, bool? empresa, bool receita = false}) {
  if (_chave(nome).isEmpty || !Db.podeGravar('contatos') || !Db.podeGravar('funcionarios')) return null;
  if (receita) return NovoCadastro(comprador: true, documento: documento);
  return NovoCadastro(funcionario: !(empresa ?? pareceEmpresa(nome, documento: documento)), documento: documento);
}

/// Inclui quem ainda não está no cadastro. O mesmo nome duas vezes no extrato entra uma só.
Future<void> incluirNoCadastro(String nome, NovoCadastro n) async {
  if (!n.incluir || acharNoCadastro(nome, documento: n.documento, exato: true) != null) return;
  if (n.funcionario) {
    await salvarFuncionario({
      'nome': nome.trim(),
      'documento': n.documento,
      'vinculo': n.fixo ? vinculoFixo : vinculoTemporario,
      'funcao': n.fixo ? null : n.funcao,
      'forma': n.fixo ? 'Mensal' : 'Diária',
    });
  } else {
    await Db.inserir('contatos', {
      'nome': nome.trim(),
      'tipo': n.comprador ? 'Comprador' : 'Fornecedor',
      'documento': n.documento,
      'propriedade_id': Db.pid,
    });
  }
}
