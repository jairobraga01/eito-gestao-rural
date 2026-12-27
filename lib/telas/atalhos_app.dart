// Atalhos do ícone do app (segurar o dedo no ícone do Eito instalado) e a
// barra fixa de baixo, com o que mais se usa ao alcance do polegar.
import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/desfazer.dart';
import '../dados/preferencias_atalhos.dart';
import '../tema.dart';
import '../util/util.dart';
import 'animais.dart' show FichaAnimalPage;
import 'base.dart';
import 'dia_a_dia.dart' show PontoPage;
import 'fila_do_dia.dart';
import 'lancamento_voz.dart';
import 'lancar_documento.dart';
import 'mover.dart' show MudarPastoPage;

/// Atalhos do ícone, na ordem do web/manifest.json (parâmetro ?atalho= da abertura).
const atalhosDoIcone = ['curral', 'voz', 'pesagem', 'fila'];

/// Aberto pelo "Compartilhar" do celular (share_target do manifest e web/sw.js).
const atalhoCompartilhado = 'compartilhado';

/// O atalho pedido no endereço de abertura do app (null se não veio por um atalho).
String? atalhoDaUrl(Uri url) {
  final a = url.queryParameters['atalho'];
  return a == atalhoCompartilhado || atalhosDoIcone.contains(a) ? a : null;
}

bool _abriuAtalho = false;

/// Abre a tela do atalho do ícone, uma vez só por abertura do app.
void abrirAtalhoDoIcone(BuildContext context, Uri url) {
  final a = atalhoDaUrl(url);
  if (a == null || _abriuAtalho) return;
  _abriuAtalho = true;
  void abrir(Widget tela) => Navigator.push(context, MaterialPageRoute(builder: (_) => tela));
  switch (a) {
    case 'curral' when podeLancar:
      abrirModoCurral(context);
    case atalhoCompartilhado when podeLancar:
      abrir(const LancarDocumentoPage(compartilhado: true));
    case 'voz' when podeLancar:
      abrir(const LancamentoVozPage());
    case 'pesagem' when podeVer(secPesagem):
      Nav.ir(secPesagem);
    case 'fila' when podeVer(secTarefas):
      abrir(const FilaDoDiaPage());
  }
}

String? _curralAbertoPara;

/// O peão começa no Modo Curral, com as tarefas do dia no alto. Uma vez por
/// abertura do app; quem entrou por um atalho do ícone vai para o atalho.
void abrirCurralDoPeao(BuildContext context, Uri url) {
  final uid = Db.autor?.uid ?? '';
  if (!Db.ehPeao || !PreferenciasTela.peaoNoCurral.value || atalhoDaUrl(url) != null || _curralAbertoPara == uid) return;
  _curralAbertoPara = uid;
  abrirModoCurral(context);
}

/// Barra fixa embaixo (celular): Painel, Animais, Fila do dia, Modo Curral e Menu.
class BarraInferior extends StatelessWidget {
  const BarraInferior({super.key});

  @override
  Widget build(BuildContext context) {
    final itens = <(String, IconData, IconData, int?, VoidCallback)>[
      ('Painel', Icons.dashboard_outlined, Icons.dashboard, secPainel, () => Nav.ir(secPainel)),
      if (podeVer(secRebanho)) ('Animais', Icons.pets_outlined, Icons.pets, secRebanho, () => Nav.ir(secRebanho)),
      if (podeVer(secTarefas))
        ('Fila do dia', Icons.format_list_bulleted, Icons.format_list_bulleted, null,
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FilaDoDiaPage()))),
      if (podeLancar)
        ('Curral', Icons.contactless_outlined, Icons.contactless, null, () => abrirModoCurral(context)),
      ('Menu', Icons.menu, Icons.menu, null, () => Scaffold.of(context).openDrawer()),
    ];
    return ValueListenableBuilder<int>(
      valueListenable: Nav.secao,
      builder: (context, atual, _) {
        final i = itens.indexWhere((it) => it.$4 == atual);
        // Aceso só se a tela atual é um dos itens da barra.
        bool aceso(Set<WidgetState> s) => i >= 0 && s.contains(WidgetState.selected);
        return NavigationBarTheme(
          data: NavigationBarThemeData(
            height: 64,
            backgroundColor: Colors.white,
            indicatorColor: Cores.oliva.withValues(alpha: 0.14),
            labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
                fontSize: 13.5,
                fontWeight: aceso(s) ? FontWeight.w800 : FontWeight.w600,
                color: aceso(s) ? Cores.olivaEscuro : const Color(0xFF55645B))),
            iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
                size: 26, color: aceso(s) ? Cores.olivaEscuro : const Color(0xFF55645B))),
          ),
          child: DecoratedBox(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE3E8E5)))),
            child: NavigationBar(
            // Sem item marcado (ex.: numa seção do menu), nenhum fica aceso.
            selectedIndex: i < 0 ? 0 : i,
            indicatorColor: i < 0 ? Colors.transparent : null,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: (k) => itens[k].$5(),
            destinations: [
              for (final (k, (texto, icone, cheio, _, _)) in itens.indexed)
                NavigationDestination(
                  icon: Icon(icone),
                  selectedIcon: Icon(k == i ? cheio : icone),
                  label: texto,
                ),
            ],
          ),
          ),
        );
      },
    );
  }
}

