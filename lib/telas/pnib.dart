import 'package:flutter/material.dart';

import '../dados/db.dart';
import '../dados/pnib.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../dispositivos/leitor_teclado.dart';
import '../tema.dart';
import '../util/util.dart';
import 'animais.dart' show FichaAnimalPage;
import 'base.dart';

/// Preparação para o PNIB: quem falta identificar, número oficial e planilha.
class PnibPage extends StatelessWidget {
  const PnibPage({super.key});

  Future<void> _numero(BuildContext context, Reg a) async {
    final n = await showDialog<String>(context: context, builder: (_) => _NumeroOficialDialog(animal: a));
    if (n == null || n.trim().isEmpty) return;
    try {
      await gravarNumeroOficial(a['id'] as int, n);
      if (context.mounted) avisar(context, 'Número oficial gravado em ${rotulo(a)}.');
    } on RegistroDuplicado catch (e) {
      if (context.mounted) avisar(context, e.mensagem);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Identificação (PNIB)',
      acoes: [
        IconButton(
          tooltip: 'Baixar a planilha do rebanho',
          icon: const Icon(Icons.download_outlined),
          onPressed: () {
            if (!baixarArquivo('identificacao_rebanho_${hojeIso()}.csv', csvIdentificacao(), tipo: 'text/csv')) {
              avisar(context, 'O download só funciona no navegador.');
            }
          },
        ),
      ],
      corpo: AoMudar<SituacaoPnib>(
        carregar: () async => situacaoPnib(),
        builder: (context, s) => ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(child: Kpi('Identificados', '${(s.percentual * 100).round()}%', icone: Icons.verified_outlined)),
              Expanded(child: Kpi('Sem número oficial', '${s.semNumero.length}', icone: Icons.warning_amber, cor: s.semNumero.isEmpty ? null : Cores.alerta)),
              Expanded(child: Kpi('Fêmeas sem número', '${s.femeasSemNumero}', icone: Icons.female)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
              child: Text(
                'O PNIB (Plano Nacional de Identificação Individual de Bovinos e Búfalos, do Ministério da Agricultura) '
                'vai exigir número oficial em cada animal até 2032, começando pelas fêmeas a partir de 2027, e '
                'a identificação antes da primeira movimentação. Lance aqui o número do brinco oficial (pode ler com o bastão). '
                'A planilha (botão de download) sai pronta para a certificadora ou o órgão de defesa do seu estado.\n\n'
                '${s.ativos} animais ativos · ${s.identificados} com número oficial'
                '${s.soEletronico > 0 ? ' · ${s.soEletronico} têm brinco eletrônico, mas falta o número oficial' : ''}.',
                style: const TextStyle(fontSize: 15, height: 1.35),
              ),
            ),
          ),
          Secao('Falta identificar (${s.semNumero.length}) · fêmeas primeiro'),
          if (s.semNumero.isEmpty) const Vazio('Todos os animais ativos têm número oficial.', icone: Icons.verified),
          for (final a in s.semNumero.take(300))
            ListTile(
              leading: Icon(a['sexo'] == 'F' ? Icons.female : Icons.male, color: a['sexo'] == 'F' ? Colors.pink : Cores.azul),
              title: Text(rotulo(a), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([txt(a['categoria']), if (txt(a['nascimento']).isNotEmpty) 'nasceu ${br(a['nascimento'])}', if (txt(a['rfid']).isNotEmpty) 'eletrônico ${a['rfid']}']
                  .where((x) => x.isNotEmpty)
                  .join(' · ')),
              trailing: FilledButton.tonal(onPressed: () => _numero(context, a), child: const Text('Nº OFICIAL')),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FichaAnimalPage(a['id'] as int))),
            ),
          if (s.semNumero.length > 300)
            const Padding(padding: EdgeInsets.all(16), child: Text('Mostrando os 300 primeiros.')),
        ]),
      ),
    );
  }
}

class _NumeroOficialDialog extends StatefulWidget {
  const _NumeroOficialDialog({required this.animal});
  final Reg animal;

  @override
  State<_NumeroOficialDialog> createState() => _NumeroOficialDialogState();
}

class _NumeroOficialDialogState extends State<_NumeroOficialDialog> {
  final c = TextEditingController();
  VoidCallback? _cancelar;

  @override
  void initState() {
    super.initState();
    _cancelar = LeitorTeclado.instancia.assinar((t) {
      if (!parecePeso(t)) setState(() => c.text = t.trim());
    });
  }

  @override
  void dispose() {
    _cancelar?.call();
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Número oficial · ${rotulo(widget.animal)}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Digite o número do brinco oficial ou encoste o bastão no brinco eletrônico oficial.'),
        gap,
        TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Número oficial (SISBOV / PNIB)', prefixIcon: Icon(Icons.verified_outlined)),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Gravar')),
      ],
    );
  }
}
