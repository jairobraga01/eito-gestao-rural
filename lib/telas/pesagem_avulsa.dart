import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/pesagem_avulsa.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../dispositivos/leitor_teclado.dart';
import '../dispositivos/voz_stub.dart' if (dart.library.js_interop) '../dispositivos/voz_web.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/teclado_grande.dart';
import 'base.dart';

/// Pesagem avulsa: pesa um lote de gado não cadastrado só para conferir
/// (total, média, menor, maior e arrobas). Nada é gravado no rebanho.
class PesagemAvulsaPage extends StatelessWidget {
  const PesagemAvulsaPage({super.key, this.doMenu = false});

  /// Aberta pelo menu lateral (com o botão Menu) ou empilhada a partir da Pesagem.
  final bool doMenu;

  @override
  Widget build(BuildContext context) => doMenu
      ? const Pagina(titulo: 'Pesagem Avulsa', corpo: PesagemAvulsa())
      : Scaffold(appBar: AppBar(title: const Text('Pesagem Avulsa')), body: const PesagemAvulsa());
}

class PesagemAvulsa extends StatefulWidget {
  const PesagemAvulsa({super.key, this.pesosIniciais = const []});

  /// Só para prévias e testes.
  final List<double> pesosIniciais;

  @override
  State<PesagemAvulsa> createState() => _PesagemAvulsaState();
}

class _PesagemAvulsaState extends State<PesagemAvulsa> {
  late final List<double> _pesos = [...widget.pesosIniciais];
  final _visor = ValueNotifier<String>('');
  final _descricao = TextEditingController();
  final _rendimento = TextEditingController(text: '50');
  final _valorArroba = TextEditingController();
  VoidCallback? _cancelarLeitor;
  bool _ouvindo = false;
  String? _lendo;

  @override
  void initState() {
    super.initState();
    _cancelarLeitor = LeitorTeclado.instancia.assinar(_aoLer);
  }

  @override
  void dispose() {
    _cancelarLeitor?.call();
    _visor.dispose();
    _descricao.dispose();
    _rendimento.dispose();
    _valorArroba.dispose();
    super.dispose();
  }

  ResumoPesagemAvulsa get _resumo => ResumoPesagemAvulsa(_pesos);
  double get _rend {
    final r = lerNumero(_rendimento.text);
    return r == null || r <= 0 || r > 100 ? 50 : r;
  }

  double? get _arroba => lerNumero(_valorArroba.text);

  /// A balança Bluetooth (modo teclado) manda o peso e ele entra direto na lista.
  void _aoLer(String leitura) {
    if (!(ModalRoute.of(context)?.isCurrent ?? false) || !parecePeso(leitura)) return;
    final p = lerNumero(leitura);
    if (p != null) _adicionar(p);
  }

  void _adicionar(double p) {
    if (p <= 0) return;
    setState(() => _pesos.add(p));
    _visor.value = '';
  }

  void _adicionarDoVisor() {
    final p = lerNumero(_visor.value);
    if (p == null || p <= 0) return;
    _adicionar(p);
  }

  Future<void> _ouvir() async {
    setState(() => _ouvindo = true);
    final (texto, falha) = await ouvirFrase();
    if (!mounted) return;
    setState(() => _ouvindo = false);
    final pesos = texto == null ? <double>[] : pesosDaFrase(texto);
    if (pesos.isEmpty) {
      avisar(context, falha ?? 'Não entendi nenhum peso. Fale só os números, por exemplo: 452, 460, 471.');
      return;
    }
    setState(() => _pesos.addAll(pesos));
    avisar(context, pesos.length == 1 ? 'Peso ${kg(pesos.first)} adicionado.' : '${pesos.length} pesos adicionados.');
  }

