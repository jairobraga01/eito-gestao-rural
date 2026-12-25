import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/caixa.dart' show possivelRepetida;
import '../dados/contas_extras.dart' show categoriaSugerida, categoriasDe, lancamentoPrecisaAprovar, ultimaFoiDoGado;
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
  String data = hojeIso();
  String status = '';
  bool lendo = false;
  bool lancando = false;

  final descricao = TextEditingController();
  final valor = TextEditingController();
  final fornecedor = TextEditingController();
  String? categoria; // null = a sugerida
  bool? gado; // null = como na última vez com o fornecedor
  bool despesaLancada = false;

  /// Texto da nota de onde sai a categoria sugerida.
  String textoCategoria = '';

  String get categoriaFinal =>
      categoria ??
      categoriaSugerida('${descricao.text} $textoCategoria', receita: false, participante: fornecedor.text) ??
      categoriasDe(false).last;

  bool get gadoFinal => gado ?? ultimaFoiDoGado(fornecedor.text) ?? false;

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

  /// Mostra para conferir o que foi entendido do texto lido.
  void _mostrar(String t) {
    final n = lerNotaXml(t) ?? lerNotaTexto(t);
    final nomes = [for (final i in Db.registros('insumos')) if (i['propriedade_id'] == Db.pid) '${i['nome'] ?? ''}'];
    final ls = lerConversaWhatsApp(t, insumos: nomes).where((m) => m.entendida).toList();
    final total = totalDoDocumento(t, nota: n);
    final itens = n.itens.map((i) => i.descricao).join(' ');
    setState(() {
      texto = t;
      nota = n;
      if (n.data != null) data = n.data!;
      fornecedor.text = n.fornecedor;
      descricao.text = n.itens.firstOrNull?.descricao ?? '';
      textoCategoria = '$itens ${itens.isEmpty ? t : ''}';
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
              if (n.itens.isEmpty && (m.conta == null || total == null || ls.where((x) => x.conta != null).length > 1)) i,
          ]);
    });
    if (n.itens.isEmpty && total == null && ls.isEmpty && mounted) {
      avisar(context, 'Não entendi este arquivo. Tente uma foto mais nítida, de frente e com boa luz.');
    }
  }

  Future<void> _lancarDespesa() async {
    final v = lerNumero(valor.text);
    if (v == null || v <= 0) return avisar(context, 'Informe o valor.');
    final conta = ContaColada(
      receita: false,
      participante: nulo(fornecedor.text),
      descricao: nulo(descricao.text) ?? 'Nota de compra',
      valor: v,
      tipoDoc: 1,
    )
      ..categoria = categoriaFinal
      ..gado = gadoFinal;
    if (possivelRepetida(conta.paraConta(data)) != null &&
        !await confirmar(context, 'Parece repetida', 'Já existe uma despesa parecida, com o mesmo valor. Lançar mesmo assim?',
            ok: 'Lançar mesmo assim')) {
      return;
    }
    if (!mounted) return;
    setState(() => lancando = true);
    try {
      await lancarContaColada(conta, data);
      if (!mounted) return;
      setState(() => despesaLancada = true);
      avisar(context, 'Despesa de ${moeda(v)} lançada em ${conta.categoriaFinal}.${lancamentoPrecisaAprovar ? ' Espera o dono aprovar.' : ''}');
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
        if (texto != null) ...[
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
        if (texto != null && !Db.ehCampo) ...[
          const Secao('Despesa no financeiro'),
          if (n != null && n.itens.isNotEmpty)
            const Text('Ração, sal e remédios que entram no estoque já viram custo quando forem usados. '
                'Lance como despesa só o que não vai para o estoque (diesel, peças, serviços).',
                style: TextStyle(color: Colors.black54)),
          gap,
          campoTexto(fornecedor, 'Fornecedor', onChanged: (_) => setState(() {})),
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
            items: [for (final x in categoriasDe(false)) DropdownMenuItem(value: x, child: Text(x))],
            onChanged: (v) => setState(() => categoria = v ?? categoria),
          ),
          const SizedBox(height: 8),
          EscolhaGeralGado(gado: gadoFinal, onChanged: despesaLancada ? null : (v) => setState(() => gado = v)),
          if (!despesaLancada && categoria == null && gado == null && ultimaFoiDoGado(fornecedor.text) != null)
            Text('Como na última vez com ${fornecedor.text.trim()}',
                style: const TextStyle(fontSize: 13, color: Color(0xFF6A1B9A))),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: Icon(despesaLancada ? Icons.check : Icons.payments_outlined),
            label: Text(despesaLancada ? 'Despesa lançada' : 'Lançar como despesa'),
            onPressed: lancando || despesaLancada ? null : _lancarDespesa,
          ),
        ],
        if (linhas.isNotEmpty) ...[
          Secao('Anotações entendidas (${linhas.length})'),
          for (final (i, m) in linhas.indexed) _linha(i, m),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: lancando || marcadas.isEmpty ? null : _lancarLinhas,
            child: Text('Lançar ${marcadas.length} anotação(ões)'),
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
    if (nova != null && mounted) setState(() => linhas[i] = linhas[i].comConta(nova));
  }

  Widget _linha(int i, MensagemWhatsApp m) {
    if (m.conta case final conta?) {
      return LinhaContaColada(
        conta: conta,
        dataTela: data,
        marcada: marcadas.contains(i),
        repetida: possivelRepetida(conta.paraConta(data)) != null,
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
