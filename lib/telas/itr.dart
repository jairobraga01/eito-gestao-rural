// Simulador do ITR: o município traz o valor da terra nua (VTN), a região e a
// lotação mínima; as áreas e o gado vêm do cadastro.
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/agendas_extras.dart' show pctBr, reais;
import '../dados/balanco_rebanho.dart' show mediaCabecasAno;
import '../dados/calendario_fiscal.dart' show fimItrPublicado;
import '../dados/db.dart';
import '../dados/itr.dart';
import '../dados/patrimonio.dart' show areaPropriedade;
import '../tema.dart';
import '../util/util.dart';
import 'base.dart' show BotaoVoltar;

const _linkDeclarar = 'https://www.gov.br/pt-br/servicos/declarar-imposto-sobre-a-propriedade-territorial-rural';
const _linkVtn = 'https://www.gov.br/receitafederal/pt-br/centrais-de-conteudo/publicacoes/documentos-tecnicos/vtn';

String _num(double v, [int casas = 2]) => v.toStringAsFixed(casas).replaceAll('.', ',');

/// Áreas da fazenda: cada uma tem o seu valor da terra nua.
enum _Area {
  pastagem('Pastagem', aptidaoPastagem),
  lavoura('Lavoura', 0),
  benfeitoria('Casas, currais e estradas', aptidaoPastagem),
  sobra('Terra sem uso', aptidaoNatural),
  preservada('APP e reserva legal', aptidaoPreservacao);

  const _Area(this.nome, this.padrao);
  final String nome;
  final int padrao;
}

class SimuladorItrPage extends StatefulWidget {
  const SimuladorItrPage({super.key});

  @override
  State<SimuladorItrPage> createState() => _SimuladorItrPageState();
}

class _SimuladorItrPageState extends State<SimuladorItrPage> {
  final total = TextEditingController(), preservada = TextEditingController(), benfeitoria = TextEditingController(),
      pastagem = TextEditingController(), lavoura = TextEditingController(), cabecas = TextEditingController(),
      lotacao = TextEditingController(), construcoes = TextEditingController(), culturas = TextEditingController();
  final vtn = {for (final a in _Area.values) a: TextEditingController()};
  late final exercicio = exercicioItr(hojeIso());
  late final Reg fazenda = Db.prop.value ?? const {};

  TabelaItr? tabela;
  bool semTabela = false;
  MunicipioItr? municipio;
  RegiaoItr regiao = RegiaoItr.demais;

  /// Tipo de terra de cada área, na ordem de [aptidoesVtn]; null quando o valor foi digitado.
  final Map<_Area, int?> tipo = {for (final a in _Area.values) a: a.padrao};
  bool unicoImovel = false;

  /// Áreas da fazenda e o valor de cada uma no cadastro ao abrir.
  late final _areas = {
    'total': total, 'preservada': preservada, 'benfeitoria': benfeitoria, 'pastagem': pastagem, 'lavoura': lavoura,
  };
  late final Map<String, double> _cadastro;
  late final double _mediaCabecas;

