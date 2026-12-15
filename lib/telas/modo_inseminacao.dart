import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/analises_ia.dart';
import '../dados/andrologico.dart' show situacaoTouros;
import '../dados/db.dart';
import '../dados/gestao.dart' show alertaConsanguinidade;
import '../dados/iatf.dart';
import '../dados/importar_iatf.dart' show codigoBrinco;
import '../dados/indicadores.dart' show notasEcc;
import '../dados/modo_ia.dart';
import '../dados/relatorio_iatf.dart' show htmlRelatorioIatf;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart' show imprimirHtml;
import '../dispositivos/leitor_teclado.dart';
import '../dispositivos/voz_stub.dart' if (dart.library.js_interop) '../dispositivos/voz_web.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/teclado_grande.dart';
import 'analises_ia.dart';
import 'colocar_implante.dart';
import 'custos_iatf.dart';
import 'importar_iatf.dart' show ImportarIatfPage;
import 'planilhas_iatf.dart' show PlanilhasIatfPage;
import 'estacao_monta.dart' show EstacoesPage;
import 'vacas_problema.dart' show VacasProblemaPage;
import 'protocolos.dart';
import 'retirada_implante.dart';
import 'sem_brinco.dart';
import 'semens.dart';

const tiposInseminacao = ['IATF', 'IA', 'TE (embrião)'];

enum EtapaIa { inseminar, diagnostico }

/// Inseminação no tronco, uma vaca atrás da outra: lê o brinco, preenche a
/// ficha da vaca (ECC, cio, implante, bezerro...) e registra IA/IATF com o
/// sêmen escolhido (dá baixa da dose). Na etapa de diagnóstico, lê o brinco e
/// marca prenhe ou vazia; prenhe já mostra o parto previsto. Prenhe com 2º
/// diagnóstico pendente abre a confirmação (perdeu = perda embrionária).
class ModoInseminacao extends StatefulWidget {
  const ModoInseminacao({super.key, this.etapa});
  /// Abre direto na tela de trabalho desta etapa; null abre a página inicial com os atalhos.
  final EtapaIa? etapa;

  @override
  State<ModoInseminacao> createState() => _ModoInseminacaoState();
}

