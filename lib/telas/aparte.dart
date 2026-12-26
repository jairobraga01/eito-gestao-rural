import 'package:material_ui/material_ui.dart';

import '../dados/aparte.dart';
import '../dados/db.dart';
import '../dispositivos/leitor_teclado.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/barra_sincronia.dart';
import '../widgets/teclado_grande.dart';
import 'animais.dart' show FichaAnimalPage;

/// Cores das porteiras, na ordem das regras.
const _coresPorteira = [
  Color(0xFF1565C0),
  Color(0xFF2E7D32),
  Color(0xFFE65100),
  Color(0xFF6A1B9A),
  Color(0xFF00838F),
  Color(0xFFAD1457),
  Color(0xFF4E342E),
  Color(0xFF37474F),
];

Color corDaPorteira(int indice) => indice < 0 ? Colors.grey.shade700 : _coresPorteira[indice % _coresPorteira.length];

/// Planejamento do aparte: regras (a primeira que o animal atender vale),
/// prévia de quantos vão para cada porteira e botão para começar no curral.
class ApartePage extends StatefulWidget {
  const ApartePage({super.key});

  @override
  State<ApartePage> createState() => _ApartePageState();
}

class _ApartePageState extends State<ApartePage> {
  late List<RegraAparte> regras = regrasAparte();
  bool mudou = false;

  Future<void> _salvar() async {
    await salvarRegrasAparte(regras);
    if (!mounted) return;
    setState(() => mudou = false);
    avisar(context, 'Regras do aparte salvas.');
  }

  Future<void> _editar([int? i]) async {
    final r = await showDialog<RegraAparte>(
      context: context,
      builder: (_) => _RegraDialog(inicial: i == null ? null : regras[i]),
    );
    if (r == null) return;
    setState(() {
      i == null ? regras.add(r) : regras[i] = r;
      mudou = true;
    });
  }

  void _mover(int i, int d) {
    final j = i + d;
    if (j < 0 || j >= regras.length) return;
    setState(() {
      final r = regras.removeAt(i);
      regras.insert(j, r);
      mudou = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    return Scaffold(
      appBar: AppBar(title: const Text('Aparte planejado'), actions: [
        if (mudou) TextButton.icon(onPressed: _salvar, icon: const Icon(Icons.save), label: const Text('SALVAR')),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _editar(),
        icon: const Icon(Icons.add),
        label: const Text('Nova regra'),
      ),
      body: AoMudar<Map<int, List<Reg>>>(
        carregar: () async => previaAparte(regras, hoje),
        builder: (context, previa) => ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          const Text(
            'Monte as regras do aparte. No curral, ao ler o brinco, o app mostra a porteira do animal. '
            'Vale a primeira regra que o animal atender, de cima para baixo. Se a balança mandar o peso, '
            'o app grava a pesagem e usa o peso do dia.',
            style: TextStyle(fontSize: 15, height: 1.35),
          ),
          gap,
          if (regras.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Vazio('Nenhuma regra ainda. Exemplo: "Peso ≥ 450 kg → lote Engorda", "Fêmeas vazias → lote Descarte".',
                  icone: Icons.alt_route),
            ),
          for (final (i, r) in regras.indexed)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: corDaPorteira(i),
                  child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
                title: Text(r.descricao, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('→ ${DestinoAparte(i, r).porteira}'
                    '${r.loteId == null ? ' (não muda o lote)' : ''} · ${previa[i]?.length ?? 0} animais'),
                onTap: () => _editar(i),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(icon: const Icon(Icons.arrow_upward), onPressed: i == 0 ? null : () => _mover(i, -1)),
                  IconButton(
                      icon: const Icon(Icons.arrow_downward),
                      onPressed: i == regras.length - 1 ? null : () => _mover(i, 1)),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => setState(() {
                      regras.removeAt(i);
                      mudou = true;
                    }),
                  ),
                ]),
              ),
            ),
          if (regras.isNotEmpty) ...[
            ListTile(
              leading: CircleAvatar(backgroundColor: corDaPorteira(-1), child: const Icon(Icons.remove, color: Colors.white)),
              title: const Text('Não atendem nenhuma regra'),
              subtitle: Text('${previa[-1]?.length ?? 0} animais ficam onde estão'),
            ),
            gap,
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64), backgroundColor: Cores.azul),
              onPressed: () async {
                if (mudou) await _salvar();
                if (!context.mounted) return;
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AparteCurralPage()));
              },
              icon: const Icon(Icons.contactless_outlined, size: 30),
              label: const Text('COMEÇAR O APARTE NO CURRAL', style: TextStyle(fontSize: 18)),
            ),
          ],
        ]),
      ),
    );
  }
}

