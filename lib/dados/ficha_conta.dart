// A ficha da despesa ou da receita: tudo o que se preenche em "Nova despesa",
// antes de gravar. Vale igual para o que é digitado, lido da foto ou colado
// do WhatsApp.
import 'cadastro_participante.dart';
import 'contas_extras.dart';
import 'db.dart';
import 'financeiro.dart';

class FichaConta {
  FichaConta({
    required this.dados,
    this.lotes = const [],
    this.todoGado = false,
    this.pessoal = false,
    this.repetir = 'uma',
    this.vezes = 1,
    this.descontarVale = false,
    this.cadastrado,
    this.novoCadastro,
  });

  /// Os campos da conta; o valor ainda sem descontar os vales.
  final Reg dados;

  /// Lotes que dividem o custo, ou [todoGado].
  List<int> lotes;
  bool todoGado;

  /// "Despesa da casa": fica fora do resultado e do custo do gado.
  final bool pessoal;

  /// uma, mes ou parcelas, por [vezes].
  final String repetir;
  final int vezes;
  final bool descontarVale;

  /// O participante no cadastro, ou a inclusão que vai junto.
  final Cadastrado? cadastrado;
  final NovoCadastro? novoCadastro;

  /// Grava a conta (ou a série), o custo do gado e o desconto dos vales. Devolve os ids.
  Future<List<int>> gravar() async {
    final vales = descontarVale ? valesAbertos('${dados['participante'] ?? ''}') : const <Reg>[];
    final v = comVales(vales);
    final ids = repetir == 'uma'
        ? [await salvarConta(registrarHistorico(null, v))]
        : await lancarSerie(v, vezes: vezes, parcelar: repetir == 'parcelas');
    if (v['tipo'] != 'Receita' && !pessoal && (todoGado || lotes.isNotEmpty)) {
      for (final id in ids) {
        await ligarCustos(id, Db.registro('contas', id) ?? {...v, 'id': id}, lotes, todoGado: todoGado);
      }
    }
    if (vales.isNotEmpty) await descontarVales(vales, ids.first);
    if ((v['participante'], novoCadastro) case (final String nome, final novo?)) await incluirNoCadastro(nome, novo);
    return ids;
  }

  /// Os dados com os [vales] já descontados do valor.
  Reg comVales(List<Reg> vales) {
    final soma = vales.fold<double>(0, (s, x) => s + ((x['valor'] as num?)?.toDouble() ?? 0));
    if (soma <= 0) return dados;
    return {
      ...dados,
      'valor': ((dados['valor'] as num) - soma).clamp(0, double.infinity).toDouble(),
      'descricao': dados['descricao'] ?? '${dados['categoria']} (vales de R\$ ${soma.toStringAsFixed(2).replaceAll('.', ',')} descontados)',
    };
  }
}
