import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/cadastro_participante.dart';
import '../dados/caixa.dart' show possivelRepetida;
import '../dados/comprovante_pix.dart';
import '../dados/contas_extras.dart' show categoriaSugerida, categoriasDe, lancamentoPrecisaAprovar, ultimaFoiDoGado;
import '../dados/extrato_banco.dart';
import '../dados/lista_contas.dart';
import '../dados/nota_compra.dart';
import '../dados/voz.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';
import 'conta_colada.dart';
import 'nota_compra.dart';

/// Lê uma foto ou PDF (nota de compra, recibo, anotação do caderno) e oferece
/// o lançamento que cabe: produtos no estoque, despesa no financeiro ou as
/// linhas que o app entende ("brinco 45 peso 450").
class LancarDocumentoPage extends StatefulWidget {
  const LancarDocumentoPage({super.key, this.textoInicial});

  /// Texto já lido, para abrir direto na conferência.
  final String? textoInicial;

  @override
  State<LancarDocumentoPage> createState() => _LancarDocumentoPageState();
}

class _LancarDocumentoPageState extends State<LancarDocumentoPage> {
  String? texto;
  NotaCompra? nota;
  ComprovantePix? pix;
  ExtratoBanco? extrato;
  String data = hojeIso();
  String status = '';
  bool lendo = false;
  bool lancando = false;

  final descricao = TextEditingController();
  final valor = TextEditingController();
  final fornecedor = TextEditingController();
  String? categoria; // null = a sugerida
  bool? gado; // null = como na última vez com o fornecedor

  /// Pix recebido: o quadro lança uma receita.
  bool get receita => pix?.recebido ?? false;
  bool despesaLancada = false;
  int? idLancada;

  Cadastrado? cadastrado;
  NovoCadastro? novoCadastro;

  /// Texto da nota de onde sai a categoria sugerida.
  String textoCategoria = '';

  String get categoriaFinal =>
      categoria ??
      categoriaSugerida('${descricao.text} $textoCategoria', receita: receita, participante: fornecedor.text) ??
      (!receita && _ehFuncionario && categoriasDe(false).contains('Mão de obra') ? 'Mão de obra' : categoriasDe(receita).last);

  bool get _ehFuncionario => cadastrado?.tipo == 'Funcionário' || (novoCadastro?.funcionario ?? false);

  bool get gadoFinal => !receita && (gado ?? ultimaFoiDoGado(fornecedor.text) ?? false);

  List<MensagemWhatsApp> linhas = [];
  final marcadas = <int>{};
  final resultado = <int, String>{};

  @override
  void dispose() {
    descricao.dispose();
    fornecedor.dispose();
    valor.dispose();
    super.dispose();
  }

