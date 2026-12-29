import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/passagem_servico.dart';
import '../util/util.dart';
import '../widgets/formulario.dart';
import '../widgets/microfone.dart';
import 'epi.dart' show pessoasDaFazenda;

/// Resumo do que está em andamento, para quem fica no lugar do vaqueiro.
class PassagemServicoPage extends StatefulWidget {
  const PassagemServicoPage({super.key});

  @override
  State<PassagemServicoPage> createState() => _PassagemServicoPageState();
}

class _PassagemServicoPageState extends State<PassagemServicoPage> {
  final de = TextEditingController(), para = TextEditingController(), recado = TextEditingController();
  final fora = <String>{};

  @override
  void dispose() {
    de.dispose();
    para.dispose();
    recado.dispose();
    super.dispose();
  }

  String get _texto => textoPassagem(hojeIso(), de: de.text.trim(), para: para.text.trim(), recado: recado.text.trim(), fora: fora);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Passagem de serviço'), actions: [
          IconButton(
              tooltip: 'Copiar',
              icon: const Icon(Icons.copy),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _texto));
                if (context.mounted) avisar(context, 'Copiado.');
              }),
        ]),
        body: AoMudar<int>(
          carregar: () async => 0,
          builder: (context, _) {
            final partes = partesPassagem(hojeIso()), pessoas = pessoasDaFazenda();
            return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
              const Text('Alguém vai de férias? Este é o resumo do que está em andamento, para quem fica.', style: TextStyle(fontSize: 16)),
              gap,
              campoComLista(de, 'Quem sai', pessoas, ajuda: 'Escreva ou toque na seta'),
              gap,
              campoComLista(para, 'Quem fica', pessoas, ajuda: 'Escreva ou toque na seta'),
              gap,
              TextField(
                  controller: recado,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: 'Recado (chave, manha do trator, vizinho…)', suffixIcon: BotaoMicrofone(recado))),
              gap,
              botaoCor(Icons.send, 'Mandar pelo WhatsApp', const Color(0xFF25A244),
                  () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_texto)}'), mode: LaunchMode.externalApplication)),
              if (partes.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Nada em andamento no Eito agora.')),
              for (final (titulo, l) in partes)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 4, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(titulo, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                        Switch(value: !fora.contains(titulo), onChanged: (v) => setState(() => v ? fora.remove(titulo) : fora.add(titulo))),
                      ]),
                      if (!fora.contains(titulo)) for (final x in l) Padding(padding: const EdgeInsets.only(right: 10, bottom: 2), child: Text('• $x')),
                    ]),
                  ),
                ),
              nota('Desligue o que não precisa ir na mensagem.'),
            ]);
          },
        ),
      );
}
