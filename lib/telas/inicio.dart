// Painel: busca, previsão do tempo, alertas, modos, indicadores e atalhos da propriedade.
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dispositivos/voz_stub.dart' if (dart.library.js_interop) '../dispositivos/voz_web.dart';
import '../dados/agenda_sanitaria.dart' show agendaSanitariaDef;
import '../dados/calendario_fiscal.dart' show checklistPendente, nomesMes;
import '../dados/clima.dart';
import '../dados/cobranca.dart';
import '../dados/contas_extras.dart' show movimentoDoMes, saldoEmCaixa, vencimentos;
import '../dados/db.dart';
import '../dados/confinamento_extras.dart' show AvisoCocho, TipoAvisoCocho, avisosConfinamento;
import '../dados/estoque.dart' show alertasEstoque;
import '../dados/fiscal.dart' show PrazoFiscal, TemaNorma, agendaFiscal;
import '../dados/cadernos.dart';
import '../dados/enfermaria.dart' show dosesDeHoje;
import '../dados/epi.dart' show vencimentosEquipe;
import '../dados/herbicida.dart' show pastosFechados;
import '../dados/ferias.dart';
import '../dados/tanque_diesel.dart' show saldoTanque, tanqueBaixo;
import '../dados/folha.dart' show AvisoFolha, avisoFolha, contratosCurtosNoFim, diasDoContratoCurto;
import '../dados/vendas_extras.dart' show parcelasDeGadoVencendo;
import '../dados/comercial.dart' show escalasProximas;
import '../dados/cria.dart' show previsaoDesmama;
import '../dados/manejo.dart' show TipoFila, filaDoDia;
import '../dados/sem_brinco.dart' show lotesComSemBrinco;
import '../dados/mapa.dart' show Ponto, Rodizio, SituacaoPasto, rodizio;
import '../dados/planos.dart';
import '../dados/preferencias_atalhos.dart';
import '../dados/plataforma.dart' show Plataforma, dataDe;
import '../tema.dart';
import '../util/util.dart';
import 'animais.dart';
import 'cadastro_animal.dart' show OcorrenciaAnimalPage;
import 'cria.dart' show ModoMaternidadePage, PrevisaoDesmamaPage;
import 'fila_do_dia.dart';
import 'atalhos_app.dart' show EscolherAtalhosPage, atalhosDoPainel, lancarComDesfazer;
import 'backup.dart' show lembrarBackup, lembreteSemanal;
import 'cadernos.dart' show AceiroPage, EmbalagensPage, GeladeiraPage, LuzPage;
import 'enfermaria.dart' show EnfermariaPage;
import 'epi.dart' show EpiPage;
import 'herbicida.dart' show PastoHerbicidaPage;
import 'socorro.dart' show SocorroPage;
import 'ferias.dart';
import 'tanque_diesel.dart' show TanqueDieselPage;
import 'base.dart';
import 'clima.dart' show iconeTempo;
import 'cotacao_compra.dart' show CartaoCotacoesRespondidas;
import 'fiscal.dart' show AgendaSanitariaPage, FiscalPage;
import 'formular_racao.dart' show BotoesRacao;
import 'funcionarios.dart' show FuncionarioPage;
import 'dia_a_dia.dart' show DiaADiaPage, FaixaRecados;
import 'lancamento_voz.dart';
import 'lancar_documento.dart';
import 'lancar_whatsapp.dart';
import 'manejo_em_serie.dart';
import 'popup_arroba.dart';
import 'equipe.dart' show MeuPlanoPage;
import 'mover.dart' show MudarPastoPage;
import 'relatorios.dart' show partosPrevistos, diagnosticosAtrasados, aplicacoesProximas, animaisEmCarencia;
import 'resumo_semanal.dart';
import 'reproducao.dart';
import 'sanidade.dart';
import 'sem_brinco.dart' show DarBrincoEmSeriePage;
import 'nps.dart';

class _Painel {
  int ativos = 0, femeas = 0, machos = 0, prenhes = 0, lotes = 0, avisosEstoque = 0;

  /// Itens da Fila do dia ainda não riscados.
  int fila = 0;

  /// Etapa de protocolo de IATF de hoje (ou amanhã) ainda não riscada.
  String? protocoloHoje;

  /// Bezerros com desmama prevista nos próximos 30 dias.
  int desmamas = 0;

  /// Parcelas de venda ou compra de gado vencidas ou vencendo em 3 dias.
  int parcelasGado = 0;

  /// Contas atrasadas, vencendo hoje ou amanhã.
  int contasVencendo = 0;
  int escalasAbate = 0;

  /// Já faz uma semana que o resumo não vai para o WhatsApp.
  bool lembrarResumo = false;

  /// Faz mais de 30 dias sem cópia de segurança.
  bool lembrarBackup = false;

  /// Próximo prazo fiscal em até 15 dias e o mês com checklist aberto.
  PrazoFiscal? prazoFiscal, prazoSanitario;
  (int, int)? checklistFiscal, checklistSanitario;
  AvisoFolha? folha;
  List<Reg> contratosCurtos = [];
  List<FeriasDoFuncionario> ferias = [];
  int doses = 0;
  bool dieselAcabando = false;
  List<Reg> partos = [], diagnosticos = [], aplicacoes = [], carencia = [];
  List<Rodizio> trocar = [];
  List<(Reg, int)> semBrinco = [];

  /// Confinamento: leitura de hoje, troca de dieta, saída chegando e pesagem.
  List<AvisoCocho> cocho = [];

  /// Avisos dos cadernos: só aparecem para quem usa cada um.
  List<(String, IconData, Color, Widget)> cadernos = [];

  /// Piquete vazio que descansou mais (sugestão para receber o gado).
  int? descansado;
}

List<(String, IconData, Color, Widget)> _avisosCadernos(String hoje) {
  final fechados = pastosFechados(hoje).where((x) => x.cabecas > 0).toList();
  final gel = geladeiraFora(hoje), emb = embalagensVencendo(hoje).length, fogo = aceirosVencendo(hoje).length;
  final equipe = Db.ehCampo ? 0 : vencimentosEquipe(somaDias(hoje, 15)).length, luz = Db.ehCampo ? 0 : luzDisparou(hoje).length;
  return [
    if (fechados.isNotEmpty)
      (fechados.length == 1 ? 'Gado em pasto com herbicida: ${txt(fechados.single.piquete['nome'])}' : 'Gado em pastos com herbicida (${fechados.length})',
          Icons.sanitizer_outlined, const Color(0xFFB3261E), const PastoHerbicidaPage()),
    if (gel != null) ('Geladeira das vacinas a ${'${gel['temp']}'.replaceAll('.', ',')} °C', Icons.kitchen_outlined, const Color(0xFFB3261E), const GeladeiraPage()),
    if (fogo > 0) ('Preparar para o fogo ($fogo)', Icons.local_fire_department_outlined, const Color(0xFFE65100), const AceiroPage()),
    if (equipe > 0) ('EPI ou curso vencendo ($equipe)', Icons.construction, const Color(0xFFBF5B00), const EpiPage()),
    if (emb > 0) ('Devolver embalagens de veneno ($emb)', Icons.recycling, const Color(0xFF00695C), const EmbalagensPage()),
    if (luz > 0) ('A conta de luz disparou', Icons.bolt, const Color(0xFF8A6D00), const LuzPage()),
  ];
}

