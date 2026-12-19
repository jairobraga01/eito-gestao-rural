// Telas das vacas sem brinco no protocolo: incluir vaca nova no lote (com
// brinco ou número provisório), dar o brinco à vaca SN e, no curral, o brinco
// não cadastrado que pode ser de uma SN do lote.
import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/sem_brinco.dart';
import '../dispositivos/leitor_teclado.dart';
import '../util/util.dart';

/// Inclui uma fêmea nova no lote. [brinco] vazio = número provisório (SN-..).
/// Devolve o id do animal cadastrado, ou null se cancelou.
Future<int?> incluirVacaNoLote(BuildContext context, Reg lote, {String brinco = ''}) async {
  final cBrinco = TextEditingController(text: brinco);
  final cRaca = TextEditingController();
  var categoria = 'Vaca';
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) => AlertDialog(
        title: Text('Incluir vaca no lote ${txt(lote['nome'])}'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                key: const Key('incluir-brinco'),
                controller: cBrinco,
                autofocus: brinco.isEmpty,
                decoration: const InputDecoration(
                  labelText: 'Brinco',
                  helperText: 'Sem brinco? Deixe em branco: entra como SN-01, SN-02…',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                for (final c in const ['Vaca', 'Novilha', 'Primípara'])
                  ChoiceChip(label: Text(c), selected: categoria == c, onSelected: (_) => setState(() => categoria = c)),
              ]),
              const SizedBox(height: 12),
              campoRaca(cRaca, label: 'Raça (opcional)'),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Incluir')),
        ],
      ),
    ),
  );
  final b = cBrinco.text.trim();
  final raca = cRaca.text.trim();
  Future.delayed(const Duration(seconds: 1), () {
    cBrinco.dispose();
    cRaca.dispose();
  });
  if (ok != true || !context.mounted) return null;
  if (b.isNotEmpty) {
    final existe = await Db.buscarPorCodigo(b, soDestaFazenda: true);
    if (!context.mounted) return null;
    if (existe != null && existe['status'] == 'Ativo') {
      if (existe['sexo'] != 'F') {
        avisar(context, 'O brinco $b é de um macho.');
        return null;
      }
      await porNoProtocolo(lote['id'] as int, existe['id'] as int);
      if (context.mounted) avisar(context, 'Brinco ${existe['brinco']} já era cadastrada: entrou no lote.');
      return existe['id'] as int;
    }
  }
  try {
    final id = await incluirNoProtocolo(lote['id'] as int, brinco: b, categoria: categoria, raca: raca);
    if (context.mounted) {
      avisar(context, 'Brinco ${Db.registro('animais', id)?['brinco'] ?? b} incluída no lote ${txt(lote['nome'])}.');
    }
    return id;
  } catch (e) {
    if (context.mounted) avisar(context, 'Não foi possível incluir: $e');
    return null;
  }
}

/// Dá o brinco à vaca de número provisório. Devolve true se gravou.
Future<bool> darBrincoNaTela(BuildContext context, Reg vaca, {String brinco = ''}) async {
  var b = brinco;
  if (b.isEmpty) {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Brinco da ${txt(vaca['brinco'])}'),
        content: TextField(
          key: const Key('dar-brinco'),
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Brinco novo',
            helperText: 'A IATF, os diagnósticos e a ficha passam para este número.',
            helperMaxLines: 2,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salvar')),
        ],
      ),
    );
    b = c.text.trim();
    Future.delayed(const Duration(seconds: 1), c.dispose);
    if (ok != true || b.isEmpty) return false;
  }
  try {
    final antes = txt(vaca['brinco']);
    await darBrinco(vaca['id'] as int, b);
    if (context.mounted) avisar(context, '$antes agora é o brinco $b. A IATF e a ficha já mostram o número novo.');
    return true;
  } catch (e) {
    if (context.mounted) avisar(context, '$e');
    return false;
  }
}

