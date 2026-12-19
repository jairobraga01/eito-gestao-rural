import 'package:material_ui/material_ui.dart';

import '../dados/assistente.dart';
import '../dispositivos/voz_stub.dart' if (dart.library.js_interop) '../dispositivos/voz_web.dart';
import '../tema.dart';
import '../util/util.dart';
import 'animais.dart' show FichaAnimalPage;

/// "Pergunte ao Eito": perguntas por texto ou voz, respondidas com os dados
/// do aparelho (funciona sem internet; a voz depende do navegador).
class AssistentePage extends StatefulWidget {
  const AssistentePage({super.key});

  @override
  State<AssistentePage> createState() => _AssistentePageState();
}

class _AssistentePageState extends State<AssistentePage> {
  final pergunta = TextEditingController();
  final rolagem = ScrollController();
  final conversa = <(String, Resposta)>[];
  bool ouvindo = false;
  String? erro;

  @override
  void dispose() {
    pergunta.dispose();
    rolagem.dispose();
    super.dispose();
  }

  void _perguntar([String? texto]) {
    final q = (texto ?? pergunta.text).trim();
    if (q.isEmpty) return;
    setState(() {
      conversa.add((q, responder(q, hojeIso())));
      pergunta.clear();
      erro = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (rolagem.hasClients) {
        rolagem.animateTo(rolagem.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _ouvir() async {
    setState(() {
      ouvindo = true;
      erro = null;
    });
    final (texto, falha) = await ouvirFrase();
    if (!mounted) return;
    setState(() => ouvindo = false);
    if (texto == null) {
      setState(() => erro = falha);
      return;
    }
    _perguntar(texto);
  }

  Widget _bolha(String texto, {required bool minha}) => Align(
        alignment: minha ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: const BoxConstraints(maxWidth: 560),
          decoration: BoxDecoration(
            color: minha ? Cores.azul : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: minha ? null : Border.all(color: Colors.black12),
          ),
          child: Text(texto,
              style: TextStyle(fontSize: 16, color: minha ? Colors.white : Cores.tinta, fontWeight: minha ? FontWeight.w600 : null)),
        ),
      );

  Widget _resposta(Resposta r) {
    final comAnimais = !r.ficha && r.animais.isNotEmpty && r.animais.length == r.detalhes.length;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: const BoxConstraints(maxWidth: 560),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.black12),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Text(r.texto, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          if (comAnimais)
            for (final (i, a) in r.animais.take(50).indexed)
              ListTile(
                dense: true,
                title: Text(r.detalhes[i]),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FichaAnimalPage(a['id'] as int))),
              )
          else ...[
            for (final d in r.detalhes.take(50))
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
                child: exemplosPergunta.contains(d)
                    ? ActionChip(label: Text(d), onPressed: () => _perguntar(d))
                    : Text('• $d', style: const TextStyle(fontSize: 15)),
              ),
            if (r.ficha && r.animais.isNotEmpty)
              TextButton(
                onPressed: () =>
                    Navigator.push(context, MaterialPageRoute(builder: (_) => FichaAnimalPage(r.animais.first['id'] as int))),
                child: const Text('Abrir a ficha'),
              ),
          ],
          if ((comAnimais ? r.animais.length : r.detalhes.length) > 50)
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Text('Mostrando os 50 primeiros.', style: TextStyle(color: Colors.black54)),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pergunte ao Eito')),
      body: Column(children: [
        Expanded(
          child: ListView(controller: rolagem, padding: const EdgeInsets.all(16), children: [
            if (conversa.isEmpty) ...[
              const Text('Pergunte sobre a sua fazenda',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('A resposta sai dos seus lançamentos, aqui no aparelho, mesmo sem internet.',
                  style: TextStyle(fontSize: 16)),
              gap,
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in exemplosPergunta) ActionChip(label: Text(e), onPressed: () => _perguntar(e)),
              ]),
            ],
            for (final (q, r) in conversa) ...[
              _bolha(q, minha: true),
              _resposta(r),
            ],
          ]),
        ),
        if (erro != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(erro!, style: const TextStyle(color: Cores.alerta)),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: pergunta,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _perguntar(),
                  decoration: const InputDecoration(hintText: 'Ex.: quantas vacas estão vazias?'),
                ),
              ),
              const SizedBox(width: 8),
              if (vozDisponivel)
                IconButton.filled(
                  tooltip: 'Perguntar falando',
                  onPressed: ouvindo ? null : _ouvir,
                  icon: Icon(ouvindo ? Icons.hearing : Icons.mic),
                ),
              const SizedBox(width: 4),
              IconButton.filled(tooltip: 'Perguntar', onPressed: _perguntar, icon: const Icon(Icons.send)),
            ]),
          ),
        ),
      ]),
    );
  }
}