  @override
  void initState() {
    super.initState();
    void area(TextEditingController c, Object? v) => c.text = v is num && v > 0 ? _num(v.toDouble()) : '';
    area(total, areaPropriedade(fazenda));
    area(preservada, fazenda['area_app']);
    area(benfeitoria, fazenda['area_benfeitoria']);
    area(pastagem, fazenda['area_pastagem']);
    area(lavoura, fazenda['area_agricultura']);
    // O uso da terra e o gado são os do ano anterior ao da declaração.
    cabecas.text = _num(mediaCabecasAno(exercicio - 1, hojeIso()), 0);
    _cadastro = {for (final e in _areas.entries) e.key: _v(e.value)};
    _mediaCabecas = _v(cabecas);
    final s = itrSalvo();
    // Área mudada na simulação: vale enquanto o cadastro da fazenda for o mesmo.
    for (final MapEntry(:key, :value) in _areas.entries) {
      final salva = (s['areas'] as Map?)?[key];
      if (salva is Map && salva['cadastro'] == _cadastro[key]) area(value, salva['valor']);
    }
    // O gado é o do ano da simulação: no ano seguinte volta para o do rebanho.
    if (s['exercicio'] == exercicio && s['cabecas'] is num) cabecas.text = _num((s['cabecas'] as num).toDouble());
    // Simulação salva antes de cada área ter o seu valor: vale para o pasto.
    final terra = s['terra'] as Map? ?? {if (s.containsKey('aptidao')) 'pastagem': {'tipo': s['aptidao'], 'valor': s['vtn']}};
    for (final a in _Area.values) {
      final t = terra[a.name];
      if (t is! Map) continue;
      tipo[a] = (t['tipo'] as num?)?.toInt();
      if (tipo[a] == null) area(vtn[a]!, t['valor']);
    }
    unicoImovel = s['unico_imovel'] == true;
    area(construcoes, s['construcoes']);
    area(culturas, s['culturas']);
    _carregar(s['municipio']);
  }