/// Atalho do "Acesso rápido" do painel.
class AtalhoPainel {
  const AtalhoPainel(this.id, this.texto, this.icone, this.cor, this.secao, {this.tela, this.grava});
  final String id, texto;
  final IconData icone;
  final Color cor;

  /// Seção do menu (para saber se o papel vê e, sem [tela], para abrir).
  final int secao;

  /// Tela que abre por cima, em vez de ir para a seção.
  final Widget Function()? tela;

  /// Tabela que precisa poder gravar para ver o atalho.
  final String? grava;

  bool get visivel => podeVer(secao) && (grava == null || Db.podeGravar(grava!));

  void abrir(BuildContext context) {
    final t = tela;
    if (t == null) {
      Nav.ir(secao);
    } else {
      Navigator.push(context, MaterialPageRoute(builder: (_) => t()));
    }
  }
}

/// Todos os atalhos que podem ir para o painel.
final catalogoAtalhos = <AtalhoPainel>[
  const AtalhoPainel('animais', 'Animais', Icons.pets, Color(0xFF2E7D32), secRebanho),
  const AtalhoPainel('lotes', 'Lotes', Icons.workspaces_outline, Cores.olivaEscuro, secLotes),
  const AtalhoPainel('reproducao', 'Reprodução', Icons.favorite_border, Color(0xFFAD1457), secReproducao),
  const AtalhoPainel('sanidade', 'Sanidade', Icons.vaccines_outlined, Color(0xFF00796B), secSanidade),
  const AtalhoPainel('pesagem', 'Pesagem', Icons.monitor_weight_outlined, Color(0xFF1565C0), secPesagem),
  // Nascimentos já tem o Modo Maternidade no topo da tela.
  const AtalhoPainel(
      'nascimentos', 'Nascimentos e maternidade', Icons.child_friendly_outlined, Color(0xFF6A1B9A), secNascimentos),
  const AtalhoPainel('piquetes', 'Pastos e piquetes', Icons.fence, Color(0xFF558B2F), secPiquetes),
  AtalhoPainel('mudar_pasto', 'Mudar de pasto', Icons.swap_horiz, const Color(0xFF6D4C41), secPiquetes,
      tela: () => const MudarPastoPage(), grava: 'pastagens'),
  const AtalhoPainel('confinamento', 'Confinamento', Icons.warehouse_outlined, Color(0xFF827717), secConfinamento),
  const AtalhoPainel('pesagem_avulsa', 'Pesar sem cadastro', Icons.scale_outlined, Color(0xFF0277BD), secPesagemAvulsa),
  const AtalhoPainel('contagem', 'Contagem do gado', Icons.format_list_numbered, Color(0xFF4E342E), secContagem),
  const AtalhoPainel('compras', 'Gado comprado', Icons.arrow_circle_down_outlined, Color(0xFF00695C), secEntradas),
  const AtalhoPainel('vendas', 'Gado vendido', Icons.arrow_circle_up_outlined, Cores.alerta, secVendas),
  const AtalhoPainel('mortes', 'Mortes', Icons.heart_broken_outlined, Color(0xFF6D4C41), secMortes),
  const AtalhoPainel('estoque', 'Estoque', Icons.inventory_2_outlined, Color(0xFF5D4037), secEstoque),
  const AtalhoPainel('medicamentos', 'Estoque de medicamentos', Icons.medication_outlined, Color(0xFF00838F),
      secMedicamentos),
  const AtalhoPainel('dieta', 'Dieta do cocho', Icons.restaurant_outlined, Color(0xFF9E9D24), secDieta),
  const AtalhoPainel('formulas', 'Fórmulas e rações', Icons.agriculture_outlined, Color(0xFF8D6E63), secProteinado),
  const AtalhoPainel('financeiro', 'Financeiro', Icons.receipt_long_outlined, Color(0xFF37474F), secContas),
  const AtalhoPainel('custos', 'Quanto custa cada cabeça', Icons.attach_money, Color(0xFF2E7D32), secCustos),
  const AtalhoPainel('relatorio_financeiro', 'Relatório financeiro', Icons.summarize_outlined, Color(0xFF283593),
      secRelatorioFinanceiro),
  const AtalhoPainel('exportacoes', 'Arquivos para o contador', Icons.ios_share, Color(0xFF4527A0), secExportacoes),
  const AtalhoPainel('fiscal', 'Agenda Fiscal', Icons.request_quote_outlined, Color(0xFF283593), secFiscal),
  const AtalhoPainel('agenda_sanitaria', 'Agenda Sanitária', Icons.health_and_safety_outlined, Color(0xFF00695C), secAgendaSanitaria),
  const AtalhoPainel('normas', 'Normas e Regulamentações', Icons.gavel_outlined, Color(0xFF5D4037), secNormas),
  const AtalhoPainel('cotacao', 'Cotação da arroba', Icons.trending_up, Color(0xFFE65100), secCotacao),
  const AtalhoPainel('chuva', 'Chuva', Icons.water_drop_outlined, Cores.azul, secChuva),
  const AtalhoPainel('mapa', 'Mapa', Icons.map_outlined, Color(0xFF00695C), secMapa),
  // Fila do dia: o que fazer hoje; as tarefas da equipe abrem de dentro dela.
  AtalhoPainel('fila', 'Fila do dia', Icons.format_list_bulleted, const Color(0xFFE65100), secTarefas,
      tela: () => const FilaDoDiaPage()),
  // Ponto dos funcionários (Dia a dia da fazenda): chegada e saída com um toque.
  AtalhoPainel('ponto', 'Ponto Eletrônico', Icons.access_time, const Color(0xFF1565C0), secTarefas,
      tela: () => const PontoPage()),
  const AtalhoPainel('relatorios', 'Relatórios', Icons.bar_chart, Color(0xFF455A64), secRelatorios),
  const AtalhoPainel('indicadores', 'Números da fazenda', Icons.speed, Color(0xFFD84315), secIndicadores),
];

