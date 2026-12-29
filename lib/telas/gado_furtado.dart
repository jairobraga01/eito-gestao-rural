import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/db.dart';
import '../dados/dia_a_dia.dart' show apagarDoDiario, nomePiquete, salvarNoDiario;
import '../dados/financeiro.dart' show dadosLcdpr;
import '../dados/gado_furtado.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/formulario.dart';

int _id(Reg r) => (r['id'] as num).toInt();

class GadoFurtadoPage extends StatelessWidget {
  const GadoFurtadoPage({super.key});

  Future<void> _imprimir(BuildContext context, Reg r) async {
    final fotos = <int, String>{};
    for (final a in animaisDoFurto(r)) {
      final f = await Db.foto(_id(a));
      if (f != null) fotos[_id(a)] = f;
    }
    final eu = Db.ehCampo ? const <String, Object?>{} : dadosLcdpr();
    if (!context.mounted) return;
    if (!imprimirHtml(htmlFurto(r, dono: txt(eu['nome']), cpf: txt(eu['cpf']), fotos: fotos))) avisar(context, 'A impressão só funciona no navegador. Mande pelo WhatsApp.');
  }

  Future<void> _baixar(BuildContext context, Reg r) async {
    final n = animaisDoFurto(r).where((a) => a['status'] == 'Ativo').length;
    if (n == 0) return avisar(context, 'Estes animais já saíram do rebanho.');
    if (!await confirmar(context, 'Tirar $n do rebanho?', 'Saem como "Desaparecido" hoje. Se aparecerem, apague a saída e eles voltam.', ok: 'Tirar')) return;
    await baixarFurtados(r, hojeIso());
    if (context.mounted) avisar(context, 'Baixa feita.');
  }

  @override
  Widget build(BuildContext context) => FolhaCaderno(
        titulo: 'Gado furtado',
        cor: Cores.alerta,
        icone: Icons.gpp_maybe_outlined,
        vazio: 'Sumiu gado? Marque quais e desde quando.\nO Eito monta a relação para a polícia, com brinco, marca, peso, último pasto e foto.',
        botao: 'Lançar furto',
        onBotao: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FurtoFormPage())),
        itens: (context) {
          final l = furtos(), pode = Db.podeGravar('diario');
          return [
            for (final r in l)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Expanded(
                          child: Text('${animaisDoFurto(r).length} cabeça${animaisDoFurto(r).length == 1 ? '' : 's'} · ${br(r['data'])}',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                      if (pode) IconButton(tooltip: 'Mudar', icon: const Icon(Icons.edit), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FurtoFormPage(furto: r)))),
                      if (pode)
                        IconButton(
                            tooltip: 'Apagar',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              if (await confirmar(context, 'Apagar este registro?', 'Não mexe na saída do rebanho, se já foi feita.', ok: 'Apagar', lixeira: true)) await apagarDoDiario(r);
                            }),
                    ]),
                    Text(animaisDoFurto(r).map((a) => txt(a['brinco'])).join(', ')),
                    if (nomePiquete(r['piquete_id']).isNotEmpty) Text('Último pasto: ${nomePiquete(r['piquete_id'])}'),
                    Text(txt(r['bo']).isEmpty ? 'Falta o número do boletim de ocorrência' : 'Boletim: ${r['bo']}',
                        style: TextStyle(color: txt(r['bo']).isEmpty ? Cores.alerta : null, fontWeight: FontWeight.w600)),
                    gap,
                    botaoCor(Icons.print_outlined, 'Relação para a polícia', const Color(0xFF1565C0), () => _imprimir(context, r)),
                    const SizedBox(height: 8),
                    botaoCor(Icons.send, 'Avisar no WhatsApp', const Color(0xFF25A244),
                        () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(textoFurto(r))}'), mode: LaunchMode.externalApplication)),
                    if (!jaBaixado(r) && Db.podeGravar('saidas')) ...[
                      const SizedBox(height: 8),
                      botaoCor(Icons.outbox_outlined, 'Tirar do rebanho', const Color(0xFF6D4C41), () => _baixar(context, r)),
                    ],
                    if (jaBaixado(r)) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Já saíram do rebanho.')),
                  ]),
                ),
              ),
            if (l.isNotEmpty) nota('Faça o boletim de ocorrência na polícia o quanto antes. Pergunte também ao órgão de defesa agropecuária do seu estado como informar a baixa.'),
          ];
        },
      );
}

