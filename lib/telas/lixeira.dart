import 'package:material_ui/material_ui.dart';

import '../dados/lixeira.dart';
import '../util/util.dart';

/// Lixeira: o que foi apagado neste aparelho nos últimos 30 dias.
class LixeiraPage extends StatelessWidget {
  const LixeiraPage({super.key});

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => Lixeira.limparVencidos());
    return Scaffold(
      appBar: AppBar(title: const Text('Lixeira'), actions: [
        ValueListenableBuilder<List<ItemLixeira>>(
          valueListenable: Lixeira.itens,
          builder: (c, l, _) => l.isEmpty
              ? const SizedBox.shrink()
              : TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () async {
                    if (await confirmar(context, 'Esvaziar a lixeira?',
                        'O que está aqui não poderá mais voltar.')) {
                      Lixeira.esvaziar();
                    }
                  },
                  child: const Text('Esvaziar'),
                ),
        ),
      ]),
      body: ValueListenableBuilder<List<ItemLixeira>>(
        valueListenable: Lixeira.itens,
        builder: (context, l, _) {
          if (l.isEmpty) {
            return const Vazio(
                'A lixeira está vazia.\nO que você apagar neste celular fica aqui por ${Lixeira.dias} dias e pode voltar.',
                icone: Icons.delete_outline);
          }
          return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text('Apagou sem querer? Toque em "Voltar" e tudo volta como estava.',
                  style: TextStyle(fontSize: 15)),
            ),
            for (final i in l)
              ListTile(
                leading: const Icon(Icons.delete_outline, size: 30),
                title: Text(i.titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                subtitle: Text('Apagado em ${br(i.quando.substring(0, 10))} às ${i.quando.substring(11, 16)}'
                    '${i.registros.length > 1 ? ' · com mais ${i.registros.length - 1} registro(s) junto' : ''}'),
                trailing: FilledButton.tonalIcon(
                  icon: const Icon(Icons.restore),
                  label: const Text('Voltar'),
                  onPressed: () async {
                    final n = await Lixeira.restaurar(i);
                    if (context.mounted) avisar(context, n == 0 ? 'Nada para voltar.' : '${i.titulo} voltou.');
                  },
                ),
              ),
          ]);
        },
      ),
    );
  }
}
