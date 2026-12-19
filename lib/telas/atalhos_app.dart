// Atalhos do ícone do app (segurar o dedo no ícone do Eito instalado) e a
// barra fixa de baixo, com o que mais se usa ao alcance do polegar.
import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import 'base.dart';
import 'fila_do_dia.dart';
import 'lancamento_voz.dart';

/// Atalhos do ícone, na ordem do web/manifest.json (parâmetro ?atalho= da abertura).
const atalhosDoIcone = ['curral', 'voz', 'pesagem', 'fila'];

/// O atalho pedido no endereço de abertura do app (null se não veio por um atalho).
String? atalhoDaUrl(Uri url) {
  final a = url.queryParameters['atalho'];
  return atalhosDoIcone.contains(a) ? a : null;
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
    case 'voz' when podeLancar:
      abrir(const LancamentoVozPage());
    case 'pesagem' when podeVer(secPesagem):
      Nav.ir(secPesagem);
    case 'fila' when podeVer(secTarefas):
      abrir(const FilaDoDiaPage());
  }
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
                fontSize: 12.5,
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
