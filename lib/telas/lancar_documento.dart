import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/cadastro_participante.dart';
import '../dados/caixa.dart' show possivelRepetida;
import '../dados/comprovante_pix.dart';
import '../dados/contas_extras.dart' show categoriaSugerida, categoriasDe, lancamentoPrecisaAprovar, ultimaFoiDoGado;
import '../dados/documentos_fazenda.dart' show SemSinalAnexo, guardarDocumentoConta;
import '../dados/extrato_banco.dart';
import '../dados/folha.dart' show Guia, lerGuia;
import '../dados/lista_contas.dart';
import '../dados/nota_compra.dart';
import '../dados/voz.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';
import 'conta_colada.dart';
import 'nota_compra.dart';

/// O arquivo que foi lido, para guardar no lançamento.
typedef ArquivoLido = ({String nome, String tipo, Uint8List bytes});

/// De onde vem a foto ou o PDF.
enum _Origem { arquivo, colar, compartilhado }

/// Lê uma foto ou PDF (nota de compra, recibo, anotação do caderno) e oferece
/// o lançamento que cabe: produtos no estoque, despesa no financeiro ou as
/// linhas que o app entende ("brinco 45 peso 450").
class LancarDocumentoPage extends StatefulWidget {
  const LancarDocumentoPage({super.key, this.textoInicial, this.arquivoInicial, this.compartilhado = false});

  /// Texto já lido, para abrir direto na conferência.
  final String? textoInicial;
  final ArquivoLido? arquivoInicial;

  /// Aberta pelo "Compartilhar" do celular: lê o que chegou.
  final bool compartilhado;

  @override
  State<LancarDocumentoPage> createState() => _LancarDocumentoPageState();
}

class _LancarDocumentoPageState extends State<LancarDocumentoPage> {
  String? texto;
  NotaCompra? nota;
  ComprovantePix? pix;
  ExtratoBanco? extrato;

  /// Guia a pagar (DARF, FGTS ou DAE): entra em aberto, com o vencimento.
  Guia? guia;
  bool guiaPaga = false;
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
      (receita ? null : categoriaDeQuemRecebe(cadastrado, novoCadastro)) ??
      categoriasDe(receita).last;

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

  ArquivoLido? arquivo;

  /// Como ficou o arquivo depois de lançar ("Comprovante guardado…").
  String? anexo;

  /// Conta em aberto que o comprovante quitou.
  ContaColada? baixa;