Future<_Painel> _carregar() async {
  final p = _Painel();
  final ativos = await Db.animais(soAtivos: true);
  p.ativos = ativos.length;
  p.femeas = ativos.where((a) => a['sexo'] == 'F').length;
  p.machos = p.ativos - p.femeas;
  p.prenhes = (await Db.reproducoes(filtro: 'Prenhe')).where((r) => r['femea_status'] == 'Ativo').length;
  p.lotes = (await Db.lotes(soAtivos: true)).length;
  p.partos = await partosPrevistos(30);
  p.diagnosticos = await diagnosticosAtrasados();
  p.aplicacoes = await aplicacoesProximas(15);
  p.carencia = await animaisEmCarencia();
  p.avisosEstoque = alertasEstoque(hojeIso()).length;
  p.semBrinco = lotesComSemBrinco();
  if (podeVer(secConfinamento)) p.cocho = avisosConfinamento(hojeIso());
  final feitos = Db.filaFeitos();
  final fila = filaDoDia(hojeIso()).where((i) => !feitos.contains(i.chave)).toList();
  p.fila = fila.length;
  p.protocoloHoje = fila.where((i) => i.tipo == TipoFila.protocolo).firstOrNull?.titulo;
  final limite = somaDias(hojeIso(), 30);
  p.desmamas = previsaoDesmama(hojeIso()).where((d) => d.data.compareTo(limite) <= 0).length;
  p.parcelasGado = parcelasDeGadoVencendo(hojeIso()).length;
  if (podeVer(secContas)) p.contasVencendo = vencimentos(hojeIso()).total;
  p.escalasAbate = escalasProximas(hojeIso()).length;
  if (Db.ehDono) p.lembrarResumo = await lembrarResumo(hojeIso());
  if (Db.ehDono) p.lembrarBackup = await lembrarBackup(hojeIso());
  if (podeVer(secFiscal)) {
    p.prazoFiscal = agendaFiscal(hoje: hojeIso(), meses: 1, tema: TemaNorma.impostos)
        .where((x) => diasEntre(hojeIso(), x.data) <= 15)
        .firstOrNull;
    p.checklistFiscal = checklistPendente(hojeIso());
    if (podeVer(secFuncionarios)) p.folha = avisoFolha(hojeIso());
  }
  if (podeVer(secFuncionarios)) {
    p.contratosCurtos = contratosCurtosNoFim(hojeIso());
    p.ferias = feriasUrgentes(hojeIso());
  }
  if (!versaoSimples && !Db.ehContador) {
    p.doses = dosesDeHoje(hojeIso()).length;
    p.cadernos = _avisosCadernos(hojeIso());
    p.dieselAcabando = podeVer(secMaquinas) && tanqueBaixo(saldoTanque());
  }
  if (podeVer(secAgendaSanitaria)) {
    p.prazoSanitario = agendaFiscal(hoje: hojeIso(), meses: 1, tema: TemaNorma.sanitario)
        .where((x) => diasEntre(hojeIso(), x.data) <= 15)
        .firstOrNull;
    if (Db.podeGravar('config')) p.checklistSanitario = checklistPendente(hojeIso(), agenda: agendaSanitariaDef);
  }
  final rod = rodizio(hojeIso());
  p.trocar = rod.where((r) => r.situacao == SituacaoPasto.trocar).toList();
  final prontos = rod.where((r) => r.situacao == SituacaoPasto.pronto).toList()
    ..sort((a, b) => (b.dias ?? 0).compareTo(a.dias ?? 0));
  p.descansado = prontos.firstOrNull?.piquete['id'] as int?;
  return p;
}

class InicioPage extends StatefulWidget {
  const InicioPage({super.key});

  @override
  State<InicioPage> createState() => _InicioPageState();
}

/// Atalhos que o painel mostra antes do botão "Mais atalhos".
const _atalhosVisiveis = 8;

class _InicioPageState extends State<InicioPage> {
  String busca = '';
  final _buscaCtrl = TextEditingController();

  /// Busca falando: "vaca 48", "vacina", "chuva".
  Future<void> _buscarFalando() async {
    if (!vozDisponivel) {
      avisar(context, 'Este navegador não ouve voz. No iPhone, use o microfone do teclado.');
      return;
    }
    avisar(context, 'Pode falar: por exemplo "vaca 48" ou "vacina".');
    final (frase, erro) = await ouvirFrase();
    if (!mounted) return;
    if (frase != null && frase.trim().isNotEmpty) {
      _buscaCtrl.text = frase.trim();
      setState(() => busca = frase.trim());
    } else if (erro != null) {
      avisar(context, erro);
    }
  }

  /// Mostra todos os atalhos (senão só os 8 primeiros).
  bool _todosAtalhos = false;

