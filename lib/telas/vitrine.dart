import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/db.dart';
import '../dados/vitrine.dart';
import '../tema.dart';
import '../dados/plataforma.dart' show Plataforma;
import '../util/util.dart';

/// Vitrine de venda: página pública de um lote à venda, para mandar a compradores.
class VitrinePage extends StatefulWidget {
  const VitrinePage({super.key});

  @override
  State<VitrinePage> createState() => _VitrinePageState();
}

class _VitrinePageState extends State<VitrinePage> {
  List<Reg> animais = [];
  int? loteId;
  List<Reg> lotes = [];
  final titulo = TextEditingController(), arroba = TextEditingController(), cabeca = TextEditingController();
  final contato = TextEditingController(), obs = TextEditingController();
  String? link;
  bool ocupado = false;
  late Future<List<Map<String, dynamic>>> publicadas = minhasVitrines();

  @override
  void initState() {
    super.initState();
    Db.lotes(soAtivos: true).then((l) {
      if (mounted) setState(() => lotes = l);
    });
  }

  @override
  void dispose() {
    for (final c in [titulo, arroba, cabeca, contato, obs]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _tituloAuto;

  Future<void> _lote(int? id) async {
    final l = id == null ? <Reg>[] : await Db.animais(loteId: id, soAtivos: true);
    if (!mounted) return;
    setState(() {
      loteId = id;
      animais = l;
      // Troca o título automático enquanto o dono não o editou.
      if ((titulo.text.isEmpty || titulo.text == _tituloAuto) && id != null) {
        titulo.text = _tituloAuto = '${l.length} cabeças · ${txt(lotes.firstWhere((x) => x['id'] == id)['nome'])}';
      }
    });
  }

  Future<void> _publicar() async {
    if (animais.isEmpty) {
      avisar(context, 'Escolha o lote ou os animais.');
      return;
    }
    setState(() => ocupado = true);
    final c = await publicarVitrine(
      titulo: titulo.text.trim().isEmpty ? '${animais.length} cabeças à venda' : titulo.text.trim(),
      animais: animais,
      hoje: hojeIso(),
      precoArroba: lerNumero(arroba.text),
      precoCabeca: lerNumero(cabeca.text),
      contato: nulo(contato.text),
      obs: nulo(obs.text),
    );
    if (!mounted) return;
    setState(() {
      ocupado = false;
      link = linkVitrine(c);
      publicadas = minhasVitrines();
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = resumoVitrine(animais, hojeIso());
    return Scaffold(
      appBar: AppBar(title: const Text('Vitrine de venda')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Monte uma página do lote à venda — quantidade, categorias, raça, idade e peso médios, vacinas e se está fora '
            'da carência — e mande o link aos compradores. Não aparecem os brincos, a fazenda nem o seu nome; preço e contato '
            'só se você preencher.', style: TextStyle(fontSize: 15, height: 1.35)),
        gap,
        escolhaId('Lote', loteId, lotes, _lote, vazio: 'Escolher animais'),
        if (loteId == null)
          TextButton.icon(
            onPressed: () async {
              final l = await pickAnimais(context, titulo: 'Animais à venda');
              if (l != null) setState(() => animais = l);
            },
            icon: const Icon(Icons.checklist),
            label: Text(animais.isEmpty ? 'Escolher os animais' : '${animais.length} animais escolhidos'),
          ),
        if (animais.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text([
              '${r['cabecas']} cabeças',
              if (txt(r['raca']).isNotEmpty) txt(r['raca']),
              if (r['idade_media_meses'] != null) '${r['idade_media_meses']} meses em média',
              if (r['peso_medio'] != null) 'peso médio ${kg(r['peso_medio'] as num)}',
              if ((r['em_carencia'] as int) > 0) '${r['em_carencia']} em carência',
            ].join(' · '), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        gap,
        campoTexto(titulo, 'Título (ex.: 40 garrotes nelore desmamados)'),
        gap,
        Row(children: [
          Expanded(child: campoTexto(arroba, 'Preço da arroba (opcional)', numero: true, sufixo: 'R\$/@')),
          const SizedBox(width: 8),
          Expanded(child: campoTexto(cabeca, 'Ou por cabeça (opcional)', numero: true, sufixo: 'R\$')),
        ]),
        gap,
        campoTexto(contato, 'WhatsApp para contato (opcional, com DDD)'),
        gap,
        campoTexto(obs, 'Observação (opcional)', linhas: 2),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: ocupado ? null : _publicar,
          icon: const Icon(Icons.storefront_outlined),
          label: const Text('PUBLICAR A VITRINE'),
        ),
        if (link != null) ...[
          gap,
          SelectableText(link!),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent('${titulo.text}: ${link!}')}'),
                  mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.chat_outlined),
              label: const Text('Mandar no WhatsApp'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: link!));
                if (context.mounted) avisar(context, 'Link copiado.');
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copiar'),
            ),
          ]),
        ],
        const Secao('Vitrines publicadas'),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: publicadas,
          builder: (context, s) {
            final l = s.data ?? const [];
            if (l.isEmpty) return const Text('Nenhuma (precisa de internet para listar).', style: TextStyle(color: Colors.black54));
            return Column(children: [
              for (final v in l)
                ListTile(
                  dense: true,
                  title: Text(txt(v['titulo'])),
                  subtitle: Text('${v['cabecas']} cabeças'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () => launchUrl(Uri.parse(linkVitrine(txt(v['codigo']))), webOnlyWindowName: '_blank'),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Cores.alerta),
                      tooltip: 'Tirar do ar',
                      onPressed: () async {
                        if (!await confirmar(context, 'Tirar a vitrine do ar?',
                            'O link já enviado aos compradores deixa de abrir. Para voltar, é preciso publicar de novo, com outro link.',
                            ok: 'Tirar do ar')) {
                          return;
                        }
                        final foi = await Plataforma.semTravar(tirarVitrine(txt(v['codigo'])));
                        if (!mounted || !context.mounted) return;
                        if (!foi) avisar(context, 'Sem sinal agora: a vitrine sai do ar quando a internet voltar.');
                        setState(() => publicadas = minhasVitrines());
                      },
                    ),
                  ]),
                ),
            ]);
          },
        ),
      ]),
    );
  }
}
