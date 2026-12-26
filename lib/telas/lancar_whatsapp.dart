import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/caixa.dart' show possivelRepetida;
import '../dados/contas_extras.dart' show lancamentoPrecisaAprovar;
import '../dados/db.dart';
import '../dados/desfazer.dart';
import '../dados/lista_contas.dart';
import '../dados/voz.dart';
import '../tema.dart';
import '../util/util.dart';
import 'conta_colada.dart';
import 'lancamento_voz.dart' show exemplosVoz;

/// Cola as mensagens do WhatsApp (o peão escreve "brinco 45 peso 450" no grupo)
/// e o app lança tudo de uma vez, depois de conferir.
class LancarWhatsAppPage extends StatefulWidget {
  const LancarWhatsAppPage({super.key});

  @override
  State<LancarWhatsAppPage> createState() => _LancarWhatsAppPageState();
}

class _LancarWhatsAppPageState extends State<LancarWhatsAppPage> {
  final conversa = TextEditingController();
  String data = hojeIso();
  List<MensagemWhatsApp> mensagens = [];
  final marcadas = <int>{};
  final resultado = <int, String>{}; // índice → "ok: ..." ou o erro
  final jaLancadas = <int>{}; // mensagens que já foram lançadas em outra vez
  final repetidas = <int>{}; // despesas parecidas com uma conta que já existe
  bool lancando = false;

  /// Último lançamento, para o Desfazer, e as mensagens que entraram nele.
  FotoLancamento? foto;
  List<MensagemWhatsApp> doUltimo = [];

  @override
  void dispose() {
    conversa.dispose();
    super.dispose();
  }

  List<String> get _insumos =>
      [for (final i in Db.registros('insumos')) if (i['propriedade_id'] == Db.pid) txt(i['nome'])];

  bool _repetida(MensagemWhatsApp m) => m.conta != null && possivelRepetida(m.conta!.paraConta(data)) != null;

  /// Cola o que foi copiado no WhatsApp e já confere.
  Future<void> _colar() async {
    String? texto;
    try {
      texto = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      if (mounted) avisar(context, 'O celular não deixou colar. Segure o dedo no campo Mensagens e toque em Colar.');
      return;
    }
    if (!mounted) return;
    if (txt(texto).trim().isEmpty) {
      avisar(context, 'Não achei texto copiado. Copie as mensagens no WhatsApp e volte aqui.');
      return;
    }
    conversa.text = texto!;
    _conferir();
  }

  /// Troca a mensagem [i] pela corrigida e já deixa marcada para lançar.
  void _trocar(int i, MensagemWhatsApp nova) => setState(() {
        mensagens[i] = nova;
        resultado.remove(i);
        _repetida(nova) ? repetidas.add(i) : repetidas.remove(i);
        nova.entendida && !repetidas.contains(i) && !jaLancadas.contains(i) ? marcadas.add(i) : marcadas.remove(i);
      });

  Future<void> _corrigirConta(int i) async {
    final nova = await corrigirContaColada(context, mensagens[i].conta!, data);
    if (nova != null && mounted) _trocar(i, mensagens[i].comConta(nova));
  }

  Future<void> _corrigirTexto(int i) async {
    final texto = await showDialog<String>(context: context, builder: (_) => _CorrigirTexto(mensagens[i].texto));
    if (texto == null || texto.trim().isEmpty || !mounted) return;
    final nova = mensagens[i].reler(texto, insumos: _insumos);
    nova.conta?.buscarCadastro();
    _trocar(i, nova);
    if (!nova.entendida) avisar(context, 'Ainda não entendi. Veja os exemplos no fim da tela.');
  }

  Future<void> _desfazer() async {
    setState(() => lancando = true);
    await foto!.desfazer();
    await esquecerMensagensLancadas([for (final m in doUltimo) if (m.chave != null) m.chave!]);
    if (!mounted) return;
    setState(() {
      for (final (i, m) in mensagens.indexed) {
        if (!doUltimo.contains(m)) continue;
        resultado.remove(i);
        jaLancadas.remove(i);
        repetidas.remove(i);
        marcadas.add(i);
      }
      foto = null;
      doUltimo = [];
      lancando = false;
    });
    avisar(context, 'Lançamento desfeito.');
  }