  void _prefsMudaram() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    PreferenciasAtalhos.escolhidos.removeListener(_prefsMudaram);
    PreferenciasAtalhos.recentes.removeListener(_prefsMudaram);
    PreferenciasTela.inicioSimples.removeListener(_prefsMudaram);
    _buscaCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    PreferenciasAtalhos.escolhidos.addListener(_prefsMudaram);
    PreferenciasAtalhos.recentes.addListener(_prefsMudaram);
    PreferenciasTela.inicioSimples.addListener(_prefsMudaram);
    PreferenciasAtalhos.ler();
    // Dono e gerente marcam o dia em que o rebanho passou do limite do plano.
    if (!Db.ehCampo && podeLancar) {
      WidgetsBinding.instance.addPostFrameCallback((_) => conferirLimiteAnimais(hojeIso()));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (Plataforma.contaNova.value) {
        Plataforma.contaNova.value = false;
        await _boasVindas();
      } else if (Db.ehDono && mounted && await sugerirVersaoCompleta(context)) {
        // Já mostrou o convite para testar a versão completa.
      } else if (!Db.ehCampo && mounted) {
        await popupArrobaDoDia(context);
        if (Db.ehDono && mounted) await pedirNps(context);
      }
    });
  }

  Future<void> _boasVindas() => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.celebration_outlined, color: Cores.oliva, size: 40),
          title: const Text('Sua conta está pronta'),
          content: Text('${versaoSimples ? 'Você tem 30 dias grátis na versão simples. Se quiser a versão completa, '
                  'troque em "Meu plano", no menu.' : 'Você tem 30 dias com tudo liberado para testar.'}\n\n'
              'Comece cadastrando a fazenda e os pastos no mapa; depois monte os lotes do rebanho. '
              'Se precisar, fale com a gente pela Ajuda dentro do app.'),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Começar'))],
        ),
      );

  void _abrir(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  /// Atalhos que a época pede (protocolo de hoje, vacinas, partos, desmama, pastos).
  List<(String, IconData, Color, VoidCallback)> _daEpoca(_Painel p, bool simples) => [
        if (p.protocoloHoje != null && Db.podeGravar('reproducoes') && !simples)
          ('IATF · ${p.protocoloHoje}', Icons.favorite, Cores.azul, () => abrirModoInseminacao(context)),
        if (p.aplicacoes.isNotEmpty && podeLancar && Db.podeGravar('sanidade'))
          ('Vacinas a dar (${p.aplicacoes.length})', Icons.vaccines, const Color(0xFF00796B),
              () => _abrir(const ManejoEmSerie(modo: ModoSerie.sanidade))),
        if (p.doses > 0)
          ('Doses da enfermaria (${p.doses})', Icons.healing, const Color(0xFFD81B60), () => _abrir(const EnfermariaPage())),
        for (final (texto, icone, cor, tela) in p.cadernos) (texto, icone, cor, () => _abrir(tela)),
        if (p.dieselAcabando)
          ('Diesel acabando no tanque', Icons.local_gas_station, const Color(0xFF37474F), () => _abrir(const TanqueDieselPage())),
        if (p.partos.isNotEmpty && podeVer(secNascimentos))
          ('Partos chegando (${p.partos.length})', Icons.baby_changing_station, const Color(0xFF8E24AA),
              () => _abrir(const ModoMaternidadePage())),
        if (p.desmamas > 0 && podeVer(secNascimentos))
          ('Desmama em 30 dias (${p.desmamas})', Icons.event_available, const Color(0xFF2E7D32),
              () => _abrir(const PrevisaoDesmamaPage())),
        if (p.lembrarBackup)
          (lembreteSemanal.value ? 'Fazer a cópia de segurança (faz mais de 7 dias)' : 'Fazer a cópia de segurança (faz mais de 30 dias)', Icons.backup_outlined, const Color(0xFF455A64),
              () => Nav.ir(secBackup)),
        if (p.lembrarResumo)
          ('Mandar o resumo da semana no WhatsApp', Icons.share, const Color(0xFF25A244),
              () => _abrir(const ResumoSemanalPage())),
        if (p.contasVencendo > 0 && podeVer(secContas))
          ('Contas atrasadas ou vencendo (${p.contasVencendo})', Icons.alarm, const Color(0xFFC62828), () => Nav.ir(secContas)),
        if (p.parcelasGado > 0 && podeVer(secContas))
          ('Parcelas do gado a vencer (${p.parcelasGado})', Icons.payments_outlined, const Color(0xFF1565C0), () => Nav.ir(secContas)),
        if (p.escalasAbate > 0 && podeVer(secComercial))
          ('Separar o gado para o abate (${p.escalasAbate})', Icons.event_available, const Color(0xFF002776), () => Nav.ir(secComercial)),
        if (p.prazoFiscal != null)
          (_comData(p.prazoFiscal!), Icons.event_note, const Color(0xFF5D4037),
              () => _abrir(const FiscalPage(aba: 1))),
        if (p.folha case final a?)
          (a.texto, Icons.badge_outlined, a.dias < 0 ? const Color(0xFFC62828) : const Color(0xFFBF5B00),
              () => _abrir(const FiscalPage(aba: 2))),
        for (final f in p.contratosCurtos)
          (switch (diasDoContratoCurto(f, hojeIso())!) {
            < 0 => 'Contrato curto de ${f['nome']}: passou dos 2 meses',
            0 => 'Contrato curto de ${f['nome']}: hoje é o último dia',
            final d => 'Contrato curto de ${f['nome']}: falta${d == 1 ? '' : 'm'} $d dia${d == 1 ? '' : 's'}',
          }, Icons.timer_outlined, const Color(0xFF6A1B9A), () => _abrir(FuncionarioPage(id: f['id'] as int))),
        if (p.ferias.isNotEmpty)
          (p.ferias.length == 1
                  ? 'Férias de ${txt(p.ferias.single.funcionario['nome'])}: ${p.ferias.single.situacao == SituacaoFerias.vencida ? 'passou do prazo' : 'começar até ${br(p.ferias.single.primeiro!.comecarAte)}'}'
                  : 'Férias para dar (${p.ferias.length})',
              Icons.beach_access_outlined, const Color(0xFF00796B),
              () => _abrir(p.ferias.length == 1 ? FeriasFuncionarioPage(id: (p.ferias.single.funcionario['id'] as num).toInt()) : const FeriasPage())),
        if (p.checklistFiscal != null)
          ('Fechar ${nomesMes[p.checklistFiscal!.$2 - 1]}: checklist fiscal', Icons.fact_check_outlined, const Color(0xFF8A6D00),
              () => _abrir(const FiscalPage(aba: 2))),
        if (p.prazoSanitario != null)
          (_comData(p.prazoSanitario!), Icons.health_and_safety_outlined,
              const Color(0xFF00695C), () => _abrir(const AgendaSanitariaPage())),
        if (p.checklistSanitario != null)
          ('Fechar ${nomesMes[p.checklistSanitario!.$2 - 1]}: checklist sanitário', Icons.fact_check_outlined,
              const Color(0xFF00796B), () => _abrir(const AgendaSanitariaPage(aba: 2))),
        for (final (tipo, texto, icone, cor) in const [
          (TipoAvisoCocho.leitura, 'Fazer a leitura de cocho', Icons.fence, Color(0xFF827717)),
          (TipoAvisoCocho.fase, 'Trocar a dieta do confinamento', Icons.swap_horiz, Color(0xFF002776)),
          (TipoAvisoCocho.saida, 'Saída do confinamento chegando', Icons.flag_outlined, Color(0xFF2E7D32)),
          (TipoAvisoCocho.pesagem, 'Pesar o lote confinado', Icons.monitor_weight_outlined, Color(0xFF6A1B9A)),
        ])
          if (p.cocho.where((a) => a.tipo == tipo).toList() case final l when l.isNotEmpty)
            (l.length == 1 ? '$texto: ${l.single.ciclo.nome}' : '$texto (${l.length})', icone, cor, () => Nav.ir(secConfinamento)),
        if (p.trocar.isNotEmpty && Db.podeGravar('pastagens'))
          ('Pastos para trocar (${p.trocar.length})', Icons.swap_horiz, const Color(0xFF6D4C41),
              () => _abrir(MudarPastoPage(origem: p.trocar.first.piquete['id'] as int, destino: p.descansado))),
      ];

  /// "Hoje na fazenda": um item por assunto. Primeiro o gado, depois o
  /// dinheiro, por último prazos, checklists e lembretes.
  List<(String, IconData, Color, VoidCallback)> _hoje(_Painel p, bool simples) {
    final epoca = _daEpoca(p, simples);
    // Da época: os do gado vêm antes, os de papel (fiscal, checklist, cópia, resumo) no fim.
    bool dePapel((String, IconData, Color, VoidCallback) e) =>
        e.$2 == Icons.event_note ||
        e.$2 == Icons.fact_check_outlined ||
        e.$2 == Icons.health_and_safety_outlined ||
        e.$2 == Icons.backup_outlined ||
        e.$2 == Icons.share;
    bool deDinheiro((String, IconData, Color, VoidCallback) e) =>
        e.$2 == Icons.alarm || e.$2 == Icons.payments_outlined;
    return [
      ...epoca.where((e) => !dePapel(e) && !deDinheiro(e)),
      if (p.diagnosticos.isNotEmpty)
        ('Fazer diagnóstico (${p.diagnosticos.length})', Icons.hourglass_empty, const Color(0xFFE65100),
            () => _abrir(ReproducaoFormPage(registro: p.diagnosticos.first))),
      for (final (lote, n) in p.semBrinco)
        ('$n vaca(s) do lote ${txt(lote['nome'])} sem brinco', Icons.sell_outlined, const Color(0xFFB45F06),
            () => _abrir(DarBrincoEmSeriePage(lote: lote))),
      if (p.carencia.isNotEmpty)
        ('Em carência, não vender (${p.carencia.length})', Icons.block, const Color(0xFFD84315),
            () => _abrir(FichaAnimalPage(p.carencia.first['id'] as int))),
      if (p.avisosEstoque > 0 && podeVer(secEstoque))
        ('Estoque acabando (${p.avisosEstoque})', Icons.inventory_2_outlined, const Color(0xFF8A6D00),
            () => Nav.ir(secEstoque)),
      ...epoca.where(deDinheiro),
      ...epoca.where(dePapel),
    ];
  }

  /// Título do prazo com a data, sem repetir quando o título já traz a data.
  String _comData(PrazoFiscal x) {
    final dia = br(x.data).substring(0, 5);
    return x.titulo.contains(dia) ? x.titulo : '${x.titulo} · $dia';
  }

  /// Número pendente no selo do atalho.
  int _selo(String id, _Painel p) => switch (id) {
        'reproducao' => p.diagnosticos.length,
        'sanidade' => p.aplicacoes.length,
        'nascimentos' => p.partos.length,
        'mudar_pasto' => p.trocar.length,
        'estoque' => p.avisosEstoque,
        'fila' => p.fila,
        _ => 0,
      };

  /// Até 3 telas abertas por último que o papel ainda vê.
  List<int> _continuar() =>
      PreferenciasAtalhos.recentes.value.where((s) => s < itensMenu.length && podeVer(s)).take(3).toList();

  /// Vai para a seção só se o papel a vê; senão o toque não faz nada.
  VoidCallback? _ir(int secao) => podeVer(secao) ? () => Nav.ir(secao) : null;

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Painel',
      // Voz e Curral já estão no botão + e na barra de baixo.
      atalhosTopo: false,
      fab: const AcoesFab(),
      corpo: Column(
        children: [
          // Busca no topo verde, que continua no cabeçalho do painel.
          Container(
            color: Cores.olivaEscuro,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _buscaCtrl,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                suffixIcon: busca.isNotEmpty
                    ? IconButton(
                        tooltip: 'Limpar',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _buscaCtrl.clear();
                          setState(() => busca = '');
                        })
                    : IconButton(tooltip: 'Buscar falando', icon: const Icon(Icons.mic_none), onPressed: _buscarFalando),
                hintText: 'Buscar animal ou função',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
              onChanged: (v) => setState(() => busca = v),
            ),
          ),
          Expanded(child: busca.trim().isEmpty ? _painel() : _resultados()),
        ],
      ),
    );
  }

  /// Modos e telas fora do menu que a busca do painel também acha.
  List<(String, IconData, String, bool, VoidCallback)> get _extras => [
        ('Modo Curral', Icons.contactless_outlined, 'curral brete bastao manejo', podeLancar,
            () => abrirModoCurral(context)),
        ('Modo Inseminação', Icons.favorite_border, 'inseminacao iatf ia protocolo diagnostico',
            podeLancar && Db.podeGravar('reproducoes') && !versaoSimples, () => abrirModoInseminacao(context)),
        ('Socorro', Icons.emergency_outlined, 'socorro samu bombeiros policia hospital cobra picada acidente emergencia veneno', true, () => _abrir(const SocorroPage())),
        ('Lançar por voz', Icons.mic, 'voz falar audio', podeLancar, () => _abrir(const LancamentoVozPage())),
        ('Fila do dia', Icons.format_list_bulleted, 'fila hoje fazer pendente', podeVer(secTarefas),
            () => _abrir(const FilaDoDiaPage())),
        ('Mudar de pasto', Icons.swap_horiz, 'mudar pasto piquete trocar lote', Db.podeGravar('pastagens'),
            () => _abrir(const MudarPastoPage())),
      ];

  /// Funções que combinam com a busca (até 6): primeiro os modos, depois as telas do menu.
  List<(String, IconData, VoidCallback)> _funcoes(String texto) {
    final k = semAcento(texto.trim());
    if (k.length < 3) return const [];
    return [
      for (final (nome, icone, palavras, pode, abrir) in _extras)
        if (pode && combinaBusca(k, '$nome $palavras')) (nome, icone, abrir),
      for (final i in buscarNoMenu(texto).where(podeVer)) (itensMenu[i].$1, itensMenu[i].$2, () => Nav.ir(i)),
    ].take(6).toList();
  }

  Widget _resultados() {
    final funcoes = _funcoes(busca);
    return AoMudar<List<Reg>>(
      carregar: () => Db.animais(busca: busca),
      builder: (context, lista) => lista.isEmpty && funcoes.isEmpty
          ? const Vazio('Nenhum animal ou função encontrada.', icone: Icons.search_off)
          : ListView(
              children: [
                if (funcoes.isNotEmpty) ...[
                  const _RotuloSecao('Funções'),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final (nome, icone, abrir) in funcoes)
                        ActionChip(
                          avatar: Icon(icone, color: Cores.oliva),
                          label: Text(nome, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          onPressed: abrir,
                        ),
                    ]),
                  ),
                ],
                if (lista.isNotEmpty) _RotuloSecao(lista.length == 1 ? '1 animal' : '${lista.length} animais'),
                for (final a in lista) ...[
                  AnimalTile(a, lista: lista),
                  if (lista.length <= 5 && a['status'] == 'Ativo') _AcoesRapidas(a),
                  const Divider(height: 1),
                ],
              ],
            ),
    );
  }

  Widget _painel() {
    return AoMudar<_Painel>(
      carregar: _carregar,
      builder: (context, p) {
        final largo = MediaQuery.sizeOf(context).width >= 700;
        final atalhos = atalhosDoPainel();
        // Início simples (escolha do aparelho) usa os mesmos botões grandes da versão simples.
        final inicioSimples = PreferenciasTela.inicioSimples.value && !versaoSimples;
        final simples = versaoSimples || inicioSimples;
        return ListView(
          padding: EdgeInsets.zero,
          children: [
            _BotoesDoTopo(
              // Mesma regra do menu: a versão simples e o contador não têm o Dia a dia.
              diaADia: versaoSimples || Db.ehContador ? null : () => _abrir(const DiaADiaPage()),
              socorro: () => _abrir(const SocorroPage()),
            ),
            _Cabecalho(p, _ir),
            // Folha clara com cantos de cima arredondados, por cima do verde.
            ColoredBox(
              color: Cores.olivaEscuro,
              child: Container(
                padding: const EdgeInsets.only(top: 14, bottom: 88),
                decoration: const BoxDecoration(
                  color: Cores.palha,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                // Material próprio: os alertas (ListTile) mostram o toque por cima do fundo claro.
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Recado do dono ou do gerente: fica no topo até a pessoa tocar em "Li".
            const FaixaRecados(),
            const _PrevisaoTopo(),
            const CartaoCotacoesRespondidas(),
            const _AvisoPlano(),
            // Primeiros passos (conta nova) numa linha e, logo abaixo, tudo o que pede atenção.
            if (Db.ehDono && !inicioSimples) const _PrimeirosPassos(),
            _HojeNaFazenda(_hoje(p, simples)),
            if (podeLancar) const _RotuloSecao('Modos de lançar'),
            // Estação de monta com etapa de protocolo hoje: o Modo Inseminação sobe para o topo.
            if (Db.podeGravar('reproducoes') && !simples && p.protocoloHoje != null)
              _BotaoModoInseminacao(hoje: p.protocoloHoje),
            // Versão simples: falar é o jeito mais fácil de lançar, então vem primeiro e grande.
            if (podeLancar && simples) _VozDestaque(() => _abrir(const LancamentoVozPage())),
            if (podeLancar) const _BotaoModoCurral(),
            // Fora das etapas do protocolo, o Modo Inseminação fica menor.
            if (Db.podeGravar('reproducoes') && !simples && p.protocoloHoje == null)
              const _BotaoModoInseminacao(compacto: true),
            if (podeLancar && simples)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                    child: _Modo('Pesagem em série', Icons.monitor_weight_outlined, const Color(0xFF1565C0),
                        () => _abrir(const ManejoEmSerie(modo: ModoSerie.pesagem)))),
                if (Db.podeGravar('sanidade')) ...[
                  const SizedBox(width: 8),
                  Expanded(
                      child: _Modo('Vacinação em série', Icons.vaccines_outlined, const Color(0xFF00796B),
                          () => _abrir(const ManejoEmSerie(modo: ModoSerie.sanidade)))),
                ],
              ])),
            ),
            if (podeLancar && !simples)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                    child: _Modo('Pesagem em série', Icons.monitor_weight_outlined, const Color(0xFF1565C0),
                        () => _abrir(const ManejoEmSerie(modo: ModoSerie.pesagem)))),
                const SizedBox(width: 8),
                if (Db.podeGravar('sanidade')) ...[
                  Expanded(
                      child: _Modo('Vacinação em série', Icons.vaccines_outlined, const Color(0xFF00796B),
                          () => _abrir(const ManejoEmSerie(modo: ModoSerie.sanidade)))),
                  const SizedBox(width: 8),
                ],
                Expanded(
                    child: _Modo('Lançar por voz', Icons.mic_none, const Color(0xFF6A1B9A),
                        () => _abrir(const LancamentoVozPage()))),
              ])),
            ),
            if (podeLancar && !simples)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                    child: _Modo('Lançar do WhatsApp', Icons.chat_outlined, const Color(0xFF2E7D32),
                        () => _abrir(const LancarWhatsAppPage()))),
                const SizedBox(width: 8),
                Expanded(
                    child: _Modo('Lançar por foto ou PDF', Icons.document_scanner_outlined, const Color(0xFF5D4037),
                        () => _abrir(const LancarDocumentoPage()))),
              ])),
            ),
            // Ração: corte, recria, leite e creep, para quem mexe com a nutrição.
            if (!simples && podeVer(secProteinado)) ...const [
              _RotuloSecao('Formular ração'),
              Padding(padding: EdgeInsets.fromLTRB(12, 0, 12, 8), child: BotoesRacao(ladoALado: true)),
            ],
            if (_continuar().isNotEmpty) ...[
              const _RotuloSecao('Continuar de onde parou'),
              _Continuar(_continuar()),
            ],
            _RotuloSecao('Acesso rápido',
                acao: simples
                    ? null
                    : IconButton(
                        tooltip: 'Escolher atalhos',
                        icon: const Icon(Icons.edit_outlined, color: Color(0xFF55645B)),
                        onPressed: () => _abrir(const EscolherAtalhosPage()),
                      )),
            if (simples) _AtalhosSimples(largo: largo, p: p, rapido: inicioSimples),
            if (!simples)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: GridView.count(
                crossAxisCount: largo ? 4 : 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: largo ? 2.0 : 0.95,
                children: [
                  for (final a in _todosAtalhos ? atalhos : atalhos.take(_atalhosVisiveis))
                    _Botao(a.texto, a.icone, a.cor, () => a.abrir(context), selo: _selo(a.id, p)),
                  if (atalhos.length > _atalhosVisiveis)
                    _BotaoMais(_todosAtalhos, () => setState(() => _todosAtalhos = !_todosAtalhos)),
                ],
              ),
            ),
                ]),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Primeira linha do painel: Dia a dia da fazenda e Socorro.
