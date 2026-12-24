import 'package:material_ui/material_ui.dart';

import '../dados/contratos.dart';
import '../dados/db.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart';

String _mesBr(String mes) => '${mes.substring(5)}/${mes.substring(0, 4)}';

/// Contratos de pastoreio, arrendamento e parceria.
class ContratosPage extends StatelessWidget {
  const ContratosPage({super.key});

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    return Pagina(
      titulo: 'Arrendamento e aluguel de pasto',
      fab: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Contrato'),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContratoFormPage())),
      ),
      corpo: AoMudar<List<Reg>>(
        carregar: () async => contratos(),
        builder: (context, l) {
          if (l.isEmpty) {
            return Vazio('Cadastre o pastoreio de gado de terceiros, o arrendamento de pasto ou a parceria: '
                'o Eito calcula a cobrança de cada mês e lança nas contas.', icone: Icons.handshake_outlined, botao: 'Cadastrar contrato', onBotao: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContratoFormPage())));
          }
          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            for (final c in l)
              Builder(builder: (context) {
                final pend = mesesPendentes(c, hoje);
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ListTile(
                      leading: Icon(recebo(c) ? Icons.call_received : Icons.call_made,
                          color: recebo(c) ? Cores.sucesso : Cores.alerta),
                      title: Text('${c['tipo']} · ${txt(c['parte'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text([
                        recebo(c) ? 'eu recebo' : 'eu pago',
                        if (c['tipo'] == 'Pastoreio') '${cabecasEm(c, hoje)} cab. × ${moeda(c['preco_cab_mes'] as num?)}/mês',
                        if (c['tipo'] == 'Arrendamento') '${moeda(valorDoMes(c, hoje.substring(0, 7)))}/mês',
                        if (c['tipo'] == 'Parceria') '${numeroBr(((c['percentual'] as num?) ?? 50).toDouble(), casas: 0)}% para mim',
                        '${br(c['inicio'])}${c['fim'] == null ? '' : ' a ${br(c['fim'])}'}',
                        if (!vigente(c, hoje)) 'encerrado',
                      ].join(' · ')),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ContratoFormPage(contrato: c))),
                      ),
                    ),
                    if (pend.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                        child: Row(children: [
                          Expanded(
                            child: Text('Sem cobrança lançada: ${pend.map(_mesBr).join(', ')}',
                                style: const TextStyle(color: Cores.alerta)),
                          ),
                          FilledButton.tonal(
                            onPressed: () async {
                              var n = 0;
                              for (final m in pend) {
                                if (await lancarCobranca(c, m)) n++;
                              }
                              if (context.mounted) avisar(context, '$n cobrança(s) lançada(s) em Contas a pagar e receber.');
                            },
                            child: const Text('LANÇAR'),
                          ),
                        ]),
                      ),
                    if (c['tipo'] == 'Pastoreio')
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        child: TextButton.icon(
                          onPressed: () async {
                            final t = await pedirTexto(context, 'Cabeças a partir de hoje', numero: true);
                            final n = int.tryParse(t ?? '');
                            if (n != null) await moverCabecas(c, hoje, n);
                          },
                          icon: const Icon(Icons.swap_vert),
                          label: const Text('Mudou o número de cabeças'),
                        ),
                      ),
                    if (c['tipo'] == 'Parceria')
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        child: TextButton.icon(
                          onPressed: () async {
                            final t = await pedirTexto(context,
                                c['base_parceria'] == 'bezerros' ? 'Bezerros desmamados no período' : 'Arrobas ganhas no período',
                                numero: true);
                            final v = lerNumero(t ?? '');
                            if (v == null || !context.mounted) return;
                            final a = acertoParceria(c, v);
                            final u = c['base_parceria'] == 'bezerros' ? 'bezerros' : '@';
                            await showDialog<void>(
                              context: context,
                              builder: (d) => AlertDialog(
                                title: const Text('Acerto da parceria'),
                                content: Text('Minha parte: ${numeroBr(a.minha)} $u\nParte de ${txt(c['parte'])}: ${numeroBr(a.dele)} $u'),
                                actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('OK'))],
                              ),
                            );
                          },
                          icon: const Icon(Icons.calculate_outlined),
                          label: const Text('Calcular o acerto'),
                        ),
                      ),
                  ]),
                );
              }),
          ]);
        },
      ),
    );
  }
}

Future<String?> pedirTexto(BuildContext context, String titulo, {bool numero = false}) async {
  final c = TextEditingController();
  final r = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(titulo),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: numero ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('OK')),
      ],
    ),
  );
  c.dispose();
  return r;
}

class ContratoFormPage extends StatefulWidget {
  const ContratoFormPage({super.key, this.contrato});
  final Reg? contrato;

  @override
  State<ContratoFormPage> createState() => _ContratoFormPageState();
}