  void _conferir() {
    setState(() {
      mensagens = lerConversaWhatsApp(conversa.text, insumos: _insumos);
      buscarCadastros([for (final m in mensagens) if (m.conta != null) m.conta!]);
      resultado.clear();
      // Colou a conversa de novo: o que já foi lançado vem desmarcado.
      final feitas = mensagensJaLancadas();
      jaLancadas
        ..clear()
        ..addAll([for (final (i, m) in mensagens.indexed) if (m.chave != null && feitas.contains(m.chave)) i]);
      repetidas
        ..clear()
        ..addAll([
          for (final (i, m) in mensagens.indexed)
            if (_repetida(m)) i,
        ]);
      marcadas
        ..clear()
        ..addAll([
          for (final (i, m) in mensagens.indexed)
            if (m.entendida && !jaLancadas.contains(i) && !repetidas.contains(i)) i,
        ]);
    });
  }

  Future<void> _lancar() async {
    setState(() => lancando = true);
    var ok = 0;
    final novas = <String>[];
    var contas = 0;
    final entraram = <MensagemWhatsApp>[];
    final antes = FotoLancamento.comecar();
    for (final i in marcadas.toList()..sort()) {
      final m = mensagens[i];
      try {
        if (m.conta case final conta?) {
          await lancarContaColada(conta, data);
          resultado[i] = 'ok: ${conta.titulo}';
          contas++;
        } else {
          final feito = await executarVoz(m.comando!, data: m.data ?? data);
          resultado[i] = 'ok: $feito';
        }
        if (m.chave != null) novas.add(m.chave!);
        entraram.add(m);
        ok++;
      } on StateError catch (e) {
        resultado[i] = e.message;
      } catch (e) {
        resultado[i] = 'Não deu para lançar: $e';
      }
    }
    antes.terminar();
    await guardarMensagensLancadas(novas);
    if (!mounted) return;
    setState(() {
      lancando = false;
      if (ok > 0) {
        foto = antes;
        doUltimo = entraram;
      }
      marcadas.removeWhere((i) => resultado[i]?.startsWith('ok') ?? false);
    });
    avisar(context,
        '$ok lançamento(s) feito(s).${contas > 0 && lancamentoPrecisaAprovar ? ' As contas esperam o dono aprovar.' : ''}');
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Lançar do WhatsApp')),
      bottomNavigationBar: marcadas.isEmpty
          ? null
          : BotaoSalvar(onPressed: lancando ? null : _lancar, texto: 'Lançar ${marcadas.length}'),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('No WhatsApp, segure as mensagens, toque em Copiar e cole aqui. '
            'Também serve a conversa exportada (Mais › Exportar conversa › sem mídia).'),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1565C0), foregroundColor: Colors.white),
          icon: const Icon(Icons.content_paste),
          label: const Text('Colar e conferir'),
          onPressed: lancando ? null : _colar,
        ),
        const SizedBox(height: 16),
        TextField(textCapitalization: TextCapitalization.sentences, 
          controller: conversa,
          minLines: 5,
          maxLines: 12,
          decoration: const InputDecoration(labelText: 'Mensagens', alignLabelWithHint: true),
        ),
        const SizedBox(height: 12),
        DateField(
          label: 'Data (quando a mensagem não traz a data)',
          value: data,
          obrigatorio: true,
          onChanged: (v) => setState(() => data = v!),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(icon: const Icon(Icons.fact_check_outlined), label: const Text('CONFERIR'), onPressed: lancando ? null : _conferir),
        if (foto != null) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE65100), foregroundColor: Colors.white),
            icon: const Icon(Icons.undo),
            label: Text('Desfazer o último (${doUltimo.length})'),
            onPressed: lancando ? null : _desfazer,
          ),
        ],
        if (mensagens.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('${mensagens.where((m) => m.entendida).length} de ${mensagens.length} mensagem(ns) entendida(s)',
              style: tema.titleSmall),
          if (marcadas.any((i) => mensagens[i].conta != null)) Text(_totais(), style: tema.bodyMedium),
          for (final (i, m) in mensagens.indexed) _linha(i, m),
        ],
        const SizedBox(height: 16),
        ExpansionTile(
          leading: const Icon(Icons.lightbulb_outline, color: Color(0xFFF9A825)),
          title: Text('O que o app entende', style: tema.titleSmall),
          tilePadding: EdgeInsets.zero,
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text(exemplosVoz),
            SizedBox(height: 8),
            Text('Lista de despesas ou de receitas:\n'
            'Lançamentos de Despesa em 22/12:\n'
            '• Agro Modelo: adubo - R\$ 1.500,00\n'
            '• Maria Exemplo: frete - R\$ 500,00 (Pix feito em 20/12)\n'
            'Para receitas, comece com "Lançamentos de Receita em 22/12:".\n'
            'Em cada despesa, marque Geral (da fazenda) ou Gado (entra também no custo do rebanho).'),
          ],
        ),
      ]),
    );
  }

  /// Soma do que está marcado, para bater com a lista do WhatsApp.
  String _totais() {
    double soma(bool receita) => [
          for (final i in marcadas)
            if (mensagens[i].conta case final c? when c.receita == receita) c.valor,
        ].fold(0, (a, b) => a + b);
    final d = soma(false), r = soma(true);
    return [if (d > 0 || r == 0) 'Despesas marcadas: ${moeda(d)}', if (r > 0) 'Receitas marcadas: ${moeda(r)}'].join(' · ');
  }

  Widget _linhaConta(int i, ContaColada c) => LinhaContaColada(
        conta: c,
        dataTela: data,
        marcada: marcadas.contains(i),
        repetida: repetidas.contains(i),
        resultado: resultado[i],
        ocupado: lancando,
        aoMarcar: (v) => setState(() => v ? marcadas.add(i) : marcadas.remove(i)),
        aoMudar: () => setState(() {}),
        aoCorrigir: () => _corrigirConta(i),
      );

  Widget _lapis(VoidCallback aoTocar) => IconButton(
        tooltip: 'Corrigir',
        icon: const Icon(Icons.edit, color: Color(0xFF1565C0)),
        onPressed: aoTocar,
      );

  Widget _linha(int i, MensagemWhatsApp m) {
    if (m.conta case final conta?) return _linhaConta(i, conta);
    final r = resultado[i];
    final feito = r != null && r.startsWith('ok');
    final quando = [if (m.autor != null) m.autor!, br(m.data ?? data)].join(' · ');
    if (m.comando == null) {
      return ListTile(
        dense: true,
        leading: const Icon(Icons.help_outline, color: Colors.grey),
        title: Text(m.texto, style: const TextStyle(color: Colors.grey)),
        subtitle: const Text('Não entendi. Toque para corrigir.'),
        trailing: const Icon(Icons.edit, color: Color(0xFF1565C0)),
        onTap: lancando ? null : () => _corrigirTexto(i),
      );
    }
    return CheckboxListTile(
      value: feito || marcadas.contains(i),
      onChanged: feito || lancando ? null : (v) => setState(() => v! ? marcadas.add(i) : marcadas.remove(i)),
      title: Text(m.comando!.descricao),
      secondary: feito || lancando ? null : _lapis(() => _corrigirTexto(i)),
      subtitle: Text(
          r == null ? (jaLancadas.contains(i) ? '$quando · já lançada antes' : quando) : (feito ? 'Lançado' : r),
          style: TextStyle(
              color: r == null ? (jaLancadas.contains(i) ? Cores.alerta : null) : (feito ? Cores.sucesso : Cores.alerta))),
      controlAffinity: ListTileControlAffinity.leading,
    );
  }
}

/// Corrige o texto de uma mensagem que o app não entendeu.
class _CorrigirTexto extends StatefulWidget {
  const _CorrigirTexto(this.texto);
  final String texto;

  @override
  State<_CorrigirTexto> createState() => _CorrigirTextoState();
}

class _CorrigirTextoState extends State<_CorrigirTexto> {
  late final texto = TextEditingController(text: widget.texto);

  @override
  void dispose() {
    texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Corrigir a mensagem'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          campoTexto(texto, 'Mensagem', linhas: 3, foco: true),
          const SizedBox(height: 8),
          const Text('Exemplos: "Maria: frete - R\$ 500,00" ou "brinco 45 peso 450".', style: TextStyle(fontSize: 13)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, texto.text), child: const Text('Conferir')),
        ],
      );
}