class _BotoesDoTopo extends StatelessWidget {
  const _BotoesDoTopo({required this.diaADia, required this.socorro});

  /// Nulo quando o papel ou o plano não tem o Dia a dia: o Socorro ocupa a linha.
  final VoidCallback? diaADia;
  final VoidCallback socorro;

  @override
  Widget build(BuildContext context) {
    Widget rotulo(String texto) => Text(texto,
        style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800, height: 1.15));
    Widget botao(String texto, IconData icone, Color cor, VoidCallback abrir) => Material(
          color: cor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: abrir,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icone, color: Colors.white, size: 28),
                  const SizedBox(width: 8),
                  // Com a letra grande do celular, a palavra única encolhe em vez de quebrar no meio.
                  Flexible(child: texto.contains(' ') ? rotulo(texto) : FittedBox(fit: BoxFit.scaleDown, child: rotulo(texto))),
                ]),
              ),
            ),
          ),
        );
    return Container(
      color: Cores.olivaEscuro,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (diaADia case final abrir?) ...[
            Expanded(flex: 11, child: botao('Dia a dia da fazenda', Icons.wb_twilight, const Color(0xFF00796B), abrir)),
            const SizedBox(width: 10),
          ],
          Expanded(flex: 9, child: botao('Socorro', Icons.emergency_outlined, Cores.alerta, socorro)),
        ]),
      ),
    );
  }
}

