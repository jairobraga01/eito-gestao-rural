import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/db.dart';
import '../dados/gestao.dart' show alertaConsanguinidade;
import '../dados/iatf.dart';
import '../dados/importar_iatf.dart' show codigoBrinco;
import '../dados/indicadores.dart' show notasEcc;
import '../dados/modo_ia.dart';
import '../dispositivos/leitor_teclado.dart';
import '../dispositivos/voz_stub.dart' if (dart.library.js_interop) '../dispositivos/voz_web.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/teclado_grande.dart';
import 'custos_iatf.dart';
import 'protocolos.dart';
import 'semens.dart';

const tiposInseminacao = ['IATF', 'IA', 'TE (embrião)'];

enum EtapaIa { inseminar, diagnostico }

/// Inseminação no tronco, uma vaca atrás da outra: lê o brinco, preenche a
/// ficha da vaca (ECC, cio, implante, bezerro...) e registra IA/IATF com o
/// sêmen escolhido (dá baixa da dose). Na etapa de diagnóstico, lê o brinco e
/// marca prenhe ou vazia; prenhe já mostra o parto previsto. Prenhe com 2º
/// diagnóstico pendente abre a confirmação (perdeu = perda embrionária).
class ModoInseminacao extends StatefulWidget {
  const ModoInseminacao({super.key, this.etapa = EtapaIa.inseminar});
  final EtapaIa etapa;

  @override
  State<ModoInseminacao> createState() => _ModoInseminacaoState();
}

class _ModoInseminacaoState extends State<ModoInseminacao> {
  late EtapaIa _etapa = widget.etapa;
  final Set<int> _feitos = {};
  VoidCallback? _cancelarLeitor;
  String _tipo = 'IATF';
  int? _semenId;
  final _inseminador = TextEditingController();
  final _protocolo = TextEditingController();
  final _tecnico = TextEditingController();
  String _data = hojeIso();
  String _hora = _agora();
  bool _fichaPorVaca = true;
  Reg _ficha = {};
  String? _sexoFeto; // sexagem fetal no diagnóstico
  final _obs = TextEditingController();
  final _peso = TextEditingController();
  final _temperatura = TextEditingController();
  final _folD = TextEditingController();
  final _folE = TextEditingController();
  bool _avisouSemEstoque = false;
  Reg? _atual; // vaca no tronco aguardando o diagnóstico
  Reg? _servico;
  String? _mensagem;
  Color _corMensagem = Cores.sucesso;
  bool _buscando = false;
  bool _ouvindo = false;
  int? _loteId; // lote escolhido no cartão "quem falta"
  /// Registros desta passada, o último por cima: (rótulo, foto de antes, vaca).
  final List<(String, FotoIa, int)> _historico = [];

  bool get _inseminar => _etapa == EtapaIa.inseminar;

  @override
  void initState() {
    super.initState();
    _cancelarLeitor = LeitorTeclado.instancia.assinar(_aoLer);
  }

  @override
  void dispose() {
    _cancelarLeitor?.call();
    for (final c in [_inseminador, _protocolo, _tecnico, _obs, _peso, _temperatura, _folD, _folE]) {
      c.dispose();
    }
    super.dispose();
  }

  void _avisar(String texto, {Color cor = Cores.sucesso}) => setState(() {
        _mensagem = texto;
        _corMensagem = cor;
      });

  void _aoLer(String leitura) {
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    if (parecePeso(leitura)) return; // leitura da balança
    _receberBrinco(leitura);
  }

  Future<void> _digitarBrinco() async {
    final c = await pedirNumero(context, titulo: 'Número do brinco');
    if (c != null && c.trim().isNotEmpty) _receberBrinco(c.trim());
  }

