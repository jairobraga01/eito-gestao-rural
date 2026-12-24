// Aba Agendas do Painel do criador: quem baixou a Agenda Fiscal ou a Agenda
// Sanitária do Pecuarista no site (web/calendario-fiscal.html e
// web/agenda-sanitaria.html), com o WhatsApp para chamar e oferecer o teste.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/db.dart';
import '../util/util.dart';

/// Mensagem pronta para chamar quem baixou a agenda.
String mensagemAgendaFiscal(Map<String, dynamic> d) {
  final nome = '${d['nome'] ?? ''}'.trim().split(' ').first;
  final sanitaria = d['agenda'] == 'sanitaria';
  return 'Olá, $nome! Aqui é do Eito Gestão Rural. Vi que você baixou a Agenda ${sanitaria ? 'Sanitária' : 'Fiscal'} do Pecuarista 2027. '
      '${sanitaria ? 'No app, a fila do dia mostra quais animais tomam cada vacina, a carência trava a venda e o celular avisa os prazos. ' : 'No app, os prazos avisam no celular, o checklist do mês fica marcado e o Funrural sai certo em cada venda. '}'
      'Quer testar 30 dias grátis? https://eitogestao.com.br/?cadastro=completa';
}

class AgendaFiscalCriador extends StatelessWidget {
  const AgendaFiscalCriador({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: Db.banco.collection('calendario_fiscal').orderBy('criado_em', descending: true).limit(500).snapshots(),
      builder: (context, s) {
        if (s.hasError) return Vazio('Sem acesso aos pedidos da agenda (${s.error}).', icone: Icons.lock_outline);
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final docs = s.data!.docs;
        final pendentes = docs.where((d) => d.data()['contatado'] != true).length;
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
          children: [
            Card(
              color: const Color(0xFFFFF8D6),
              child: ListTile(
                leading: const Icon(Icons.event_note, color: Color(0xFF002776), size: 32),
                title: Text('${docs.length} pedido(s) das agendas · $pendentes sem contato'),
                subtitle: const Text(
                  'Links: eitogestao.com.br/calendario-fiscal.html e /agenda-sanitaria.html\n'
                  'Ponha ?origem=instagram (ou outro) no fim do link para saber de onde veio.',
                ),
                isThreeLine: true,
                trailing: IconButton(
                  tooltip: 'Abrir a página',
                  icon: const Icon(Icons.open_in_new),
                  onPressed: () => launchUrl(Uri.base.resolve('/calendario-fiscal.html'), webOnlyWindowName: '_blank'),
                ),
              ),
            ),
            if (docs.isEmpty) const Vazio('Ninguém pediu as agendas ainda.', icone: Icons.event_note),
            for (final d in docs) _Item(d),
          ],
        );
      },
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.doc);
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;

  @override
  Widget build(BuildContext context) {
    final d = doc.data();
    final quando = d['criado_em'] is Timestamp ? dataHoraBr((d['criado_em'] as Timestamp).toDate()) : '';
    final contatado = d['contatado'] == true;
    final fone = '${d['whatsapp'] ?? ''}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${d['nome'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      Text(
                        [
                          d['agenda'] == 'sanitaria' ? 'Sanitária' : 'Fiscal',
                          '${d['cidade'] ?? ''}',
                          '${d['cabecas'] ?? ''}',
                          if ('${d['origem'] ?? ''}'.isNotEmpty) 'veio de ${d['origem']}',
                        ].where((t) => t.isNotEmpty).join(' · '),
                      ),
                      Text(quando, style: const TextStyle(color: Colors.black54, fontSize: 12)),
                    ],
                  ),
                ),
                if (contatado) const Chip(label: Text('Contatado'), avatar: Icon(Icons.check, size: 16)),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                if (fone.length >= 10)
                  FilledButton.icon(
                    onPressed: () => launchUrl(
                      Uri.parse(
                        'https://wa.me/${fone.length > 11 && fone.startsWith('55') ? fone : '55$fone'}'
                        '?text=${Uri.encodeComponent(mensagemAgendaFiscal(d))}',
                      ),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text('WhatsApp'),
                  ),
                TextButton.icon(
                  onPressed: () => doc.reference.update({'contatado': !contatado}),
                  icon: Icon(contatado ? Icons.undo : Icons.check_circle_outline),
                  label: Text(contatado ? 'Desmarcar' : 'Marcar contatado'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