AtalhoPainel? atalhoPorId(String id) => catalogoAtalhos.where((a) => a.id == id).firstOrNull;

/// Atalhos de cada papel quando a pessoa ainda não escolheu os seus.
List<String> atalhosDoPapel() {
  if (Db.ehPeao) {
    return ['ponto', 'animais', 'pesagem', 'sanidade', 'nascimentos', 'piquetes', 'mudar_pasto', 'contagem', 'pesagem_avulsa',
        'chuva', 'fila', 'mapa', 'lotes'];
  }
  if (Db.ehVeterinario) {
    return ['reproducao', 'sanidade', 'nascimentos', 'animais', 'pesagem', 'medicamentos', 'fila', 'contagem',
        'pesagem_avulsa'];
  }
  if (Db.ehZootecnista) {
    return ['pesagem', 'confinamento', 'dieta', 'formulas', 'estoque', 'piquetes', 'animais', 'contagem',
        'pesagem_avulsa', 'fila', 'chuva', 'mudar_pasto'];
  }
  if (Db.ehContador) {
    return ['financeiro', 'relatorio_financeiro', 'custos', 'compras', 'vendas', 'exportacoes', 'fiscal', 'cotacao',
        'relatorios'];
  }
  // Os 8 primeiros aparecem no painel; os outros em "Mais atalhos".
  return ['animais', 'reproducao', 'sanidade', 'pesagem', 'nascimentos', 'piquetes', 'ponto', 'financeiro',
      'relatorios', 'lotes', 'mudar_pasto', 'confinamento', 'pesagem_avulsa', 'contagem', 'compras', 'vendas', 'estoque', 'chuva',
      'fila', 'indicadores'];
}

