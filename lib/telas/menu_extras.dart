import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../dados/agenda_sanitaria.dart' show agendaSanitariaDef;
import '../dados/agendas_extras.dart' show estoqueParaManejos;
import '../dados/calendario_fiscal.dart' show checklistPendente;
import '../dados/fiscal.dart' show TemaNorma, agendaFiscal;
import '../dados/contas_extras.dart' show vencimentos;
import '../dados/db.dart';
import '../dados/dia_a_dia.dart' show manutencaoAtrasada, manutencoes, segurosVencendo;
import '../dados/estoque.dart' show alertasEstoque, categoriasGeral, categoriasMedicamento;
import '../dispositivos/voz_stub.dart' if (dart.library.js_interop) '../dispositivos/voz_web.dart';
import '../util/util.dart';
import 'animais.dart' show AnimalFormPage;
import 'base.dart';
import 'chuva.dart' show lancarChuva;
import 'estoque.dart' show InsumoFormPage;
import 'financeiro.dart' show ContaFormPage;
import 'relatorios.dart' show aplicacoesProximas, diagnosticosAtrasados;

/// Número de pendências que aparece no cartão de cada grupo do menu.
class PendenciasMenu {
  PendenciasMenu._();
  static final selos = ValueNotifier<Map<String, int>>(const {});
  static DateTime? _ultima;

  /// Recalcula no máximo a cada 30 segundos (o menu abre muitas vezes).
  static Future<void> atualizar() async {
    final agora = DateTime.now();
    if (_ultima != null && agora.difference(_ultima!).inSeconds < 30) return;
    _ultima = agora;
    try {
      final hoje = hojeIso();
      final v = vencimentos(hoje);
      bool receita(Reg c) => c['tipo'] == 'Receita';
      final r = <String, int>{
        grupoDespesas: [...v.atrasadas, ...v.hoje].where((c) => !receita(c)).length,
        grupoReceitas: v.atrasadas.where(receita).length,
        'Insumos': alertasEstoque(hoje).length,
        'Rebanho': (await aplicacoesProximas(7)).length + (await diagnosticosAtrasados()).length,
        'Agenda Fiscal': _prazosEm15(hoje, TemaNorma.impostos) + (checklistPendente(hoje) == null ? 0 : 1),
        'Agenda Sanitária': _prazosEm15(hoje, TemaNorma.sanitario) +
            (checklistPendente(hoje, agenda: agendaSanitariaDef) == null ? 0 : 1) +
            estoqueParaManejos(hoje).length,
        grupoDiaADia: [for (final r in manutencoes(feitas: false)) if (manutencaoAtrasada(r, hoje)) r].length +
            (Db.ehCampo ? 0 : segurosVencendo(hoje).length),
      };
      selos.value = r;
    } catch (_) {}
  }

  /// O que cada número quer dizer, para o leitor de tela e a dica.
  static const explica = {
    grupoDespesas: 'despesas atrasadas ou vencendo hoje',
    grupoReceitas: 'receitas atrasadas para cobrar',
    'Insumos': 'avisos de estoque',
    'Rebanho': 'vacinas e remédios para aplicar em 7 dias e diagnósticos atrasados',
    'Agenda Fiscal': 'prazos fiscais em 15 dias e checklist do mês aberto',
    'Agenda Sanitária': 'prazos sanitários oficiais em 15 dias, checklist aberto e remédio faltando',
    grupoDiaADia: 'consertos atrasados e seguros vencendo em 30 dias',
  };

  static int _prazosEm15(String hoje, TemaNorma tema) => agendaFiscal(hoje: hoje, meses: 1, tema: tema)
      .where((p) => !p.recomendada && diasEntre(hoje, p.data) <= 15)
      .length;
}

/// Botão "+" no cartão do grupo: lança sem abrir a tela antes.
VoidCallback? lancarDoGrupo(BuildContext context, String titulo, VoidCallback fechar) {
  void abrir(Widget p) {
    fechar();
    Navigator.push(context, MaterialPageRoute(builder: (_) => p));
  }

  return switch (titulo) {
    'Rebanho' when podeLancar => () => abrir(const AnimalFormPage()),
    grupoDespesas => () => abrir(const ContaFormPage()),
    grupoReceitas => () => abrir(const ContaFormPage(receita: true)),
    'Clima' when podeLancar && podeVer(secChuva) => () {
        // O menu sai da tela: a janela da chuva abre pelo navegador, que continua.
        final nav = Navigator.of(context);
        fechar();
        lancarChuva(nav.context);
      },
    'Insumos' when podeLancar && podeVer(secCadastroInsumos) => () => abrir(const InsumoFormPage(categorias: categoriasGeral)),
    'Medicamentos' when podeLancar && podeVer(secCadastroMedicamentos) => () => abrir(const InsumoFormPage(categorias: categoriasMedicamento)),
    _ => null,
  };
}