class _RegraDialog extends StatefulWidget {
  const _RegraDialog({this.inicial});
  final RegraAparte? inicial;

  @override
  State<_RegraDialog> createState() => _RegraDialogState();
}

class _RegraDialogState extends State<_RegraDialog> {
  late String criterio = widget.inicial?.criterio ?? 'peso_min';
  late final valor = TextEditingController(
      text: widget.inicial?.valor == null ? '' : numeroBr(widget.inicial!.valor!, casas: widget.inicial!.valor! % 1 == 0 ? 0 : 2));
  late String? texto = widget.inicial?.texto;
  late int? loteId = widget.inicial?.loteId;
  late final porteira = TextEditingController(text: widget.inicial?.porteira ?? '');
  List<Reg> lotes = [];

  @override
  void initState() {
    super.initState();
    Db.lotes(soAtivos: true).then((l) {
      if (mounted) setState(() => lotes = l);
    });
  }

  @override
  void dispose() {
    valor.dispose();
    porteira.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final precisaNumero = criteriosComNumero.contains(criterio);
    final opcoesTexto = criterio == 'sexo'
        ? const ['M', 'F']
        : (criterio == 'categoria' ? [...categoriasF, ...categoriasM] : const <String>[]);
    if (opcoesTexto.isNotEmpty && !opcoesTexto.contains(texto)) texto = opcoesTexto.first;
    return AlertDialog(
      title: const Text('Regra do aparte'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: criterio,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Quem vai'),
              items: [for (final e in criteriosAparte.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() => criterio = v ?? criterio),
            ),
            if (precisaNumero) ...[
              gap,
              TextField(
                controller: valor,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Valor'),
              ),
            ],
            if (opcoesTexto.isNotEmpty) ...[
              gap,
              DropdownButtonFormField<String>(
                initialValue: texto,
                isExpanded: true,
                decoration: InputDecoration(labelText: criterio == 'sexo' ? 'Sexo' : 'Categoria'),
                items: [
                  for (final o in opcoesTexto)
                    DropdownMenuItem(value: o, child: Text(o == 'M' ? 'Macho' : (o == 'F' ? 'Fêmea' : o))),
                ],
                onChanged: (v) => setState(() => texto = v),
              ),
            ],
            gap,
            DropdownButtonFormField<int?>(
              initialValue: lotes.any((l) => l['id'] == loteId) ? loteId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Vai para o lote'),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('Não muda o lote (só separa)')),
                for (final l in lotes) DropdownMenuItem<int?>(value: l['id'] as int, child: Text(txt(l['nome']))),
              ],
              onChanged: (v) => setState(() => loteId = v),
            ),
            gap,
            TextField(textCapitalization: TextCapitalization.sentences, 
              controller: porteira,
              decoration: const InputDecoration(
                  labelText: 'Porteira ou curral (opcional)', hintText: 'Ex.: Porteira 2, Curral do fundo'),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            final n = lerNumero(valor.text);
            if (precisaNumero && n == null) {
              avisar(context, 'Informe o valor.');
              return;
            }
            Navigator.pop(
              context,
              RegraAparte(
                criterio: criterio,
                valor: precisaNumero ? n : null,
                texto: opcoesTexto.isEmpty ? null : texto,
                loteId: loteId,
                porteira: porteira.text.trim(),
              ),
            );
          },
          child: const Text('OK'),
        ),
      ],
    );
  }
}

/// Aparte no curral: leu o brinco, mostra a porteira em letra grande.
class AparteCurralPage extends StatefulWidget {
  const AparteCurralPage({super.key});

  @override
  State<AparteCurralPage> createState() => _AparteCurralPageState();
}

class _AparteCurralPageState extends State<AparteCurralPage> {
  VoidCallback? _cancelar;
  final regras = regrasAparte();
  Reg? animal;
  DestinoAparte? destino;
  double? pesoHoje;
  String? aviso;
  bool ocupado = false;

  @override
  void initState() {
    super.initState();
    _cancelar = LeitorTeclado.instancia.assinar(_aoLer);
  }

  @override
  void dispose() {
    _cancelar?.call();
    super.dispose();
  }