/// No curral, brinco não cadastrado: é uma vaca SN do lote, uma vaca nova
/// para incluir no lote, ou nada. Devolve o id da vaca para seguir, ou null.
Future<int?> brincoNaoCadastrado(BuildContext context, Reg lote, String brinco) async {
  final sn = semBrincoNoProtocolo(lote);
  final escolha = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Brinco $brinco não cadastrado'),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (sn.isNotEmpty) ...[
            Text('É uma das vacas sem brinco do lote ${txt(lote['nome'])}? Toque nela para dar o brinco $brinco:'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in sn)
                ActionChip(
                  key: Key('sn-${a['brinco']}'),
                  avatar: const Icon(Icons.sell_outlined, size: 18),
                  label: Text(txt(a['brinco'])),
                  onPressed: () => Navigator.pop(d, 'sn:${a['id']}'),
                ),
            ]),
            const SizedBox(height: 12),
          ],
          Text('Ou cadastre como vaca nova e inclua no lote ${txt(lote['nome'])}.'),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
        FilledButton.icon(
          key: const Key('incluir-nova'),
          onPressed: () => Navigator.pop(d, 'nova'),
          icon: const Icon(Icons.add),
          label: const Text('Vaca nova no lote'),
        ),
      ],
    ),
  );
  if (escolha == null || !context.mounted) return null;
  if (escolha == 'nova') return incluirVacaNoLote(context, lote, brinco: brinco);
  final id = int.parse(escolha.substring(3));
  final vaca = Db.registro('animais', id);
  if (vaca == null) return null;
  return await darBrincoNaTela(context, vaca, brinco: brinco) ? id : null;
}