/// Cabeçalho verde do painel: total de cabeças e seis indicadores em vidro fosco.
class _Cabecalho extends StatelessWidget {
  const _Cabecalho(this.p, this.ir);
  final _Painel p;
  final VoidCallback? Function(int secao) ir;

  @override
  Widget build(BuildContext context) {
    final itens = versaoSimples
        ? <(String, String, Color, int)>[
            ('${p.femeas} / ${p.machos}', 'Fêmeas / machos', const Color(0xFF8FD3FF), secRebanho),
            ('${p.aplicacoes.length}', 'Vacinas a dar', Cores.laranja, secSanidade),
            ('${p.carencia.length}', 'Em carência', const Color(0xFFFFB38A), secSanidade),
          ]
        : <(String, String, Color, int)>[
      ('${p.lotes}', 'Lotes ativos', Cores.laranja, secLotes),
      ('${p.femeas} / ${p.machos}', 'Fêmeas / machos', const Color(0xFF8FD3FF), secRebanho),
      ('${p.prenhes}', 'Prenhes', const Color(0xFFFF9FB2), secReproducao),
      ('${p.partos.length}', 'Partos em 30 dias', const Color(0xFF8FD3FF), secReproducao),
      ('${p.carencia.length}', 'Em carência', const Color(0xFFFFB38A), secRelatorios),
      ('${p.avisosEstoque}', 'Avisos de estoque', Cores.laranja, secEstoque),
    ];
    return Container(
      color: Cores.olivaEscuro,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: ir(secRebanho),
          child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text('${p.ativos}',
                style: const TextStyle(color: Colors.white, fontSize: 52, fontWeight: FontWeight.w800, height: 1)),
            const SizedBox(width: 10),
            Text(p.ativos == 1 ? 'cabeça' : 'cabeças',
                style: const TextStyle(color: Colors.white70, fontSize: 20, fontWeight: FontWeight.w500)),
          ]),
        ),
        if (!Db.ehCampo && podeVer(secSaldoCaixa)) _SaldoNoPainel(ir(secSaldoCaixa)),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, c) {
          final colunas = c.maxWidth >= 700 ? 6 : 3;
          final largura = (c.maxWidth - 10 * (colunas - 1)) / colunas;
          return Wrap(spacing: 10, runSpacing: 10, children: [
            for (final (valor, rotulo, cor, secao) in itens)
              SizedBox(width: largura, child: _Indicador(valor, rotulo, cor, ir(secao))),
          ]);
        }),
      ]),
    );
  }
}

/// Saldo em Caixa da fazenda aberta no cabeçalho do painel, com a seta do mês.
class _SaldoNoPainel extends StatelessWidget {
  const _SaldoNoPainel(this.onTap);
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final saldo = saldoEmCaixa();
    final m = movimentoDoMes(hojeIso().substring(0, 7));
    final sobe = m.entrou >= m.saiu;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.account_balance_wallet, color: Colors.white70, size: 18),
          const SizedBox(width: 6),
          Text('Saldo em Caixa: ${moeda(saldo)}',
              style: TextStyle(color: saldo < 0 ? const Color(0xFFFFB3A8) : Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(width: 6),
          Icon(sobe ? Icons.trending_up : Icons.trending_down, color: sobe ? const Color(0xFFA5D6A7) : const Color(0xFFFFB3A8), size: 20),
        ]),
      ),
    );
  }
}

/// Versão simples: lançar por voz, grande, no topo dos modos de lançar.
class _VozDestaque extends StatelessWidget {
  const _VozDestaque(this.onTap);
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Material(
          color: const Color(0xFF6A1B9A),
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              child: Row(children: [
                CircleAvatar(radius: 30, backgroundColor: Colors.white24, child: Icon(Icons.mic, color: Colors.white, size: 34)),
                SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Lançar por voz',
                        style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                    SizedBox(height: 2),
                    Text('Fale "pesei o 25 com 380 quilos" e o app anota',
                        style: TextStyle(color: Colors.white70, fontSize: 14)),
                  ]),
                ),
                Icon(Icons.chevron_right, color: Colors.white, size: 30),
              ]),
            ),
          ),
        ),
      );
}

/// Versão simples: poucos atalhos, grandes, e o convite para ver as outras funções.
class _AtalhosSimples extends StatelessWidget {
  const _AtalhosSimples({required this.largo, required this.p, this.rapido = false});
  final bool largo;
  final _Painel p;

  /// Início simples: os 6 serviços do dia a dia, em vez das telas da versão simples.
  final bool rapido;

