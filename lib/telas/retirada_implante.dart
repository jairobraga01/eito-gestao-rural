// Retirada do implante (D7, D8 ou D9): vaca por vaca no curral, lendo o
// brinco, com Retirado normal, Perda antecipada ou Não retirado. A situação
// vai para o lote e preenche o campo Implante da ficha da IA.
import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/iatf.dart';
import '../dados/modo_ia.dart' show animalPorBrinco;
import '../dispositivos/leitor_teclado.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/barra_sincronia.dart';
import '../widgets/teclado_grande.dart';

/// Cor de cada situação do implante na retirada.
const coresRetirada = {
  'Retirado normal': Color(0xFF2E7D32),
  'Perda antecipada': Color(0xFFB45F06),
  'Não retirado': Color(0xFFC62828),
};

class RetiradaImplantePage extends StatefulWidget {
  const RetiradaImplantePage({super.key, required this.loteId, this.data});
  final int loteId;
  final String? data;

  @override
  State<RetiradaImplantePage> createState() => _RetiradaImplantePageState();
}

class _RetiradaImplantePageState extends State<RetiradaImplantePage> {
  late String _data = widget.data ?? hojeIso();
  Reg? _atual;
  String? _mensagem;
  Color _cor = Cores.olivaEscuro;
  final _feitas = <int>[];
  VoidCallback? _cancelarLeitor;

  Reg get _lote => Db.registro('protocolos', widget.loteId) ?? const {};

  @override
  void initState() {
    super.initState();
    _cancelarLeitor = LeitorTeclado.instancia.assinar((c) {
      if (!(ModalRoute.of(context)?.isCurrent ?? false) || parecePeso(c)) return;
      _receber(c.trim());
    });
  }

  @override
  void dispose() {
    _cancelarLeitor?.call();
    super.dispose();
  }

  void _avisar(String m, {Color cor = Cores.olivaEscuro}) => setState(() {
        _mensagem = m;
        _cor = cor;
      });

  Future<void> _digitar() async {
    final c = await pedirNumero(context, titulo: 'Número do brinco');
    if (c != null && c.trim().isNotEmpty) _receber(c.trim());
  }

  void _receber(String codigo, {Reg? animal}) {
    final a = animal ?? animalPorBrinco(codigo);
    if (a == null) return _avisar('Brinco $codigo não encontrado.', cor: Cores.alerta);
    final (todas, _) = vacasDaRetirada(_lote);
    if (!todas.any((x) => x['id'] == a['id'])) {
      return _avisar('Brinco ${a['brinco']} não está implantado neste lote.', cor: Cores.alerta);
    }
    setState(() {
      _atual = a;
      _mensagem = null;
    });
  }

  Future<void> _lancar(String status) async {
    final a = _atual;
    if (a == null) return;
    await lancarRetirada(widget.loteId, a['id'] as int, status, _data);
    if (!mounted) return;
    _feitas.add(a['id'] as int);
    setState(() => _atual = null);
    _avisar('✔ Brinco ${a['brinco']}: ${status.toUpperCase()}', cor: coresRetirada[status]!);
  }

  Future<void> _desfazer() async {
    if (_feitas.isEmpty) return;
    final id = _feitas.removeLast();
    await desfazerRetirada(widget.loteId, id);
    if (!mounted) return;
    _avisar('Desfeita a retirada do brinco ${Db.registro('animais', id)?['brinco']}.');
  }

