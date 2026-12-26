import 'package:material_ui/material_ui.dart';

import '../dados/extrato_ofx.dart';
import '../dados/financeiro.dart' show categoriasDespesa, categoriasReceita, contasBancarias;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart';

/// Importa o extrato do banco (OFX) e confere com as contas.
class ExtratoPage extends StatefulWidget {
  const ExtratoPage({super.key});

  @override
  State<ExtratoPage> createState() => _ExtratoPageState();
}

class _ExtratoPageState extends State<ExtratoPage> {
  List<TransacaoOfx>? transacoes;
  final categoria = <String, String>{};
  bool ocupado = false;
  /// Conta bancária do LCDPR de onde veio o extrato (sem ela, sai como dinheiro).
  int? banco = contasBancarias().length == 1 ? (contasBancarias().first['codigo'] as num?)?.toInt() : null;

  Future<void> _abrir() async {
    final t = await escolherArquivoTexto(aceitar: '.ofx,.OFX,application/x-ofx,text/plain');
    if (t == null || !mounted) return;
    final l = lerOfx(t);
    if (l.isEmpty) {
      avisar(context, 'Não achei lançamentos no arquivo. Baixe o extrato no formato OFX (Money) no site do banco.');
      return;
    }
    setState(() => transacoes = l);
  }

  Future<void> _aplicarTudo(List<ConciliacaoOfx> l) async {
    setState(() => ocupado = true);
    var n = 0;
    for (final c in l.where((c) => c.situacao == SituacaoOfx.bate)) {
      await confirmarConciliacao(c, contaBanco: banco);
      n++;
    }
    if (mounted) {
      setState(() => ocupado = false);
      avisar(context, '$n conta(s) dadas como pagas.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ts = transacoes;
    return Pagina(
      titulo: 'Extrato do banco (OFX)',
      corpo: ts == null
          ? ListView(padding: const EdgeInsets.all(16), children: [
              const Text(
                'No internet banking, baixe o extrato do mês no formato OFX (às vezes chamado "Money"). '
                'O Eito confere cada lançamento com as contas a pagar e receber pelo valor e pela data: o que bate é dado '
                'como pago; o que não estava no Eito você lança com um toque. O que já foi importado não entra duas vezes.',
                style: TextStyle(fontSize: 15, height: 1.35),
              ),
              gap,
              FilledButton.icon(onPressed: _abrir, icon: const Icon(Icons.upload_file), label: const Text('ESCOLHER O ARQUIVO OFX')),
            ])
          : AoMudar<List<ConciliacaoOfx>>(
              carregar: () async => conciliar(ts),
              builder: (context, l) {
                final batem = l.where((c) => c.situacao == SituacaoOfx.bate).length;
                return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      Expanded(child: Kpi('Batem', '$batem', cor: Cores.sucesso)),
                      Expanded(child: Kpi('Novos', '${l.where((c) => c.situacao == SituacaoOfx.nova).length}')),
                      Expanded(child: Kpi('Já importados', '${l.where((c) => c.situacao == SituacaoOfx.jaImportada).length}')),
                    ]),
                  ),
                  if (contasBancarias().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: DropdownButtonFormField<int?>(
                        isExpanded: true,
                        initialValue: banco,
                        decoration: const InputDecoration(labelText: 'Conta do banco deste extrato (LCDPR)'),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('Escolha a conta')),
                          for (final b in contasBancarias())
                            DropdownMenuItem(
                                value: (b['codigo'] as num?)?.toInt(),
                                child: Text('${b['nome_banco'] ?? ''} · ag. ${b['agencia'] ?? ''} c/c ${b['numero'] ?? ''}')),
                        ],
                        onChanged: (v) => setState(() => banco = v),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(spacing: 8, children: [
                      if (batem > 0)
                        FilledButton.icon(
                          onPressed: ocupado ? null : () => _aplicarTudo(l),
                          icon: const Icon(Icons.done_all),
                          label: Text('Dar baixa nas $batem que batem'),
                        ),
                      OutlinedButton.icon(onPressed: _abrir, icon: const Icon(Icons.upload_file), label: const Text('Outro arquivo')),
                    ]),
                  ),
                  for (final c in l)
                    Builder(builder: (context) {
                      final t = c.transacao;
                      final cats = t.entrada ? categoriasReceita : categoriasDespesa;
                      final cat = categoria[t.fitid] ?? cats.last;
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(
                                child: Text('${br(t.data)} · ${t.descricao}', style: const TextStyle(fontWeight: FontWeight.w600)),
                              ),
                              Text(moeda(t.valor),
                                  style: TextStyle(fontWeight: FontWeight.w800, color: t.entrada ? Cores.sucesso : Cores.alerta)),
                            ]),
                            const SizedBox(height: 4),
                            switch (c.situacao) {
                              SituacaoOfx.jaImportada => Text('Já está no Eito: ${txt(c.conta?['descricao'])}',
                                  style: const TextStyle(color: Colors.black54)),
                              SituacaoOfx.bate => Row(children: [
                                  Expanded(
                                    child: Text('Bate com: ${txt(c.conta?['descricao'])} (venc. ${br(c.conta?['vencimento'])})',
                                        style: const TextStyle(color: Cores.sucesso)),
                                  ),
                                  TextButton(onPressed: () => confirmarConciliacao(c, contaBanco: banco), child: const Text('CONFIRMAR')),
                                ]),
                              SituacaoOfx.nova => Row(children: [
                                  Expanded(
                                    child: DropdownButton<String>(
                                      value: cat,
                                      isExpanded: true,
                                      items: [for (final x in cats) DropdownMenuItem(value: x, child: Text(x, overflow: TextOverflow.ellipsis))],
                                      onChanged: (v) => setState(() => categoria[t.fitid] = v ?? cat),
                                    ),
                                  ),
                                  TextButton(onPressed: () => lancarDoExtrato(t, cat, contaBanco: banco), child: const Text('LANÇAR')),
                                ]),
                            },
                          ]),
                        ),
                      );
                    }),
                ]);
              },
            ),
    );
  }
}