  @override
  Widget build(BuildContext context) {
    final itens = (rapido
            ? <(String, IconData, Color, int, int)>[
                ('Pesar', Icons.monitor_weight_outlined, const Color(0xFF1565C0), secPesagem, 0),
                ('Vacinar', Icons.vaccines_outlined, const Color(0xFF00796B), secSanidade, p.aplicacoes.length),
                ('Nasceu', Icons.child_friendly_outlined, const Color(0xFF6A1B9A), secNascimentos, p.partos.length),
                ('Morreu', Icons.heart_broken_outlined, const Color(0xFF5D4037), secMortes, 0),
                ('Vendeu', Icons.arrow_circle_up_outlined, Cores.alerta, secVendas, 0),
                ('Chuva', Icons.water_drop_outlined, const Color(0xFF0277BD), secChuva, 0),
              ]
            : <(String, IconData, Color, int, int)>[
      ('Animais', Icons.pets, const Color(0xFF2E7D32), secRebanho, 0),
      ('Pesagem', Icons.monitor_weight_outlined, const Color(0xFF1565C0), secPesagem, 0),
      ('Vacinas e remédios', Icons.vaccines_outlined, const Color(0xFF00796B), secSanidade, p.aplicacoes.length),
      ('Nascimentos', Icons.child_friendly_outlined, const Color(0xFF6A1B9A), secNascimentos, p.partos.length),
      ('Gado comprado', Icons.arrow_circle_down_outlined, const Color(0xFF00695C), secEntradas, 0),
      ('Gado vendido', Icons.arrow_circle_up_outlined, Cores.alerta, secVendas, 0),
      ('Financeiro', Icons.receipt_long_outlined, const Color(0xFF37474F), secContas, 0),
      ('Contagem do gado', Icons.format_list_numbered, const Color(0xFF4E342E), secContagem, 0),
    ])
        .where((it) => podeVer(it.$4))
        .toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(children: [
        GridView.count(
          crossAxisCount: largo ? 4 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: largo ? 2.2 : 1.45,
          children: [
            for (final (texto, icone, cor, secao, selo) in itens)
              _CartaoSuave(
                onTap: () => Nav.ir(secao),
                padding: const EdgeInsets.all(8),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  _ComSelo(selo, child: _IconeSuave(icone, cor, tamanho: 60)),
                  const SizedBox(height: 8),
                  Text(texto,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: Color(0xFF2A3530))),
                ]),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (rapido)
          TextButton.icon(
            icon: const Icon(Icons.apps),
            label: const Text('Voltar ao início completo'),
            onPressed: () => PreferenciasTela.mudarInicioSimples(false),
          ),
        if (!rapido) ...[
        Text('Você está na versão simples do app.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700)),
        TextButton.icon(
          icon: const Icon(Icons.apps),
          label: const Text('Mostrar todas as funções'),
          onPressed: () {
            Nav.mostrarTudo.value = true;
            Scaffold.maybeOf(context)?.openDrawer();
          },
        ),
        ],
      ]),
    );
  }
}

/// Primeiros passos da conta nova: cinco tarefas que se marcam sozinhas
/// quando são feitas. Some quando tudo está pronto ou quando o dono fecha.
class _PrimeirosPassos extends StatefulWidget {
  const _PrimeirosPassos();

  @override
  State<_PrimeirosPassos> createState() => _PrimeirosPassosState();
}

class _PrimeirosPassosState extends State<_PrimeirosPassos> {
  static const _chave = 'primeiros_passos_fechado';
  bool _fechado = true;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _fechado = p.getBool(_chave) ?? false);
    }).catchError((Object _) {});
  }

  void _fechar() {
    setState(() => _fechado = true);
    SharedPreferences.getInstance().then((p) => p.setBool(_chave, true)).catchError((Object _) => false);
  }

  bool _tem(String tabela) => Db.registros(tabela).any((r) {
        final pid = r['propriedade_id'];
        return pid == null || pid == Db.pid;
      });

  @override
  Widget build(BuildContext context) {
    if (_fechado) return const SizedBox.shrink();
    final passos = <(String, bool, int)>[
      ('Cadastrar os pastos', _tem('piquetes'), secPiquetes),
      ('Cadastrar os animais', _tem('animais'), secRebanho),
      ('Fazer a primeira pesagem', _tem('pesagens'), secPesagem),
      ('Lançar a primeira vacina', _tem('sanidade'), secSanidade),
      ('Anotar a chuva do dia', _tem('chuvas'), secChuva),
    ];
    final feitos = passos.where((x) => x.$2).length;
    if (feitos == passos.length) return const SizedBox.shrink();
    final (proximo, _, secao) = passos.firstWhere((x) => !x.$2);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Card(
        color: const Color(0xFFE8F3EA),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 12, right: 4),
          leading: SizedBox(
            width: 44,
            height: 44,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                    value: feitos / passos.length,
                    strokeWidth: 5,
                    color: const Color(0xFF2E7D32),
                    backgroundColor: Colors.white),
              ),
              Text('$feitos/${passos.length}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            ]),
          ),
          title: const Text('Primeiros passos',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF1B5E20))),
          subtitle: Text('Próximo: $proximo', style: const TextStyle(fontSize: 15)),
          trailing: IconButton(tooltip: 'Fechar', icon: const Icon(Icons.close), onPressed: _fechar),
          onTap: podeVer(secao) ? () => Nav.ir(secao) : null,
        ),
      ),
    );
  }
}

/// Indicador do cabeçalho: fundo branco translúcido e filete colorido à esquerda.
class _Indicador extends StatelessWidget {
  const _Indicador(this.valor, this.rotulo, this.cor, this.onTap);
  final String valor, rotulo;
  final Color cor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: cor, width: 3))),
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(valor,
                  style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, height: 1.1)),
            ),
            const SizedBox(height: 2),
            Text(rotulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 13.5, fontWeight: FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}

/// Rótulo de seção do painel, em letras pequenas e espaçadas.
class _RotuloSecao extends StatelessWidget {
  const _RotuloSecao(this.texto, {this.acao});
  final String texto;

  /// Botão à direita do rótulo (ex.: lápis para escolher os atalhos).
  final Widget? acao;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, acao == null ? 14 : 4, acao == null ? 16 : 4, acao == null ? 10 : 0),
        child: Row(children: [
          Expanded(
            child: Text(texto.toUpperCase(),
                style: const TextStyle(
                    color: Color(0xFF55645B), fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1.4)),
          ),
          ?acao,
        ]),
      );
}

/// "Continuar de onde parou": as últimas telas abertas, em cartões baixos.
class _Continuar extends StatelessWidget {
  const _Continuar(this.secoes);
  final List<int> secoes;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
        child: Row(children: [
          for (final (i, s) in secoes.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _CartaoSuave(
                onTap: () => Nav.ir(s),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                child: Row(children: [
                  Icon(itensMenu[s].$2, color: Cores.oliva, size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(itensMenu[s].$1,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF2A3530))),
                  ),
                ]),
              ),
            ),
          ],
          for (var i = secoes.length; i < 3; i++) ...[const SizedBox(width: 8), const Expanded(child: SizedBox())],
        ]),
      );
}

/// Cartão branco e suave, com sombra leve (base dos atalhos do painel).
class _CartaoSuave extends StatelessWidget {
  const _CartaoSuave({required this.onTap, required this.child, this.padding = const EdgeInsets.all(10)});
  final VoidCallback? onTap;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [BoxShadow(color: Color(0x0F0B1F14), blurRadius: 12, offset: Offset(0, 3))],
        ),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE6ECE8)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      );
}

/// Quadradinho claro com o ícone na cor do assunto.
class _IconeSuave extends StatelessWidget {
  const _IconeSuave(this.icone, this.cor, {this.tamanho = 56});
  final IconData icone;
  final Color cor;
  final double tamanho;

  @override
  Widget build(BuildContext context) => Container(
        width: tamanho,
        height: tamanho,
        decoration: BoxDecoration(color: cor.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(16)),
        child: Icon(icone, color: cor, size: tamanho * 0.5),
      );
}

/// Atalho da tela inicial: cartão branco, ícone colorido num quadrado claro e texto escuro.
class _Botao extends StatelessWidget {
  const _Botao(this.texto, this.icone, this.cor, this.onTap, {this.selo = 0});
  final String texto;
  final IconData icone;
  final Color cor;
  final VoidCallback onTap;

  /// Quantos itens pendentes (0 = sem selo).
  final int selo;

  @override
  Widget build(BuildContext context) {
    return _CartaoSuave(
      onTap: onTap,
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _ComSelo(selo, child: _IconeSuave(icone, cor)),
          const SizedBox(height: 10),
          Text(texto,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: Color(0xFF2A3530))),
        ],
      ),
    );
  }
}