  /// Planilha (CSV/TXT, como o Excel salva) ou foto/PDF da anotação lida pelo app.
  Future<void> _importar({required bool planilha}) async {
    setState(() => _lendo = planilha ? 'Escolha a planilha…' : 'Escolha a foto ou o PDF…');
    String? texto;
    try {
      texto = planilha
          ? await escolherArquivoTexto(
              aceitar: '.csv,.txt,text/csv,text/plain,text/comma-separated-values,application/vnd.ms-excel')
          : await lerNotaDeArquivo(aviso: (s) {
              if (mounted) setState(() => _lendo = s.replaceFirst('a nota', 'a anotação'));
            });
    } catch (e) {
      if (mounted) avisar(context, '$e');
    }
    if (!mounted) return;
    setState(() => _lendo = null);
    if (texto == null) return;
    final achados = pesosDoArquivo(texto);
    if (achados.isEmpty) {
      avisar(context,
          planilha ? 'Não achei pesos na planilha. Deixe uma coluna "Peso" ou um peso por linha.' : 'Não achei pesos no arquivo.');
      return;
    }
    final conferidos = await _conferir(achados);
    if (conferidos == null || conferidos.isEmpty || !mounted) return;
    setState(() => _pesos.addAll(conferidos));
    avisar(context, '${conferidos.length} pesos adicionados.');
  }

