import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/vendas_extras.dart';
import '../util/planilha_escrita.dart';
import 'planilhas_iatf.dart' show baixarTabela;

/// Baixa a planilha (Excel) com as entradas e saídas de um ano.
Future<void> exportarEntradasSaidas(BuildContext context) async {
  final atual = DateTime.now().year;
  final ano = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const ListTile(title: Text('Planilha de entradas e saídas', style: TextStyle(fontWeight: FontWeight.w700))),
        for (final a in [atual, atual - 1, atual - 2])
          ListTile(
            key: Key('exportar-ano-$a'),
            leading: const Icon(Icons.table_view_outlined),
            title: Text('$a'),
            onTap: () => Navigator.pop(c, a),
          ),
      ]),
    ),
  );
  if (ano == null || !context.mounted) return;
  final linhas = linhasEntradasSaidas(await Db.entradas(), await Db.saidas(), ano);
  if (!context.mounted) return;
  final fazenda = '${Db.registro('propriedades', Db.pid)?['nome'] ?? ''}';
  baixarTabela(
    context,
    TabelaPlanilha(
      aba: 'Entradas e saídas $ano',
      titulo: 'Entradas e saídas de animais · $ano${fazenda.isEmpty ? '' : ' · $fazenda'}',
      cabecalho: cabecalhoEntradasSaidas,
      linhas: linhas,
      larguras: const [11, 10, 14, 9, 14, 13, 28, 14, 18, 30],
    ),
    'entradas-e-saidas-$ano',
    FormatoPlanilha.xlsx,
  );
}
