import 'package:material_ui/material_ui.dart';

import '../dados/contas_extras.dart' show noMesFechado;
import '../dados/db.dart';
import '../dados/financeiro.dart';
import '../util/util.dart';

/// Pagamentos lançados em Funcionários, Máquinas e Custos que ainda não estão
/// em Despesas e Pagamentos, só da fazenda aberta. Os que parecem repetidos vêm desmarcados.
class ConferirPagamentosPage extends StatefulWidget {
  const ConferirPagamentosPage({super.key});

  @override
  State<ConferirPagamentosPage> createState() => _ConferirPagamentosPageState();
}

class _ConferirPagamentosPageState extends State<ConferirPagamentosPage> {
  /// Só o que a pessoa mudou; o resto segue a sugestão.
  final _mudados = <String, bool>{};
  bool _gravando = false;

  Future<void> _gravar(Future<void> Function() acao, String aviso) async {
    setState(() => _gravando = true);
    try {
      await acao();
      if (mounted) avisar(context, aviso);
    } finally {
      if (mounted) setState(() => _gravando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pagamentos para conferir')),
      body: AoMudar<List<(Reg, Reg?, bool)>>(
        carregar: () async => [
          for (final v in pagamentosParaConferir()) (v, contaParecida(v), noMesFechado(txt(v['pago_em']))),
        ],
        builder: (context, lista) {
          if (lista.isEmpty) {
            return const Vazio('Tudo conferido. Os novos pagamentos entram sozinhos.', icone: Icons.check_circle_outline);
          }
          bool marcado((Reg, Reg?, bool) x) => !x.$3 && (_mudados[x.$1['origem']] ?? x.$2 == null);
          final sim = [for (final x in lista) if (marcado(x)) x.$1];
          final nao = [for (final x in lista) if (!x.$3 && !marcado(x)) x.$1];
          final total = sim.fold<double>(0, (s, c) => s + (c['valor'] as num).toDouble());
          return Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.only(bottom: 12), children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: Text(txt(Db.registro('propriedades', Db.pid)?['nome']),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF2E7D32))),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 6),
                  child: Text('Estes pagamentos ainda não saíram do Saldo em Caixa. Deixe marcado o que falta entrar. '
                      'O que parece repetido já vem desmarcado.'),
                ),
                for (final x in lista)
                  CheckboxListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    value: marcado(x),
                    onChanged: x.$3 || _gravando ? null : (v) => setState(() => _mudados['${x.$1['origem']}'] = v ?? false),
                    title: Text(txt(x.$1['descricao'])),
                    subtitle: Text([
                      br(x.$1['pago_em']),
                      txt(x.$1['categoria']),
                      if (x.$3) 'mês fechado: reabra para levar',
                      if (x.$2 case final r?)
                        'parece com ${txt(r['descricao']).isEmpty ? txt(r['categoria']) : txt(r['descricao'])}'
                            ' de ${br(r['pago'] == true ? r['pago_em'] : r['vencimento'])}',
                    ].join(' · ')),
                    secondary: Text(moeda(x.$1['valor'] as num?), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
              ]),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (nao.isNotEmpty)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF6A1B9A)),
                      icon: const Icon(Icons.done_all),
                      label: Text('Já lançados: ${nao.length} desmarcado(s)'),
                      onPressed: _gravando
                          ? null
                          : () async {
                              if (!await confirmar(context, 'Tirar ${nao.length} da lista?',
                                  'Não entram no caixa nem contam de novo nos relatórios. O custo do gado não muda.',
                                  ok: 'Tirar da lista')) {
                                return;
                              }
                              await _gravar(() => deixarForaDoCaixa(nao), '${nao.length} tirado(s) da lista.');
                            },
                    ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFFC62828), foregroundColor: Colors.white),
                    icon: const Icon(Icons.playlist_add_check),
                    label: Text('Levar ${sim.length} · ${moeda(total)}'),
                    onPressed: sim.isEmpty || _gravando
                        ? null
                        : () => _gravar(() => levarPagamentos(sim), '${sim.length} pagamento(s) em Despesas e Pagamentos.'),
                  ),
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