  /// [colar]: usa a foto ou o print copiado, em vez de abrir a escolha de arquivo.
  Future<void> _ler({bool colar = false}) async {
    setState(() {
      lendo = true;
      status = colar ? 'Se o celular perguntar, toque em "Colar"…' : 'Escolha a foto ou o PDF…';
    });
    try {
      void aviso(String s) {
        if (mounted) setState(() => status = s);
      }

      final t = await (colar ? lerNotaColada(aviso: aviso) : lerNotaDeArquivo(aviso: aviso));
      if (t == null || !mounted) return;
      _mostrar(t);
    } catch (e) {
      if (mounted) avisar(context, '$e');
    } finally {
      if (mounted) setState(() => lendo = false);
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.textoInicial case final t?) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _mostrar(t));
    }
  }

  /// O comprovante, quando o nome no campo ainda é o de quem recebeu (como lido ou como está no cadastro).
  ComprovantePix? get _pixDoNome =>
      pix != null && (fornecedor.text == pix!.participante || fornecedor.text == _nomeDoPix) ? pix : null;
  String? _nomeDoPix;

  /// Procura no cadastro o nome que está no campo Fornecedor.
  void _buscarCadastro({bool digitado = false}) {
    final nome = fornecedor.text;
    // O documento é de quem está no comprovante: não vale se trocarem o nome.
    final p = _pixDoNome;
    cadastrado = acharNoCadastro(nome, documento: p?.documento, exato: digitado);
    novoCadastro = cadastrado != null ? null : sugerirCadastro(nome, documento: p?.documento, empresa: p?.empresa, receita: receita);
  }

  /// Mostra para conferir o que foi entendido do texto lido.
  void _mostrar(String t) {
    final n = lerNotaXml(t) ?? lerNotaTexto(t);
    final nomes = [for (final i in Db.registros('insumos')) if (i['propriedade_id'] == Db.pid) '${i['nome'] ?? ''}'];
    final e = n.itens.isEmpty ? lerExtratoBanco(t) : null;
    final p = n.itens.isEmpty && e == null ? lerComprovantePix(t) : null;
    // O comprovante é uma despesa só, a do quadro de cima.
    final ls = p != null
        ? <MensagemWhatsApp>[]
        : e != null
            ? [for (final c in e.contas) MensagemWhatsApp(c.titulo, c.data, null, null, conta: c)]
            : lerConversaWhatsApp(t, insumos: nomes).where((m) => m.entendida).toList();
    buscarCadastros([for (final m in ls) if (m.conta != null) m.conta!]);
    final total = e != null ? null : p?.valor ?? totalDoDocumento(t, nota: n);
    final itens = n.itens.map((i) => i.descricao).join(' ');
    setState(() {
      texto = t;
      nota = n;
      pix = p;
      extrato = e;
      data = p?.data ?? n.data ?? data;
      _nomeDoPix = null;
      fornecedor.text = p?.participante ?? n.fornecedor;
      _buscarCadastro();
      _nomeDoPix = cadastrado?.nome;
      if (cadastrado case final c?) fornecedor.text = c.nome;
      descricao.text = p?.descricao ?? n.itens.firstOrNull?.descricao ?? '';
      // Os rótulos do comprovante ("Valor", "Conta") não dizem a categoria.
      textoCategoria = p != null ? '' : '$itens ${itens.isEmpty ? t : ''}';
      valor.text = total == null ? '' : numeroBr(total, casas: 2);
      categoria = null;
      gado = null;
      despesaLancada = false;
      linhas = ls;
      resultado.clear();
      marcadas
        ..clear()
        // Numa nota fiscal, linha "entendida" pode ser engano: a pessoa marca.
        ..addAll([
            for (final (i, m) in ls.indexed)
              // Uma conta só, num recibo com total, é a mesma despesa do quadro de cima.
              if (e != null ? !pagamentoJaLancado(m.conta!, data) : n.itens.isEmpty && (m.conta == null || total == null || ls.where((x) => x.conta != null).length > 1)) i,
          ]);
    });
    if (n.itens.isEmpty && total == null && ls.isEmpty && e == null && mounted) {
      avisar(context, 'Não entendi este arquivo. Tente uma foto mais nítida, de frente e com boa luz.');
    }
  }

  /// A despesa do quadro. O valor pode faltar quando é para abrir a ficha.
  ContaColada _doQuadro(double v) => ContaColada(
      receita: receita,
      participante: nulo(fornecedor.text),
      descricao: nulo(descricao.text) ?? 'Nota de compra',
      valor: v,
      tipoDoc: pix != null ? 3 : 1, // comprovante de Pix é recibo, não nota
    )
      ..categoria = categoriaFinal
      ..gado = gadoFinal
      ..documento = _pixDoNome?.documento
      ..cadastrado = cadastrado
      ..novoCadastro = novoCadastro;

  /// Abre a ficha completa; o botão Salvar dela já lança.
  Future<void> _fichaCompleta() async {
    final conta = await corrigirContaColada(context, _doQuadro(lerNumero(valor.text) ?? 0), data, botao: 'Salvar');
    if (conta == null || !mounted) return;
    setState(() {
      fornecedor.text = conta.participante ?? '';
      cadastrado = conta.cadastrado;
      novoCadastro = conta.novoCadastro;
      descricao.text = conta.descricao;
      valor.text = numeroBr(conta.valor, casas: 2);
      categoria = conta.receita == receita ? conta.categoria : null;
      gado = conta.gado;
      data = conta.data ?? data;
    });
    await _gravar(conta);
  }

  Future<void> _lancarDespesa() async {
    final v = lerNumero(valor.text);
    if (v == null || v <= 0) return avisar(context, 'Informe o valor.');
    await _gravar(_doQuadro(v));
  }

  Future<void> _gravar(ContaColada conta) async {
    final repetida = pix != null ? pagamentoJaLancado(conta, data) : possivelRepetida(conta.paraConta(data)) != null;
    if (repetida &&
        !await confirmar(context, 'Parece repetida', 'Já existe um lançamento parecido, com o mesmo valor. Lançar mesmo assim?',
            ok: 'Lançar mesmo assim')) {
      return;
    }
    if (!mounted) return;
    setState(() => lancando = true);
    try {
      await lancarContaColada(conta, data);
      if (!mounted) return;
      setState(() {
        despesaLancada = true;
        idLancada = conta.idLancada;
      });
      avisar(context, '${conta.receita ? 'Receita' : 'Despesa'} de ${moeda(conta.valor)} lançada em ${conta.categoriaFinal}.${lancamentoPrecisaAprovar ? ' Espera o dono aprovar.' : ''}');
    } on StateError catch (e) {
      if (mounted) avisar(context, e.message);
    } finally {
      if (mounted) setState(() => lancando = false);
    }
  }

  Future<void> _lancarLinhas() async {
    setState(() => lancando = true);
    var ok = 0;
    for (final i in marcadas.toList()..sort()) {
      try {
        if (linhas[i].conta case final conta?) {
          await lancarContaColada(conta, data);
          resultado[i] = 'ok: ${conta.titulo}';
        } else {
          resultado[i] = 'ok: ${await executarVoz(linhas[i].comando!, data: linhas[i].data ?? data)}';
        }
        ok++;
      } on StateError catch (e) {
        resultado[i] = e.message;
      } catch (e) {
        resultado[i] = 'Não deu para lançar: $e';
      }
    }
    if (!mounted) return;
    setState(() {
      lancando = false;
      marcadas.removeWhere((i) => resultado[i]?.startsWith('ok') ?? false);
    });
    avisar(context, '$ok lançamento(s) feito(s).');
  }

  @override
  Widget build(BuildContext context) {
    final n = nota;
    final tema = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Lançar por foto ou PDF')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
        const Text('Tire uma foto, cole um print ou escolha o PDF da nota de compra, do recibo ou da anotação do caderno. '
            'O Eito lê no seu aparelho e mostra o que dá para lançar. Você confere antes.'),
        gap,
        FilledButton.icon(
          icon: const Icon(Icons.document_scanner_outlined),
          label: Text(texto == null ? 'Escolher foto ou PDF' : 'Ler outro arquivo'),
          onPressed: lendo || lancando ? null : _ler,
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1565C0), foregroundColor: Colors.white),
          icon: const Icon(Icons.content_paste),
          label: const Text('Colar foto ou print'),
          onPressed: lendo || lancando ? null : () => _ler(colar: true),
        ),
        if (lendo) ...[
          gap,
          const LinearProgressIndicator(),
          const SizedBox(height: 6),
          Text(status, style: const TextStyle(color: Colors.black54)),
        ],
        // No extrato cada movimento já tem a sua data.
        if (texto != null && (extrato == null || extrato!.contas.any((c) => c.data == null))) ...[
          gap,
          DateField(label: 'Data', value: data, obrigatorio: true, onChanged: (v) => setState(() => data = v ?? data)),
        ],
        if (n != null && n.itens.isNotEmpty) ...[
          Secao('Produtos para o estoque (${n.itens.length})'),
          Text(n.itens.take(4).map((i) => '• ${i.descricao}').join('\n') + (n.itens.length > 4 ? '\n…' : '')),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.inventory_2_outlined),
            label: const Text('Conferir e lançar no estoque'),
            onPressed: lancando
                ? null
                : () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => NotaCompraPage(inicial: NotaCompra(itens: n.itens, fornecedor: n.fornecedor, data: data)))),
          ),
        ],
        if (texto != null && extrato == null && !Db.ehCampo) ...[
          Secao(receita ? 'Receita no financeiro' : 'Despesa no financeiro'),
          if (n != null && n.itens.isNotEmpty)
            const Text('Ração, sal e remédios que entram no estoque já viram custo quando forem usados. '
                'Lance como despesa só o que não vai para o estoque (diesel, peças, serviços).',
                style: TextStyle(color: Colors.black54)),
          gap,
          campoTexto(fornecedor, receita ? 'De quem' : 'Fornecedor', onChanged: (_) => setState(() => _buscarCadastro(digitado: true))),
          if (!despesaLancada)
            EscolhaCadastro(
                cadastrado: cadastrado, novo: novoCadastro, onChanged: lancando ? null : () => setState(() {})),
          gap,
          campoTexto(descricao, 'Descrição', onChanged: (_) => setState(() {})),
          gap,
          campoTexto(valor, 'Valor (R\$)', numero: true),
          gap,
          DropdownButtonFormField<String>(
            key: ValueKey(categoriaFinal),
            initialValue: categoriaFinal,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Categoria'),
            items: [for (final x in categoriasDe(receita)) DropdownMenuItem(value: x, child: Text(x))],
            onChanged: (v) => setState(() => categoria = v ?? categoria),
          ),
          const SizedBox(height: 8),
          if (!receita) EscolhaGeralGado(gado: gadoFinal, onChanged: despesaLancada ? null : (v) => setState(() => gado = v)),
          if (!receita && !despesaLancada && categoria == null && gado == null && ultimaFoiDoGado(fornecedor.text) != null)
            Text('Como na última vez com ${fornecedor.text.trim()}',
                style: const TextStyle(fontSize: 13, color: Color(0xFF6A1B9A))),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: Icon(despesaLancada ? Icons.check : Icons.payments_outlined),
            label: Text(receita
                ? (despesaLancada ? 'Receita lançada' : 'Lançar como receita')
                : (despesaLancada ? 'Despesa lançada' : 'Lançar como despesa')),
            onPressed: lancando || despesaLancada ? null : _lancarDespesa,
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1565C0), foregroundColor: Colors.white),
            icon: const Icon(Icons.edit_note),
            label: Text(despesaLancada ? 'Alterar o lançamento' : 'Abrir a ficha completa'),
            onPressed: lancando
                ? null
                : despesaLancada
                    ? (idLancada == null ? null : () => abrirContaLancada(context, idLancada!))
                    : _fichaCompleta,
          ),
        ],
        if (extrato case final e?) ...[
          Secao('Extrato do banco (${e.contas.length})'),
          if (e.contas.isEmpty) const Text('Nenhum pagamento ou recebimento neste extrato.'),
          if (e.ilegiveis > 0)
            Text('${e.ilegiveis} movimento(s) com o valor mal lido na foto. Lance à mão ou tente um print mais nítido.',
                style: const TextStyle(color: Cores.alerta)),
          if (e.fora.isNotEmpty)
            Text('Não entram na lista: ${e.fora.toSet().join(', ')}.', style: const TextStyle(color: Colors.black54)),
        ],
        if (linhas.isNotEmpty) ...[
          if (extrato == null) Secao('Anotações entendidas (${linhas.length})'),
          for (final (i, m) in linhas.indexed) _linha(i, m),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: lancando || marcadas.isEmpty ? null : _lancarLinhas,
            child: Text('Lançar ${marcadas.length} ${extrato == null ? 'anotação(ões)' : 'movimento(s)'}'),
          ),
        ],
        if (texto != null) ...[
          const SizedBox(height: 16),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('Texto lido', style: tema.titleSmall),
            children: [SelectableText(texto!, style: const TextStyle(fontSize: 13))],
          ),
        ],
      ]),
    );
  }

  Future<void> _corrigir(int i) async {
    final nova = await corrigirContaColada(context, linhas[i].conta!, data);
    if (nova == null || !mounted) return;
    setState(() => linhas[i] = linhas[i].comConta(nova));
  }

  Widget _linha(int i, MensagemWhatsApp m) {
    if (m.conta case final conta?) {
      return LinhaContaColada(
        conta: conta,
        dataTela: data,
        marcada: marcadas.contains(i),
        repetida: extrato != null ? pagamentoJaLancado(conta, data) : possivelRepetida(conta.paraConta(data)) != null,
        resultado: resultado[i],
        ocupado: lancando,
        aoMarcar: (v) => setState(() => v ? marcadas.add(i) : marcadas.remove(i)),
        aoMudar: () => setState(() {}),
        aoCorrigir: () => _corrigir(i),
      );
    }
    final r = resultado[i];
    final feito = r != null && r.startsWith('ok');
    return CheckboxListTile(
      value: feito || marcadas.contains(i),
      onChanged: feito || lancando ? null : (v) => setState(() => v! ? marcadas.add(i) : marcadas.remove(i)),
      title: Text(m.comando!.descricao),
      subtitle: Text(r == null ? m.texto : (feito ? 'Lançado' : r),
          style: TextStyle(color: r == null ? null : (feito ? Cores.sucesso : Cores.alerta))),
      controlAffinity: ListTileControlAffinity.leading,
    );
  }
}
