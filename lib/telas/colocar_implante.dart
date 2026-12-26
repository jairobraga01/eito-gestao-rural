// D0 da IATF: colocar o implante, vaca por vaca no curral, lendo o brinco.
// Implantada entra no lote; Não implantada fica fora da IATF. O ECC do D0
// (opcional) vai para o histórico de escores da vaca. Com [ultrassom], é a
// avaliação antes do implante: Vazia segue para o implante; Prenha fica fora
// e a gestação vai para a ficha.
import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/iatf.dart';
import '../dados/modo_ia.dart' show animalPorBrinco;
import '../dispositivos/leitor_teclado.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/barra_sincronia.dart';
import '../widgets/teclado_grande.dart';

/// Cor de cada situação do D0.
const coresD0 = {'Implantada': Color(0xFF2E7D32), 'Não implantada': Color(0xFFC62828)};

class ColocarImplantePage extends StatefulWidget {
  const ColocarImplantePage({super.key, required this.loteId, this.data, this.ultrassom = false});
  final int loteId;
  final String? data;
  final bool ultrassom;

  @override
  State<ColocarImplantePage> createState() => _ColocarImplantePageState();
}

class _ColocarImplantePageState extends State<ColocarImplantePage> {
  late String _data = widget.data ?? hojeIso();
  Reg? _atual;
  double? _ecc;
  String? _mensagem;
  Color _cor = Cores.olivaEscuro;
  final _feitas = <int>[];
  VoidCallback? _cancelarLeitor;