/// Ficha do animal: escolher o protocolo (lote de IATF) da vaca. Toque num
/// lote para pôr a vaca; toque no lote em que ela está para tirar (só sem IA
/// lançada nele). Devolve true se mudou.
Future<bool> escolherProtocoloDaVaca(BuildContext context, Reg vaca) async {
  final id = vaca['id'] as int;
  final lotes = protocolosParaEscolher(id, hojeIso());
  if (lotes.isEmpty) {
    avisar(context, 'Nenhum protocolo de IATF cadastrado. Crie o lote em Reprodução › Protocolos de IATF.');
    return false;
  }
  bool noLote(Reg p) => ((p['femeas'] as List?) ?? const []).any((f) => '$f' == '$id');
  final escolhido = await showDialog<Reg>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Protocolo da ${txt(vaca['brinco'])}'),
      content: SizedBox(
        width: 440,
        child: ListView(shrinkWrap: true, children: [
          for (final p in lotes)
            ListTile(
              key: Key('protocolo-${p['id']}'),
              leading: Icon(noLote(p) ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: noLote(p) ? Colors.green.shade700 : null),
              title: Text(txt(p['nome'])),
              subtitle: Text('D0 ${br(p['inicio'])} · ${((p['femeas'] as List?) ?? const []).length} vacas'
                  '${noLote(p) ? ' · toque para tirar' : ''}'),
              onTap: () => Navigator.pop(d, p),
            ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Fechar'))],
    ),
  );
  if (escolhido == null || !context.mounted) return false;
  final pid = escolhido['id'] as int;
  if (noLote(escolhido)) {
    if (!await confirmar(context, 'Tirar do lote ${txt(escolhido['nome'])}?',
        'A ${txt(vaca['brinco'])} sai do protocolo de D0 ${br(escolhido['inicio'])}.', ok: 'Tirar')) {
      return false;
    }
    final ok = await tirarDoProtocolo(pid, id);
    if (context.mounted) {
      avisar(context, ok ? 'Brinco ${txt(vaca['brinco'])} saiu do lote.' : 'Já tem inseminação lançada neste lote. Desfaça a IA antes.');
    }
    return ok;
  }
  final aberta = await Db.reproducaoAberta(id);
  if (!context.mounted) return false;
  if (aberta?['diagnostico'] == 'Prenhe') {
    avisar(context, 'Brinco ${txt(vaca['brinco'])} está PRENHE. Não entra no protocolo.');
    return false;
  }
  final outro = lotes.where((p) => p['id'] != pid && noLote(p) && '${p['inicio'] ?? ''}'.compareTo(txt(escolhido['inicio'])) == 0);
  if (outro.isNotEmpty) {
    avisar(context, 'Já está no lote ${txt(outro.first['nome'])} com o mesmo D0.');
    return false;
  }
  await porNoProtocolo(pid, id);
  if (context.mounted) avisar(context, 'Brinco ${txt(vaca['brinco'])} entrou no lote ${txt(escolhido['nome'])} (D0 ${br(escolhido['inicio'])}).');
  return true;
}

/// Quadro do lote: vacas sem brinco (toque para dar o brinco) e o botão
/// para incluir vaca nova no protocolo que já existe.
/// Azul do que abre ao tocar (o mesmo do Modo Inseminação).
const _azul = Color(0xFF1F6FB2);
final _botaoAzul = OutlinedButton.styleFrom(
  foregroundColor: _azul,
  backgroundColor: const Color(0xFFEAF3FB),
  side: const BorderSide(color: _azul, width: 1.5),
  textStyle: const TextStyle(fontWeight: FontWeight.w800),
);

class SemBrincoNoLote extends StatefulWidget {
  const SemBrincoNoLote({super.key, required this.lote, this.aoMudar, this.aviso});
  final Reg lote;

  /// Frase a mais quando há vacas sem brinco (ex.: no dia do DG).
  final String? aviso;
  final VoidCallback? aoMudar;

  @override
  State<SemBrincoNoLote> createState() => _SemBrincoNoLoteState();
}

class _SemBrincoNoLoteState extends State<SemBrincoNoLote> {
  void _mudou() {
    if (!mounted) return;
    setState(() {});
    widget.aoMudar?.call();
  }

  @override
  Widget build(BuildContext context) {
    final lote = Db.registro('protocolos', widget.lote['id']) ?? widget.lote;
    final sn = semBrincoNoProtocolo(lote);
    final pode = Db.podeGravar('animais') && Db.podeGravar('protocolos');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (sn.isNotEmpty) ...[
        Row(children: [
          const Icon(Icons.sell_outlined, color: Color(0xFFB45F06)),
          const SizedBox(width: 6),
          Expanded(
            child: Text('${sn.length} sem brinco: toque para dar o brinco',
                style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFB45F06))),
          ),
        ]),
        if (widget.aviso != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(widget.aviso!, style: const TextStyle(color: Color(0xFFB45F06))),
          ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final a in sn)
            ActionChip(
              key: Key('dar-${a['brinco']}'),
              avatar: const Icon(Icons.touch_app, size: 18, color: _azul),
              backgroundColor: Colors.white,
              side: const BorderSide(color: _azul, width: 1.5),
              label: Text(txt(a['brinco']), style: const TextStyle(fontWeight: FontWeight.w800, color: _azul)),
              onPressed: !pode ? null : () async {
                if (await darBrincoNaTela(context, a)) _mudou();
              },
            ),
        ]),
        if (pode && sn.length > 1)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              style: _botaoAzul,
              key: const Key('brinco-em-serie'),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => DarBrincoEmSeriePage(lote: lote)));
                _mudou();
              },
              icon: const Icon(Icons.playlist_play),
              label: Text('Dar o brinco em série (${sn.length})'),
            ),
          ),
        const SizedBox(height: 6),
      ],
      if (pode)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
              style: _botaoAzul,
            key: const Key('incluir-vaca'),
            onPressed: () async {
              if (await incluirVacaNoLote(context, lote) != null) _mudou();
            },
            icon: const Icon(Icons.add_circle_outline),
            label: const Text('Incluir vaca no lote (com ou sem brinco)'),
          ),
        ),
    ]);
  }
}

/// No curral: uma vaca sem brinco por vez (número provisório, categoria,
/// raça), para lançar os brincos novos um atrás do outro. Aceita o bastão.
class DarBrincoEmSeriePage extends StatefulWidget {
  const DarBrincoEmSeriePage({super.key, required this.lote});
  final Reg lote;

