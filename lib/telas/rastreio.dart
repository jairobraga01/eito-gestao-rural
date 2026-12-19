import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/db.dart';
import '../dados/rastreio.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';

/// Ficha pública (QR code) de um animal: publicar, mandar o link e imprimir a etiqueta.
class RastreioAnimalPage extends StatefulWidget {
  const RastreioAnimalPage({super.key, required this.animalId});
  final int animalId;

  @override
  State<RastreioAnimalPage> createState() => _RastreioAnimalPageState();
}

class _RastreioAnimalPageState extends State<RastreioAnimalPage> {
  bool ocupado = false;

  Future<void> _publicar() async {
    setState(() => ocupado = true);
    try {
      await publicarRastreio(widget.animalId);
      if (mounted) avisar(context, 'Ficha pública atualizada.');
    } catch (e) {
      if (mounted) avisar(context, 'Não deu para publicar: $e');
    }
    if (mounted) setState(() => ocupado = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rastreio por QR code')),
      body: AoMudar<Reg?>(
        carregar: () async => Db.registro('animais', widget.animalId),
        builder: (context, a) {
          if (a == null) return const Vazio('Animal não encontrado.');
          final codigo = txt(a['rastreio']);
          final link = codigo.length >= 20 ? linkRastreio(codigo) : null;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text(rotulo(a), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text(
              'A ficha pública mostra a origem, o nascimento, as pesagens, as vacinas e os remédios (com carência) e as GTAs '
              'deste animal. Quem ler o QR code ou abrir o link vê o histórico sem precisar de login. '
              'Não aparecem valores em dinheiro nem os seus dados pessoais.',
              style: TextStyle(fontSize: 16, height: 1.35),
            ),
            gap,
            if (link == null)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
                onPressed: ocupado ? null : _publicar,
                icon: const Icon(Icons.qr_code_2),
                label: const Text('CRIAR A FICHA PÚBLICA'),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: SelectableText(link, style: const TextStyle(fontSize: 15)),
              ),
              gap,
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: ocupado ? null : _publicar,
                  icon: const Icon(Icons.sync),
                  label: const Text('Atualizar a ficha'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: link));
                    if (context.mounted) avisar(context, 'Link copiado.');
                  },
                  icon: const Icon(Icons.copy),
                  label: const Text('Copiar link'),
                ),
                OutlinedButton.icon(
                  onPressed: () => launchUrl(
                      Uri.parse('https://wa.me/?text=${Uri.encodeComponent('Histórico do animal ${a['brinco']}: $link')}'),
                      mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('WhatsApp'),
                ),
                OutlinedButton.icon(
                  onPressed: () => launchUrl(Uri.parse(link), webOnlyWindowName: '_blank'),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Ver a ficha'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    if (!imprimirHtml(htmlEtiquetas([(a, codigo)]))) {
                      avisar(context, 'A impressão só funciona no navegador.');
                    }
                  },
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Imprimir etiqueta'),
                ),
              ]),
              const SizedBox(height: 24),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Cores.alerta),
                onPressed: () async {
                  if (await confirmar(context, 'Tirar do ar?', 'O link e o QR code param de funcionar.', ok: 'Tirar do ar')) {
                    await removerRastreio(widget.animalId);
                  }
                },
                icon: const Icon(Icons.link_off),
                label: const Text('Tirar a ficha do ar'),
              ),
            ],
          ]);
        },
      ),
    );
  }
}

/// Etiquetas com QR code para vários animais de uma vez (publica ou atualiza as fichas).
Future<void> imprimirEtiquetasRastreio(BuildContext context) async {
  final animais = await pickAnimais(context, titulo: 'Animais para etiquetar');
  if (animais == null || animais.isEmpty || !context.mounted) return;
  final itens = <(Reg, String)>[];
  for (final a in animais) {
    final c = await publicarRastreio(a['id'] as int);
    itens.add((Db.registro('animais', a['id']) ?? a, c));
  }
  if (!context.mounted) return;
  if (!imprimirHtml(htmlEtiquetas(itens))) {
    avisar(context, 'A impressão só funciona no navegador.');
  } else {
    avisar(context, '${itens.length} fichas públicas atualizadas.');
  }
}