  void _aoLer(String leitura) {
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    if (parecePeso(leitura)) {
      final p = lerNumero(leituraParaVisor(leitura) ?? leitura);
      if (animal == null || p == null) {
        setState(() => aviso = 'Chegou um peso, mas falta ler o brinco primeiro.');
      } else {
        _pesar(p);
      }
      return;
    }
    _receber(leitura);
  }

  Future<void> _receber(String codigo) async {
    if (ocupado) return;
    // Leu outro brinco sem confirmar: o anterior fica como estava.
    final a = await Db.buscarPorCodigo(codigo, soDestaFazenda: true);
    if (!mounted) return;
    if (a == null) {
      setState(() {
        animal = null;
        destino = null;
        aviso = 'Brinco $codigo não encontrado nesta propriedade.';
      });
      return;
    }
    if ((a['status'] ?? 'Ativo') != 'Ativo') {
      setState(() {
        animal = null;
        destino = null;
        aviso = 'Brinco $codigo já saiu do rebanho (${a['status']}).';
      });
      return;
    }
    final hoje = hojeIso();
    setState(() {
      animal = a;
      pesoHoje = null;
      destino = destinoAparte(a, regras, hoje);
      aviso = apartadosHoje(hoje).containsKey(a['id']) ? 'Este animal já passou no aparte hoje.' : null;
    });
  }

  /// O peso fica no visor (a balança manda várias leituras enquanto o animal
  /// se ajeita); só é gravado ao confirmar, uma vez por animal.
  void _pesar(double peso) {
    final a = animal;
    if (a == null) return;
    if (peso <= 0 || peso > 2000) {
      setState(() => aviso = 'Peso de ${kg(peso)} fora do normal: confira a balança.');
      return;
    }
    final hoje = hojeIso();
    setState(() {
      pesoHoje = peso;
      destino = destinoAparte(a, regras, hoje, pesoAgora: peso);
      aviso = 'Peso ${kg(peso)}: grava ao confirmar.';
    });
  }

  /// Grava a pesagem do aparte; se o animal já foi pesado no aparte hoje, substitui.
  Future<void> _gravarPeso(int id, double peso, String hoje) async {
    final ja = Db.registros('pesagens')
        .where((p) => p['animal_id'] == id && p['data'] == hoje && p['evento'] == 'Aparte')
        .firstOrNull;
    if (ja != null) {
      await Db.atualizar('pesagens', ja['id'] as int, {'peso': peso});
    } else {
      await Db.registrarPesagem(id, peso, evento: 'Aparte', data: hoje);
    }
  }

  Future<void> _confirmar({int? outroLote, bool usarOutro = false}) async {
    final a = animal;
    if (a == null) return;
    setState(() => ocupado = true);
    final hoje = hojeIso();
    var d = destino;
    if (usarOutro) {
      d = DestinoAparte(-1, RegraAparte(criterio: 'todos', loteId: outroLote));
    }
    final peso = pesoHoje;
    if (peso != null) await _gravarPeso(a['id'] as int, peso, hoje);
    await apartar(a, d, hoje);
    if (!mounted) return;
    setState(() {
      ocupado = false;
      aviso = '${rotulo(a)} apartado${d?.loteId == null ? '' : ' para ${d!.porteira}'}. Leia o próximo brinco.';
      animal = null;
      destino = null;
      pesoHoje = null;
    });
  }