class _ModoInseminacaoState extends State<ModoInseminacao> {
  late EtapaIa _etapa = widget.etapa ?? EtapaIa.inseminar;
  /// false: página inicial (atalhos e os botões Inseminar/Diagnóstico); true: tela de trabalho.
  late bool _trabalhando = widget.etapa != null;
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
    if (!_trabalhando) setState(() => _trabalhando = true); // leu um brinco na página inicial: vai inseminar
    _receberBrinco(leitura);
  }

  Future<void> _digitarBrinco() async {
    final c = await pedirNumero(context,
        titulo: 'Número do brinco',
        sn: Db.podeGravar('animais') && Db.podeGravar('protocolos'),
        dica: 'Vaca sem número? Toque em SN e confirme para incluir no lote (ou SN + número para achar a SN-01, SN-02…).');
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
    // "SN" sozinho: vaca nova sem brinco, entra no lote com número provisório.
    if (animalId == null && RegExp(r'^sn\s*-?\s*$', caseSensitive: false).hasMatch(codigo.trim())) {
      final lote = _loteAtual();
      if (lote == null || !Db.podeGravar('animais') || !Db.podeGravar('protocolos')) {
        return _avisar('Sem lote de IATF para incluir a vaca sem número.', cor: Cores.alerta);
      }
      final novo = await incluirVacaNoLote(context, lote);
      if (!mounted || novo == null) return;
      setState(() {});
      return _receberBrinco('', animalId: novo);
    }
    setState(() => _buscando = true);
    var a = animalId != null ? await Db.animal(animalId) : await Db.buscarPorCodigo(codigo, soDestaFazenda: true);
    if (a == null) {
      // "1" acha a "01" (e o contrário).
      final b = animalPorBrinco(codigo);
      if (b != null) a = await Db.animal(b['id'] as int);
    }
    if (!mounted) return;
    setState(() => _buscando = false);

    if (a == null) {
      // Pode ser uma vaca sem brinco (SN) do lote, ou vaca nova para incluir no protocolo.
      final lote = _loteAtual();
      if (lote == null || !Db.podeGravar('animais')) return _avisar('Brinco $codigo não cadastrado.', cor: Cores.alerta);
      final novo = await brincoNaoCadastrado(context, lote, codigo);
      if (!mounted) return;
      if (novo == null) return _avisar('Brinco $codigo não cadastrado.', cor: Cores.alerta);
      setState(() {});
      return _receberBrinco(codigo, animalId: novo);
    }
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
    // Mesmo brinco lido de novo no dia (outro aparelho ou depois de fechar o app).
    final repetido = _feitos.contains(id) ? null : jaLancadoNoDia(id, _data, diagnostico: !_inseminar);
    if (repetido != null) {
      if (!_inseminar) return _avisar('Brinco $brinco: $repetido Não registrei de novo.', cor: Cores.alerta);
      if (!await _perguntar('Brinco $brinco já passou hoje', '$repetido Lançar outra inseminação?', 'INSEMINAR DE NOVO')) return;
      if (!mounted) return;
    }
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
        repetido == null &&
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
        'categoria_ia': auto['categoria_ia'],
        'ecc': auto['ecc'],
        'implante': auto['implante'] ?? 'Retirado normal',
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
    foto.terminar();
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

  /// Atalhos no topo da tela, com ícone e nome: 3 por linha no celular.
  Widget _atalhos(Reg? lote) {
    void abrir(Widget Function(int) pagina) => lote == null
        ? escolherProtocoloEAbrir(context, pagina)
        : Navigator.push(context, MaterialPageRoute(builder: (_) => pagina(lote['id'] as int)));
    final itens = <(IconData, String, Color, VoidCallback)>[
      (Icons.picture_as_pdf_outlined, 'Relatório IATF', const Color(0xFFC0392B), () => _relatorioPdf(lote)),
      (Icons.request_quote_outlined, 'Orçamento', const Color(0xFF6A3FA0), () => abrir((id) => OrcamentoIatfPage(id))),
      (Icons.receipt_long_outlined, 'Despesas', const Color(0xFF8E5A1F), () => abrir((id) => DespesasIatfPage(id))),
      (Icons.table_view_outlined, 'Vacas do lote', const Color(0xFF7A5C00), () => abrir((id) => ProtocoloResultadoPage(id))),
      (Icons.table_chart_outlined, 'Planilhas Excel/Calc', const Color(0xFF1D6F42),
          () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlanilhasIatfPage(protocoloId: lote?['id'] as int?)))),
      (Icons.upload_file, 'Importar planilha', const Color(0xFF0369A3),
          () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ImportarIatfPage()))),
      (Icons.share, 'Resumo do dia', const Color(0xFF25A244), () => _resumo(lote)),
      (Icons.event_note, 'Protocolos', Cores.oliva,
          () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProtocolosPage()))),
      (Icons.science_outlined, 'Sêmen e touros', const Color(0xFF2E6DA4),
          () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SemensPage()))),
    ];
    return _grade(itens);
  }

  /// Análises da estação: indicadores, comparação, partos, descarte, touros e simulador.
  Widget _analises() {
    void ir(Widget p) => Navigator.push(context, MaterialPageRoute(builder: (_) => p));
    return _grade([
      (Icons.date_range, 'Estação de monta', const Color(0xFF00796B), () => ir(const EstacoesPage())),
      (Icons.compare_arrows, 'Comparar estações', const Color(0xFF1F4E79), () => ir(const CompararEstacoesPage())),
      (Icons.child_friendly_outlined, 'Partos e bezerros', const Color(0xFFB0367C), () => ir(const PartosBezerrosPage())),
      (Icons.block, 'Descarte sugerido', Cores.alerta, () => ir(const VacasProblemaPage())),
      (Icons.emoji_events_outlined, 'Ranking touros', const Color(0xFFB45F06), () => ir(const TourosIaPage())),
      (Icons.calculate_outlined, 'IATF × monta', const Color(0xFF6A3FA0), () => ir(const SimuladorIatfPage())),
    ]);
  }

  Widget _grade(List<(IconData, String, Color, VoidCallback)> itens) {
    return LayoutBuilder(builder: (context, c) {
      final colunas = c.maxWidth < 560 ? 3 : 6;
      final largura = (c.maxWidth - 8 * (colunas - 1)) / colunas;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (icone, nome, cor, acao) in itens)
          SizedBox(
            width: largura,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              elevation: 1,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: acao,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  child: Column(children: [
                    CircleAvatar(
                        radius: 20, backgroundColor: cor.withValues(alpha: 0.12), child: Icon(icone, color: cor, size: 24)),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 30,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(nome.replaceFirst(' ', '\n'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.15)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }

  /// Abre o D0 (colocar implante): o lote com D0 perto de hoje, ou escolher;
  /// sem nenhum protocolo, abre o cadastro do lote novo.
  Future<void> _abrirD0() async {
    final lote = lotesDoD0(_data).firstOrNull;
    if (lote != null) {
      await Navigator.push(
          context, MaterialPageRoute(builder: (_) => ColocarImplantePage(loteId: lote['id'] as int, data: _data)));
    } else if ((await Db.protocolos()).isEmpty) {
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProtocoloFormPage()));
    } else {
      if (!mounted) return;
      await escolherProtocoloEAbrir(context, (id) => ColocarImplantePage(loteId: id, data: _data));
    }
    if (mounted) setState(() {});
  }

  void _abrirRetirada() {
    final lote = lotesDaRetirada(_data).firstOrNull;
    lote == null
        ? escolherProtocoloEAbrir(context, (id) => RetiradaImplantePage(loteId: id, data: _data))
        : Navigator.push(
            context, MaterialPageRoute(builder: (_) => RetiradaImplantePage(loteId: lote['id'] as int, data: _data)));
  }

  void _trabalhar(EtapaIa e) => setState(() {
        _trocarEtapa(e);
        _trabalhando = true;
      });

  /// Ressincronizar as vazias: o lote com vazias (ou escolher entre eles).
  Future<void> _ressincronizarEscolher() async {
    final lotes = [
      for (final p in await Db.protocolos())
        if (vaziasParaRessinc(p).isNotEmpty) p,
    ];
    if (!mounted) return;
    if (lotes.isEmpty) return avisar(context, 'Nenhum lote com vazias para ressincronizar.');
    final lote = lotes.length == 1
        ? lotes.first
        : await showModalBottomSheet<Reg>(
            context: context,
            showDragHandle: true,
            builder: (c) => SafeArea(
              child: ListView(shrinkWrap: true, children: [
                const ListTile(title: Text('Ressincronizar qual lote?', style: TextStyle(fontWeight: FontWeight.w700))),
                for (final p in lotes.take(12))
                  ListTile(
                    leading: const Icon(Icons.autorenew),
                    title: Text('${p['nome']} · D0 ${br(p['inicio'])}'),
                    subtitle: Text('${vaziasParaRessinc(p).length} vazias'),
                    onTap: () => Navigator.pop(c, p),
                  ),
              ]),
            ),
          );
    if (lote != null && mounted) await _ressincronizar(lote);
  }

  /// Atalhos de todas as fases da IATF, na ordem do protocolo, com a data de
  /// cada fase do lote mostrado. A fase de hoje fica destacada.
  Widget _fases(Reg? lote) {
    final r = lote == null ? null : resultadoProtocolo(lote);
    final d0 = lote == null ? null : (lote['inicio'] as String?)?.substring(0, 10);
    final retirada = lote == null ? null : dataRetirada(lote);
    final ia = lote == null ? null : dataIaProtocolo(lote);
    final vazias = lote == null ? 0 : vaziasParaRessinc(lote).length;
    String quando(String? d) => d == null ? '' : (d == _data ? 'hoje' : br(d));
    final itens = <(String, String, IconData, Color, String?, VoidCallback)>[
      ('D0', 'Colocar implante', Icons.vaccines_outlined, const Color(0xFF00796B), d0, _abrirD0),
      ('D8', 'Retirar implante', Icons.content_cut, const Color(0xFF8A4B00), retirada, _abrirRetirada),
      ('IATF', 'Inseminar', Icons.favorite, Cores.olivaEscuro, ia, () => _trabalhar(EtapaIa.inseminar)),
      ('DG', 'Ultrassom', Icons.monitor_heart_outlined, const Color(0xFF1F4E79), r?.dgPrevisto,
          () => _trabalhar(EtapaIa.diagnostico)),
      ('2º DG', 'Confirmar prenhez', Icons.fact_check_outlined, const Color(0xFF6A3FA0), r?.confirmacaoPrevista,
          () => _trabalhar(EtapaIa.diagnostico)),
      ('Vazias', 'Ressincronizar', Icons.autorenew, Cores.alerta, null, _ressincronizarEscolher),
    ];
    return LayoutBuilder(builder: (context, c) {
      final colunas = c.maxWidth < 560 ? 3 : 6;
      final largura = (c.maxWidth - 8 * (colunas - 1)) / colunas;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (fase, nome, icone, cor, data, acao) in itens)
          SizedBox(
            width: largura,
            child: Material(
              color: data != null && data == _data ? cor.withValues(alpha: 0.14) : Colors.white,
              elevation: 1,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: cor, width: data != null && data == _data ? 2.5 : 1),
              ),
              child: InkWell(
                key: Key('fase-$fase'),
                borderRadius: BorderRadius.circular(14),
                onTap: acao,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Column(children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(icone, color: cor, size: 22),
                        const SizedBox(width: 4),
                        Text(fase, style: TextStyle(color: cor, fontSize: 15, fontWeight: FontWeight.w900)),
                      ]),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 30,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(nome.replaceFirst(' ', '\n'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.15)),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        fase == 'Vazias' ? (lote == null ? '' : '$vazias no lote') : quando(data),
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade700, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }

  /// Botão grande do D0 (colocar implante), quando há lote com D0 perto de hoje.
  Widget _botaoD0(Reg lote) {
    final (todas, faltam) = vacasDoD0(lote);
    return Material(
      color: const Color(0xFF00796B),
      borderRadius: BorderRadius.circular(20),
      elevation: 2,
      child: InkWell(
        key: const Key('botao-d0'),
        borderRadius: BorderRadius.circular(20),
        onTap: _abrirD0,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 20),
          child: Row(children: [
            const CircleAvatar(
                radius: 32, backgroundColor: Cores.laranja, child: Icon(Icons.vaccines_outlined, size: 34, color: Cores.azul)),
            const SizedBox(width: 18),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('D0 · COLOCAR IMPLANTE',
                    style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
                Text(
                  'Lote ${lote['nome']} · ${(lote['inicio'] as String?)?.substring(0, 10) == _data ? 'hoje' : br(lote['inicio'])}'
                  ' · faltam ${faltam.length} de ${todas.length}',
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Colors.white, size: 36),
          ]),
        ),
      ),
    );
  }

  /// Botão da retirada do implante (D7, D8 ou D9): o lote do dia, ou escolher.
  Widget _botaoRetirada() {
    final lotes = lotesDaRetirada(_data);
    final lote = lotes.firstOrNull;
    final (todas, faltam) = lote == null ? (const <Reg>[], const <Reg>[]) : vacasDaRetirada(lote);
    final dia = lote == null ? null : dataRetirada(lote);
    return Material(
      color: const Color(0xFF8A4B00),
      borderRadius: BorderRadius.circular(20),
      elevation: 2,
      child: InkWell(
        key: const Key('botao-retirada'),
        borderRadius: BorderRadius.circular(20),
        onTap: _abrirRetirada,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: lote == null ? 14 : 22, horizontal: 20),
          child: Row(children: [
            CircleAvatar(
              radius: lote == null ? 24 : 32,
              backgroundColor: Cores.laranja,
              child: Icon(Icons.content_cut, size: lote == null ? 26 : 34, color: Cores.azul),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('RETIRADA DO IMPLANTE',
                    style: TextStyle(color: Colors.white, fontSize: lote == null ? 20 : 26, fontWeight: FontWeight.w900)),
                Text(
                  lote == null
                      ? 'Nenhum lote na retirada agora. Toque para escolher o lote.'
                      : 'Lote ${lote['nome']} · ${dia == _data ? 'hoje' : br(dia)} · faltam ${faltam.length} de ${todas.length}',
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Colors.white, size: 36),
          ]),
        ),
      ),
    );
  }

  /// Botão grande da página inicial que leva para a tela de trabalho.
  Widget _botaoEtapa(EtapaIa e) {
    final insem = e == EtapaIa.inseminar;
    final lotes = protocolosEmAndamento(_data, diagnostico: !insem);
    final pend = lotes.isEmpty ? null : pendenciasLote(lotes.first, _data, diagnostico: !insem);
    return Material(
      color: insem ? Cores.olivaEscuro : const Color(0xFF1F4E79),
      borderRadius: BorderRadius.circular(20),
      elevation: 2,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _trabalhar(e),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 20),
          child: Row(children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: Cores.laranja,
              child: Icon(insem ? Icons.favorite : Icons.search, size: 36, color: Cores.azul),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(insem ? 'INSEMINAR' : 'DIAGNÓSTICO',
                    style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                Text(
                  pend == null
                      ? (insem ? 'IA, IATF e TE no tronco' : 'Prenhe ou vazia, com sexagem')
                      : 'Lote ${pend.protocolo['nome']} · faltam ${pend.faltam.length} de ${pend.total}',
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Colors.white, size: 36),
          ]),
        ),
      ),
    );
  }

  /// Relatório completo do lote em PDF; sem lote em andamento, escolhe o protocolo.
  void _relatorioPdf(Reg? lote) {
    if (lote == null) {
      escolherProtocoloEAbrir(context, (id) => ProtocoloResultadoPage(id));
      return;
    }
    if (!imprimirHtml(htmlRelatorioIatf(lote, hoje: hojeIso()))) avisar(context, 'Não deu para abrir a impressão neste aparelho.');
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
    avisar(context, id == null ? 'Nenhuma vazia para ressincronizar.' : '✔ $n vazias no protocolo de ressincronização, D0 ${br(d.toIso8601String())}.');
  }

  void _trocarEtapa(EtapaIa e) => setState(() {
        _etapa = e;
        _feitos.clear();
        _loteId = null;
        _atual = null;
        _servico = null;
        _mensagem = null;
      });

  /// Lote mostrado no cartão (o escolhido ou o primeiro em andamento).
  Reg? _loteAtual() {
    final escolhido = _loteId == null ? null : Db.registro('protocolos', _loteId);
    if (escolhido != null) return escolhido;
    return loteDoCartao(_data, diagnostico: !_inseminar);
  }

  @override
  Widget build(BuildContext context) {
    final lotes = protocolosEmAndamento(_data, diagnostico: !_inseminar);
    // Mantém o lote escolhido mesmo depois que acabou (para ver a ressinc. e as taxas).
    final escolhido = _loteId == null ? null : Db.registro('protocolos', _loteId);
    final lote = escolhido ?? (lotes.isEmpty ? loteDoCartao(_data, diagnostico: !_inseminar) : lotes.first);
    if (lote != null && !lotes.any((l) => l['id'] == lote['id'])) lotes.insert(0, lote);
    return Scaffold(
      appBar: AppBar(
        title: Text(!_trabalhando ? 'Modo Inseminação' : (_inseminar ? 'Inseminar' : 'Diagnóstico')),
        leading: _trabalhando
            ? IconButton(
                tooltip: 'Voltar aos atalhos',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() {
                  _trabalhando = false;
                  _atual = null;
                  _servico = null;
                  _mensagem = null;
                }),
              )
            : null,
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
        child: !_trabalhando
            ? ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
                // No curral primeiro: Inseminar, Diagnóstico e o lote do momento.
                const TituloSecaoIa('Fases da IATF', Icons.timeline),
                _fases(lote),
                const TituloSecaoIa('No curral', Icons.agriculture),
                if (lotesDoD0(_data).firstOrNull case final d0?) ...[_botaoD0(d0), const SizedBox(height: 12)],
                if (lotesDaRetirada(_data).isNotEmpty) ...[_botaoRetirada(), const SizedBox(height: 12)],
                _botaoEtapa(EtapaIa.inseminar),
                const SizedBox(height: 12),
                _botaoEtapa(EtapaIa.diagnostico),
                if (lotesDaRetirada(_data).isEmpty) ...[const SizedBox(height: 12), _botaoRetirada()],
                if (lote != null) ...[const SizedBox(height: 12), _cartaoLote(lote, lotes)],
                ..._lembretes(),
                const TituloSecaoIa('Relatórios e cadastros', Icons.folder_open),
                _atalhos(lote),
                const TituloSecaoIa('Análises da estação', Icons.insights),
                _analises(),
              ])
            : ListView(padding: const EdgeInsets.all(16), children: [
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
              if (lote != null) ...[const SizedBox(height: 12), _cartaoLote(lote, lotes)],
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
                    label: 'Data da inseminação', value: _data, obrigatorio: true, permitirFuturo: false,
                    onChanged: (v) => setState(() => _data = v!)),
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
    final ids = {for (final a in pend.faltam) a['id']};
    final segundoDg =
        _inseminar ? 0 : r.vacas.where((v) => ids.contains(v.animal['id']) && v.situacao == SituacaoIatf.prenhe).length;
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
                  ? Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF3FB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: corAbrirIa, width: 1.5),
                      ),
                      child: DropdownButton<int>(
                      isExpanded: true,
                      underline: const SizedBox.shrink(),
                      iconEnabledColor: corAbrirIa,
                      iconSize: 32,
                      value: lote['id'] as int,
                      items: [
                        for (final l in lotes)
                          DropdownMenuItem(value: l['id'] as int, child: Text('Lote ${l['nome']} · D0 ${br(l['inicio'])}')),
                      ],
                      onChanged: (v) => setState(() => _loteId = v),
                    ))
                  : Text('Lote ${lote['nome']} · D0 ${br(lote['inicio'])}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ]),
          Text(
            pend.faltam.isEmpty
                ? (_inseminar ? 'Todas inseminadas (${pend.total}).' : 'Todas diagnosticadas (${pend.total}).')
                : 'Faltam ${pend.faltam.length} de ${pend.total}'
                    '${_inseminar && ia != null ? ' · IATF ${br(ia)}' : ''}'
                    '${segundoDg > 0 ? ' · $segundoDg no 2º DG' : ''}',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: pend.faltam.isEmpty ? Cores.sucesso : const Color(0xFFB45F06)),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: pend.total == 0 ? 0 : pend.feitas / pend.total, minHeight: 10),
          ),
          if (_inseminar && pend.faltam.isNotEmpty) _avisoDoses(lote),
          if (pend.faltam.isNotEmpty)
            AbrirIa(
              titulo: 'Vacas que faltam (${pend.faltam.length})',
              subtitulo: 'Toque para ver; toque no brinco para abrir a vaca',
              icone: Icons.format_list_numbered,
              children: [
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final a in pend.faltam)
                    ActionChip(
                      avatar: const Icon(Icons.touch_app, size: 18, color: corAbrirIa),
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: corAbrirIa, width: 1.5),
                      label: Text(txt(a['brinco']),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: corAbrirIa)),
                      onPressed: () {
                        setState(() => _trabalhando = true);
                        _receberBrinco(txt(a['brinco']), animalId: a['id'] as int);
                      },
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
            () {
              final (total, prenhes, porPrenhe) = custoPorPrenhe(lote);
              if (porPrenhe == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Custo por prenhe até agora: ${moeda(porPrenhe)} (${moeda(total)} ÷ $prenhes)',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF8E5A1F))),
              );
            }(),
          ],
          LinkIa('Abrir o lote completo (implantadas e não implantadas)', Icons.open_in_new,
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProtocoloResultadoPage(lote['id'] as int)))),
          const Divider(),
          SemBrincoNoLote(
            lote: lote,
            aoMudar: () => setState(() {}),
            aviso: _inseminar ? null : 'Dia do DG: aproveite o curral para dar o brinco.',
          ),
          const Divider(),
          _linhaRepasse(lote),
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

  /// Aviso de doses de sêmen em estoque para as vacas que faltam.
  Widget _avisoDoses(Reg lote) {
    final d = dosesParaLote(lote, _data);
    final ok = d.falta == 0;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFEAF5EC) : const Color(0xFFFDECEA),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Icon(ok ? Icons.check_circle : Icons.warning_amber, color: ok ? Cores.sucesso : Cores.alerta),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            d.estoque == 0
                ? 'Nenhuma dose de sêmen em estoque para ${d.faltam} vacas.'
                : '${d.estoque} doses em estoque para ${d.faltam} vacas'
                    '${ok ? '' : ': faltam ${d.falta} doses'} (${d.porTouro.entries.map((e) => '${e.key} ${e.value}').join(', ')})',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ]),
    );
  }

  /// Touro de repasse do lote (com aviso do exame andrológico).
  Widget _linhaRepasse(Reg lote) {
    final touro = repasseDo(lote);
    final aviso = touro == null ? null : avisoAndrologicoRepasse(lote);
    final prenhes = prenhesDoRepasse(lote);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Icon(Icons.male, color: Cores.azul),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            touro == null
                ? 'Sem touro de repasse'
                : 'Repasse: $touro desde ${br(lote['repasse_inicio'])}${prenhes > 0 ? ' · $prenhes prenhes dele' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        FilledButton.tonal(
          style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEAF3FB), foregroundColor: corAbrirIa, minimumSize: const Size(0, 44),
              side: const BorderSide(color: corAbrirIa, width: 1.5)),
          onPressed: () => _definirRepasse(lote),
          child: Text(touro == null ? 'INFORMAR' : 'MUDAR'),
        ),
      ]),
      if (aviso != null)
        Text('⚠ $aviso', style: const TextStyle(color: Cores.alerta, fontWeight: FontWeight.w700)),
    ]);
  }

  Future<void> _definirRepasse(Reg lote) async {
    final touros = situacaoTouros();
    final nome = TextEditingController(text: repasseDo(lote) ?? '');
    int? touroId = lote['repasse_touro_id'] as int?;
    var inicio = txt(lote['repasse_inicio']).isNotEmpty
        ? txt(lote['repasse_inicio'])
        : Db.dataEtapa(dataIaProtocolo(lote) ?? _data, 10);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Touro de repasse'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (touros.isNotEmpty)
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final t in touros)
                    ChoiceChip(
                      label: Text('${txt(t.touro['brinco'])}${txt(t.touro['nome']).isEmpty ? '' : ' ${t.touro['nome']}'}'),
                      selected: touroId == t.touro['id'],
                      onSelected: (_) => set(() {
                        touroId = t.touro['id'] as int;
                        nome.text = txt(t.touro['nome']).isEmpty ? 'Touro ${t.touro['brinco']}' : txt(t.touro['nome']);
                      }),
                    ),
                ]),
              TextField(
                controller: nome,
                decoration: const InputDecoration(labelText: 'Nome do touro'),
                onChanged: (_) => touroId = null,
              ),
              DateField(label: 'Entrou com as vacas em', value: inicio, obrigatorio: true, onChanged: (v) => set(() => inicio = v!)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, nome.text.trim().isNotEmpty), child: const Text('SALVAR')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await salvarRepasse(lote['id'] as int, touro: nome.text.trim(), touroId: touroId, inicio: inicio);
    if (mounted) setState(() {});
  }

  /// Etapas de hoje até depois de amanhã, com envio pelo WhatsApp.
  List<Widget> _lembretes() {
    final lista = proximasEtapas(_data);
    if (lista.isEmpty) return const [];
    return [
      const TituloSecaoIa('Próximas etapas', Icons.notifications_active_outlined, cor: Color(0xFFB45F06)),
      for (final l in lista)
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => ProtocoloResultadoPage(l.protocolo['id'] as int))),
            child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF8D6),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF2D36B)),
          ),
          child: Row(children: [
            Column(children: [
              Text(l.data == _data ? 'HOJE' : (l.data == Db.dataEtapa(_data, 1) ? 'AMANHÃ' : br(l.data).substring(0, 5)),
                  style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFB45F06))),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.etapa, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                Text('Lote ${l.protocolo['nome']} · ${l.vacas.length} vacas'),
                const Text('Toque para abrir o lote',
                    style: TextStyle(color: corAbrirIa, fontWeight: FontWeight.w700, decoration: TextDecoration.underline,
                        decorationColor: corAbrirIa)),
              ]),
            ),
            IconButton(
              tooltip: 'Mandar no WhatsApp',
              icon: const Icon(Icons.send, color: Color(0xFF25A244)),
              onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(textoLembrete(l))}'),
                  mode: LaunchMode.externalApplication),
            ),
            const Icon(Icons.chevron_right, color: corAbrirIa, size: 30),
          ]),
            ),
          ),
        ),
    ];
  }

  /// Vaca prenhe do touro de repasse, não da IATF.
  Future<void> _prenheRepasse(Reg a, Reg s, Reg lote) async {
    final foto = fotoIa();
    await prenheDoRepasse(s, lote, _data, sexoFeto: _sexoFeto);
    _feitos.add(a['id'] as int);
    _guardar('prenhez do repasse do brinco ${a['brinco']}', foto, a['id'] as int);
    if (!mounted) return;
    setState(() {
      _atual = null;
      _servico = null;
    });
    _avisar('✔ Brinco ${a['brinco']}: PRENHE DO REPASSE (${repasseDo(lote)})');
  }

  Widget _ajustesDiagnostico() => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: DateField(
              label: 'Data do diagnóstico', value: _data, obrigatorio: true, permitirFuturo: false,
              onChanged: (v) => setState(() => _data = v!)),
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
      if (Db.registro('protocolos', s['protocolo_id']) case final lote? when repasseDo(lote) != null) ...[
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
              foregroundColor: Cores.azul, minimumSize: const Size.fromHeight(64), side: const BorderSide(color: Cores.azul, width: 2)),
          onPressed: () => _prenheRepasse(a, s, lote),
          icon: const Icon(Icons.male, size: 30),
          label: Text('PRENHE DO REPASSE · ${repasseDo(lote)}'),
        ),
      ],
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
        _ficha['categoria_ia'] ?? auto['categoria_ia'],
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
            _opcoes('Categoria', 'categoria_ia', categoriasIa),
            _opcoes('Escore de cio', 'escore_cio', escoresCio),
            _opcoes('Implante', 'implante', statusImplante),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bezerro ao pé', style: TextStyle(fontWeight: FontWeight.w700)),
              value: _ficha['bezerro'] == true,
              onChanged: (v) => setState(() => _ficha['bezerro'] = v),
            ),
            AbrirIa(
              titulo: 'Mais detalhes',
              subtitulo: 'Ciclicidade, saída do brete, tratamentos, peso…',
              icone: Icons.tune,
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