/// Atalhos que o painel mostra agora: os escolhidos ou os do papel, só os que o papel vê.
List<AtalhoPainel> atalhosDoPainel() => [
      for (final id in PreferenciasAtalhos.escolhidos.value ?? atalhosDoPapel())
        if (atalhoPorId(id) case final a? when a.visivel) a,
    ];

/// Tela para marcar quais atalhos aparecem no painel e arrastar a ordem.
class EscolherAtalhosPage extends StatefulWidget {
  const EscolherAtalhosPage({super.key});

  @override
  State<EscolherAtalhosPage> createState() => _EscolherAtalhosPageState();
}

class _EscolherAtalhosPageState extends State<EscolherAtalhosPage> {
  late List<AtalhoPainel> _ordem;
  late Set<String> _marcados;

  @override
  void initState() {
    super.initState();
    _carregar(PreferenciasAtalhos.escolhidos.value ?? atalhosDoPapel());
  }

  void _carregar(List<String> ids) {
    final marcados = [for (final id in ids) ?atalhoPorId(id)].where((a) => a.visivel).toList();
    _marcados = {for (final a in marcados) a.id};
    // Os marcados primeiro, na ordem do painel; depois os outros.
    _ordem = [...marcados, ...catalogoAtalhos.where((a) => a.visivel && !_marcados.contains(a.id))];
  }

  void _salvar() {
    PreferenciasAtalhos.escolher([for (final a in _ordem) if (_marcados.contains(a.id)) a.id]);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Escolher atalhos'), actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          onPressed: () => setState(() => _carregar(atalhosDoPapel())),
          child: const Text('PADRÃO'),
        ),
      ]),
      body: Column(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('Marque os atalhos do painel e arraste pela alça da direita para mudar a ordem.',
              style: TextStyle(fontSize: 15)),
        ),
        Expanded(
          child: ReorderableListView(
            buildDefaultDragHandles: false,
            onReorder: (de, para) => setState(() {
              if (para > de) para--;
              _ordem.insert(para, _ordem.removeAt(de));
            }),
            children: [
              for (final (i, a) in _ordem.indexed)
                ListTile(
                  key: ValueKey(a.id),
                  leading: Checkbox(
                    value: _marcados.contains(a.id),
                    onChanged: (v) => setState(() => v == true ? _marcados.add(a.id) : _marcados.remove(a.id)),
                  ),
                  title: Row(children: [
                    CircleAvatar(
                        radius: 18, backgroundColor: a.cor.withValues(alpha: 0.12), child: Icon(a.icone, color: a.cor)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(a.texto)),
                  ]),
                  trailing: ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_handle)),
                  onTap: () => setState(() => _marcados.contains(a.id) ? _marcados.remove(a.id) : _marcados.add(a.id)),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.check),
                label: Text('Salvar (${_marcados.length} atalhos)'),
                onPressed: _salvar,
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Ajustes da tela: letra grande e modo sol forte (valem só neste aparelho).
Future<void> mostrarAjustesTela(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => ListenableBuilder(
        listenable: Listenable.merge(
            [PreferenciasTela.letraGrande, PreferenciasTela.solForte, PreferenciasTela.inicioSimples, PreferenciasTela.escura, PreferenciasTela.peaoNoCurral]),
        builder: (c, _) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Tela do app', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.format_size, size: 30),
              title: const Text('Letra grande'),
              subtitle: const Text('Textos e botões maiores, para ler melhor ou usar com luva.'),
              value: PreferenciasTela.letraGrande.value,
              onChanged: PreferenciasTela.mudarLetraGrande,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.wb_sunny, size: 30, color: Color(0xFFF9A825)),
              title: const Text('Modo sol forte'),
              subtitle: const Text('Fundo branco, letra preta e em negrito, para ler no curral ao meio-dia.'),
              value: PreferenciasTela.solForte.value,
              onChanged: PreferenciasTela.mudarSolForte,
            ),
            SwitchListTile(
              key: const Key('ajuste-tela-escura'),
              secondary: const Icon(Icons.dark_mode_outlined, size: 30, color: Color(0xFF283593)),
              title: const Text('Tela escura'),
              subtitle: const Text('Cores escuras para usar à noite sem ofuscar. Fotos e mapa ficam normais.'),
              value: PreferenciasTela.escura.value,
              onChanged: PreferenciasTela.mudarEscura,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.grid_view_rounded, size: 30, color: Color(0xFF2E7D32)),
              title: const Text('Início simples'),
              subtitle: const Text('Só 6 botões grandes no início: Pesar, Vacinar, Nasceu, Morreu, Vendeu e Chuva.'),
              value: PreferenciasTela.inicioSimples.value,
              onChanged: PreferenciasTela.mudarInicioSimples,
            ),
            if (Db.ehPeao)
              SwitchListTile(
                secondary: const Icon(Icons.contactless_outlined, size: 30, color: Cores.olivaEscuro),
                title: const Text('Abrir no Modo Curral'),
                subtitle: const Text('O app abre direto nos botões do curral, com as tarefas do dia no alto.'),
                value: PreferenciasTela.peaoNoCurral.value,
                onChanged: PreferenciasTela.mudarPeaoNoCurral,
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Text('Vale só neste aparelho.', style: TextStyle(color: Colors.black54)),
            ),
          ]),
        ),
      ),
    );