class _ContratoFormPageState extends State<ContratoFormPage> {
  late final c = widget.contrato;
  late String tipo = tiposContrato.contains(c?['tipo']) ? c!['tipo'] as String : 'Pastoreio';
  late String papel = txt(c?['papel']).isEmpty ? 'recebo' : txt(c!['papel']);
  late String base = txt(c?['base_parceria']).isEmpty ? 'arrobas' : txt(c!['base_parceria']);
  late final parte = TextEditingController(text: txt(c?['parte']));
  late String? inicio = (c?['inicio'] as String?) ?? hojeIso();
  late String? fim = c?['fim'] as String?;
  late final preco = _n(c?['preco_cab_mes']), cabecas = _n(c?['cabecas']), valor = _n(c?['valor_mensal']);
  late final reajuste = _n(c?['reajuste_pct']), percentual = _n(c?['percentual'] ?? 50), dia = _n(c?['dia_vencimento'] ?? 10);
  late final obs = TextEditingController(text: txt(c?['obs']));

  static TextEditingController _n(Object? v) => TextEditingController(text: v is num ? numeroBr(v.toDouble(), casas: v % 1 == 0 ? 0 : 2) : '');

  @override
  void dispose() {
    for (final x in [parte, preco, cabecas, valor, reajuste, percentual, dia, obs]) {
      x.dispose();
    }
    super.dispose();
  }

  Future<void> _salvar() async {
    if (parte.text.trim().isEmpty) {
      avisar(context, 'Informe com quem é o contrato.');
      return;
    }
    await salvarContrato({
      'tipo': tipo,
      'papel': papel,
      'parte': parte.text.trim(),
      'inicio': inicio,
      'fim': fim,
      'preco_cab_mes': tipo == 'Pastoreio' ? lerNumero(preco.text) : null,
      'cabecas': tipo == 'Pastoreio' ? lerNumero(cabecas.text)?.round() : null,
      'valor_mensal': tipo == 'Arrendamento' ? lerNumero(valor.text) : null,
      'reajuste_pct': tipo == 'Arrendamento' ? lerNumero(reajuste.text) : null,
      'percentual': tipo == 'Parceria' ? lerNumero(percentual.text) : null,
      'base_parceria': tipo == 'Parceria' ? base : null,
      'dia_vencimento': lerNumero(dia.text)?.round(),
      'obs': nulo(obs.text),
    }, id: c?['id'] as int?);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text(c == null ? 'Novo contrato' : 'Editar contrato'), actions: [
        if (c != null)
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirmar(context, 'Excluir o contrato?', 'As contas já lançadas continuam.', ok: 'Excluir')) {
                await Db.excluir('contratos', c!['id'] as int);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SegmentedButton<String>(
          segments: [for (final t in tiposContrato) ButtonSegment(value: t, label: Text(t))],
          selected: {tipo},
          onSelectionChanged: (s) => setState(() => tipo = s.first),
        ),
        gap,
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'recebo', label: Text(tipo == 'Parceria' ? 'Eu cedo o pasto' : 'Eu recebo')),
            ButtonSegment(value: 'pago', label: Text(tipo == 'Parceria' ? 'Eu cedo o gado' : 'Eu pago')),
          ],
          selected: {papel},
          onSelectionChanged: (s) => setState(() => papel = s.first),
        ),
        gap,
        campoTexto(parte, tipo == 'Pastoreio' && papel == 'recebo' ? 'Dono do gado' : 'Com quem (nome)'),
        gap,
        Row(children: [
          Expanded(child: DateField(label: 'Início', value: inicio, onChanged: (v) => setState(() => inicio = v))),
          const SizedBox(width: 8),
          Expanded(child: DateField(label: 'Fim (opcional)', value: fim, onChanged: (v) => setState(() => fim = v))),
        ]),
        gap,
        if (tipo == 'Pastoreio') ...[
          Row(children: [
            Expanded(child: campoTexto(cabecas, 'Cabeças', numero: true)),
            const SizedBox(width: 8),
            Expanded(child: campoTexto(preco, 'Preço por cabeça/mês', numero: true, sufixo: 'R\$')),
          ]),
        ],
        if (tipo == 'Arrendamento') ...[
          Row(children: [
            Expanded(child: campoTexto(valor, 'Valor por mês', numero: true, sufixo: 'R\$')),
            const SizedBox(width: 8),
            Expanded(child: campoTexto(reajuste, 'Reajuste por ano', numero: true, sufixo: '%')),
          ]),
        ],
        if (tipo == 'Parceria') ...[
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'arrobas', label: Text('Divide as arrobas')), ButtonSegment(value: 'bezerros', label: Text('Divide os bezerros'))],
            selected: {base},
            onSelectionChanged: (s) => setState(() => base = s.first),
          ),
          gap,
          campoTexto(percentual, 'Minha parte', numero: true, sufixo: '%'),
        ],
        if (tipo != 'Parceria') ...[gap, campoTexto(dia, 'Dia do vencimento', numero: true)],
        gap,
        campoTexto(obs, 'Observação', linhas: 2),
        const SizedBox(height: 24),
        BotaoSalvar(onPressed: _salvar),
      ]),
    ));
  }
}