  Reg get _lote => Db.registro('protocolos', widget.loteId) ?? const {};
  bool get _us => widget.ultrassom;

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
    if (a == null) return _avisar('Brinco $codigo não encontrado. Cadastre a vaca primeiro.', cor: Cores.alerta);
    if (a['sexo'] == 'M') return _avisar('Brinco ${a['brinco']} é macho.', cor: Cores.alerta);
    final (todas, _) = _us ? vacasDoUs(_lote) : vacasDoD0(_lote);
    final noLote = todas.any((x) => x['id'] == a['id']);
    setState(() {
      _atual = a;
      _ecc = (implantesDo(_lote)[a['id']]?['ecc'] as num?)?.toDouble();
      _mensagem = noLote ? null : 'Brinco ${a['brinco']} não estava no lote: entra ao lançar.';
      _cor = const Color(0xFF1F4E79);
    });
  }

  Future<void> _lancar(String status) async {
    final a = _atual;
    if (a == null) return;
    final erro = _us
        ? await lancarUsD0(widget.loteId, a['id'] as int, status, _data)
        : await lancarD0(widget.loteId, a['id'] as int, status, _data, ecc: _ecc);
    if (!mounted) return;
    if (erro != null) return _avisar(erro, cor: Cores.alerta);
    _feitas.add(a['id'] as int);
    setState(() {
      _atual = null;
      _ecc = null;
    });
    _avisar(
      '✔ Brinco ${a['brinco']}: ${status.toUpperCase()}${_us && status == 'Vazia' ? ' · vai para o implante' : ''}',
      cor: _corDe(status),
    );
  }

  Color _corDe(String status) =>
      coresD0[status] ?? (status == 'Vazia' ? const Color(0xFF2E7D32) : const Color(0xFF6A3FA0));

  Future<void> _desfazer() async {
    if (_feitas.isEmpty || _us) return;
    final id = _feitas.removeLast();
    await desfazerD0(widget.loteId, id);
    if (!mounted) return;
    _avisar('Desfeito o D0 do brinco ${Db.registro('animais', id)?['brinco']}.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_us ? 'Ultrassom · cheia ou vazia' : 'D0 · Colocar implante'),
        actions: [
          if (!_us)
            IconButton(
              tooltip: 'Desfazer a última',
              icon: const Icon(Icons.undo),
              onPressed: _feitas.isEmpty ? null : _desfazer,
            ),
        ],
      ),
      body: comBarraSincronia(AoMudar<int>(
        carregar: () async => implantesDo(_lote).length + ultrassonsDo(_lote).length,
        builder: (context, _) {
          final lote = _lote;
          final (todas, faltam) = _us ? vacasDoUs(lote) : vacasDoD0(lote);
          final feitas = _us ? ultrassonsDo(lote) : implantesDo(lote);
          final campo = _us ? 'resultado' : 'status';
          final cont = <String, int>{};
          for (final a in todas) {
            var s = txt(feitas[a['id']]?[campo]);
            if (_us && s.isNotEmpty && s != 'Vazia') s = 'Prenha';
            if (s.isNotEmpty) cont[s] = (cont[s] ?? 0) + 1;
          }
          final legenda = _us ? const {'Vazia': Color(0xFF2E7D32), 'Prenha': Color(0xFF6A3FA0)} : coresD0;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Lote ${txt(lote['nome'])} · D0 ${br(lote['inicio'])}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                todas.isEmpty
                    ? 'Lote sem vacas: leia o brinco para incluir.'
                    : (faltam.isEmpty
                          ? 'Todas com o ${_us ? 'ultrassom' : 'D0'} lançado (${todas.length}).'
                          : 'Faltam ${faltam.length} de ${todas.length}'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: todas.isNotEmpty && faltam.isEmpty ? Cores.sucesso : const Color(0xFFB45F06),
                ),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: todas.isEmpty ? 0 : (todas.length - faltam.length) / todas.length,
                  minHeight: 10,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final e in legenda.entries)
                    Chip(
                      avatar: CircleAvatar(backgroundColor: e.value, radius: 6),
                      label: Text('${e.key}: ${cont[e.key] ?? 0}'),
                    ),
                ],
              ),
              DateField(
                label: _us ? 'Data do ultrassom' : 'Data do D0',
                value: _data,
                obrigatorio: true,
                permitirFuturo: false,
                onChanged: (v) => setState(() => _data = v!),
              ),
              if (_mensagem != null)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: _cor, borderRadius: BorderRadius.circular(14)),
                  child: Text(
                    _mensagem!,
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                ),
              const SizedBox(height: 12),
              if (_atual == null)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(20)),
                  child: Column(
                    children: [
                      const Icon(Icons.contactless_outlined, size: 72, color: Cores.laranja),
                      const SizedBox(height: 8),
                      Text(
                        '${_us ? 'Ultrassom' : 'D0'}:\nencoste o bastão no brinco',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        key: const Key('d0-digitar'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Cores.laranja,
                          foregroundColor: Cores.azul,
                          minimumSize: const Size.fromHeight(64),
                        ),
                        onPressed: _digitar,
                        icon: const Icon(Icons.dialpad, size: 28),
                        label: const Text('DIGITAR Nº DO BRINCO'),
                      ),
                    ],
                  ),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(16)),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Brinco ${_atual!['brinco']}',
                              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900),
                            ),
                            Text(
                              [
                                txt(_atual!['categoria']),
                                if (feitas[_atual!['id']] case final f?) 'já lançada: ${f[campo]}',
                              ].where((x) => x.isNotEmpty).join(' · '),
                              style: const TextStyle(color: Colors.white70, fontSize: 16),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Trocar animal',
                        iconSize: 32,
                        color: Colors.white,
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _atual = null),
                      ),
                    ],
                  ),
                ),
                if (_us) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: FilledButton(
                      key: const Key('us-Vazia'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _corDe('Vazia'),
                        minimumSize: const Size.fromHeight(72),
                      ),
                      onPressed: () => _lancar('Vazia'),
                      child: const Text(
                        'VAZIA · VAI PARA O IMPLANTE',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                  const Text('PRENHA · quantos meses?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 6),
                  LayoutBuilder(
                    builder: (context, c) {
                      final opcoes = [
                        for (final o in opcoesUsD0)
                          if (o != 'Vazia') o,
                      ];
                      final largura = (c.maxWidth - 8 * 2) / 3;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final o in opcoes)
                            SizedBox(
                              width: largura,
                              child: FilledButton(
                                key: Key('us-$o'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: _corDe(o),
                                  minimumSize: const Size.fromHeight(64),
                                ),
                                onPressed: () => _lancar(o),
                                child: Text(
                                  o.replaceFirst('Prenha ', ''),
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Prenha fica fora do implante e a gestação vai para a ficha da vaca.',
                    style: TextStyle(color: Colors.black54),
                  ),
                ] else ...[
                  const SizedBox(height: 10),
                  const Text('ECC (opcional)', style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final n in const [2.0, 2.5, 3.0, 3.5, 4.0, 4.5])
                        ChoiceChip(
                          label: Text(n.toStringAsFixed(1).replaceAll('.', ','), style: const TextStyle(fontSize: 18)),
                          selected: _ecc == n,
                          onSelected: (s) => setState(() => _ecc = s ? n : null),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final e in coresD0.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: FilledButton(
                        key: Key('d0-${e.key}'),
                        style: FilledButton.styleFrom(backgroundColor: e.value, minimumSize: const Size.fromHeight(72)),
                        onPressed: () => _lancar(e.key),
                        child: Text(
                          e.key.toUpperCase(),
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                ],
              ],
              if (faltam.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Faltam (toque no brinco)',
                  style: TextStyle(fontWeight: FontWeight.w800, color: Colors.blue.shade800),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final a in faltam)
                      ActionChip(
                        avatar: const Icon(Icons.touch_app, size: 18, color: Color(0xFF1F6FB2)),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFF1F6FB2), width: 1.5),
                        label: Text(
                          txt(a['brinco']),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1F6FB2)),
                        ),
                        onPressed: () => _receber(txt(a['brinco']), animal: a),
                      ),
                  ],
                ),
              ],
              if (feitas.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('Lançadas', style: TextStyle(fontWeight: FontWeight.w800)),
                for (final a in todas.where((a) => feitas.containsKey(a['id'])))
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(backgroundColor: _corDe(txt(feitas[a['id']]![campo])), radius: 8),
                    title: Text('Brinco ${a['brinco']}'),
                    subtitle: Text(
                      [
                        txt(feitas[a['id']]![campo]),
                        if (feitas[a['id']]!['ecc'] case final num e)
                          'ECC ${e.toStringAsFixed(1).replaceAll('.', ',')}',
                        br(feitas[a['id']]!['data']),
                      ].join(' · '),
                    ),
                    trailing: const Icon(Icons.edit, size: 18),
                    onTap: () => _receber(txt(a['brinco']), animal: a),
                  ),
              ],
            ],
          );
        },
      )),
    );
  }
}