/// "Mais atalhos" em laranja, cheio, com seta para baixo (ou "Menos atalhos" com seta para cima),
/// para se destacar dos outros cartões.
class _BotaoMais extends StatelessWidget {
  const _BotaoMais(this.aberto, this.onTap);
  final bool aberto;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        elevation: 2,
        shadowColor: const Color(0x55E65100),
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFB8C00), Color(0xFFE65100)],
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), shape: BoxShape.circle),
                  child: Icon(aberto ? Icons.keyboard_double_arrow_up : Icons.keyboard_double_arrow_down,
                      color: Colors.white, size: 38),
                ),
                const SizedBox(height: 10),
                Text(aberto ? 'Menos atalhos' : 'Mais atalhos',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Colors.white)),
              ]),
            ),
          ),
        ),
      );
}

/// Lançar direto no animal achado na busca, sem abrir a ficha inteira.
class _AcoesRapidas extends StatelessWidget {
  const _AcoesRapidas(this.a);
  final Reg a;

  @override
  Widget build(BuildContext context) {
    final acoes = <(String, IconData, Color, VoidCallback)>[
      if (Db.podeGravar('pesagens'))
        ('Pesar', Icons.monitor_weight_outlined, const Color(0xFF1565C0),
            () => lancarComDesfazer(context, 'Pesagem', PesagemFormPage(animal: a))),
      if (Db.podeGravar('sanidade'))
        ('Vacinar', Icons.vaccines_outlined, const Color(0xFF00796B),
            () => lancarComDesfazer(context, 'Sanidade', SanidadeFormPage(animal: a))),
      if (Db.podeGravar('ocorrencias'))
        ('Ocorrência', Icons.report_problem_outlined, const Color(0xFFE65100),
            () => lancarComDesfazer(context, 'Ocorrência', OcorrenciaAnimalPage(animal: a))),
    ];
    if (acoes.isEmpty || !podeLancar) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(68, 0, 12, 10),
      child: Wrap(spacing: 8, runSpacing: 6, children: [
        for (final (texto, icone, cor, onTap) in acoes)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: cor,
              side: BorderSide(color: cor.withValues(alpha: 0.5)),
              visualDensity: VisualDensity.compact,
            ),
            icon: Icon(icone, size: 20),
            label: Text(texto),
            onPressed: onTap,
          ),
      ]),
    );
  }
}

/// Selo vermelho com o número de pendências no canto do ícone do atalho.
class _ComSelo extends StatelessWidget {
  const _ComSelo(this.n, {required this.child});
  final int n;
  final Widget child;

  @override
  Widget build(BuildContext context) => n <= 0
      ? child
      : Badge(
          label: Text(n > 99 ? '99+' : '$n', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          backgroundColor: Cores.alerta,
          largeSize: 22,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          offset: const Offset(6, -6),
          child: child,
        );
}

/// Modo de trabalho em série (cartão médio, abaixo do Modo Curral e do Modo Inseminação).
class _Modo extends StatelessWidget {
  const _Modo(this.texto, this.icone, this.cor, this.onTap);
  final String texto;
  final IconData icone;
  final Color cor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _CartaoSuave(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        _IconeSuave(icone, cor, tamanho: 44),
        const SizedBox(height: 6),
        Text(texto,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(color: Color(0xFF2A3530), fontSize: 13, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

/// Previsão do tempo da fazenda no topo do painel: agora e os próximos 7 dias.
class _PrevisaoTopo extends StatefulWidget {
  const _PrevisaoTopo();

  @override
  State<_PrevisaoTopo> createState() => _PrevisaoTopoState();
}

class _PrevisaoTopoState extends State<_PrevisaoTopo> {
  static const _semanas = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
  int _pid = -1;
  Ponto? _local;
  Future<Clima>? _f;

  void _carregar() {
    _pid = Db.pid;
    final local = _local = localDaFazenda(_pid);
    _f = local == null ? null : buscarClima(local);
  }

  // A sede pode mudar no cadastro da propriedade com o painel aberto.
  void _propMudou() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    Db.prop.addListener(_propMudou);
  }

  @override
  void dispose() {
    Db.prop.removeListener(_propMudou);
    super.dispose();
  }

  String _dia(String iso, int i) {
    if (i == 0) return 'Hoje';
    final d = DateTime.tryParse(iso);
    return d == null ? '' : _semanas[d.weekday - 1];
  }

  @override
  Widget build(BuildContext context) {
    // Recarrega ao trocar de propriedade ou ao mudar a localização da sede.
    if (Db.pid != _pid || localDaFazenda(Db.pid) != _local) _carregar();
    final f = _f;
    Widget cartao(Widget filho) => Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: _CartaoSuave(
            onTap: () => Nav.ir(secClima),
            padding: const EdgeInsets.all(14),
            child: filho,
          ),
        );
    const branco = TextStyle(color: Cores.tinta);
    if (f == null) {
      return cartao(const Row(children: [
        Icon(Icons.location_off_outlined, color: Cores.azul),
        SizedBox(width: 12),
        Expanded(child: Text('Previsão do tempo: toque para marcar a localização da fazenda.', style: branco)),
      ]));
    }
    return FutureBuilder<Clima>(
      future: f,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return cartao(const SizedBox(
              height: 48, child: Center(child: CircularProgressIndicator())));
        }
        if (s.hasError || s.data == null) {
          return cartao(const Row(children: [
            Icon(Icons.cloud_off_outlined, color: Cores.azul),
            SizedBox(width: 12),
            Expanded(child: Text('Sem previsão agora. Confira a internet.', style: branco)),
          ]));
        }
        final c = s.data!;
        return cartao(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(iconeTempo(c.codigo), size: 40, color: const Color(0xFFF2A900)),
            const SizedBox(width: 12),
            Text(c.temperatura == null ? '—' : '${c.temperatura!.round()}°C',
                style: const TextStyle(color: Cores.azul, fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(width: 12),
            Expanded(
              child: Text('${descricaoTempo(c.codigo)}\nChuva em 7 dias: ${num1(c.chuva7Dias)} mm',
                  style: const TextStyle(color: Color(0xFF4D5A53), fontSize: 14)),
            ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            for (final (i, d) in c.dias.take(7).indexed)
              Expanded(
                child: Column(children: [
                  Text(_dia(d.data, i), style: const TextStyle(color: Color(0xFF7A867F), fontSize: 13)),
                  Icon(iconeTempo(d.codigo), size: 20, color: Cores.azul),
                  Text('${d.max?.round() ?? '—'}°', style: const TextStyle(color: Cores.tinta, fontSize: 13)),
                  Text('${num1(d.chuvaMm ?? 0)}mm', style: const TextStyle(color: Color(0xFF1565C0), fontSize: 12)),
                ]),
              ),
          ]),
        ]));
      },
    );
  }
}

/// Atalho grande para o Modo Curral (lançar o serviço feito no curral).
class _BotaoModoCurral extends StatelessWidget {
  const _BotaoModoCurral();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Material(
        color: Cores.olivaEscuro,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            image: DecorationImage(
              image: const AssetImage('assets/imagens/fundo_gado.jpg'),
              fit: BoxFit.cover,
              alignment: const Alignment(0.35, -0.2),
              colorFilter: ColorFilter.mode(Cores.olivaEscuro.withValues(alpha: 0.72), BlendMode.srcATop),
              onError: (_, __) {},
            ),
          ),
          child: InkWell(
            onTap: () => abrirModoCurral(context),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 18),
              child: Row(children: [
                Icon(Icons.contactless_outlined, size: 52, color: Cores.laranja),
                SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('MODO CURRAL',
                        style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                    SizedBox(height: 2),
                    Text('Pesagem, vacina, nascimento e saída com botões grandes e bastão.',
                        style: TextStyle(color: Colors.white70, fontSize: 15)),
                  ]),
                ),
                Icon(Icons.chevron_right, color: Colors.white, size: 32),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Atalho para o Modo Inseminação, logo abaixo do Modo Curral.
class _BotaoModoInseminacao extends StatelessWidget {
  const _BotaoModoInseminacao({this.hoje, this.compacto = false});