  Future<bool> _perguntar(String titulo, String texto, String ok) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(titulo),
          content: Text(texto, style: const TextStyle(fontSize: 18)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('PULAR')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
          ],
        ),
      ) ==
      true;

  Future<void> _receberBrinco(String codigo, {int? animalId}) async {
    if (_buscando) return;
    setState(() => _buscando = true);
    var a = animalId != null ? await Db.animal(animalId) : await Db.buscarPorCodigo(codigo, soDestaFazenda: true);
    if (a == null) {
      // "1" acha a "01" (e o contrário).
      final b = animalPorBrinco(codigo);
      if (b != null) a = await Db.animal(b['id'] as int);
    }
    if (!mounted) return;
    setState(() => _buscando = false);

    if (a == null) return _avisar('Brinco $codigo não cadastrado.', cor: Cores.alerta);
    final brinco = a['brinco'];
    if (a['status'] != 'Ativo') return _avisar('Brinco $brinco já saiu do rebanho (${a['status']}).', cor: Cores.alerta);
    if (a['sexo'] != 'F') return _avisar('Brinco $brinco é macho.', cor: Cores.alerta);
    final id = a['id'] as int;
    // Outra vaca chegou com a atual ainda na tela sem registro: pergunta antes de trocar.
    final naTela = _atual;
    if (naTela != null && naTela['id'] != id &&
        !await _perguntar('Brinco ${naTela['brinco']} ainda não foi registrada',
            'Trocar para o brinco $brinco? A ${naTela['brinco']} fica sem ${_inseminar ? 'inseminação' : 'diagnóstico'}.', 'TROCAR')) {
      return;
    }
    if (!mounted) return;
    final aberto = await Db.reproducaoAberta(id);
    if (!mounted) return;

    if (!_inseminar) {
      // 2º diagnóstico só a partir de 45 dias da IA (e não na mesma passada do 1º).
      final confirmar = aberto?['diagnostico'] == 'Prenhe' &&
          aberto?['data_confirmacao'] == null &&
          !_feitos.contains(id) &&
          txt(aberto?['data']).isNotEmpty &&
          diasEntre(txt(aberto!['data']), _data) >= 45;
      if (aberto == null || (aberto['diagnostico'] != 'Pendente' && !confirmar)) {
        return _avisar(
            aberto == null
                ? 'Brinco $brinco não tem serviço aguardando diagnóstico.'
                : 'Brinco $brinco já está PRENHE · parto previsto ${br(aberto['parto_previsto'])}.',
            cor: Cores.alerta);
      }
      // 1º diagnóstico (ultrassom) só a partir de 28 dias da IA.
      final dias = txt(aberto['data']).isEmpty ? 999 : diasEntre(txt(aberto['data']), _data);
      if (aberto['diagnostico'] == 'Pendente' && dias < 28) {
        return _avisar(
            'Brinco $brinco: ${aberto['tipo']} há $dias dia(s). Diagnóstico só a partir de ${br(somaDias(txt(aberto['data']), 28))}.',
            cor: Cores.alerta);
      }
      final fora = avisoForaDaFase(id, _data, diagnostico: true, servico: aberto);
      if (fora != null && !await _perguntar('Antes do dia do DG', fora, 'DIAGNOSTICAR')) return;
      if (!mounted) return;
      setState(() {
        _atual = a;
        _servico = aberto;
        _sexoFeto = aberto['sexo_feto'] as String?;
        _mensagem = null;
      });
      return;
    }

    if (_feitos.contains(id)) {
      return _avisar('Brinco $brinco JÁ foi inseminada agora. Não registrei de novo.', cor: Cores.alerta);
    }
    if (aberto?['diagnostico'] == 'Prenhe') {
      return _avisar('Brinco $brinco já está PRENHE · parto previsto ${br(aberto!['parto_previsto'])}. Não registrei.',
          cor: Cores.alerta);
    }
    if (aberto != null &&
        !await _perguntar('Brinco $brinco aguarda diagnóstico',
            '${aberto['tipo']} de ${br(aberto['data'])} ainda sem diagnóstico. Registrar nova inseminação? A anterior fica como vazia.',
            'INSEMINAR')) {
      return;
    }
    final fora = avisoForaDaFase(id, _data, diagnostico: false);
    if (fora != null && (!mounted || !await _perguntar('Fora do dia da IATF', fora, 'INSEMINAR ASSIM'))) return;
    if (!mounted) return;
    if (_fichaPorVaca) {
      _abrirFicha(a);
      return;
    }
    await _registrar(a);
  }

  /// Vaca no tronco: abre a ficha já com o que o app sabe (categoria, dias de parida, ECC recente).
  void _abrirFicha(Reg a) {
    final auto = fichaAutomatica(a['id'] as int, _data);
    for (final c in [_obs, _peso, _temperatura, _folD, _folE]) {
      c.clear();
    }
    setState(() {
      _atual = a;
      _mensagem = null;
      _ficha = {
        'ecc': auto['ecc'],
        'implante': 'Retirado normal',
        'tratamentos': <String>[],
        if (auto['categoria_ia'] == 'Novilha') 'bezerro': false,
      };
    });
  }

  Reg _fichaPreenchida() => {
        ..._ficha,
        'hora': _hora,
        'tecnico': nulo(_tecnico.text),
        'peso': lerNumero(_peso.text),
        'temperatura': lerNumero(_temperatura.text),
        'foliculo_d': lerNumero(_folD.text),
        'foliculo_e': lerNumero(_folE.text),
        'obs': nulo(_obs.text),
      };

  Future<void> _registrar(Reg a, {Reg ficha = const {}}) async {
    final id = a['id'] as int;
    final brinco = a['brinco'];
    final semen = Db.registro('semens', _semenId);
    final parentesco = alertaConsanguinidade(id, semen?['touro']);
    if (parentesco != null) {
      if (!mounted || !await _perguntar('Atenção: consanguinidade', parentesco, 'INSEMINAR ASSIM')) return;
    }
    final doses = (semen?['doses'] as num?)?.toInt() ?? 0;
    if (semen != null && doses <= 0 && !_avisouSemEstoque) {
      if (!mounted) return;
      if (!await _perguntar('Sem doses no estoque',
          'O sêmen de ${semen['touro']} está sem doses cadastradas. Registrar mesmo assim?', 'REGISTRAR')) {
        return;
      }
      _avisouSemEstoque = true;
    }
    final int servico;
    final foto = fotoIa();
    try {
      servico = await inseminarComFicha(
        femeaId: id,
        data: _data,
        tipo: _tipo,
        semenId: semen == null ? null : _semenId,
        inseminador: nulo(_inseminador.text),
        protocolo: nulo(_protocolo.text),
        ficha: {'hora': _hora, 'tecnico': nulo(_tecnico.text), ...ficha},
      );
    } on RegistroDuplicado catch (e) {
      return _avisar(e.mensagem, cor: Cores.alerta);
    }
    _feitos.add(id);
    _guardar('inseminação do brinco $brinco', foto, id);
    if (!mounted) return;
    final lote = Db.registro('protocolos', Db.registro('reproducoes', servico)?['protocolo_id']);
    final dg = (lote?['dg_dias'] as num?)?.toInt() ?? 30;
    setState(() => _atual = null);
    _avisar([
      '✔ Brinco $brinco: $_tipo',
      if (semen != null) '${semen['touro']} (restam ${doses - 1})',
      'DG a partir de ${br(somaDias(_data, dg))}',
    ].join(' · '));
  }

  Future<void> _descartar(Reg a) async {
    final lote = Db.protocoloDaFemea(a['id'] as int, _data);
    if (!await _perguntar('Descarte / refugo', 'Brinco ${a['brinco']} fica marcada para descarte'
        '${lote == null ? '' : ' e sai do protocolo ${lote['nome']}'}. Não registra a inseminação.', 'DESCARTAR')) {
      return;
    }
    final foto = fotoIa();
    if (lote != null) {
      await descartarDoProtocolo(lote['id'] as int, a['id'] as int);
    } else {
      await Db.atualizar('animais', a['id'] as int, {'descarte': true});
    }
    _feitos.add(a['id'] as int);
    _guardar('descarte do brinco ${a['brinco']}', foto, a['id'] as int);
    if (!mounted) return;
    setState(() => _atual = null);
    _avisar('Brinco ${a['brinco']} marcada para DESCARTE.', cor: Cores.alerta);
  }

  Future<void> _confirmar(bool prenhe) async {
    final a = _atual, s = _servico;
    if (a == null || s == null) return;
    final foto = fotoIa();
    await Db.lancarConfirmacao(s['id'] as int, prenhe, _data, sexoFeto: prenhe ? _sexoFeto : null);
    _feitos.add(a['id'] as int);
    _guardar('2º diagnóstico do brinco ${a['brinco']}', foto, a['id'] as int);
    if (!mounted) return;
    setState(() {
      _atual = null;
      _servico = null;
    });
    _avisar(prenhe ? '✔ Brinco ${a['brinco']}: PRENHEZ CONFIRMADA' : '✔ Brinco ${a['brinco']}: PERDA · fica vazia',
        cor: prenhe ? Cores.sucesso : Cores.alerta);
  }

  Future<void> _diagnosticar(String diagnostico) async {
    final a = _atual, s = _servico;
    if (a == null || s == null) return;
    final foto = fotoIa();
    await Db.lancarDiagnostico(s['id'] as int, diagnostico, _data,
        sexoFeto: diagnostico == 'Prenhe' ? _sexoFeto : null);
    _feitos.add(a['id'] as int);
    _guardar('diagnóstico do brinco ${a['brinco']}', foto, a['id'] as int);
    if (!mounted) return;
    setState(() {
      _atual = null;
      _servico = null;
    });
    _avisar(
        diagnostico == 'Prenhe'
            ? '✔ Brinco ${a['brinco']}: PRENHE${_sexoFeto == null ? '' : ' ($_sexoFeto)'} · parto previsto ${br(Db.partoPrevisto(s['data']))}'
            : '✔ Brinco ${a['brinco']}: VAZIA',
        cor: diagnostico == 'Prenhe' ? Cores.sucesso : Cores.alerta);
  }

  void _guardar(String rotulo, FotoIa foto, int vacaId) {
    _historico.add((rotulo, foto, vacaId));
    if (_historico.length > 20) _historico.removeAt(0);
  }

  /// Desfaz o último registro desta passada (apaga a IA e devolve a dose, ou volta o diagnóstico).
  Future<void> _desfazer() async {
    if (_historico.isEmpty) return;
    final (rotulo, foto, vaca) = _historico.last;
    if (!await _perguntar('Desfazer', 'Desfazer a $rotulo?', 'DESFAZER')) return;
    await desfazerIa(foto);
    _historico.removeLast();
    _feitos.remove(vaca);
    if (!mounted) return;
    _avisar('↩ Desfeita a $rotulo.', cor: Cores.azul);
  }

  /// Fala o brinco e o que fazer: "23 prenhe", "23 vazia macho", "45 Bravo insemina".
  Future<void> _falar() async {
    setState(() => _ouvindo = true);
    final (texto, falha) = await ouvirFrase();
    if (!mounted) return;
    setState(() => _ouvindo = false);
    if (texto == null || texto.trim().isEmpty) return _avisar(falha ?? 'Não ouvi nada.', cor: Cores.alerta);
    final semens = await Db.semens();
    if (!mounted) return;
    final c = lerComandoVozIa(texto, [for (final s in semens) txt(s['touro'])]);
    if (c.vazio) {
      return _avisar('Ouvi "$texto", mas não entendi. Fale, por exemplo: "23 prenhe" ou "23 Bravo insemina".',
          cor: Cores.alerta);
    }
    if (c.touro != null && _inseminar) {
      final doTouro = semens.where((s) => txt(s['touro']) == c.touro).toList()
        ..sort((x, y) => ((y['doses'] as num?) ?? 0).compareTo((x['doses'] as num?) ?? 0));
      setState(() {
        _semenId = doTouro.first['id'] as int;
        _avisouSemEstoque = false;
      });
    }
    bool mesma(Reg? a) => a != null && (c.brinco == null || codigoBrinco(txt(a['brinco'])) == codigoBrinco(c.brinco!));
    if (c.brinco != null && !mesma(_atual)) {
      await _receberBrinco(c.brinco!);
      if (!mounted) return;
    }
    final a = _atual;
    if (!mesma(a)) {
      if (c.brinco == null && c.touro != null) _avisar('Sêmen: ${c.touro}');
      return;
    }
    if (c.sexo != null && !_inseminar) setState(() => _sexoFeto = c.sexo);
    final s = _servico;
    switch (c.acao) {
      case 'prenhe' || 'vazia' when !_inseminar && s != null:
        if (s['diagnostico'] == 'Prenhe') {
          await _confirmar(c.acao == 'prenhe');
        } else {
          await _diagnosticar(c.acao == 'prenhe' ? 'Prenhe' : 'Vazia');
        }
      case 'inseminar' when _inseminar:
        await _registrar(a!, ficha: _fichaPreenchida());
      case 'descarte' when _inseminar:
        await _descartar(a!);
    }
  }

  /// Resumo do manejo do dia: WhatsApp ou copiar.
  Future<void> _resumo(Reg? lote) async {
    final texto = resumoDiaIa(_data, lote: lote, diagnostico: !_inseminar);
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Resumo do dia'),
        content: SingleChildScrollView(child: SelectableText(texto)),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: texto));
              Navigator.pop(c);
              avisar(context, 'Resumo copiado.');
            },
            child: const Text('COPIAR'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(c);
              launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}'), mode: LaunchMode.externalApplication);
            },
            icon: const Icon(Icons.send),
            label: const Text('WHATSAPP'),
          ),
        ],
      ),
    );
  }

  /// Novo protocolo com as vazias do lote, começando no D0 escolhido.
  Future<void> _ressincronizar(Reg lote) async {
    final n = vaziasParaRessinc(lote).length;
    final d = await showDatePicker(
      context: context,
      helpText: 'D0 da ressincronização ($n vazias)',
      initialDate: DateTime.parse(somaDias(_data, 1)),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null || !mounted) return;
    final id = await ressincronizar(lote, d.toIso8601String().substring(0, 10));
    if (!mounted) return;
    _avisar(id == null ? 'Nenhuma vazia para ressincronizar.' : '✔ $n vazias no protocolo de ressincronização, D0 ${br(d.toIso8601String())}.');
  }

  void _trocarEtapa(EtapaIa e) => setState(() {
        _etapa = e;
        _feitos.clear();
        _loteId = null;
        _atual = null;
        _servico = null;
        _mensagem = null;
      });

  @override
  Widget build(BuildContext context) {
    final lotes = protocolosEmAndamento(_data, diagnostico: !_inseminar);
    // Mantém o lote escolhido mesmo depois que acabou (para ver a ressinc. e as taxas).
    final escolhido = _loteId == null ? null : Db.registro('protocolos', _loteId);
    final lote = escolhido ?? (lotes.isEmpty ? null : lotes.first);
    if (escolhido != null && !lotes.any((l) => l['id'] == escolhido['id'])) lotes.insert(0, escolhido);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Modo Inseminação'),
        actions: [
          if (vozDisponivel)
            IconButton(
              tooltip: 'Falar: "23 prenhe", "23 Bravo insemina"',
              icon: Icon(_ouvindo ? Icons.hearing : Icons.mic),
              onPressed: _ouvindo ? null : _falar,
            ),
          IconButton(
            tooltip: _historico.isEmpty ? 'Desfazer' : 'Desfazer a ${_historico.last.$1}',
            icon: const Icon(Icons.undo),
            onPressed: _historico.isEmpty ? null : _desfazer,
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais',
            onSelected: (v) => switch (v) {
              'resumo' => _resumo(lote),
              'protocolos' => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProtocolosPage())),
              'despesas' => escolherProtocoloEAbrir(context, (id) => DespesasIatfPage(id)),
              _ => Navigator.push(context, MaterialPageRoute(builder: (_) => const SemensPage())),
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'resumo', child: ListTile(leading: Icon(Icons.share), title: Text('Resumo do dia (WhatsApp)'))),
              PopupMenuItem(value: 'protocolos', child: ListTile(leading: Icon(Icons.event_note), title: Text('Protocolos de IATF'))),
              PopupMenuItem(
                  value: 'despesas', child: ListTile(leading: Icon(Icons.receipt_long_outlined), title: Text('Despesas e orçamento'))),
              PopupMenuItem(value: 'semens', child: ListTile(leading: Icon(Icons.science_outlined), title: Text('Sêmen e touros'))),
            ],
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('${_feitos.length} feitos',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Cores.laranja)),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          SegmentedButton<EtapaIa>(
            segments: const [
              ButtonSegment(value: EtapaIa.inseminar, label: Text('INSEMINAR'), icon: Icon(Icons.favorite_border)),
              ButtonSegment(value: EtapaIa.diagnostico, label: Text('DIAGNÓSTICO'), icon: Icon(Icons.search)),
            ],
            selected: {_etapa},
            onSelectionChanged: (s) => _trocarEtapa(s.first),
          ),
          const SizedBox(height: 12),
          if (_inseminar) _ajustesInseminacao() else _ajustesDiagnostico(),
          if (lote != null) _cartaoLote(lote, lotes),
          if (_mensagem != null)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: _corMensagem, borderRadius: BorderRadius.circular(14)),
              child: Text(_mensagem!,
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            ),
          const SizedBox(height: 8),
          if (!_inseminar && _atual != null)
            _servico!['diagnostico'] == 'Prenhe' ? _painelConfirmacao(_atual!, _servico!) : _painelDiagnostico(_atual!, _servico!)
          else if (_inseminar && _atual != null)
            _painelFicha(_atual!)
          else
            _painelEspera(),
        ]),
      ),
    );
  }

  Widget _ajustesInseminacao() => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, children: [
              for (final t in tiposInseminacao)
                ChoiceChip(
                  label: Text(t, style: const TextStyle(fontSize: 16)),
                  selected: _tipo == t,
                  onSelected: (_) => setState(() => _tipo = t),
                ),
            ]),
            gap,
            AoMudar<List<Reg>>(
              carregar: Db.semens,
              builder: (context, semens) => Row(children: [
                Expanded(
                  child: escolhaId('Sêmen / touro', _semenId, [
                    for (final s in semens)
                      {
                        ...s,
                        'rotulo': '${s['touro']} · ${(s['doses'] as num?)?.toInt() ?? 0} doses'
                            '${s['preco_dose'] is num ? ' · ${moeda(s['preco_dose'] as num)}' : ''}',
                      },
                  ], (v) => setState(() {
                    _semenId = v;
                    _avisouSemEstoque = false;
                  }), vazio: semens.isEmpty ? 'Nenhum cadastrado' : 'Não informado', campo: 'rotulo'),
                ),
                TextButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SemenFormPage())),
                  child: const Text('NOVO'),
                ),
              ]),
            ),
            gap,
            Row(children: [
              Expanded(child: campoTexto(_inseminador, 'Inseminador')),
              const SizedBox(width: 12),
              Expanded(child: campoTexto(_tecnico, 'Técnico / veterinário')),
            ]),
            gap,
            campoTexto(_protocolo, 'Protocolo (vazio = o do lote)'),
            gap,
            Row(children: [
              Expanded(
                child: DateField(
                    label: 'Data da inseminação', value: _data, obrigatorio: true, onChanged: (v) => setState(() => _data = v!)),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(onPressed: _escolherHora, icon: const Icon(Icons.schedule), label: Text(_hora)),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ficha de cada vaca'),
              subtitle: const Text('ECC, cio, implante, bezerro ao pé... Desligado: registra direto ao ler o brinco.'),
              value: _fichaPorVaca,
              onChanged: (v) => setState(() => _fichaPorVaca = v),
            ),
          ]),
        ),
      );

  /// Lote em andamento: quantas faltam, quem são (toque abre a vaca), e no
  /// diagnóstico a taxa ao vivo por touro e inseminador e a ressincronização.
  Widget _cartaoLote(Reg lote, List<Reg> lotes) {
    final pend = pendenciasLote(lote, _data, diagnostico: !_inseminar);
    final ia = dataIaProtocolo(lote);
    final vazias = _inseminar ? 0 : vaziasParaRessinc(lote).length;
    final r = resultadoProtocolo(lote);
    String pct(double? v) => v == null ? '-' : '${(v * 100).round()}%';
    Widget taxas(String fator) {
      final linhas = concepcaoPorFator(fator, protocoloId: lote['id'] as int)
          .where((l) => l.valor != 'Não informado' || l.total > 0)
          .toList();
      if (linhas.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Por ${fator.toLowerCase()}', style: const TextStyle(fontWeight: FontWeight.w700)),
          for (final l in linhas)
            Row(children: [
              Expanded(child: Text(l.valor, overflow: TextOverflow.ellipsis)),
              Text('${l.prenhes}/${l.total} · ${pct(l.taxa)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
        ]),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: lotes.length > 1
                  ? DropdownButton<int>(
                      isExpanded: true,
                      value: lote['id'] as int,
                      items: [
                        for (final l in lotes)
                          DropdownMenuItem(value: l['id'] as int, child: Text('Lote ${l['nome']} · D0 ${br(l['inicio'])}')),
                      ],
                      onChanged: (v) => setState(() => _loteId = v),
                    )
                  : Text('Lote ${lote['nome']} · D0 ${br(lote['inicio'])}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ]),
          Text(
            pend.faltam.isEmpty
                ? (_inseminar ? 'Todas inseminadas (${pend.total}).' : 'Todas diagnosticadas (${pend.total}).')
                : 'Faltam ${pend.faltam.length} de ${pend.total}'
                    '${_inseminar && ia != null ? ' · IATF ${br(ia)}' : ''}',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: pend.faltam.isEmpty ? Cores.sucesso : Cores.laranja),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: pend.total == 0 ? 0 : pend.feitas / pend.total, minHeight: 8),
          if (pend.faltam.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Ver quem falta (toque para abrir a vaca)'),
              children: [
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final a in pend.faltam)
                    ActionChip(
                      label: Text(txt(a['brinco']), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      onPressed: () => _receberBrinco(txt(a['brinco']), animalId: a['id'] as int),
                    ),
                ]),
              ],
            ),
          if (!_inseminar && r.diagnosticadas > 0) ...[
            const Divider(),
            Text('Prenhez até agora: ${r.prenhes} de ${r.diagnosticadas} · ${pct(r.taxaPrenhez)}',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Cores.oliva)),
            taxas('Touro'),
            taxas('Inseminador'),
          ],
          if (vazias > 0) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _ressincronizar(lote),
              icon: const Icon(Icons.replay),
              label: Text('RESSINCRONIZAR $vazias VAZIA${vazias == 1 ? '' : 'S'}'),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _ajustesDiagnostico() => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: DateField(
              label: 'Data do diagnóstico', value: _data, obrigatorio: true, onChanged: (v) => setState(() => _data = v!)),
        ),
      );

  Widget _painelEspera() => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(20)),
        child: Column(children: [
          _buscando
              ? const SizedBox(height: 72, width: 72, child: CircularProgressIndicator(color: Cores.laranja))
              : const Icon(Icons.contactless_outlined, size: 84, color: Cores.laranja),
          const SizedBox(height: 12),
          Text(_inseminar ? 'Próxima vaca:\nencoste o bastão no brinco' : 'Diagnóstico:\nencoste o bastão no brinco',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: Cores.laranja, foregroundColor: Cores.azul, minimumSize: const Size.fromHeight(68)),
            onPressed: _digitarBrinco,
            icon: const Icon(Icons.dialpad, size: 30),
            label: const Text('DIGITAR Nº DO BRINCO'),
          ),
        ]),
      );

  Widget _painelDiagnostico(Reg a, Reg s) {
    final dias = diasEntre(txt(s['data']), _data);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Brinco ${a['brinco']}',
                  style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
              Text(
                [
                  '${s['tipo']} em ${br(s['data'])} ($dias dias)',
                  if (txt(s['touro']).isNotEmpty) txt(s['touro']),
                ].join(' · '),
                style: const TextStyle(color: Colors.white70, fontSize: 17),
              ),
            ]),
          ),
          IconButton(
            tooltip: 'Trocar animal',
            iconSize: 32,
            color: Colors.white,
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _atual = null),
          ),
        ]),
      ),
      _sexagem(),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: Cores.sucesso, minimumSize: const Size.fromHeight(80)),
        onPressed: () => _diagnosticar('Prenhe'),
        icon: const Icon(Icons.favorite, size: 34),
        label: Text('PRENHE · parto ${br(Db.partoPrevisto(s['data']))}'),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: Cores.alerta, minimumSize: const Size.fromHeight(80)),
        onPressed: () => _diagnosticar('Vazia'),
        icon: const Icon(Icons.close, size: 34),
        label: const Text('VAZIA'),
      ),
    ]);
  }

  Future<void> _escolherHora() async {
    final p = _hora.split(':');
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 8, minute: int.tryParse(p.last) ?? 0));
    if (t != null) setState(() => _hora = _hhmm(t.hour, t.minute));
  }

  Widget _cabecalhoVaca(Reg a, String linha) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Brinco ${a['brinco']}',
                  style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
              Text(linha, style: const TextStyle(color: Colors.white70, fontSize: 17)),
            ]),
          ),
          IconButton(
            tooltip: 'Trocar animal',
            iconSize: 32,
            color: Colors.white,
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _atual = null),
          ),
        ]),
      );

  Widget _opcoes(String titulo, String campo, List<String> opcoes, {String Function(String)? rotulo}) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final o in opcoes)
              ChoiceChip(
                label: Text(rotulo == null ? o : rotulo(o), style: const TextStyle(fontSize: 16)),
                selected: _ficha[campo] == o,
                onSelected: (sel) => setState(() => _ficha[campo] = sel ? o : null),
              ),
          ]),
        ]),
      );

  Widget _painelFicha(Reg a) {
    final auto = fichaAutomatica(a['id'] as int, _data);
    final dias = auto['dias_parida'];
    final tratamentos = (_ficha['tratamentos'] as List<String>?) ?? <String>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _cabecalhoVaca(a, [
        auto['categoria_ia'],
        if (dias != null) '$dias dias de parida',
        '${auto['ordem']}º serviço',
        if (txt(a['raca']).isNotEmpty) txt(a['raca']),
      ].join(' · ')),
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('ECC', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final n in notasEcc)
                    ChoiceChip(
                      label: Text(num1(n), style: const TextStyle(fontSize: 16)),
                      selected: _ficha['ecc'] == n,
                      onSelected: (sel) => setState(() => _ficha['ecc'] = sel ? n : null),
                    ),
                ]),
              ]),
            ),
            _opcoes('Escore de cio', 'escore_cio', escoresCio),
            _opcoes('Implante', 'implante', statusImplante),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bezerro ao pé', style: TextStyle(fontWeight: FontWeight.w700)),
              value: _ficha['bezerro'] == true,
              onChanged: (v) => setState(() => _ficha['bezerro'] = v),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Mais detalhes', style: TextStyle(fontWeight: FontWeight.w700)),
              childrenPadding: const EdgeInsets.only(bottom: 8),
              children: [
                _opcoes('Ciclicidade', 'ciclicidade', opcoesCiclicidade),
                _opcoes('Saída do brete', 'saida_brete', saidasBrete),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final t in tratamentosIa)
                      FilterChip(
                        label: Text(t),
                        selected: tratamentos.contains(t),
                        onSelected: (sel) => setState(() => _ficha['tratamentos'] = [
                              for (final x in tratamentosIa)
                                if (x == t ? sel : tratamentos.contains(x)) x,
                            ]),
                      ),
                  ]),
                ),
                gap,
                Row(children: [
                  Expanded(child: campoTexto(_peso, 'Peso', numero: true, sufixo: 'kg')),
                  const SizedBox(width: 8),
                  Expanded(child: campoTexto(_temperatura, 'Temp. retal', numero: true, sufixo: '°C')),
                ]),
                gap,
                Row(children: [
                  Expanded(child: campoTexto(_folD, 'Folículo direito', numero: true, sufixo: 'mm')),
                  const SizedBox(width: 8),
                  Expanded(child: campoTexto(_folE, 'Folículo esquerdo', numero: true, sufixo: 'mm')),
                ]),
              ],
            ),
            campoTexto(_obs, 'Observação clínica'),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: Cores.sucesso, minimumSize: const Size.fromHeight(80)),
        onPressed: () => _registrar(a, ficha: _fichaPreenchida()),
        icon: const Icon(Icons.favorite, size: 34),
        label: Text('INSEMINAR · $_tipo'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(foregroundColor: Cores.alerta, minimumSize: const Size.fromHeight(56)),
        onPressed: () => _descartar(a),
        icon: const Icon(Icons.block),
        label: const Text('DESCARTE / REFUGO'),
      ),
    ]);
  }

  /// Sexagem fetal (opcional): marca o sexo antes de tocar em PRENHE.
  Widget _sexagem() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const Text('Sexagem:', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          for (final x in ['Fêmea', 'Macho'])
            ChoiceChip(
              label: Text(x, style: const TextStyle(fontSize: 18)),
              selected: _sexoFeto == x,
              onSelected: (sel) => setState(() => _sexoFeto = sel ? x : null),
            ),
        ]),
      );

  Widget _painelConfirmacao(Reg a, Reg s) {
    final dias = diasEntre(txt(s['data']), _data);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _cabecalhoVaca(a, [
        '2º diagnóstico · ${s['tipo']} em ${br(s['data'])} ($dias dias)',
        if (txt(s['touro']).isNotEmpty) txt(s['touro']),
      ].join(' · ')),
      _sexagem(),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: Cores.sucesso, minimumSize: const Size.fromHeight(80)),
        onPressed: () => _confirmar(true),
        icon: const Icon(Icons.verified, size: 34),
        label: Text('CONFIRMA PRENHE · parto ${br(s['parto_previsto'])}'),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: Cores.alerta, minimumSize: const Size.fromHeight(80)),
        onPressed: () => _confirmar(false),
        icon: const Icon(Icons.close, size: 34),
        label: const Text('PERDEU · VAZIA'),
      ),
    ]);
  }
}

String _hhmm(int h, int m) => '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

String _agora() {
  final d = DateTime.now();
  return _hhmm(d.hour, d.minute);
}
