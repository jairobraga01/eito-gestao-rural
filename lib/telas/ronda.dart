import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/dia_a_dia.dart' show apagarDoDiario, doDiario;
import '../dados/ronda.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/microfone.dart';
import 'mapa.dart' show PontoFormPage, iconePonto;

const _azul = Color(0xFF0277BD), _amarelo = Color(0xFFB26A00);

Color _cor(Object? estado) => switch (estado) { estadoCerto => Cores.sucesso, estadoPouco => _amarelo, _ => Cores.alerta };

/// Ronda da água e do cocho: um toque por ponto visitado.
class RondaPage extends StatelessWidget {
  const RondaPage({super.key});

  Future<void> _marcar(BuildContext context, Reg p, String estado) async {
    String? obs;
    if (estado == estadoProblema) {
      final c = TextEditingController();
      obs = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('Problema · ${txt(p['nome'])}'),
          content: TextField(
            controller: c,
            autofocus: true,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'O que houve (boia, vazamento, seco…)', suffixIcon: BotaoMicrofone(c)),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Salvar')),
          ],
        ),
      );
      if (obs == null) return;
    }
    final h = TimeOfDay.now();
    await marcarRonda(p, estado, data: hojeIso(), hora: '${'${h.hour}'.padLeft(2, '0')}:${'${h.minute}'.padLeft(2, '0')}', obs: nulo(obs ?? ''));
    if (context.mounted) avisar(context, estado == estadoProblema ? 'Marcado, e o conserto entrou na Manutenção da fazenda.' : 'Marcado.');
  }

  Future<void> _dias(BuildContext context, Reg p) async {
    final r = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(title: Text('Olhar ${txt(p['nome'])} de quanto em quanto?'), children: [
        for (final n in const [1, 2, 3, 5, 7, 15, 0])
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, n),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(n == 0 ? 'Tirar da ronda' : n == 1 ? 'Todo dia' : 'A cada $n dias',
                  style: TextStyle(fontSize: 17, fontWeight: n == diasDaRonda(p) ? FontWeight.w800 : null)),
            ),
          ),
      ]),
    );
    if (r != null) await mudarDiasDaRonda(p, r);
  }

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso(), pode = Db.podeGravar('diario'), cadastra = Db.podeGravar('pontos');
    void novo() => Navigator.push(context, MaterialPageRoute(builder: (_) => const PontoFormPage()));
    return Scaffold(
      appBar: AppBar(title: const Text('Ronda da água e do cocho')),
      floatingActionButton: !cadastra
          ? null
          : FloatingActionButton.extended(
              heroTag: null, backgroundColor: _azul, foregroundColor: Colors.white, icon: const Icon(Icons.add), label: const Text('Novo ponto'), onPressed: novo),
      body: AoMudar<(List<PontoDaRonda>, List<Reg>)>(
        carregar: () async => (pontosDaRonda(hoje), doDiario('ronda')),
        builder: (context, d) {
          final (l, visitas) = d;
          if (l.isEmpty) {
            return Vazio(
                cadastra
                    ? 'Cadastre os bebedouros, cochos e saleiros.\nDepois, quem passar marca como estava, e o Eito avisa qual ficou sem visita.'
                    : 'Nenhum bebedouro ou cocho cadastrado. Peça ao dono para cadastrar.',
                icone: Icons.water_drop_outlined,
                botao: cadastra ? 'Cadastrar o primeiro' : null,
                onBotao: cadastra ? novo : null);
          }
          final atrasados = l.where((x) => x.atrasado).length;
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(atrasados == 0 ? 'Todos vistos no prazo.' : '$atrasados de ${l.length} para olhar',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            for (final x in l)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(iconePonto(x.ponto['tipo']), color: x.atrasado ? Cores.alerta : _azul, size: 30),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(txt(x.ponto['nome']), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                          Text(
                            [
                              switch (x.dias) { null => 'Sem visita ainda', 0 => 'Visto hoje', 1 => 'Visto ontem', final n => 'Há $n dias sem visita' },
                              x.limite == 1 ? 'olhar todo dia' : 'olhar a cada ${x.limite} dias',
                            ].join(' · '),
                            style: TextStyle(color: x.atrasado ? Cores.alerta : Colors.black54, fontWeight: FontWeight.w600),
                          ),
                          if (x.comProblema)
                            Text([txt(x.ultima!['estado']), txt(x.ultima!['obs'])].where((t) => t.isNotEmpty).join(': '),
                                style: TextStyle(color: _cor(x.ultima!['estado']), fontWeight: FontWeight.w700)),
                        ]),
                      ),
                      if (cadastra) IconButton(tooltip: 'De quantos em quantos dias', icon: const Icon(Icons.event_repeat), onPressed: () => _dias(context, x.ponto)),
                    ]),
                    if (pode) ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final (e, icone) in const [(estadoCerto, Icons.check), (estadoPouco, Icons.trending_down), (estadoProblema, Icons.build_outlined)])
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                                backgroundColor: _cor(e), foregroundColor: Colors.white, minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 12), textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                            icon: Icon(icone, size: 18),
                            label: Text(e),
                            onPressed: () => _marcar(context, x.ponto, e),
                          ),
                      ]),
                    ],
                  ]),
                ),
              ),
            if (visitas.isNotEmpty) const Secao('Últimas visitas'),
            for (final v in visitas.take(30))
              ListTile(
                dense: true,
                leading: Icon(Icons.circle, size: 14, color: _cor(v['estado'])),
                title: Text('${txt(Db.registro('pontos', v['ponto_id'])?['nome']).isEmpty ? 'Ponto apagado' : txt(Db.registro('pontos', v['ponto_id'])!['nome'])} · ${v['estado']}'),
                subtitle: Text([br(v['data']), txt(v['hora']), txt(v['criado_nome']), txt(v['obs'])].where((t) => t.isNotEmpty).join(' · ')),
                trailing: !pode
                    ? null
                    : IconButton(
                        tooltip: 'Apagar',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          if (await confirmar(context, 'Apagar esta visita?', '', ok: 'Apagar', lixeira: true)) await apagarDoDiario(v);
                        },
                      ),
              ),
          ]);
        },
      ),
    );
  }
}