  Future<void> _outroLote() async {
    final lotes = await Db.lotes(soAtivos: true);
    if (!mounted) return;
    final escolha = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('Mandar para o lote'), children: [
        for (final l in lotes)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, l['id'] as int),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(txt(l['nome']), style: const TextStyle(fontSize: 18)),
            ),
          ),
      ]),
    );
    if (escolha != null) await _confirmar(outroLote: escolha, usarOutro: true);
  }

  Future<void> _digitar() async {
    final c = await pedirNumero(context, titulo: 'Número do brinco');
    if (c != null && c.trim().isNotEmpty) await _receber(c.trim());
  }

  Future<void> _digitarPeso() async {
    final c = await pedirNumero(context, titulo: 'Peso (kg)', decimal: true, sufixo: 'kg');
    final p = c == null ? null : lerNumero(c);
    if (p != null) _pesar(p);
  }

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    final a = animal;
    final d = destino;
    final cor = a == null ? Cores.olivaEscuro : corDaPorteira(d?.indice ?? -1);
    return Scaffold(
      appBar: AppBar(title: const Text('Aparte no curral'), actions: [
        IconButton(
          tooltip: 'Recomeçar o aparte de hoje',
          icon: const Icon(Icons.restart_alt),
          onPressed: () async {
            if (await confirmar(context, 'Recomeçar o aparte?', 'Zera a contagem de hoje. Os lotes já mudados continuam.')) {
              await zerarAparteDoDia(hoje);
            }
          },
        ),
      ]),
      body: comBarraSincronia(AoMudar<(Map<int, int>, Map<int, List<Reg>>)>(
        carregar: () async => (apartadosHoje(hoje), previaAparte(regras, hoje)),
        builder: (context, dados) {
          final (feitos, previa) = dados;
          final total = previa.values.fold<int>(0, (s, l) => s + l.length);
          final porRegra = <int, int>{};
          for (final v in feitos.values) {
            porRegra[v] = (porRegra[v] ?? 0) + 1;
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (regras.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Nenhuma regra salva: todos os animais ficam onde estão. Monte as regras em "Aparte planejado".',
                    style: TextStyle(color: Cores.alerta, fontSize: 16)),
              ),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(20)),
              child: a == null
                  ? Column(children: [
                      const Icon(Icons.contactless_outlined, size: 72, color: Cores.laranja),
                      const SizedBox(height: 8),
                      const Text('Encoste o bastão no brinco',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: Cores.laranja, foregroundColor: Cores.azul, minimumSize: const Size.fromHeight(64)),
                        onPressed: _digitar,
                        icon: const Icon(Icons.dialpad, size: 28),
                        label: const Text('DIGITAR Nº DO BRINCO'),
                      ),
                    ])
                  : Column(children: [
                      Text(rotulo(a),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                      Text(
                          [
                            txt(a['categoria']),
                            if (a['lote_nome'] != null) 'lote ${a['lote_nome']}',
                            if (pesoHoje != null) 'pesou ${kg(pesoHoje)} hoje' else if (a['ultimo_peso'] is num) 'último peso ${kg(a['ultimo_peso'] as num)}',
                          ].where((s) => s.isNotEmpty).join(' · '),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 16)),
                      const SizedBox(height: 12),
                      const Text('VAI PARA', style: TextStyle(color: Colors.white70, fontSize: 16, letterSpacing: 1)),
                      FittedBox(
                        child: Text(d == null ? 'FICA NO LOTE' : d.porteira.toUpperCase(),
                            style: const TextStyle(color: Colors.white, fontSize: 54, fontWeight: FontWeight.w900)),
                      ),
                      if (d != null)
                        Text('Regra ${d.indice + 1}: ${d.regra.descricao}',
                            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
                    ]),
            ),
            if (aviso != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(aviso!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              ),
            if (a != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(72), backgroundColor: Cores.sucesso),
                onPressed: ocupado ? null : _confirmar,
                icon: const Icon(Icons.check_circle, size: 32),
                label: const Text('CONFIRMAR E PRÓXIMO', style: TextStyle(fontSize: 20)),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    onPressed: ocupado ? null : _digitarPeso,
                    icon: const Icon(Icons.monitor_weight_outlined),
                    label: const Text('PESO'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    onPressed: ocupado ? null : _outroLote,
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('OUTRO LOTE'),
                  ),
                ),
              ]),
              TextButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FichaAnimalPage(a['id'] as int))),
                child: const Text('Ver ficha do animal'),
              ),
            ],
            const SizedBox(height: 20),
            Text('Andamento de hoje: ${feitos.length} de $total', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: total == 0 ? 0 : (feitos.length / total).clamp(0, 1).toDouble(), minHeight: 10),
            const SizedBox(height: 8),
            for (final (i, r) in regras.indexed)
              ListTile(
                dense: true,
                leading: CircleAvatar(radius: 12, backgroundColor: corDaPorteira(i)),
                title: Text(DestinoAparte(i, r).porteira),
                trailing: Text('${porRegra[i] ?? 0} de ${previa[i]?.length ?? 0}', style: const TextStyle(fontSize: 16)),
              ),
            if (porRegra.containsKey(-1) || previa.containsKey(-1))
              ListTile(
                dense: true,
                leading: CircleAvatar(radius: 12, backgroundColor: corDaPorteira(-1)),
                title: const Text('Fica no lote / outro lote'),
                trailing: Text('${porRegra[-1] ?? 0}', style: const TextStyle(fontSize: 16)),
              ),
          ]);
        },
      )),
    );
  }
}