  Future<void> _carregar(Object? chave) async {
    try {
      final t = await tabelaItr();
      if (!mounted) return;
      setState(() {
        tabela = t;
        semTabela = false;
        final m = t.achar(chave);
        if (m != null) _usar(m);
        _lotacaoSalva();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          semTabela = true;
          _lotacaoSalva();
        });
      }
    }
  }

  /// Região e lotação mínima escolhidas à mão na simulação salva.
  void _lotacaoSalva() {
    final s = itrSalvo();
    if (municipio?.regiao == null) {
      regiao = RegiaoItr.values.where((r) => r.name == s['regiao']).firstOrNull ?? regiao;
    }
    if (s['lotacao'] case final num l when l > 0) lotacao.text = _num(l.toDouble());
  }

  @override
  void dispose() {
    for (final c in [total, preservada, benfeitoria, pastagem, lavoura, cabecas, lotacao, construcoes, culturas, ...vtn.values]) {
      c.dispose();
    }
    super.dispose();
  }

  void _usar(MunicipioItr m) {
    municipio = m;
    regiao = m.regiao ?? RegiaoItr.demais;
    lotacao.text = m.lotacao == null ? '' : _num(m.lotacao!);
    for (final a in _Area.values) {
      final t = tipo[a];
      if (t == null) continue;
      final com = m.aptidaoComValor(t);
      if (com != null) tipo[a] = com;
      vtn[a]!.text = com == null ? '' : _num(m.valor(com)!);
    }
  }

  Future<void> _escolherMunicipio() async {
    final t = tabela;
    if (t == null) return;
    final m = await showModalBottomSheet<MunicipioItr>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EscolherMunicipio(tabela: t, uf: fazenda['uf'] as String?),
    );
    if (m == null || !mounted) return;
    setState(() {
      // Município novo: o valor digitado para o outro não serve mais.
      if (m.chave != municipio?.chave && m.temVtn) {
        for (final a in _Area.values) {
          tipo[a] ??= a.padrao;
        }
      }
      _usar(m);
    });
  }

  Future<void> _salvar() async {
    await salvarItr({
      'municipio': municipio?.chave,
      'terra': {for (final a in _Area.values) a.name: {'tipo': tipo[a], 'valor': _v(vtn[a]!)}},
      'construcoes': _v(construcoes),
      'culturas': _v(culturas),
      'unico_imovel': unicoImovel,
      'exercicio': exercicio,
      // Só o que foi mudado: o resto continua vindo do cadastro.
      'areas': {
        for (final MapEntry(:key, :value) in _areas.entries)
          if (_v(value) != _cadastro[key]) key: {'cadastro': _cadastro[key], 'valor': _v(value)},
      },
      if (_v(cabecas) != _mediaCabecas) 'cabecas': _v(cabecas),
      if (municipio?.regiao == null) 'regiao': regiao.name,
      if (_v(lotacao) != (municipio?.lotacao ?? 0)) 'lotacao': _v(lotacao),
    });
    if (mounted) avisar(context, 'Simulação salva nesta fazenda.');
  }

  Future<void> _abrir(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  double _v(TextEditingController c) => lerNumero(c.text) ?? 0;

  bool get dispensado => _v(total) < regiao.limiteLotacao;
  bool get cabeNaGleba => _v(total) > 0 && _v(total) <= regiao.limiteGleba;
  bool get imune => cabeNaGleba && unicoImovel;
  double get _vtnTotal => _partes.fold(0, (t, p) => t + p.valor);
  bool get _faltaVtn => _comArea.any((a) => _v(vtn[a]!) <= 0);
  bool get faltaLotacao => !dispensado && _v(lotacao) <= 0;

  double get _somaAreas => _v(preservada) + _v(benfeitoria) + _v(pastagem) + _v(lavoura);
  bool get _areaDemais => _v(total) > 0 && _somaAreas > _v(total) + 0.01;

  /// Hectares de cada área. O que não foi informado é terra sem uso.
  double _ha(_Area a) => switch (a) {
        _Area.pastagem => _v(pastagem),
        _Area.lavoura => _v(lavoura),
        _Area.benfeitoria => _v(benfeitoria),
        _Area.preservada => _v(preservada),
        _Area.sobra => () {
            final r = _v(total) - _v(preservada) - _v(pastagem) - _v(lavoura) - _v(benfeitoria);
            return r > 0.01 ? r : 0.0;
          }(),
      };

  List<_Area> get _comArea => [for (final a in _Area.values) if (_ha(a) > 0) a];

  String _origem(_Area a) {
    final m = municipio, t = tipo[a];
    if (m == null || t == null || m.valor(t) == null) return 'valor digitado';
    return '${aptidoesVtn[t]}, Receita ${m.doAnoAnterior(t) ? tabela!.ano - 1 : tabela!.ano}';
  }

  List<ParteTerra> get _partes => [for (final a in _comArea) ParteTerra(a.nome, _ha(a), _v(vtn[a]!), _origem(a))];

  @override
  Widget build(BuildContext context) {
    final s = simularItr(
      areaTotal: _v(total),
      preservada: _v(preservada),
      benfeitoria: _v(benfeitoria),
      pastagem: _v(pastagem),
      lavoura: _v(lavoura),
      cabecas: _v(cabecas),
      lotacaoMinima: dispensado ? null : _v(lotacao),
      vtnTotal: _vtnTotal,
    );
    final pronto = _v(total) > 0 && (imune || (!_areaDemais && !_faltaVtn && !faltaLotacao));
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: Navigator.of(context).canPop() ? const BotaoVoltar() : null,
        leadingWidth: 118,
        titleSpacing: 8,
        title: const FittedBox(fit: BoxFit.scaleDown, child: Text('Simulador do ITR')),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
        _resultado(s, pronto),
        _cartaoMunicipio(),
        _cartaoAreas(),
        _cartaoTerra(s),
        _cartaoGado(),
        if (cabeNaGleba) _cartaoGleba(),
        if (pronto && !imune) _cartaoConta(s),
        if (pronto && !imune) _cartaoDeclaracao(s),
        _botoes(s, pronto),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: Text(
            'É uma estimativa. Confira com o contador antes de entregar a declaração. '
            'Regras: Lei 9.393/1996 e IN SRF 256/2002.',
            style: TextStyle(fontSize: 13, color: Colors.black54),
          ),
        ),
      ]),
    );
  }

  Widget _cartao(String titulo, IconData icone, List<Widget> filhos) => Card(
        margin: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(icone, color: Cores.olivaEscuro),
              const SizedBox(width: 8),
              Expanded(child: Text(titulo, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
            ]),
            const SizedBox(height: 10),
            ...filhos,
          ]),
        ),
      );

  Widget _campo(TextEditingController c, String rotulo, {String? unidade, String? ajuda, VoidCallback? mudou, Key? key}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: TextField(
          key: key,
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: rotulo,
            suffixText: unidade,
            helperText: ajuda,
            helperMaxLines: 4,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() => mudou?.call()),
        ),
      );

  Widget _linha(String a, String b, {Color? cor}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(a)),
          const SizedBox(width: 8),
          Text(b, style: TextStyle(fontWeight: FontWeight.w800, color: cor)),
        ]),
      );

  Widget _aviso(String texto, {Color cor = Cores.alerta, IconData icone = Icons.info_outline}) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, color: cor, size: 20),
          const SizedBox(width: 6),
          Expanded(child: Text(texto, style: TextStyle(color: cor, fontWeight: FontWeight.w600))),
        ]),
      );

  Widget _resultado(SimulacaoItr s, bool pronto) {
    const claro = TextStyle(color: Colors.white, fontSize: 15);
    final fim = fimItr(exercicio), quotas = quotasItr(s.imposto);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('ITR $exercicio${txt(fazenda['nome']).isEmpty ? '' : ' · ${fazenda['nome']}'}',
            style: claro.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        if (!pronto)
          Text(
            _v(total) <= 0
                ? 'Preencha a área total para ver o imposto.'
                : _areaDemais
                    ? 'As áreas somam mais que a área total. Corrija para ver o imposto.'
                : _faltaVtn
                    ? (municipio == null
                        ? 'Escolha o município para ver o imposto.'
                        : 'Preencha o valor da terra de cada área para ver o imposto.')
                    : 'Preencha a lotação mínima para ver o imposto.',
            style: const TextStyle(color: Cores.laranja, fontSize: 20, fontWeight: FontWeight.w900),
          )
        else ...[
          Text(imune ? 'Não paga ITR' : reais(s.imposto),
              key: const Key('itr-valor'),
              style: const TextStyle(color: Cores.laranja, fontSize: 32, fontWeight: FontWeight.w900)),
          Text(
            imune
                ? 'Pequena gleba imune: até ${_num(regiao.limiteGleba, 0)} ha, de quem não tem outro imóvel.'
                : '${quotas == 1 ? 'Quota única' : 'À vista ou em até $quotas quotas de ${reais(s.imposto / quotas)}, com juros da Selic a partir da 2ª'}'
                    ' · alíquota de ${pctBr(s.aliquota)}%',
            style: claro,
          ),
        ],
        const SizedBox(height: 6),
        if (!imune)
          Text('Declarar até ${br(fim)}${fimItrPublicado.containsKey(exercicio) ? '' : ' (data prevista)'}', style: claro),
      ]),
    );
  }

  Widget _cartaoMunicipio() => _cartao('Município do imóvel', Icons.location_on_outlined, [
        if (semTabela) ...[
          _aviso('A lista de municípios não abriu. Confira a internet ou digite o valor da terra abaixo.'),
          TextButton(onPressed: () => _carregar(itrSalvo()['municipio']), child: const Text('TENTAR DE NOVO')),
        ] else
          FilledButton.icon(
            key: const Key('itr-municipio'),
            onPressed: tabela == null ? null : _escolherMunicipio,
            style: FilledButton.styleFrom(backgroundColor: Cores.azul, foregroundColor: Colors.white),
            icon: const Icon(Icons.search),
            label: Text(municipio == null ? 'ESCOLHER O MUNICÍPIO' : '${municipio!.nome} (${municipio!.uf})'),
          ),
        if (municipio != null && municipio!.regiao != null)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text('Região na lei do ITR: ${regiao.nome}.')),
        if (municipio?.regiao == null && (municipio != null || semTabela)) ...[
          const SizedBox(height: 10),
          const Text('Este município não está na lista de regiões da Receita. Escolha a região:'),
          for (final r in RegiaoItr.values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(regiao == r ? Icons.radio_button_checked : Icons.radio_button_off, color: Cores.oliva),
              title: Text(r.nome),
              onTap: () => setState(() => regiao = r),
            ),
        ],
      ]);

  Widget _cartaoTerra(SimulacaoItr s) {
    final m = municipio, ano = tabela?.ano;
    final areas = _comArea;
    final anterior = areas.any((a) => tipo[a] != null && m != null && m.doAnoAnterior(tipo[a]!));
    return _cartao('Valor da terra nua (VTN)', Icons.landscape_outlined, [
      const Text('Cada área entra com o valor do seu tipo de terra. '
          'É o preço só da terra, sem casa, curral, cerca, pasto formado nem lavoura.'),
      if (m != null && !m.temVtn)
        _aviso('${m.nome} não mandou o VTN em $ano nem em ${ano! - 1}. Peça o valor na prefeitura ou use um laudo.'),
      if (areas.isEmpty) _aviso('Preencha as áreas da fazenda acima.', cor: Cores.azul),
      for (final a in areas) _valorDaArea(a),
      if (areas.isNotEmpty) ...[
        const Divider(height: 24),
        Row(children: [
          const Expanded(child: Text('Valor da terra nua da fazenda', style: TextStyle(fontWeight: FontWeight.w900))),
          Text(reais(_vtnTotal),
              key: const Key('itr-soma'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
        ]),
      ],
      if (_v(preservada) > 0 && _v(total) > 0)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('APP e reserva legal entram na soma, mas o imposto é só sobre a parte dos '
              '${_num(s.areaTributavel)} ha que pagam: ${reais(s.vtnTributavel)}.'),
        ),
      if (anterior) _aviso('Onde aparece a tabela de ${ano! - 1}, o município não informou o valor de $ano e vale o do ano anterior.'),
      if (ano != null && ano < exercicio && m != null && m.temVtn)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('A tabela de $exercicio ainda não está no Eito. A conta usa a de $ano.',
              style: const TextStyle(color: Colors.black54)),
        ),
      if (areas.any((a) => tipo[a] == null))
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text('Declarar abaixo do preço de mercado pode fazer a Receita cobrar a diferença.',
              style: TextStyle(color: Colors.black54)),
        ),
    ]);
  }

  Widget _valorDaArea(_Area a) {
    final m = municipio, temTabela = m != null && m.temVtn;
    const outro = 'Outro valor (laudo ou prefeitura)';
    final tipos = [for (var i = 0; i < aptidoesVtn.length; i++) if (m?.valor(i) != null) i, -1];
    String preco(int i) => '${reais(m!.valor(i)!)} por ha · tabela de ${m.doAnoAnterior(i) ? tabela!.ano - 1 : tabela!.ano}';
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Text('${a.nome} · ${_num(_ha(a))} ha', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
          const SizedBox(width: 8),
          Text(reais(_ha(a) * _v(vtn[a]!)), style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 8),
        if (temTabela)
          DropdownButtonFormField<int>(
            key: Key('itr-tipo-${a.name}-${m.chave}-${tipo[a]}'),
            initialValue: tipo[a] ?? -1,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Tipo de terra',
              helperText: tipo[a] == null ? null : preco(tipo[a]!),
              border: const OutlineInputBorder(),
            ),
            itemHeight: 60,
            selectedItemBuilder: (_) => [
              for (final i in tipos)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(i < 0 ? outro : aptidoesVtn[i], overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5)),
                ),
            ],
            items: [
              for (final i in tipos)
                DropdownMenuItem(
                  value: i,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(i < 0 ? outro : aptidoesVtn[i], overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5)),
                      if (i >= 0) Text(preco(i), style: const TextStyle(fontSize: 13, color: Colors.black54)),
                    ],
                  ),
                ),
            ],
            onChanged: (v) => setState(() {
              tipo[a] = v == null || v < 0 ? null : v;
              if (tipo[a] != null) vtn[a]!.text = _num(m.valor(tipo[a]!)!);
            }),
          ),
        if (!temTabela || tipo[a] == null)
          _campo(vtn[a]!, 'Valor por hectare', key: Key('itr-vtn-${a.name}'), unidade: r'R$/ha', mudou: () => tipo[a] = null),
      ]),
    );
  }

  Widget _cartaoAreas() {
    final soma = _somaAreas;
    return _cartao('Áreas da fazenda', Icons.crop_free, [
      _campo(total, 'Área total', unidade: 'ha'),
      _campo(preservada, 'APP e reserva legal', unidade: 'ha', ajuda: 'Não pagam imposto. Precisam estar no CAR.'),
      _campo(benfeitoria, 'Casas, currais e estradas', unidade: 'ha'),
      _campo(pastagem, 'Pastagem usada pelo gado', unidade: 'ha'),
      _campo(lavoura, 'Lavoura', unidade: 'ha'),
      if (_areaDemais)
        _aviso('As áreas somam ${_num(soma)} ha, mais que a área total. Confira.')
      else if (_v(total) - soma > 0.01)
        _aviso('Sobram ${_num(_v(total) - soma)} ha sem uso, que aumentam a alíquota.', cor: Cores.azul),
    ]);
  }

  Widget _cartaoGado() => _cartao('Rebanho', Icons.pets_outlined, [
        if (dispensado)
          _aviso(
            'O gado não entra na sua conta: abaixo de ${_num(regiao.limiteLotacao, 0)} ha nesta região, '
            'todo o pasto usado já conta como área utilizada.',
            cor: Cores.sucesso,
            icone: Icons.check_circle_outline,
          )
        else ...[
          _campo(cabecas, 'Média de cabeças em ${exercicio - 1}',
              ajuda: 'Soma do gado no fim de cada mês dividida por 12. Cada cabeça vale 1, de qualquer idade.'),
          _campo(lotacao, 'Lotação mínima do município',
              unidade: 'cab/ha', ajuda: 'Abaixo dela, parte do pasto conta como terra sem uso.'),
        ],
      ]);

  Widget _cartaoGleba() => _cartao('Você pode não pagar', Icons.verified_outlined, [
        Text('Até ${_num(regiao.limiteGleba, 0)} ha nesta região, a pequena gleba é imune.'),
        SwitchListTile(
          key: const Key('itr-gleba'),
          contentPadding: EdgeInsets.zero,
          value: unicoImovel,
          onChanged: (v) => setState(() => unicoImovel = v),
          title: const Text('Não tenho outro imóvel, rural nem na cidade, e a terra não está arrendada, em comodato ou parceria'),
        ),
      ]);

  Widget _cartaoConta(SimulacaoItr s) => _cartao('Como chegamos no valor', Icons.calculate_outlined, [
        _linha('Área que paga imposto', '${_num(s.areaTributavel)} ha'),
        _linha('Área que dá para usar', '${_num(s.areaAproveitavel)} ha'),
        _linha('Área usada', '${_num(s.areaUtilizada)} ha'),
        _linha('Grau de utilização (GU)', '${_num(s.gu, 1)}%', cor: s.gu > 80 ? Cores.sucesso : Cores.alerta),
        _linha('Alíquota', '${pctBr(s.aliquota)}%'),
        _linha('Valor da terra que paga imposto', reais(s.vtnTributavel)),
        if (s.imposto <= 10) const Text('O imposto mínimo é de R\$ 10,00.'),
        if (s.gu > 80)
          _aviso('A terra está bem usada: você já paga a menor alíquota para o tamanho da fazenda.',
              cor: Cores.sucesso, icone: Icons.check_circle_outline)
        else if (s.cabecasPara80 != null)
          _aviso('Com média de ${s.cabecasPara80} cabeças no ano, o imposto cai para ${reais(s.impostoCom80)}.', cor: Cores.azul)
        else
          _aviso('Usando mais de 80% da área, o imposto cai para ${reais(s.impostoCom80)}.', cor: Cores.azul),
      ]);

  Widget _cartaoDeclaracao(SimulacaoItr s) => _cartao('Números para a declaração', Icons.description_outlined, [
        const Text('Não mudam o imposto, mas a declaração pede. Preencha para ver o valor total do imóvel.'),
        _campo(construcoes, 'Construções e benfeitorias', unidade: r'R$', ajuda: 'Casas, currais, cercas, represas e galpões.'),
        _campo(culturas, 'Pastos formados e lavouras', unidade: r'R$'),
        const SizedBox(height: 4),
        _linha('Valor total do imóvel', reais(_vtnTotal + _v(construcoes) + _v(culturas))),
        _linha('Valor da terra nua', reais(_vtnTotal)),
        _linha('Terra nua que paga imposto', reais(s.vtnTributavel)),
      ]);

  Widget _botoes(SimulacaoItr s, bool pronto) {
    Widget b(String t, IconData i, Color cor, VoidCallback? f) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: FilledButton.icon(
            onPressed: f,
            style: FilledButton.styleFrom(
                backgroundColor: cor, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(50)),
            icon: Icon(i),
            label: Text(t),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (Db.podeGravar('config')) b('SALVAR A SIMULAÇÃO', Icons.save_outlined, Cores.oliva, pronto ? _salvar : null),
      b('MANDAR PARA O CONTADOR', Icons.send, const Color(0xFF128C7E), !pronto ? null : () {
        final texto = textoItr(
          fazenda: txt(fazenda['nome']),
          exercicio: exercicio,
          municipio: municipio == null ? '' : '${municipio!.nome} (${municipio!.uf})',
          areaTotal: _v(total),
          partes: _partes,
          construcoes: _v(construcoes),
          culturas: _v(culturas),
          s: s,
          imune: imune,
          lotacaoMinima: dispensado ? null : _v(lotacao),
          cabecas: _v(cabecas),
        );
        _abrir('https://wa.me/?text=${Uri.encodeComponent(texto)}');
      }),
      b('DECLARAR NO SITE DA RECEITA', Icons.open_in_new, Cores.azul, () => _abrir(_linkDeclarar)),
      TextButton(onPressed: () => _abrir(_linkVtn), child: const Text('Ver a tabela do VTN na Receita')),
    ]);
  }
}