  Future<void> _ler([_Origem origem = _Origem.arquivo]) async {
    setState(() {
      lendo = true;
      status = switch (origem) {
        _Origem.arquivo => 'Escolha a foto ou o PDF…',
        _Origem.colar => 'Se o celular perguntar, toque em "Colar"…',
        _Origem.compartilhado => 'Lendo o que você compartilhou…',
      };
    });
    try {
      void aviso(String s) {
        if (mounted) setState(() => status = s);
      }

      ArquivoLido? lido;
      void guardar(String nome, String tipo, Uint8List bytes) => lido = (nome: nome, tipo: tipo, bytes: bytes);
      final t = await switch (origem) {
        _Origem.arquivo => lerNotaDeArquivo(aviso: aviso, arquivo: guardar),
        _Origem.colar => lerNotaColada(aviso: aviso, arquivo: guardar),
        _Origem.compartilhado => lerNotaCompartilhada(aviso: aviso, arquivo: guardar),
      };
      if (!mounted) return;
      if (t == null) {
        if (origem == _Origem.compartilhado) avisar(context, 'Não chegou nenhum arquivo. Escolha a foto ou o PDF aqui.');
        return;
      }
      arquivo = lido;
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
      arquivo = widget.arquivoInicial;
      WidgetsBinding.instance.addPostFrameCallback((_) => _mostrar(t));
    } else if (widget.compartilhado) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ler(_Origem.compartilhado));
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
    novoCadastro = cadastrado != null ? null : sugerirCadastro(nome, documento: p?.documento, empresa: p?.empresa, receita: receita, texto: '${descricao.text} $textoCategoria');
  }

  /// Mostra para conferir o que foi entendido do texto lido.
  void _mostrar(String t) {
    final g = lerGuia(t);
    final n = g != null ? NotaCompra(itens: const []) : lerNotaXml(t) ?? lerNotaTexto(t);
    final nomes = [for (final i in Db.registros('insumos')) if (i['propriedade_id'] == Db.pid) '${i['nome'] ?? ''}'];
    final e = g == null && n.itens.isEmpty ? lerExtratoBanco(t) : null;
    final p = g == null && n.itens.isEmpty && e == null ? lerComprovantePix(t) : null;
    // O comprovante é uma despesa só, a do quadro de cima.
    final ls = p != null || g != null
        ? <MensagemWhatsApp>[]
        : e != null
            ? [for (final c in e.contas) MensagemWhatsApp(c.titulo, c.data, null, null, conta: c)]
            : lerConversaWhatsApp(t, insumos: nomes).where((m) => m.entendida).toList();
    buscarCadastros([for (final m in ls) if (m.conta != null) m.conta!]);
    if (e != null) acharContasAbertas(e.contas, p?.data ?? n.data ?? data);
    final total = e != null ? null : g != null ? g.valor : p?.valor ?? totalDoDocumento(t, nota: n);
    final itens = n.itens.map((i) => i.descricao).join(' ');
    setState(() {
      texto = t;
      nota = n;
      pix = p;
      extrato = e;
      guia = g;
      guiaPaga = false;
      data = g?.vencimento ?? p?.data ?? n.data ?? data;
      _nomeDoPix = null;
      fornecedor.text = g?.recebedor ?? p?.participante ?? n.fornecedor;
      _buscarCadastro();
      _nomeDoPix = cadastrado?.nome;
      if (cadastrado case final c?) fornecedor.text = c.nome;
      if (g != null) novoCadastro = null; // o governo não entra em Fornecedores
      descricao.text = g?.descricao ?? p?.descricao ?? n.itens.firstOrNull?.descricao ?? '';
      // Os rótulos do comprovante ("Valor", "Conta") não dizem a categoria.
      textoCategoria = p != null || g != null ? '' : '$itens ${itens.isEmpty ? t : ''}';
      valor.text = total == null ? '' : numeroBr(total, casas: 2);
      categoria = g?.categoria;
      gado = null;
      despesaLancada = false;
      anexo = null;
      final doPix = p == null ? null : _doQuadro(p.valor ?? 0);
      if (doPix != null) acharContasAbertas([doPix], data);
      baixa = doPix?.aberta == null ? null : doPix;
      linhas = ls;
      resultado.clear();
      marcadas
        ..clear()
        // Numa nota fiscal, linha "entendida" pode ser engano: a pessoa marca.
        ..addAll([
            for (final (i, m) in ls.indexed)
              // Uma conta só, num recibo com total, é a mesma despesa do quadro de cima.
              if (e != null ? m.conta!.darBaixa || !pagamentoJaLancado(m.conta!, data) : n.itens.isEmpty && (m.conta == null || total == null || ls.where((x) => x.conta != null).length > 1)) i,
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
      tipoDoc: pix != null ? 3 : guia != null ? 2 : 1, // comprovante de Pix é recibo, não nota; guia é fatura
      emAberto: guia != null && !guiaPaga,
    )
      ..boleto = guia?.codigo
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

  /// Guarda a foto ou o PDF lido junto da conta. Não segura a tela.
  Future<void> _guardarArquivo(int contaId) async {
    final a = arquivo;
    if (a == null || a.bytes.isEmpty) return;
    final pixLido = pix != null;
    setState(() => anexo = 'Guardando ${pixLido ? 'o comprovante' : 'o arquivo'}…');
    var r = '${pixLido ? 'Comprovante guardado' : 'Arquivo guardado'} neste lançamento.';
    try {
      final bytes = await reduzirFoto(a.bytes, a.tipo);
      final reduzida = !identical(bytes, a.bytes);
      await guardarDocumentoConta(contaId, pixLido ? 'comprovante' : 'recibo',
          nome: reduzida ? '${a.nome.replaceFirst(RegExp(r'\.[^.]*$'), '')}.jpg' : a.nome,
          tipo: reduzida ? 'image/jpeg' : a.tipo,
          bytes: bytes);
    } on SemSinalAnexo {
      r = 'Sem sinal: o arquivo está no aparelho e sobe quando a internet voltar.';
    } on FormatException catch (e) {
      r = e.message;
    } catch (_) {
      r = 'Não consegui guardar o arquivo. Anexe em "Alterar o lançamento".';
    }
    if (mounted) setState(() => anexo = r);
  }

  Future<void> _gravar(ContaColada conta) async {
    final repetida = conta.darBaixa ? false : pix != null ? pagamentoJaLancado(conta, data) : possivelRepetida(conta.paraConta(data)) != null;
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
      unawaited(_guardarArquivo(conta.idLancada!));
      avisar(context, conta.darBaixa ? 'Baixa dada na conta de ${moeda(conta.valor)}.' : '${conta.receita ? 'Receita' : 'Despesa'} de ${moeda(conta.valor)} lançada em ${conta.categoriaFinal}.${lancamentoPrecisaAprovar ? ' Espera o dono aprovar.' : ''}');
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
        const Text('Tire uma foto, cole um print ou escolha o PDF da nota de compra, do recibo, da guia (DARF ou FGTS) ou da anotação do caderno. '
            'O Eito lê no seu aparelho e mostra o que dá para lançar. Você confere antes, e o arquivo fica guardado no lançamento.'),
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
          onPressed: lendo || lancando ? null : () => _ler(_Origem.colar),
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
          if (guia != null) ...[
            Wrap(spacing: 8, children: [
              for (final (paga, nome, cor) in const [(false, 'A pagar', Color(0xFFBF5B00)), (true, 'Já paguei', Cores.sucesso)])
                ChoiceChip(
                  label: Text(nome),
                  selected: guiaPaga == paga,
                  selectedColor: cor,
                  checkmarkColor: Colors.white,
                  labelStyle: TextStyle(color: guiaPaga == paga ? Colors.white : cor),
                  side: BorderSide(color: cor),
                  onSelected: despesaLancada
                      ? null
                      : (_) => setState(() {
                            guiaPaga = paga;
                            data = paga ? hojeIso() : guia!.vencimento ?? data;
                          }),
                ),
            ]),
            if (guia!.vencimento == null && !guiaPaga)
              const Text('Não achei o vencimento na guia. Confira a data.', style: TextStyle(color: Cores.alerta)),
            const SizedBox(height: 8),
          ],
          DateField(label: guia == null ? 'Data' : guiaPaga ? 'Data do pagamento' : 'Vencimento', value: data, obrigatorio: true, onChanged: (v) => setState(() => data = v ?? data)),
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
        if (baixa case final b? when !Db.ehCampo && (!despesaLancada || b.idLancada != null)) ...[
          const Secao('Conta em aberto'),
          Text(() {
            final a = b.aberta!;
            final nome = [txt(a['participante']), txt(a['descricao'])].where((x) => x.isNotEmpty).join(' · ');
            return '${nome.isEmpty ? txt(a['categoria']) : nome}\n${moeda(a['valor'] as num?)}, vence ${br(a['vencimento'])}';
          }()),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6A1B9A), foregroundColor: Colors.white),
            icon: const Icon(Icons.check_circle_outline),
            label: Text(b.idLancada != null ? 'Baixa dada' : 'Dar baixa nesta conta'),
            onPressed: lancando || despesaLancada ? null : () => _gravar(b),
          ),
          if (anexo != null && b.idLancada != null) _anexo(),
          if (!despesaLancada) const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Se não for esta conta, lance como nova aqui embaixo.', style: TextStyle(color: Colors.black54)),
          ),
        ],
        if (texto != null && extrato == null && !Db.ehCampo && baixa?.idLancada == null) ...[
          Secao(receita ? 'Receita no financeiro' : guia == null ? 'Despesa no financeiro' : guiaPaga ? 'Guia paga' : 'Guia a pagar'),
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
          if (anexo != null) _anexo(),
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
            child: Text('Lançar ${marcadas.length} ${extrato == null ? 'anotação(ões)' : 'movimento(s)'}${_baixas == 0 ? '' : ' ($_baixas com baixa)'}'),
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

  int get _baixas => [for (final i in marcadas) if (linhas[i].conta?.darBaixa ?? false) i].length;

  Widget _anexo() => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          const Icon(Icons.attach_file, size: 18, color: Color(0xFF6A1B9A)),
          const SizedBox(width: 4),
          Expanded(child: Text(anexo!, style: const TextStyle(color: Color(0xFF6A1B9A)))),
        ]),
      );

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