/// Abre a tela de lançamento e, se algo foi salvo nela, mostra por alguns
/// segundos "Salvo em ... · DESFAZER".
Future<void> lancarComDesfazer(BuildContext context, String nome, Widget tela) async {
  final mensageiro = ScaffoldMessenger.maybeOf(context);
  // Aviso do lançamento anterior não fica por cima da tela nova.
  mensageiro?.hideCurrentSnackBar();
  final foto = FotoLancamento.comecar();
  try {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => tela));
  } finally {
    final n = foto.terminar();
    if (n > 0 && mensageiro != null) {
      mensageiro
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('Salvo em $nome.'),
          persist: false, // com botão, o padrão é ficar até a pessoa fechar
          duration: const Duration(seconds: 4),
          showCloseIcon: true,
          action: SnackBarAction(
            label: 'DESFAZER',
            onPressed: () async {
              await foto.desfazer();
              mensageiro.showSnackBar(SnackBar(content: Text('$nome desfeito.')));
            },
          ),
        ));
    }
  }
}

/// Pedido de abrir uma tela pela voz: "abrir vacinação", "mostrar a vaca 48".
/// Devolve a seção do menu ou o brinco do animal (os dois null se não é pedido).
({int? secao, String? brinco})? pedidoDeAbrir(String frase) {
  final k = semAcento(frase.trim()).replaceAll(RegExp(r'[.,;!?]'), ' ').replaceAll(RegExp(r'\s+'), ' ');
  final m = RegExp(r'^(abrir|abre|abra|mostrar|mostra|mostre|ir para|ir pra|vai para|vai pra|va para|va pra|ver|veja)\s+(.+)$')
      .firstMatch(k);
  if (m == null) return null;
  var resto = m.group(2)!.trim();
  final animal = RegExp(r'^(o |a )?(vaca|boi|animal|brinco|novilha|novilho|bezerro|bezerra|touro|garrote)( numero)? (\w+)$')
      .firstMatch(resto);
  if (animal != null) return (secao: null, brinco: animal.group(4));
  resto = resto.replaceFirst(RegExp(r'^(o |a |os |as )?(tela )?(de |do |da |dos |das )?'), '');
  final achou = buscarNoMenu(resto).where(podeVer);
  return achou.isEmpty ? null : (secao: achou.first, brinco: null);
}

/// Faz o pedido de abrir: vai para a seção ou abre a ficha do animal.
/// Devolve false se não achou o animal.
Future<bool> abrirPedido(BuildContext context, ({int? secao, String? brinco}) p) async {
  if (p.secao != null) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    Nav.ir(p.secao!);
    return true;
  }
  final lista = await Db.animais(busca: p.brinco!);
  final a = lista.where((a) => txt(a['brinco']) == p.brinco).firstOrNull;
  if (a == null || !context.mounted) return false;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => FichaAnimalPage(a['id'] as int)));
  return true;
}