class _EscolherMunicipio extends StatefulWidget {
  const _EscolherMunicipio({required this.tabela, this.uf});
  final TabelaItr tabela;
  final String? uf;

  @override
  State<_EscolherMunicipio> createState() => _EscolherMunicipioState();
}

class _EscolherMunicipioState extends State<_EscolherMunicipio> {
  String texto = '';
  late String? uf = widget.uf;

  @override
  Widget build(BuildContext context) {
    final lista = widget.tabela.procurar(texto, uf: uf);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const Key('itr-busca'),
              autofocus: true,
              decoration: const InputDecoration(
                  labelText: 'Nome do município', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()),
              onChanged: (v) => setState(() => texto = v),
            ),
          ),
          if (widget.uf != null)
            SwitchListTile(
              dense: true,
              value: uf == null,
              onChanged: (v) => setState(() => uf = v ? null : widget.uf),
              title: Text('Procurar fora de ${widget.uf}'),
            ),
          Expanded(
            child: lista.isEmpty
                ? const Center(child: Text('Nenhum município com esse nome.'))
                : ListView.builder(
                    itemCount: lista.length,
                    itemBuilder: (_, i) => ListTile(
                      title: Text('${lista[i].nome} (${lista[i].uf})'),
                      subtitle: lista[i].temVtn ? null : const Text('Sem VTN na tabela da Receita'),
                      onTap: () => Navigator.pop(context, lista[i]),
                    ),
                  ),
          ),
        ]),
      ),
    );
  }
}