class FurtoFormPage extends StatefulWidget {
  const FurtoFormPage({super.key, this.furto});
  final Reg? furto;

  @override
  State<FurtoFormPage> createState() => _FurtoFormPageState();
}

class _FurtoFormPageState extends State<FurtoFormPage> {
  late final r = widget.furto;
  late List<Reg> animais = r == null ? [] : animaisDoFurto(r!);
  late String data = txt(r?['data']).isEmpty ? hojeIso() : txt(r!['data']);
  late String? visto = nulo(txt(r?['visto_em']));
  late int? pasto = (r?['piquete_id'] as num?)?.toInt();
  late final como = TextEditingController(text: txt(r?['como']));
  late final bo = TextEditingController(text: txt(r?['bo']));
  List<Reg> pastos = [];

  @override
  void initState() {
    super.initState();
    Db.piquetes().then((l) => mounted ? setState(() => pastos = l) : null);
  }

  @override
  void dispose() {
    como.dispose();
    bo.dispose();
    super.dispose();
  }

  Future<void> _escolher() async {
    final l = await pickAnimais(context, titulo: 'Quais sumiram', iniciais: [for (final a in animais) _id(a)]);
    if (l == null || !mounted) return;
    final onde = {for (final a in l) (a['piquete_id'] as num?)?.toInt()};
    setState(() {
      animais = l;
      if (pasto == null && onde.length == 1) pasto = onde.single;
    });
  }

  Future<void> _salvar() async {
    if (animais.isEmpty) return avisar(context, 'Marque quais animais sumiram.');
    if (visto != null && visto!.compareTo(data) > 0) return avisar(context, 'O dia em que foram vistos é antes do dia em que deu falta.');
    await salvarNoDiario('furto', {
      'data': data,
      'visto_em': visto,
      'piquete_id': pasto,
      'animais': [for (final a in animais) a['id']],
      'como': nulo(como.text),
      'bo': nulo(bo.text),
    }, id: r == null ? null : _id(r!));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AvisoSairSemSalvar(
        child: Scaffold(
          appBar: AppBar(title: Text(r == null ? 'Lançar furto' : 'Mudar o registro')),
          bottomNavigationBar: BotaoSalvar(onPressed: _salvar),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (jaBaixado(r ?? const {}))
              Text('${animais.length} já saíram do rebanho: ${animais.map((a) => txt(a['brinco'])).join(', ')}')
            else ...[
              botaoCor(Icons.checklist, animais.isEmpty ? 'Marcar os que sumiram' : 'Marcados: ${animais.length} (mudar)', Cores.alerta, _escolher),
              if (animais.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(animais.map((a) => txt(a['brinco'])).join(', '))),
            ],
            gap,
            DateField(label: 'Dia em que deu falta *', value: data, obrigatorio: true, permitirFuturo: false, onChanged: (v) => setState(() => data = v ?? data)),
            gap,
            DateField(label: 'Vistos pela última vez', value: visto, permitirFuturo: false, onChanged: (v) => setState(() => visto = v)),
            gap,
            escolhaId('Último pasto', pasto, pastos, (v) => setState(() => pasto = v), vazio: 'Não sei'),
            gap,
            campoTexto(como, 'Como foi (cerca cortada, marca de caminhão…)', linhas: 3),
            gap,
            campoTexto(bo, 'Número do boletim de ocorrência'),
          ]),
        ),
      );
}