  /// Mostra os pesos achados, um por linha, para a pessoa corrigir antes de somar.
  Future<List<double>?> _conferir(List<double> achados) {
    final ctrl = TextEditingController(text: achados.map(num1).join('\n'));
    return showDialog<List<double>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final lidos = pesosDaFrase(ctrl.text.replaceAll('\n', ' ; '));
          return AlertDialog(
            title: Text('Achei ${lidos.length} pesos'),
            content: SizedBox(
              width: 360,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Confira e corrija se precisar (um peso por linha).'),
                const SizedBox(height: 8),
                Flexible(
                  child: TextField(
                    controller: ctrl,
                    maxLines: 12,
                    minLines: 4,
                    keyboardType: TextInputType.multiline,
                    decoration: const InputDecoration(border: OutlineInputBorder(), suffixText: 'kg'),
                    onChanged: (_) => set(() {}),
                  ),
                ),
                const SizedBox(height: 8),
                Text('Total ${kg(ResumoPesagemAvulsa(lidos).total)}'),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
              FilledButton(onPressed: lidos.isEmpty ? null : () => Navigator.pop(c, lidos), child: const Text('Adicionar')),
            ],
          );
        },
      ),
    ).whenComplete(ctrl.dispose);
  }

  Future<void> _remover(int i) async {
    final p = _pesos[i];
    setState(() => _pesos.removeAt(i));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Peso ${kg(p)} tirado da lista.'),
        action: SnackBarAction(
          label: 'DESFAZER',
          onPressed: () {
            if (mounted) setState(() => _pesos.insert(i.clamp(0, _pesos.length), p));
          },
        ),
      ));
  }

  Future<void> _limpar() async {
    if (_pesos.isEmpty) return;
    if (!await confirmar(context, 'Começar de novo?', 'Os ${_pesos.length} pesos da lista serão apagados.',
        ok: 'Apagar')) {
      return;
    }
    setState(_pesos.clear);
    _visor.value = '';
  }

  String get _texto => _resumo.texto(
      data: dataBr(DateTime.now()), descricao: _descricao.text, rendimento: _rend, valorArroba: _arroba);

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: _texto));
    if (mounted) avisar(context, 'Resultado copiado.');
  }

  void _whatsapp() => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_texto)}'),
      mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final r = _resumo;
    final vazio = _pesos.isEmpty;
    return PopScope(
      canPop: vazio,
      onPopInvokedWithResult: (saiu, _) async {
        if (saiu) return;
        final sair = await confirmar(
            context, 'Sair da pesagem avulsa?', 'A lista não fica salva. Copie ou envie o resultado antes de sair.',
            ok: 'Sair');
        if (sair && context.mounted) {
          setState(_pesos.clear);
          Navigator.of(context).maybePop();
        }
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _ResumoCartao(resumo: r, rendimento: _rend, valorArroba: _arroba),
          const SizedBox(height: 6),
          Text(
            'Gado não cadastrado, só para conferir. Nada é lançado no rebanho.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          VisorNumero(valor: _visor, sufixo: 'kg'),
          const SizedBox(height: 4),
          const Text('A balança adiciona sozinha, ou digite abaixo.', textAlign: TextAlign.center),
          const SizedBox(height: 10),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: TecladoGrande(valor: _visor, decimal: true, maxDigitos: 5),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            if (vozDisponivel) ...[
              SizedBox(
                height: 72,
                width: 72,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    backgroundColor: _ouvindo ? Cores.alerta : Cores.oliva,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _ouvindo ? null : _ouvir,
                  child: Icon(_ouvindo ? Icons.hearing : Icons.mic, size: 34, semanticLabel: 'Falar os pesos'),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: _visor,
                builder: (context, v, _) => FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: Cores.laranja, foregroundColor: Cores.azul, minimumSize: const Size.fromHeight(72)),
                  onPressed: v.isEmpty ? null : _adicionarDoVisor,
                  icon: const Icon(Icons.add, size: 32),
                  label: const Text('ADICIONAR PESO'),
                ),
              ),
            ),
          ]),
          if (vozDisponivel)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('No microfone, fale vários pesos de uma vez: "452, 460, 471".', textAlign: TextAlign.center),
            ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: _lendo != null ? null : () => _importar(planilha: true),
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('Planilha'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: _lendo != null ? null : () => _importar(planilha: false),
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text('Foto ou PDF'),
              ),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_lendo ?? 'Importe os pesos de uma planilha ou da foto/PDF das anotações.',
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _rendimento,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Rend. carcaça', suffixText: '%', isDense: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _valorArroba,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Valor da @', prefixText: 'R\$ ', isDense: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ]),
          gap,
          TextField(
            controller: _descricao,
            decoration: const InputDecoration(
                labelText: 'Descrição (opcional)', hintText: 'Ex.: garrotes do vizinho', isDense: true),
          ),
          const SizedBox(height: 16),
          if (!vazio) ...[
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), minimumSize: const Size.fromHeight(52)),
                  onPressed: _whatsapp,
                  icon: const Icon(Icons.send),
                  label: const Text('WHATSAPP'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _copiar,
                  icon: const Icon(Icons.copy),
                  label: const Text('COPIAR'),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: Text('Pesos (${_pesos.length})', style: Theme.of(context).textTheme.titleMedium),
              ),
              TextButton.icon(onPressed: _limpar, icon: const Icon(Icons.delete_sweep_outlined), label: const Text('Limpar')),
            ]),
            Card(
              margin: EdgeInsets.zero,
              color: Colors.white,
              child: Column(children: [
                for (var i = _pesos.length - 1; i >= 0; i--) ...[
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 16,
                      backgroundColor: Cores.oliva.withValues(alpha: 0.12),
                      child: Text('${i + 1}', style: const TextStyle(fontSize: 13, color: Cores.olivaEscuro)),
                    ),
                    title: Text(kg(_pesos[i]), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                    trailing: IconButton(
                      tooltip: 'Tirar da lista',
                      icon: const Icon(Icons.close),
                      onPressed: () => _remover(i),
                    ),
                  ),
                  if (i > 0) const Divider(height: 1),
                ],
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResumoCartao extends StatelessWidget {
  const _ResumoCartao({required this.resumo, required this.rendimento, this.valorArroba});
  final ResumoPesagemAvulsa resumo;
  final double rendimento;
  final double? valorArroba;

  @override
  Widget build(BuildContext context) {
    final m = resumo.media;
    final arrobasTotal = ResumoPesagemAvulsa.arrobas(resumo.total, rendimento);
    Widget dado(String rotulo, String valor, {bool grande = false}) => Expanded(
          child: Column(children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(valor,
                  style: TextStyle(
                      color: Colors.white, fontSize: grande ? 26 : 19, fontWeight: FontWeight.w800)),
            ),
            Text(rotulo, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(16)),
      child: Column(children: [
        Row(children: [
          dado('cabeças', '${resumo.cabecas}', grande: true),
          dado('peso total', resumo.cabecas == 0 ? '—' : kg(resumo.total), grande: true),
          dado('média', m == null ? '—' : kg(m), grande: true),
        ]),
        const Divider(color: Colors.white24, height: 20),
        Row(children: [
          dado('menor', m == null ? '—' : kg(resumo.menor)),
          dado('maior', m == null ? '—' : kg(resumo.maior)),
          dado('média em @', m == null ? '—' : '${num1(ResumoPesagemAvulsa.arrobas(m, rendimento))} @'),
        ]),
        if (m != null) ...[
          const SizedBox(height: 10),
          Text(
            'Total ${num1(arrobasTotal)} @ (rendimento ${numeroBr(rendimento)}%)'
            '${valorArroba != null && valorArroba! > 0 ? ' · ${moeda(arrobasTotal * valorArroba!)}' : ''}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Cores.laranja, fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ],
      ]),
    );
  }
}