  @override
  Widget build(BuildContext context) {
    final lote = _lote;
    final (todas, faltam) = vacasDaRetirada(lote);
    final feitas = retiradasDo(lote);
    final cont = <String, int>{};
    for (final a in todas) {
      final s = txt(feitas[a['id']]?['status']);
      if (s.isNotEmpty) cont[s] = (cont[s] ?? 0) + 1;
    }
    final dia = dataRetirada(lote);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Retirada do implante'),
        actions: [
          IconButton(
            tooltip: 'Desfazer a última',
            icon: const Icon(Icons.undo),
            onPressed: _feitas.isEmpty ? null : _desfazer,
          ),
        ],
      ),
      body: comBarraSincronia(AoMudar<int>(
        carregar: () async => retiradasDo(_lote).length,
        builder: (context, _) => ListView(padding: const EdgeInsets.all(16), children: [
          Text('Lote ${txt(lote['nome'])} · D0 ${br(lote['inicio'])}${dia == null ? '' : ' · retirada ${br(dia)}'}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            faltam.isEmpty ? 'Todas com a retirada lançada (${todas.length}).' : 'Faltam ${faltam.length} de ${todas.length}',
            style: TextStyle(
                fontSize: 22, fontWeight: FontWeight.w900, color: faltam.isEmpty ? Cores.sucesso : const Color(0xFFB45F06)),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
                value: todas.isEmpty ? 0 : (todas.length - faltam.length) / todas.length, minHeight: 10),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final e in coresRetirada.entries)
              Chip(
                avatar: CircleAvatar(backgroundColor: e.value, radius: 6),
                label: Text('${e.key}: ${cont[e.key] ?? 0}'),
              ),
          ]),
          DateField(
              label: 'Data da retirada', value: _data, obrigatorio: true, permitirFuturo: false,
              onChanged: (v) => setState(() => _data = v!)),
          if (_mensagem != null)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: _cor, borderRadius: BorderRadius.circular(14)),
              child: Text(_mensagem!, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            ),
          const SizedBox(height: 12),
          if (_atual == null)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(20)),
              child: Column(children: [
                const Icon(Icons.contactless_outlined, size: 72, color: Cores.laranja),
                const SizedBox(height: 8),
                const Text('Retirada:\nencoste o bastão no brinco',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const Key('retirada-digitar'),
                  style: FilledButton.styleFrom(
                      backgroundColor: Cores.laranja, foregroundColor: Cores.azul, minimumSize: const Size.fromHeight(64)),
                  onPressed: _digitar,
                  icon: const Icon(Icons.dialpad, size: 28),
                  label: const Text('DIGITAR Nº DO BRINCO'),
                ),
              ]),
            )
          else ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Brinco ${_atual!['brinco']}',
                        style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                    Text(
                      [
                        txt(_atual!['categoria']),
                        if (feitas[_atual!['id']] case final f?) 'já lançada: ${f['status']}',
                      ].where((x) => x.isNotEmpty).join(' · '),
                      style: const TextStyle(color: Colors.white70, fontSize: 16),
                    ),
                  ]),
                ),
                IconButton(
                  tooltip: 'Trocar animal',
                  iconSize: 32,
                  color: Colors.white,
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _atual = null),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            for (final e in coresRetirada.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FilledButton(
                  key: Key('retirada-${e.key}'),
                  style: FilledButton.styleFrom(backgroundColor: e.value, minimumSize: const Size.fromHeight(72)),
                  onPressed: () => _lancar(e.key),
                  child: Text(e.key.toUpperCase(), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                ),
              ),
          ],
          if (faltam.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('Faltam (toque no brinco)', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.blue.shade800)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in faltam)
                ActionChip(
                  avatar: const Icon(Icons.touch_app, size: 18, color: Color(0xFF1F6FB2)),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFF1F6FB2), width: 1.5),
                  label: Text(txt(a['brinco']),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1F6FB2))),
                  onPressed: () => _receber(txt(a['brinco']), animal: a),
                ),
            ]),
          ],
          if (feitas.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Lançadas', style: TextStyle(fontWeight: FontWeight.w800)),
            for (final a in todas.where((a) => feitas.containsKey(a['id'])))
              ListTile(
                dense: true,
                leading: CircleAvatar(backgroundColor: coresRetirada[feitas[a['id']]!['status']] ?? Colors.grey, radius: 8),
                title: Text('Brinco ${a['brinco']}'),
                subtitle: Text('${feitas[a['id']]!['status']} · ${br(feitas[a['id']]!['data'])}'),
                trailing: const Icon(Icons.edit, size: 18),
                onTap: () => _receber(txt(a['brinco']), animal: a),
              ),
          ],
        ]),
      )),
    );
  }
}