  @override
  State<DarBrincoEmSeriePage> createState() => _DarBrincoEmSeriePageState();
}

class _DarBrincoEmSeriePageState extends State<DarBrincoEmSeriePage> {
  final _brinco = TextEditingController();
  final _foco = FocusNode();
  final _pulas = <Object?>{};
  int _feitas = 0;
  bool _gravando = false;
  String? _erro;
  VoidCallback? _cancelarLeitor;

  Reg get _lote => Db.registro('protocolos', widget.lote['id']) ?? widget.lote;
  List<Reg> get _faltam => semBrincoNoProtocolo(_lote);
  Reg? get _atual => _faltam.where((a) => !_pulas.contains(a['id'])).firstOrNull;

  @override
  void initState() {
    super.initState();
    _cancelarLeitor = LeitorTeclado.instancia.assinar((c) {
      if (!(ModalRoute.of(context)?.isCurrent ?? false) || parecePeso(c)) return;
      _brinco.text = c.trim();
      _salvar();
    });
  }

  @override
  void dispose() {
    _cancelarLeitor?.call();
    _brinco.dispose();
    _foco.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final a = _atual;
    final b = _brinco.text.trim();
    if (a == null || b.isEmpty || _gravando) return;
    setState(() => _gravando = true);
    try {
      await darBrinco(a['id'] as int, b);
      if (!mounted) return;
      setState(() {
        _feitas++;
        _erro = null;
        _brinco.clear();
      });
    } catch (e) {
      if (mounted) setState(() => _erro = e is RegistroDuplicado ? e.mensagem : '$e');
    }
    if (mounted) setState(() => _gravando = false);
    _foco.requestFocus();
  }

  void _pular() => setState(() {
        _pulas.add(_atual?['id']);
        _erro = null;
        _brinco.clear();
      });

  @override
  Widget build(BuildContext context) {
    final a = _atual;
    final faltam = _faltam.length;
    return Scaffold(
      appBar: AppBar(title: Text('Brincos · lote ${txt(_lote['nome'])}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(
          a == null
              ? (faltam == 0 ? 'Pronto: todas as vacas do lote têm brinco.' : 'Fim da fila. $faltam vaca(s) pulada(s) ainda sem brinco.')
              : 'Faltam $faltam · $_feitas brinco(s) dado(s) agora',
          style: TextStyle(
              fontSize: 18, fontWeight: FontWeight.w800, color: faltam == 0 ? Colors.green.shade800 : const Color(0xFFB45F06)),
        ),
        gap,
        if (a != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(txt(a['brinco']), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
                Text([
                  txt(a['categoria']),
                  if (txt(a['raca']).isNotEmpty) txt(a['raca']),
                  if (txt(a['pelagem']).isNotEmpty) txt(a['pelagem']),
                ].join(' · ')),
                if (txt(a['obs']).isNotEmpty)
                  Text(txt(a['obs']), style: const TextStyle(color: Colors.black54)),
              ]),
            ),
          ),
          gap,
          TextField(
            key: const Key('serie-brinco'),
            controller: _brinco,
            focusNode: _foco,
            autofocus: true,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _salvar(),
            decoration: InputDecoration(
              labelText: 'Brinco novo da ${txt(a['brinco'])}',
              helperText: 'Digite ou passe o bastão. A IATF e a ficha passam para este número.',
              helperMaxLines: 2,
              errorText: _erro,
            ),
          ),
          gap,
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(onPressed: _gravando ? null : _pular, icon: const Icon(Icons.skip_next), label: const Text('Pular')),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                key: const Key('serie-salvar'),
                onPressed: _gravando ? null : _salvar,
                icon: const Icon(Icons.check),
                label: const Text('Salvar e próxima'),
              ),
            ),
          ]),
        ] else ...[
          if (_pulas.isNotEmpty && faltam > 0)
            OutlinedButton.icon(
              onPressed: () => setState(_pulas.clear),
              icon: const Icon(Icons.replay),
              label: const Text('Voltar às puladas'),
            ),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Concluir')),
        ],
      ]),
    );
  }
}