/// O que cada "+" lança (dica do botão).
const dicaLancar = {
  'Rebanho': 'Cadastrar animal',
  'Clima': 'Lançar chuva',
  'Insumos': 'Cadastrar insumo',
  'Medicamentos': 'Cadastrar medicamento',
  grupoDespesas: 'Lançar pagamento',
  grupoReceitas: 'Lançar recebimento',
};

/// Ordem e grupos escondidos do menu, guardados no aparelho.
class OrdemMenu {
  OrdemMenu._();
  static const _chaveOrdem = 'menu_ordem', _chaveEscondidos = 'menu_escondidos';
  static final ordem = ValueNotifier<List<String>>(const []);
  static final escondidos = ValueNotifier<Set<String>>(const {});
  static bool _lido = false;

  /// Grupo que mudou de nome: a ordem guardada no aparelho continua valendo.
  static String nomeAtual(String t) => switch (t) { 'Despesas' => grupoDespesas, 'Receitas' => grupoReceitas, _ => t };

  static Future<void> ler() async {
    if (_lido) return;
    _lido = true;
    try {
      final p = await SharedPreferences.getInstance();
      ordem.value = [for (final t in p.getStringList(_chaveOrdem) ?? const <String>[]) nomeAtual(t)];
      escondidos.value = {for (final t in p.getStringList(_chaveEscondidos) ?? const <String>[]) nomeAtual(t)};
    } catch (_) {}
  }

  static Future<void> salvar(List<String> nova, Set<String> esconder) async {
    ordem.value = nova;
    escondidos.value = esconder;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_chaveOrdem, nova);
      await p.setStringList(_chaveEscondidos, esconder.toList());
    } catch (_) {}
  }
}

/// Grupos do menu na ordem escolhida; os novos (que não estão na ordem salva)
/// entram no lugar padrão. [comEscondidos]: mostra também os escondidos.
List<(String, IconData, List<int>)> gruposOrdenados({List<String>? ordem, Set<String>? escondidos, bool comEscondidos = false}) {
  final o = ordem ?? OrdemMenu.ordem.value;
  final e = escondidos ?? OrdemMenu.escondidos.value;
  int pos(String t) {
    final i = o.indexOf(t);
    return i >= 0 ? i : o.length + gruposMenu.indexWhere((g) => g.$1 == t);
  }

  final r = [...gruposMenu]..sort((a, b) {
      final c = pos(a.$1).compareTo(pos(b.$1));
      return c != 0 ? c : gruposMenu.indexOf(a).compareTo(gruposMenu.indexOf(b));
    });
  return comEscondidos ? r : r.where((g) => !e.contains(g.$1)).toList();
}

/// Tela para mudar a ordem dos grupos e esconder os que não usa.
class OrganizarMenuPage extends StatefulWidget {
  const OrganizarMenuPage({super.key});

  @override
  State<OrganizarMenuPage> createState() => _OrganizarMenuPageState();
}

class _OrganizarMenuPageState extends State<OrganizarMenuPage> {
  late final titulos = [for (final g in gruposOrdenados(comEscondidos: true)) g.$1];
  late final esconder = {...OrdemMenu.escondidos.value};

  void _salvar() => OrdemMenu.salvar([...titulos], {...esconder});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Organizar o menu'), actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          onPressed: () {
            setState(() {
              titulos
                ..clear()
                ..addAll([for (final g in gruposMenu) g.$1]);
              esconder.clear();
            });
            _salvar();
          },
          child: const Text('Voltar ao padrão'),
        ),
      ]),
      body: Column(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('Arraste pela alça para mudar a ordem. Desligue o que não usa: some do menu, mas a busca ainda acha.'),
        ),
        Expanded(
          child: ReorderableListView(
            buildDefaultDragHandles: false,
            onReorderItem: (de, para) {
              setState(() => titulos.insert(para, titulos.removeAt(de)));
              _salvar();
            },
            children: [
              for (final (i, t) in titulos.indexed)
                ListTile(
                  key: ValueKey(t),
                  leading: Icon(gruposMenu.firstWhere((g) => g.$1 == t).$2, color: corDoGrupo(t)),
                  title: Text(t, style: TextStyle(fontWeight: FontWeight.w700, color: esconder.contains(t) ? Colors.grey : corDoGrupo(t))),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Switch(
                      value: !esconder.contains(t),
                      onChanged: (v) {
                        setState(() => v ? esconder.remove(t) : esconder.add(t));
                        _salvar();
                      },
                    ),
                    ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_handle)),
                  ]),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Microfone da busca do menu: escreve o que a pessoa falou no campo.
Future<void> procurarPorVoz(BuildContext context) async {
  if (!vozDisponivel) {
    avisar(context, 'Este navegador não ouve voz. No iPhone, use o microfone do teclado.');
    return;
  }
  avisar(context, 'Pode falar: por exemplo "vacina" ou "despesas".');
  final (frase, erro) = await ouvirFrase();
  if (frase != null && frase.trim().isNotEmpty) {
    MenuLateral.busca.text = frase.trim();
  } else if (erro != null && context.mounted) {
    avisar(context, erro);
  }
}
