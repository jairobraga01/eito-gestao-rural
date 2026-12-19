import 'package:material_ui/material_ui.dart';

import '../dados/dossie_origem.dart';
import '../dados/financeiro.dart' show dadosLcdpr;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';

/// Dossiê de origem do gado (frigorífico, exportação, EUDR).
class DossieOrigemPage extends StatelessWidget {
  const DossieOrigemPage({super.key});

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    return Scaffold(
      appBar: AppBar(title: const Text('Dossiê de origem')),
      body: AoMudar<DossieOrigem>(
        carregar: () async => dossieOrigem(hoje),
        builder: (context, d) => ListView(padding: const EdgeInsets.all(16), children: [
          const Text(
            'Frigoríficos que exportam (e a lei europeia contra o desmatamento, a EUDR) pedem a origem do gado: a sua fazenda '
            '(CAR e localização) e as fazendas de onde vieram os animais nos últimos anos, com a GTA. O Eito junta tudo numa '
            'página para salvar em PDF e mandar ao comprador.',
            style: TextStyle(fontSize: 15, height: 1.35),
          ),
          gap,
          Row(children: [
            Expanded(child: Kpi('Compras (24 meses)', '${d.compras.length}')),
            Expanded(child: Kpi('Vendas (24 meses)', '${d.vendas.length}')),
          ]),
          if (d.pendencias.isNotEmpty) ...[
            const Secao('Falta completar'),
            for (final p in d.pendencias)
              ListTile(dense: true, leading: const Icon(Icons.warning_amber, color: Cores.alerta), title: Text(p)),
            const Text('O CAR e o município da origem ficam na compra (Compras › editar).', style: TextStyle(color: Colors.black54)),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: () {
              final l = dadosLcdpr();
              if (!imprimirHtml(htmlDossieOrigem(hoje, produtor: txt(l['nome']), cpf: txt(l['cpf'])))) {
                avisar(context, 'A impressão só funciona no navegador.');
              }
            },
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('GERAR O DOSSIÊ (PDF OU IMPRIMIR)'),
          ),
        ]),
      ),
    );
  }
}
