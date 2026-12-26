import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/contas_extras.dart' show telefoneDe;
import '../dados/cotacao_compra.dart' show telefoneWhats;
import '../dados/db.dart';
import '../dados/funcionarios.dart';
import '../dados/tarefa_mensagem.dart';
import '../dados/tarefas.dart';
import '../util/util.dart';
import '../widgets/microfone.dart';

/// A pessoa escreve ou fala "João, vacinar o lote 3 amanhã"; o Eito cria a
/// tarefa e deixa a mensagem pronta no WhatsApp de quem faz.
class TarefaMensagemPage extends StatefulWidget {
  const TarefaMensagemPage({super.key, this.equipe});

  /// uid → nome de quem tem acesso ao app.
  final Future<Map<String, String>>? equipe;

  @override
  State<TarefaMensagemPage> createState() => _TarefaMensagemPageState();
}

class _TarefaMensagemPageState extends State<TarefaMensagemPage> {
  final texto = TextEditingController();
  Map<String, String> equipe = {};
  late final List<Reg> pessoal = pessoasDaFazenda(soAtivos: true);
  bool salvando = false;

  /// Trocados à mão; valem até o texto mudar.
  String? quemEscolhido, prazoEscolhido;
  bool trocouQuem = false, trocouPrazo = false;

  @override
  void initState() {
    super.initState();
    texto.addListener(_mudou);
    widget.equipe?.then((e) {
      if (mounted) setState(() => equipe = e);
    });
  }

  String _antes = '';
  void _mudou() {
    if (texto.text == _antes) return;
    _antes = texto.text;
    setState(() => trocouQuem = trocouPrazo = false);
  }

  @override
  void dispose() {
    texto.dispose();
    super.dispose();
  }

  List<String> get nomes => {
        for (final n in equipe.values) if (n.trim().isNotEmpty) n.trim(),
        for (final f in pessoal) if (txt(f['nome']).trim().isNotEmpty) txt(f['nome']).trim(),
      }.toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  Future<void> _criar(TarefaLida t, String? quem, String? prazo, {required bool mandar}) async {
    setState(() => salvando = true);
    // Abre o WhatsApp antes de gravar: o celular só deixa logo depois do toque.
    if (mandar) {
      final f = pessoal.where((f) => txt(f['nome']).trim() == quem).firstOrNull;
      final fone = telefoneWhats(txt(f?['telefone'])) ?? (quem == null ? null : telefoneDe(quem));
      final m = textoDaTarefa(t.titulo, quem: quem, prazo: prazo, fazenda: txt(Db.registro('propriedades', Db.pid)?['nome']));
      launchUrl(Uri.parse('https://wa.me/${fone ?? ''}?text=${Uri.encodeComponent(m)}'), mode: LaunchMode.externalApplication)
          .ignore();
    }
    await salvarTarefa({
      'titulo': t.titulo,
      'prazo': prazo,
      // Quem não tem acesso ao app fica só com o nome.
      'responsavel': equipe.entries.where((e) => e.value.trim() == quem).firstOrNull?.key,
      'responsavel_nome': quem,
    });
    if (!mounted) return;
    avisar(context, 'Tarefa criada${quem == null ? '' : ' para $quem'}.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = lerTarefa(texto.text, nomes, hojeIso());
    final quem = trocouQuem ? quemEscolhido : t?.quem;
    final prazo = trocouPrazo ? prazoEscolhido : t?.prazo;
    return Scaffold(
      appBar: AppBar(title: const Text('Tarefa por mensagem')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Escreva ou fale como no WhatsApp: quem faz, o que fazer e até quando.'),
        gap,
        TextField(
          key: const Key('tarefa-mensagem'),
          controller: texto,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: 'Mensagem',
            hintText: 'João, vacinar o lote 3 amanhã',
            suffixIcon: BotaoMicrofone(texto),
          ),
        ),
        if (t != null) ...[
          const Secao('A tarefa fica assim'),
          Text(t.titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          gap,
          DropdownButtonFormField<String?>(
            key: ValueKey('quem|$quem|${nomes.length}'),
            initialValue: quem,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Quem faz'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Qualquer um da equipe')),
              for (final n in nomes) DropdownMenuItem<String?>(value: n, child: Text(n)),
            ],
            onChanged: (v) => setState(() {
              quemEscolhido = v;
              trocouQuem = true;
            }),
          ),
          gap,
          DateField(
              label: 'Prazo',
              value: prazo,
              onChanged: (v) => setState(() {
                    prazoEscolhido = v;
                    trocouPrazo = true;
                  })),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B8A4B), foregroundColor: Colors.white),
            icon: const Icon(Icons.send),
            label: const Text('Criar e mandar no WhatsApp'),
            onPressed: salvando ? null : () => _criar(t, quem, prazo, mandar: true),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1565C0), foregroundColor: Colors.white),
            icon: const Icon(Icons.add_task),
            label: const Text('Só criar a tarefa'),
            onPressed: salvando ? null : () => _criar(t, quem, prazo, mandar: false),
          ),
        ],
      ]),
    );
  }
}
