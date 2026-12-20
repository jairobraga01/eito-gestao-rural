// Aba Diagnósticos do Painel do criador: quem fez o diagnóstico grátis do
// site (web/diagnostico.html), com a nota, os indicadores e o WhatsApp para
// chamar e oferecer o teste de 30 dias.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/db.dart';
import '../util/util.dart';

const _verde = Color(0xFF2E9D48), _amarelo = Color(0xFFF2B705), _vermelho = Color(0xFFD93A2B);

const _nomes = {
  'desembolso': 'Desembolso',
  'gmd': 'GMD',
  'lotacao': 'Lotação',
  'mortalidade': 'Mortalidade',
  'venda': 'Venda',
};

Color _cor(Object? c) => switch (c) {
      'verde' => _verde,
      'amarelo' => _amarelo,
      'vermelho' => _vermelho,
      _ => Colors.blueGrey,
    };

/// Mensagem pronta para chamar quem fez o diagnóstico.
String mensagemDiagnostico(Map<String, dynamic> d) {
  final nome = '${d['nome'] ?? ''}'.trim().split(' ').first;
  return 'Olá, $nome! Aqui é do Eito Gestão Rural. Vi que você fez o diagnóstico da fazenda '
      '(nota ${d['nota'] ?? '-'}). Posso te ajudar a criar a conta e testar a versão completa grátis por 30 dias? '
      'É só entrar em https://eitogestao.com.br/?cadastro=completa';
}

class DiagnosticosCriador extends StatelessWidget {
  const DiagnosticosCriador({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: Db.banco.collection('diagnosticos').orderBy('criado_em', descending: true).limit(300).snapshots(),
      builder: (context, s) {
        if (s.hasError) return Vazio('Sem acesso aos diagnósticos (${s.error}).', icone: Icons.lock_outline);
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final docs = s.data!.docs;
        final pendentes = docs.where((d) => d.data()['contatado'] != true).length;
        return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
          Card(
            color: const Color(0xFFFFF8D6),
            child: ListTile(
              leading: const Icon(Icons.speed, color: Color(0xFFD84315), size: 32),
              title: Text('${docs.length} diagnóstico(s) · $pendentes sem contato'),
              subtitle: const Text('Link para divulgar: eitogestao.com.br/diagnostico.html'),
              trailing: IconButton(
                tooltip: 'Abrir o diagnóstico',
                icon: const Icon(Icons.open_in_new),
                onPressed: () => launchUrl(Uri.base.resolve('/diagnostico.html'), webOnlyWindowName: '_blank'),
              ),
            ),
          ),
          if (docs.isEmpty) const Vazio('Ninguém fez o diagnóstico ainda.', icone: Icons.speed),
          for (final d in docs) _Item(d),
        ]);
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
    final nota = d['nota'] is num ? (d['nota'] as num).toInt() : null;
    final cores = (d['cores'] as Map?) ?? const {};
    final quando = d['criado_em'] is Timestamp ? dataHoraBr((d['criado_em'] as Timestamp).toDate()) : '';
    final contatado = d['contatado'] == true;
    final fone = '${d['whatsapp'] ?? ''}';
    final corNota = nota == null ? Colors.blueGrey : (nota >= 80 ? _verde : (nota >= 50 ? const Color(0xFFE09A00) : _vermelho));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: corNota,
              child: Text(nota == null ? '-' : '$nota', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${d['nome'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text([
                  '${d['cidade'] ?? ''}',
                  '${d['perfil'] ?? ''}',
                  '${d['sistema'] ?? ''}',
                  if (d['cabecas'] is num) '${d['cabecas']} cab.',
                  if (d['area'] is num) '${numeroBr((d['area'] as num).toDouble())} ha',
                ].where((t) => t.isNotEmpty).join(' · ')),
                Text(quando, style: const TextStyle(color: Colors.black54, fontSize: 12)),
              ]),
            ),
            if (contatado) const Chip(label: Text('Contatado'), avatar: Icon(Icons.check, size: 16)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in _nomes.entries)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: _cor(cores[e.key]), borderRadius: BorderRadius.circular(12)),
                child: Text(e.value, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            if (fone.length >= 10)
              FilledButton.icon(
                onPressed: () => launchUrl(
                    Uri.parse('https://wa.me/${fone.length > 11 && fone.startsWith('55') ? fone : '55$fone'}?text=${Uri.encodeComponent(mensagemDiagnostico(d))}'),
                    mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.chat_outlined),
                label: const Text('WhatsApp'),
              ),
            if ('${d['email'] ?? ''}'.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('mailto:${d['email']}')),
                icon: const Icon(Icons.mail_outline),
                label: const Text('E-mail'),
              ),
            TextButton.icon(
              onPressed: () => doc.reference.update({'contatado': !contatado}),
              icon: Icon(contatado ? Icons.undo : Icons.check_circle_outline),
              label: Text(contatado ? 'Desmarcar' : 'Marcar contatado'),
            ),
          ]),
        ]),
      ),
    );
  }
}
