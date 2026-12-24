// Aba Marketing do Painel do criador: folder, livretos, posts com legenda,
// mensagens prontas, roteiro de vídeo e plano de divulgação.
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/marketing.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/tela_escura.dart';

/// Endereço público do arquivo (para mandar a alguém).
String linkMarketing(String arquivo) => '$siteEito/marketing/$arquivo';

/// Endereço no próprio site aberto (funciona também fora do domínio principal).
String _local(String arquivo) => Uri.base.resolve('/marketing/$arquivo').toString();

Future<void> _abrir(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

Future<void> _whats(String texto) => _abrir('https://wa.me/?text=${Uri.encodeComponent(texto)}');

Future<void> _copiar(BuildContext context, String texto, String oQue) async {
  await Clipboard.setData(ClipboardData(text: texto));
  if (context.mounted) avisar(context, '$oQue copiado.');
}

class MarketingCriador extends StatelessWidget {
  const MarketingCriador({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        const Secao('Folder on-line'),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          child: ListTile(
            leading: const Icon(Icons.public, color: Cores.oliva),
            title: const Text('eitogestao.com.br/folder.html'),
            subtitle: const Text('Todas as funções do app numa página. É o link para mandar no WhatsApp.'),
            trailing: _Acoes(
              abrir: () => _abrir(linkFolder),
              copiar: () => _copiar(context, linkFolder, 'Link'),
              whats: () => _whats('Conheça o Eito, o caderno do rebanho no seu celular: $linkFolder'),
            ),
          ),
        ),
        const Secao('Para imprimir ou mandar'),
        for (final m in materiaisMarketing)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined, color: Cores.oliva),
              title: Text(m.nome),
              subtitle: Text(m.detalhe),
              trailing: _Acoes(
                abrir: () => _abrir(_local(m.arquivo)),
                copiar: () => _copiar(context, linkMarketing(m.arquivo), 'Link'),
                whats: () => _whats('${m.nome} do Eito: ${linkMarketing(m.arquivo)}'),
              ),
            ),
          ),
        const Secao('Posts para Instagram e WhatsApp'),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text('Imagens 1080x1080. Toque na imagem para abrir e salvar; a legenda vai pronta para colar.'),
        ),
        for (final p in postsMarketing) _Post(p),
        const Secao('Mensagens prontas'),
        for (final m in mensagensMarketing)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.para, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(m.texto),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton.icon(onPressed: () => _copiar(context, m.texto, 'Mensagem'), icon: const Icon(Icons.copy), label: const Text('Copiar')),
                  TextButton.icon(onPressed: () => _whats(m.texto), icon: const Icon(Icons.send), label: const Text('WhatsApp')),
                ]),
              ]),
            ),
          ),
        Secao('Roteiro de vídeo (40 s)',
            acao: IconButton(
              tooltip: 'Copiar roteiro',
              icon: const Icon(Icons.copy),
              onPressed: () => _copiar(
                  context,
                  [for (final r in roteiroVideo) '${r.tempo} · ${r.imagem} · "${r.fala}"', '', 'Versão de 15 s: "$roteiroCurto"'].join('\n'),
                  'Roteiro'),
            )),
        for (final r in roteiroVideo)
          ListTile(
            dense: true,
            leading: SizedBox(width: 48, child: Text(r.tempo, style: const TextStyle(fontWeight: FontWeight.w700))),
            title: Text('"${r.fala}"'),
            subtitle: Text(r.imagem),
          ),
        const ListTile(
          dense: true,
          leading: SizedBox(width: 48, child: Text('15 s', style: TextStyle(fontWeight: FontWeight.w700))),
          title: Text('"$roteiroCurto"'),
          subtitle: Text('Versão curta, para anúncio'),
        ),
        const Secao('Plano de 4 semanas'),
        for (final s in planoDivulgacao)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.semana, style: const TextStyle(fontWeight: FontWeight.w700)),
                for (final t in s.tarefas) Text('• $t'),
              ]),
            ),
          ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text('Quem assina com um código de indicação ganha 20% de desconto. Crie os códigos em Menu › Códigos de indicação '
              'e acompanhe os resultados na aba Indicações.'),
        ),
      ],
    );
  }
}

class _Acoes extends StatelessWidget {
  const _Acoes({required this.abrir, required this.copiar, required this.whats});
  final VoidCallback abrir, copiar, whats;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(tooltip: 'Abrir', icon: const Icon(Icons.open_in_new), onPressed: abrir),
      IconButton(tooltip: 'Copiar link', icon: const Icon(Icons.link), onPressed: copiar),
      IconButton(tooltip: 'Mandar no WhatsApp', icon: const Icon(Icons.send), onPressed: whats),
    ]);
  }
}

class _Post extends StatelessWidget {
  const _Post(this.p);
  final ({String arquivo, String titulo, String legenda}) p;

  @override
  Widget build(BuildContext context) {
    final arquivo = 'posts/${p.arquivo}';
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            onTap: () => _abrir(_local(arquivo)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SemEscurecer(child: Image.network(_local(arquivo),
                  width: 96,
                  height: 96,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox(width: 96, height: 96, child: Icon(Icons.image_outlined)))),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(p.legenda, maxLines: 3, overflow: TextOverflow.ellipsis),
              Wrap(spacing: 4, children: [
                TextButton.icon(
                    onPressed: () => _copiar(context, p.legenda, 'Legenda'), icon: const Icon(Icons.copy), label: const Text('Legenda')),
                TextButton.icon(
                    onPressed: () => _whats('${p.legenda}\n${linkMarketing(arquivo)}'),
                    icon: const Icon(Icons.send),
                    label: const Text('WhatsApp')),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