  /// Etapa do protocolo de hoje (estação de monta): aparece no lugar da descrição.
  final String? hoje;

  /// Fora das etapas do protocolo: uma linha só, mais baixa.
  final bool compacto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(12, hoje != null ? 4 : 0, 12, 8),
      child: Material(
        color: Cores.azul,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => abrirModoInseminacao(context),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 18, vertical: compacto ? 10 : 14),
            child: Row(children: [
              Icon(Icons.favorite_border, size: compacto ? 30 : 44, color: Cores.laranja),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('MODO INSEMINAÇÃO',
                      style: TextStyle(color: Colors.white, fontSize: compacto ? 17 : 20, fontWeight: FontWeight.w900)),
                  if (!compacto) ...[
                    const SizedBox(height: 2),
                    Text(hoje == null ? 'IA e IATF com baixa do sêmen, e diagnóstico em série.' : 'Hoje: $hoje',
                        style: TextStyle(
                            color: hoje == null ? Colors.white70 : Cores.laranja,
                            fontSize: 15,
                            fontWeight: hoje == null ? null : FontWeight.w700)),
                  ],
                ]),
              ),
              Icon(Icons.chevron_right, color: Colors.white, size: compacto ? 26 : 32),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Já sugeriu a versão completa nesta abertura do app?
bool _sugeriuCompleta = false;

/// Ao entrar, a conta em teste na versão simples recebe o convite para testar a
/// completa (o Fazenda Simples PRO). Devolve true se mostrou o convite.
Future<bool> sugerirVersaoCompleta(BuildContext context) async {
  final conta = Plataforma.conta.value;
  final uid = conta?['uid'] as String?;
  if (_sugeriuCompleta || uid == null || !emTeste(conta, DateTime.now()) || conta!['versao'] != 'simples') return false;
  _sugeriuCompleta = true;
  final ate = dataDe(conta['teste_ate']);
  const pro = PlanoEito.simplesPro;
  final quero = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.rocket_launch_outlined, color: Cores.oliva, size: 40),
      title: const Text('Teste a versão completa por 30 dias'),
      content: Text('Você está na versão simples. Experimente grátis a versão completa, a do plano ${pro.titulo}: '
          'inseminação, confinamento, estoque, dieta, equipe, LCDPR e relatórios'
          '${ate == null ? '' : ', até ${br(ate.toIso8601String())}'}.\n\n'
          'Seus dados continuam os mesmos, e você pode voltar para a simples quando quiser em "Meu plano".'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Continuar no simples')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Testar a completa')),
      ],
    ),
  );
  if (quero == true) {
    try {
      await Plataforma.trocarVersaoDoTeste(uid, 'completa');
      if (context.mounted) avisar(context, 'Pronto: versão completa liberada até o fim do teste.');
    } catch (e) {
      if (context.mounted) avisar(context, 'Não deu para trocar agora (sem internet?). Tente em "Meu plano".');
    }
  }
  return true;
}

/// Aviso do limite de animais do plano (a partir de 90% do limite) e do
/// vencimento do plano pago (com a cobrança por Pix ligada).
class _AvisoPlano extends StatelessWidget {
  const _AvisoPlano();

  Widget _faixaVencimento(BuildContext context, String texto, Map<String, dynamic>? conta) {
    final vencido = (diasParaVencer(conta, DateTime.now()) ?? -1) < 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Material(
        color: vencido ? Cores.alerta : Colors.orange.shade800,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MeuPlanoPage())),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              const Icon(Icons.qr_code_2, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(child: Text(texto, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
              const Icon(Icons.chevron_right, color: Colors.white),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Db.changes,
      builder: (context, _, __) => ValueListenableBuilder<bool>(
        valueListenable: Cobranca.ligada,
        builder: (context, _, __) => ValueListenableBuilder<String?>(
        valueListenable: Db.planoDaFazenda,
        builder: (context, _, __) {
          final p = planoAtual();
          final n = animaisAtivos();
          final situacao = p.situacao(n);
          final conta = Plataforma.conta.value;
          final venceu = Db.ehDono && conta?['plano'] == 'Teste' && testeVencido(conta!, DateTime.now());
          final vencimento = Db.ehDono ? avisoVencimento(conta, DateTime.now(), cobrancaLigada: Cobranca.ligada.value, cobrancaDesde: Cobranca.desde) : null;
          final rebaixado = Db.ehDono && planoRebaixado(conta, DateTime.now(), Cobranca.desde);
          if (vencimento != null && situacao == 'ok' && !venceu) return _faixaVencimento(context, vencimento, conta);
          if ((situacao == 'ok' && !venceu) || Db.ehCampo) return const SizedBox.shrink();
          final dias = diasParaTravar(hojeIso());
          final limite = situacao == 'ok'
              ? 'Seu teste de $diasDeTeste dias acabou. A fazenda segue no ${PlanoEito.simples.titulo} (versão simples, até '
                  '${PlanoEito.simples.maxAnimais} animais). Para liberar tudo, escolha um plano em Menu › Meu plano (toque aqui).'
              : situacao == 'perto'
              ? 'Plano ${p.nome}: $n de ${p.maxAnimais} animais. Falta pouco para o limite.'
              : 'Plano ${p.nome}: $n animais, acima do limite de ${p.maxAnimais}. '
                  '${dias != null && dias > 0 ? 'Você ainda pode cadastrar por $dias dia(s); depois, só com um plano maior.' : 'Novos cadastros estão travados até mudar de plano.'}';
          // Rebaixado por falta de pagamento: explica primeiro por que o limite mudou.
          final texto = rebaixado && vencimento != null ? '$vencimento\n$limite' : limite;
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: Material(
              color: situacao == 'acima' ? Cores.alerta : Colors.orange.shade800,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: InkWell(
                  onTap: Db.ehDono
                      ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MeuPlanoPage()))
                      : null,
                  child: Row(children: [
                    const Icon(Icons.info_outline, color: Colors.white),
                    const SizedBox(width: 12),
                    Expanded(child: Text(texto, style: const TextStyle(color: Colors.white))),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
      ),
    );
  }
}

/// Cartão "Hoje na fazenda": tudo o que pede atenção, um item por assunto,
/// do mais urgente ao menos. Mostra 4 e "Ver tudo".
class _HojeNaFazenda extends StatefulWidget {
  const _HojeNaFazenda(this.itens);
  final List<(String, IconData, Color, VoidCallback)> itens;

  @override
  State<_HojeNaFazenda> createState() => _HojeNaFazendaState();
}

class _HojeNaFazendaState extends State<_HojeNaFazenda> {
  static const _visiveis = 4;
  bool _tudo = false;

  @override
  Widget build(BuildContext context) {
    final itens = widget.itens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Card(
        color: Colors.white,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(itens.isEmpty ? 'Hoje na fazenda' : 'Hoje na fazenda (${itens.length})',
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            ),
            if (itens.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Text('Tudo em dia. Partos, vacinas, diagnósticos, pastos para trocar e prazos aparecem aqui.'),
              ),
            for (final (texto, icone, cor, abrir) in _tudo ? itens : itens.take(_visiveis))
              ListTile(
                leading: CircleAvatar(backgroundColor: cor, child: Icon(icone, color: Colors.white, size: 22)),
                title: Text(texto, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                trailing: const Icon(Icons.chevron_right),
                onTap: abrir,
              ),
            if (itens.length > _visiveis)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: TextButton.icon(
                    icon: Icon(_tudo ? Icons.expand_less : Icons.expand_more),
                    label: Text(_tudo ? 'Mostrar menos' : 'Ver tudo (${itens.length})',
                        style: const TextStyle(fontSize: 16)),
                    onPressed: () => setState(() => _tudo = !_tudo),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
