import 'package:flutter/material.dart';

import '../dados/db.dart';
import '../dados/analises_ia.dart' show IatfDaVaca, iatfDaVaca;
import '../dados/gestao.dart' show Genealogia;
import '../dados/iatf.dart' show SituacaoIatf;
import '../dados/manejo.dart' show intervaloEntrePartos, partosDaVaca;
import '../dispositivos/leitor_teclado.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/foto_animal.dart';
import '../dados/planos.dart';
import '../dados/pnib.dart' show dispositivosPnib;
import '../dados/cadastro_animal.dart';
import 'base.dart';
import 'ficha_animal.dart' show FichaCurral;
import 'mover.dart';
import 'andrologico.dart' show AndrologicoPage;
import 'cadastro_animal.dart';
import 'peso_fita.dart';
import 'protocolos.dart' show ProtocoloResultadoPage;
import 'rastreio.dart';
import 'reproducao.dart';
import 'sanidade.dart';
import 'vendas.dart';
import 'importar_animais.dart';

// ======================= Lista de animais =======================

class AnimaisPage extends StatefulWidget {
  const AnimaisPage({super.key});

  @override
  State<AnimaisPage> createState() => _AnimaisPageState();
}

class _AnimaisPageState extends State<AnimaisPage> {
  String busca = '';
  bool soAtivos = true;
  String? sexo;
  String ordem = 'Número';
  bool buscando = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Pagina(
      titulo: 'Animais',
      acoes: [
        if (!Db.ehCampo)
          IconButton(
            tooltip: 'Importar animais de planilha',
            icon: const Icon(Icons.upload_file),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ImportarAnimaisPage())),
          ),
        IconButton(
          tooltip: 'Mover animais de lote, piquete ou propriedade',
          icon: const Icon(Icons.swap_horiz),
          onPressed: () async {
            final r = await pickAnimais(context, titulo: 'Animais para mover');
            if (r == null || r.isEmpty || !context.mounted) return;
            Navigator.push(context, MaterialPageRoute(builder: (_) => MoverAnimaisPage(animais: r)));
          },
        ),
        IconButton(
          tooltip: 'Editar vários animais de uma vez',
          icon: const Icon(Icons.edit_note),
          onPressed: () async {
            final r = await pickAnimais(context, titulo: 'Animais para editar');
            if (r == null || r.isEmpty || !context.mounted) return;
            Navigator.push(context, MaterialPageRoute(builder: (_) => EditarVariosPage(animais: r)));
          },
        ),
        IconButton(
          tooltip: 'Para descarte',
          icon: const Icon(Icons.outbox_outlined),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ParaDescartePage(
                vender: (c, l) => Navigator.push(c, MaterialPageRoute(builder: (_) => SaidaFormPage(animais: l))),
                abrir: (c, a) => Navigator.push(c, MaterialPageRoute(builder: (_) => FichaAnimalPage(a['id'] as int))),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Buscar',
          icon: Icon(buscando ? Icons.close : Icons.search),
          onPressed: () => setState(() {
            buscando = !buscando;
            if (!buscando) busca = '';
          }),
        ),
      ],
      fab: const AcoesFab(),
      corpo: Column(
        children: [
          if (buscando)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Buscar por brinco, nome, lote ou raça',
                ),
                onChanged: (v) => setState(() => busca = v),
              ),
            ),
          Material(
            color: cs.surfaceContainer,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Row(
                children: [
                  Icon(Icons.sort_by_alpha, color: cs.onSurfaceVariant),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: ordem,
                      decoration: const InputDecoration(
                          labelText: 'Ordem', border: InputBorder.none, isDense: true),
                      items: [
                        for (final o in Db.ordens.keys) DropdownMenuItem(value: o, child: Text(o)),
                      ],
                      onChanged: (v) => setState(() => ordem = v ?? 'Número'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('Só ativos'),
                  selected: soAtivos,
                  onSelected: (v) => setState(() => soAtivos = v),
                ),
                ChoiceChip(
                  label: const Text('Todos'),
                  selected: sexo == null,
                  onSelected: (_) => setState(() => sexo = null),
                ),
                ChoiceChip(
                  label: const Text('Fêmeas'),
                  selected: sexo == 'F',
                  onSelected: (_) => setState(() => sexo = 'F'),
                ),
                ChoiceChip(
                  label: const Text('Machos'),
                  selected: sexo == 'M',
                  onSelected: (_) => setState(() => sexo = 'M'),
                ),
              ],
            ),
          ),
          Expanded(
            child: AoMudar<List<Reg>>(
              carregar: () => Db.animais(
                  busca: busca, sexo: sexo, soAtivos: soAtivos, ordem: Db.ordens[ordem] ?? 'numero'),
              builder: (context, lista) {
                if (lista.isEmpty) {
                  return const Vazio('Nenhum animal nesta propriedade.\nToque em + para cadastrar.',
                      icone: Icons.pets);
                }
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: lista.length + 1,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                        child: Text('${lista.length} animal(is)',
                            style: Theme.of(context).textTheme.labelMedium),
                      );
                    }
                    return AnimalTile(lista[i - 1]);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> menuNovoAnimal(BuildContext context) async {
  final op = await showModalBottomSheet<int>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.add_circle_outline),
            title: const Text('Cadastrar animal'),
            subtitle: const Text('Compra, animal já existente na fazenda'),
            onTap: () => Navigator.pop(c, 1),
          ),
          ListTile(
            leading: const Icon(Icons.child_friendly_outlined),
            title: const Text('Registrar nascimento'),
            subtitle: const Text('Cria nascida de uma vaca do rebanho'),
            onTap: () => Navigator.pop(c, 2),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted || op == null) return;
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => op == 1 ? const AnimalFormPage() : const NascimentoFormPage()),
  );
}

class AnimalTile extends StatelessWidget {
  const AnimalTile(this.a, {super.key});
  final Reg a;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ativo = a['status'] == 'Ativo';
    final partes = [
      txt(a['categoria']).isEmpty ? 'Sem categoria' : txt(a['categoria']),
      txt(a['raca']),
      if (txt(a['lote_nome']).isNotEmpty) 'Lote ${a['lote_nome']}',
      if (txt(a['piquete_nome']).isNotEmpty) 'Piquete/Pasto ${a['piquete_nome']}',
      idade(a['nascimento']),
      if (a['ultimo_peso'] != null) kg(a['ultimo_peso'] as num),
    ].where((x) => x.isNotEmpty);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: a['sexo'] == 'F' ? Colors.pink.shade50 : Colors.blue.shade50,
        child: Icon(a['sexo'] == 'F' ? Icons.female : Icons.male,
            color: a['sexo'] == 'F' ? Colors.pink : Colors.blue),
      ),
      title: Row(children: [
        Flexible(child: Text(rotulo(a), style: TextStyle(color: ativo ? null : cs.outline))),
        if (ativo && a['descarte'] == true) ...[
          const SizedBox(width: 6),
          const Icon(Icons.outbox_outlined, size: 16, color: Cores.alerta),
        ],
      ]),
      subtitle: Text(partes.join(' · ')),
      trailing: ativo ? const Icon(Icons.chevron_right) : Chip(label: Text(txt(a['status']))),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => FichaAnimalPage(a['id'] as int)),
      ),
    );
  }
}

// ======================= Cadastro / edição =======================

class AnimalFormPage extends StatefulWidget {
  const AnimalFormPage({super.key, this.animal, this.codigoLido});
  final Reg? animal;

  /// Código lido pelo bastão (ou digitado) que não foi encontrado no rebanho.
  final String? codigoLido;

  @override
  State<AnimalFormPage> createState() => _AnimalFormPageState();
}

class _AnimalFormPageState extends State<AnimalFormPage> {
  late final brinco = TextEditingController(text: txt(widget.animal?['brinco']));
  late final nome = TextEditingController(text: txt(widget.animal?['nome']));
  late final raca = TextEditingController(text: txt(widget.animal?['raca']));
  late final pai = TextEditingController(text: txt(widget.animal?['pai']));
  late final obs = TextEditingController(text: txt(widget.animal?['obs']));
  late final rfid = TextEditingController(text: txt(widget.animal?['rfid']));
  late final sisbov = TextEditingController(text: txt(widget.animal?['sisbov']));
  late String? pnibDispositivo = widget.animal?['pnib_dispositivo'] as String?;
  late String? pnibData = widget.animal?['pnib_data'] as String?;
  late bool importado = widget.animal?['importado'] == true;
  final peso = TextEditingController();
  late final rgn = TextEditingController(text: txt(widget.animal?['rgn']));
  late final rgd = TextEditingController(text: txt(widget.animal?['rgd']));
  late final marca = TextEditingController(text: txt(widget.animal?['marca']));
  late final pesoEntrada = TextEditingController(text: txt(widget.animal?['peso_entrada']).replaceAll('.', ','));
  late final valorEntrada = TextEditingController(text: txt(widget.animal?['valor_entrada']).replaceAll('.', ','));
  late String? pelagem = widget.animal?['pelagem'] as String?;
  late String? grauSangue = widget.animal?['grau_sangue'] as String?;
  late String? dentes = widget.animal?['dentes'] as String?;
  late String? dataEntrada = widget.animal?['data_entrada'] as String?;
  late bool quarentena = !editando;
  late bool maisDados = [pelagem, grauSangue, dentes, widget.animal?['rgn'], widget.animal?['rgd'], widget.animal?['marca'],
    widget.animal?['data_entrada']].any((x) => txt(x).isNotEmpty);
  VoidCallback? _cancelarLeitor;

  late String sexo = txt(widget.animal?['sexo']).isEmpty ? 'F' : txt(widget.animal?['sexo']);
  late String? nascimento = widget.animal?['nascimento'] as String?;
  late String? categoria = widget.animal?['categoria'] as String?;
  late String? origem = (widget.animal?['origem'] as String?) ?? 'Compra';
  late String status = (widget.animal?['status'] as String?) ?? 'Ativo';
  Reg? mae;
  late int? loteId = widget.animal?['lote_id'] as int?;
  late int? piqueteId = widget.animal?['piquete_id'] as int?;
  List<Reg> lotes = [], piquetes = [];
  bool categoriaManual = false;
  bool salvando = false;

  bool get editando => widget.animal != null;

  @override
  void initState() {
    super.initState();
    final c = widget.codigoLido;
    if (c != null) {
      // Brinco eletrônico (RFID) tem 15 dígitos; o brinco visual é curto.
      (RegExp(r'^\d{15}$').hasMatch(c) ? rfid : brinco).text = c;
    }
    // Encostou o bastão com esta tela aberta: preenche o brinco eletrônico.
    _cancelarLeitor = LeitorTeclado.instancia.assinar((leitura) {
      if (parecePeso(leitura)) return;
      setState(() => rfid.text = leitura.trim());
      // O bastão "digita" no campo que estiver com o cursor: tira de lá.
      Future.delayed(const Duration(milliseconds: 150), () {
        if (!mounted) return;
        for (final c in [brinco, nome, raca, pai, obs, sisbov, peso]) {
          if (c.text.endsWith(leitura.trim())) {
            c.text = c.text.substring(0, c.text.length - leitura.trim().length);
          }
        }
      });
    });
    categoriaManual = editando;
    final maeId = widget.animal?['mae_id'];
    if (maeId != null) {
      mae = {'id': maeId, 'brinco': widget.animal?['mae_brinco'] ?? '?', 'nome': widget.animal?['mae_nome']};
    }
    categoria ??= sugerirCategoria(sexo, nascimento);
    Db.lotes().then((v) {
      if (mounted) setState(() => lotes = v.where((l) => Db.loteAtivo(l) || l['id'] == loteId).toList());
    });
    Db.piquetes().then((v) {
      if (mounted) setState(() => piquetes = v);
    });
  }

  @override
  void dispose() {
    _cancelarLeitor?.call();
    for (final c in [brinco, nome, raca, pai, obs, rfid, sisbov, peso, rgn, rgd, marca, pesoEntrada, valorEntrada]) {
      c.dispose();
    }
    super.dispose();
  }

  void _recalcularCategoria() {
    if (!categoriaManual) categoria = sugerirCategoria(sexo, nascimento);
    final validas = sexo == 'F' ? categoriasF : categoriasM;
    if (!validas.contains(categoria)) categoria = sugerirCategoria(sexo, nascimento);
  }

  Future<void> salvar() async {
    final antes = (widget.animal?['status'] as String?) ?? 'Ativo';
    if (editando && status != antes) {
      // A saída (venda, morte) tem valor e data: mudar só a situação deixa a venda sem o animal.
      if (antes == 'Ativo') {
        avisar(context, 'Para tirar do rebanho, use Venda/Saída na ficha do animal.');
        return;
      }
      if (widget.animal?['saida_id'] != null) {
        avisar(context, 'Para voltar ao rebanho, exclua a saída em Vendas ou Mortes/Outras Causas.');
        return;
      }
    }
    final trava = editando && !(status == 'Ativo' && antes != 'Ativo') ? null : bloqueioDeAnimais(hojeIso());
    if (trava != null) {
      avisar(context, trava);
      return;
    }
    if (brinco.text.trim().isEmpty) {
      avisar(context, 'Informe o número do brinco.');
      return;
    }
    // "7" e "07" (ou "A-7" e "A07") são o mesmo brinco: não deixa repetir.
    final k = Db.codigoBrinco(brinco.text);
    final igual = Db.registros('animais').where((x) =>
        x['status'] == 'Ativo' &&
        x['id'] != widget.animal?['id'] &&
        x['propriedade_id'] == Db.pid &&
        Db.codigoBrinco(txt(x['brinco'])) == k).firstOrNull;
    if (igual != null && status == 'Ativo') {
      avisar(context, 'O brinco ${brinco.text.trim()} é o mesmo do animal ${igual['brinco']} (zeros e traços não contam).');
      return;
    }
    if (mae != null && mae!['id'] == widget.animal?['id']) {
      avisar(context, 'O animal não pode ser mãe dele mesmo.');
      return;
    }
    final pesoDigitado = lerNumero(peso.text);
    if (pesoDigitado != null && (pesoDigitado <= 0 || pesoDigitado > 2000)) {
      avisar(context, 'Peso fora do normal (de 1 a 2.000 kg).');
      return;
    }
    if (nascimento != null && nascimento!.compareTo(hojeIso()) > 0) {
      avisar(context, 'A data de nascimento está no futuro.');
      return;
    }
    setState(() => salvando = true);
    final v = <String, Object?>{
      'brinco': brinco.text.trim(),
      'rfid': nulo(rfid.text),
      'sisbov': nulo(sisbov.text),
      'pnib_dispositivo': nulo(sisbov.text) == null ? null : pnibDispositivo,
      'pnib_data': nulo(sisbov.text) == null ? null : (pnibData ?? (txt(widget.animal?['sisbov']) == sisbov.text.trim() ? null : hojeIso())),
      'importado': importado,
      'nome': nulo(nome.text),
      'sexo': sexo,
      'raca': nulo(raca.text),
      'categoria': categoria,
      'nascimento': nascimento,
      'mae_id': mae?['id'],
      'pai': nulo(pai.text),
      'lote_id': loteId,
      'piquete_id': piqueteId,
      'origem': origem,
      'obs': nulo(obs.text),
      'pelagem': pelagem,
      'grau_sangue': grauSangue,
      'dentes': dentes,
      'rgn': nulo(rgn.text),
      'rgd': nulo(rgd.text),
      'marca': nulo(marca.text),
      'data_entrada': origem == 'Nascimento' ? null : dataEntrada,
      'peso_entrada': origem == 'Nascimento' ? null : lerNumero(pesoEntrada.text),
      'valor_entrada': origem == 'Nascimento' ? null : lerNumero(valorEntrada.text),
    };
    try {
      if (editando) {
        v['status'] = status;
        if (status == 'Ativo') v['saida_id'] = null;
        final a = widget.animal!;
        // Brinco caiu e trocou: o número antigo fica guardado e continua achando o animal.
        final antigos = trocaDeBrinco(Db.registro('animais', a['id']) ?? a, brinco.text.trim(), hojeIso());
        if (antigos != null) v['brincos_antigos'] = antigos;
        // Trocou de piquete: como Mover, registra a saída e a entrada no
        // histórico de pastagem (rodízio, mapa de pastejo, "ocupado desde").
        final atual = Db.registro('animais', a['id']) ?? a;
        if ((atual['piquete_id'] as num?)?.toInt() != piqueteId) {
          await Db.moverAnimais([atual], {'piquete_id': piqueteId}, hojeIso());
          v.remove('piquete_id');
        }
        v.addAll(Db.movimentoAoEditar(Db.registro('animais', a['id']) ?? a, v, hojeIso()) ?? const {});
        await Db.atualizar('animais', a['id'] as int, v);
      } else {
        v['status'] = 'Ativo';
        v['propriedade_id'] = Db.pid;
        v['criado_em'] = DateTime.now().toIso8601String();
        if (origem == 'Compra' && quarentena) {
          v['quarentena_ate'] = isoDe(DateTime.parse(dataEntrada ?? hojeIso()).add(const Duration(days: diasQuarentena)));
        }
        if (loteId != null || piqueteId != null) {
          v['movimentos'] = [{'data': dataEntrada ?? hojeIso(), 'lote_id': loteId, 'piquete_id': piqueteId}];
        }
        final id = await Db.inserir('animais', v);
        if (piqueteId != null) {
          await Db.inserir('pastagens', {
            'piquete_id': piqueteId,
            'data': dataEntrada ?? hojeIso(),
            'tipo': 'Entrada de animais',
            'quantidade': '1 cab.',
            'descricao': brinco.text.trim(),
          });
        }
        final p = lerNumero(peso.text);
        if (p != null && p > 0 && p <= 2000) {
          await Db.inserir('pesagens', {
            'animal_id': id,
            'data': hojeIso(),
            'peso': p,
            'evento': origem == 'Compra' ? 'Entrada' : 'Rotina',
          });
        }
      }
      if (mounted) Navigator.pop(context, true);
    } on RegistroDuplicado catch (e) {
      setState(() => salvando = false);
      if (!mounted) return;
      avisar(context, e.mensagem);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(editando ? 'Editar animal' : 'Cadastrar animal')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          campoTexto(brinco, 'Brinco / identificação *', foco: !editando),
          gap,
          TextField(
            controller: rfid,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Brinco eletrônico (RFID)',
              helperText: 'Encoste o bastão no brinco para preencher',
              prefixIcon: Icon(Icons.contactless_outlined),
            ),
          ),
          gap,
          TextField(
            controller: sisbov,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Número oficial (SISBOV / PNIB)',
              helperText: 'Identificação individual do MAPA, se o animal já tiver',
              prefixIcon: Icon(Icons.verified_outlined),
            ),
          ),
          if (sisbov.text.trim().isNotEmpty) ...[
            gap,
            escolha('Dispositivo (PNIB)', pnibDispositivo, dispositivosPnib, (v) => setState(() => pnibDispositivo = v)),
            gap,
            DateField(
              label: 'Identificado em',
              value: pnibData,
              permitirFuturo: false,
              onChanged: (v) => setState(() => pnibData = v),
            ),
          ],
          CheckboxListTile(
            value: importado,
            onChanged: (v) => setState(() => importado = v ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Animal importado (veio de outro país)'),
          ),
          gap,
          campoTexto(nome, 'Nome (opcional)'),
          gap,
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'F', label: Text('Fêmea'), icon: Icon(Icons.female)),
              ButtonSegment(value: 'M', label: Text('Macho'), icon: Icon(Icons.male)),
            ],
            selected: {sexo},
            onSelectionChanged: (s) => setState(() {
              sexo = s.first;
              _recalcularCategoria();
            }),
          ),
          gap,
          DateField(
            label: 'Data de nascimento',
            value: nascimento,
            permitirFuturo: false,
            onChanged: (v) => setState(() {
              nascimento = v;
              _recalcularCategoria();
            }),
          ),
          if (nascimento != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 12),
              child: Text('Idade: ${idade(nascimento)}'),
            ),
          gap,
          escolha('Categoria', categoria, sexo == 'F' ? categoriasF : categoriasM, (v) {
            setState(() {
              categoria = v;
              categoriaManual = true;
            });
          }),
          gap,
          campoTexto(raca, 'Raça'),
          gap,
          escolhaId('Lote', loteId, lotes, (v) => setState(() => loteId = v), vazio: 'Sem lote'),
          gap,
          escolhaId('Piquete/Pasto', piqueteId, piquetes, (v) => setState(() => piqueteId = v), vazio: 'Nenhum'),
          gap,
          AnimalField(
            label: 'Mãe',
            animal: mae,
            sexo: 'F',
            onChanged: (a) => setState(() => mae = a),
          ),
          if (mae != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => setState(() => mae = null), child: const Text('Remover mãe')),
            ),
          gap,
          campoTexto(pai, 'Pai (touro ou sêmen)'),
          gap,
          escolha('Origem', origem, const ['Compra', 'Nascimento', 'Outro'], (v) => setState(() => origem = v)),
          if (origem != 'Nascimento') ...[
            gap,
            DateField(
              label: 'Data de entrada na fazenda',
              value: dataEntrada,
              permitirFuturo: false,
              onChanged: (v) => setState(() => dataEntrada = v),
            ),
            gap,
            Row(children: [
              Expanded(child: campoTexto(pesoEntrada, 'Peso na entrada', numero: true, sufixo: 'kg')),
              const SizedBox(width: 12),
              Expanded(child: campoTexto(valorEntrada, r'Valor pago (R$)', numero: true)),
            ]),
          ],
          if (!editando && origem == 'Compra')
            CheckboxListTile(
              value: quarentena,
              onChanged: (v) => setState(() => quarentena = v ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Pôr em quarentena ($diasQuarentena dias)'),
              subtitle: const Text('Avisa na ficha para manter separado, vacinar e vermifugar'),
            ),
          if (!editando) ...[
            gap,
            campoTexto(peso, 'Peso atual (opcional)', numero: true, sufixo: 'kg'),
          ],
          gap,
          Card(
            margin: EdgeInsets.zero,
            child: ExpansionTile(
              initiallyExpanded: maisDados,
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Mais dados'),
              subtitle: const Text('Pelagem, grau de sangue, dentição, registro e marca'),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              children: [
                escolha('Pelagem', pelagem, pelagens, (v) => setState(() => pelagem = v)),
                gap,
                escolha('Grau de sangue', grauSangue, grausSangue, (v) => setState(() => grauSangue = v)),
                gap,
                escolha('Dentição', dentes, [for (final d in denticoes) d.$1], (v) => setState(() => dentes = v)),
                if (idadePelosDentes(dentes) case final t?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 12),
                    child: Row(children: [
                      Expanded(child: Text('Idade pelos dentes: $t')),
                      if (nascimento == null)
                        TextButton(
                          onPressed: () => setState(() {
                            nascimento = nascimentoPelosDentes(dentes, hojeIso());
                            _recalcularCategoria();
                          }),
                          child: const Text('Usar como nascimento'),
                        ),
                    ]),
                  ),
                gap,
                Row(children: [
                  Expanded(child: campoTexto(rgn, 'RGN (ABCZ)')),
                  const SizedBox(width: 12),
                  Expanded(child: campoTexto(rgd, 'RGD (ABCZ)')),
                ]),
                gap,
                campoTexto(marca, 'Marca a fogo / ferro'),
              ],
            ),
          ),
          if (editando) ...[
            gap,
            escolha('Situação', status, ['Ativo', ...statusPorSaida.values], (v) => setState(() => status = v!)),
          ],
          gap,
          campoTexto(obs, 'Observações', linhas: 3),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: salvando ? null : salvar,
            icon: const Icon(Icons.save),
            label: const Text('Salvar'),
          ),
        ],
      ),
    );
  }
}

// ======================= Nascimento =======================

/// Crias nascidas na propriedade, da mais nova para a mais velha.
class NascimentosPage extends StatelessWidget {
  const NascimentosPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Nascimentos',
      fab: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Registrar nascimento'),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NascimentoFormPage())),
      ),
      corpo: AoMudar<List<Reg>>(
        carregar: () async =>
            (await Db.animais(ordem: 'nascimento')).where((a) => a['origem'] == 'Nascimento').toList(),
        builder: (context, lista) {
          if (lista.isEmpty) {
            return const Vazio('Nenhum nascimento registrado.', icone: Icons.child_friendly_outlined);
          }
          final machos = lista.where((a) => a['sexo'] == 'M').length;
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 88),
            itemCount: lista.length + 1,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (c, i) => i == 0
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Text('${lista.length} nascimento(s) · ${lista.length - machos} fêmea(s) · $machos macho(s)'),
                  )
                : AnimalTile(lista[i - 1]),
          );
        },
      ),
    );
  }
}


class NascimentoFormPage extends StatefulWidget {
  const NascimentoFormPage({super.key, this.mae, this.reproducao});
  final Reg? mae;
  final Reg? reproducao;

  @override
  State<NascimentoFormPage> createState() => _NascimentoFormPageState();
}

class _NascimentoFormPageState extends State<NascimentoFormPage> {
  Reg? mae;
  Reg? servico;
  String data = hojeIso();
  String sexo = 'F';
  final brinco = TextEditingController();
  final nome = TextEditingController();
  final raca = TextEditingController();
  final pai = TextEditingController();
  final peso = TextEditingController();
  final obs = TextEditingController();
  int? loteId;
  List<Reg> lotes = [];
  bool salvando = false;

  @override
  void initState() {
    super.initState();
    servico = widget.reproducao;
    mae = widget.mae;
    if (mae != null) _completarMae(mae!);
    Db.lotes(soAtivos: true).then((v) {
      if (mounted) setState(() => lotes = v);
    });
  }

  @override
  void dispose() {
    for (final c in [brinco, nome, raca, pai, peso, obs]) {
      c.dispose();
    }
    super.dispose();
  }

  void _definirMae(Reg m) {
    setState(() {
      mae = m;
      if (!_usaServicoOriginal(m)) servico = null;
    });
    _completarMae(m);
  }

  /// O serviço recebido só vale enquanto a mãe for a mesma de quando a tela abriu.
  bool _usaServicoOriginal(Reg m) =>
      widget.reproducao != null && widget.reproducao!['femea_id'] == m['id'];

  Future<void> _completarMae(Reg m) async {
    final completo = await Db.animal(m['id'] as int);
    final rep = _usaServicoOriginal(m) ? widget.reproducao : await Db.reproducaoAberta(m['id'] as int);
    if (!mounted) return;
    setState(() {
      servico = rep;
      if (completo != null) {
        if (raca.text.isEmpty) raca.text = txt(completo['raca']);
        loteId ??= completo['lote_id'] as int?;
      }
      if (rep != null && pai.text.isEmpty) pai.text = txt(rep['touro']);
    });
  }

  Future<void> salvar() async {
    final trava = bloqueioDeAnimais(hojeIso(), novos: 1);
    if (trava != null) {
      avisar(context, trava);
      return;
    }
    if (mae == null) {
      avisar(context, 'Escolha a mãe.');
      return;
    }
    if (brinco.text.trim().isEmpty) {
      avisar(context, 'Informe o brinco da cria.');
      return;
    }
    if (data.compareTo(hojeIso()) > 0) {
      avisar(context, 'A data do parto está no futuro.');
      return;
    }
    final pn = lerNumero(peso.text);
    if (pn != null && pn > 0 && (pn < 10 || pn > 80)) {
      avisar(context, 'Peso ao nascer de ${numeroBr(pn)} kg fora do normal (10 a 80 kg). Confira a vírgula.');
      return;
    }
    setState(() => salvando = true);
    try {
      await Db.registrarNascimento(
        maeId: mae!['id'] as int,
        data: data,
        brinco: brinco.text.trim(),
        sexo: sexo,
        nome: nulo(nome.text),
        raca: nulo(raca.text),
        pai: nulo(pai.text),
        peso: lerNumero(peso.text),
        loteId: loteId,
        obs: nulo(obs.text),
        reproducaoId: servico?['id'] as int?,
      );
      if (!mounted) return;
      avisar(context, 'Nascimento registrado.');
      Navigator.pop(context, true);
    } on RegistroDuplicado catch (e) {
      setState(() => salvando = false);
      if (!mounted) return;
      avisar(context, e.mensagem);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Registrar nascimento')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AnimalField(label: 'Mãe *', animal: mae, sexo: 'F', onChanged: (a) => _definirMae(a!)),
          if (servico != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 12),
              child: Text(
                'Serviço vinculado: ${txt(servico!['tipo'])} em ${br(servico!['data'])}'
                '${servico!['parto_previsto'] != null ? ' · parto previsto ${br(servico!['parto_previsto'])}' : ''}',
              ),
            ),
          gap,
          DateField(label: 'Data do parto', value: data, obrigatorio: true, onChanged: (v) => setState(() => data = v!)),
          gap,
          campoTexto(brinco, 'Brinco da cria *'),
          gap,
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'F', label: Text('Fêmea'), icon: Icon(Icons.female)),
              ButtonSegment(value: 'M', label: Text('Macho'), icon: Icon(Icons.male)),
            ],
            selected: {sexo},
            onSelectionChanged: (s) => setState(() => sexo = s.first),
          ),
          gap,
          campoTexto(nome, 'Nome (opcional)'),
          gap,
          campoTexto(peso, 'Peso ao nascer', numero: true, sufixo: 'kg'),
          gap,
          campoTexto(raca, 'Raça'),
          gap,
          campoTexto(pai, 'Pai (touro ou sêmen)'),
          gap,
          escolhaId('Lote', loteId, lotes, (v) => setState(() => loteId = v), vazio: 'Sem lote'),
          gap,
          campoTexto(obs, 'Observações', linhas: 3),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: salvando ? null : salvar,
            icon: const Icon(Icons.save),
            label: const Text('Salvar nascimento'),
          ),
        ],
      ),
    );
  }
}

// ======================= Ficha do animal =======================

class _Ficha {
  _Ficha(this.a, this.filhos, this.pesagens, this.reproducoes, this.sanidade, this.saida);
  final Reg a;
  final List<Reg> filhos, pesagens, reproducoes, sanidade;
  final Reg? saida;
}

class FichaAnimalPage extends StatelessWidget {
  const FichaAnimalPage(this.id, {super.key});
  final int id;

  Future<_Ficha?> _carregar() async {
    final a = await Db.animal(id);
    if (a == null) return null;
    return _Ficha(
      a,
      await Db.filhos(id),
      await Db.pesagens(animalId: id),
      a['sexo'] == 'F' ? await Db.reproducoes(femeaId: id) : <Reg>[],
      await Db.sanidadeDoAnimal(id),
      a['saida_id'] == null ? null : await Db.saida(a['saida_id'] as int),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AoMudar<_Ficha?>(
      carregar: _carregar,
      builder: (context, f) {
        if (f == null) {
          return Scaffold(appBar: AppBar(), body: const Vazio('Animal não encontrado.'));
        }
        final a = f.a;
        final femea = a['sexo'] == 'F';
        void ir(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
        final ativo = a['status'] == 'Ativo';
        final atalhos = <AtalhoAnimal>[
          if (ativo) AtalhoAnimal(Icons.contactless_outlined, 'Modo Curral', Colors.orange.shade800, () => ir(FichaCurral(animalId: id))),
          if (ativo && Db.podeGravar('pesagens')) AtalhoAnimal(Icons.monitor_weight_outlined, 'Pesar', Cores.oliva, () => ir(PesagemFormPage(animal: a))),
          if (ativo && femea) AtalhoAnimal(Icons.favorite_outline, 'Serviço', Colors.pink, () => ir(ReproducaoFormPage(femea: a))),
          if (ativo) AtalhoAnimal(Icons.vaccines_outlined, 'Sanidade', Colors.teal, () => ir(SanidadeFormPage(animal: a))),
          if (ativo) AtalhoAnimal(Icons.report_outlined, 'Ocorrência', Cores.alerta, () => ir(OcorrenciaAnimalPage(animal: a))),
          AtalhoAnimal(Icons.grading, 'Avaliação e dentes', Colors.indigo, () => ir(AvaliacaoAnimalPage(animal: a))),
          AtalhoAnimal(Icons.timeline, 'Histórico', Colors.blueGrey, () => ir(LinhaDoTempoPage(id))),
          AtalhoAnimal(Icons.insights_outlined, 'Desempenho', Cores.azul, () => ir(DesempenhoAnimalPage(id))),
          AtalhoAnimal(Icons.photo_library_outlined, 'Fotos e documentos', Colors.purple, () => ir(DocumentosAnimalPage(animal: a))),
          AtalhoAnimal(Icons.share_outlined, 'PDF / WhatsApp', Cores.sucesso, () => compartilharFicha(context, a)),
          if (ativo) AtalhoAnimal(Icons.swap_horiz, 'Mudar de lote', Colors.brown, () => ir(MoverAnimaisPage(animais: [a]))),
          if (ativo && Db.podeGravar('saidas')) AtalhoAnimal(Icons.sell_outlined, 'Vender / saída', Colors.green.shade800, () => ir(SaidaFormPage(animais: [a]))),
          if (ativo) AtalhoAnimal(Icons.outbox_outlined, a['descarte'] == true ? 'Descarte (${txt(a['descarte_motivo']).isEmpty ? 'marcado' : a['descarte_motivo']})' : 'Marcar descarte', Cores.alerta, () => escolherDescarte(context, a)),
          if (ativo && Db.podeGravar('pesagens')) AtalhoAnimal(Icons.straighten, 'Peso pela fita', Colors.orange, () => ir(PesoFitaPage(animal: a))),
          AtalhoAnimal(Icons.qr_code_2, 'Rastreio (QR)', Colors.black87, () => ir(RastreioAnimalPage(animalId: id))),
          AtalhoAnimal(Icons.edit_outlined, 'Editar cadastro', Cores.olivaEscuro, () => ir(AnimalFormPage(animal: a))),
        ];
        final antigos = brincosAntigos(a);
        return Scaffold(
          appBar: AppBar(
            title: Text(rotulo(a)),
            actions: [
              IconButton(
                tooltip: 'Editar',
                icon: const Icon(Icons.edit),
                onPressed: () => ir(AnimalFormPage(animal: a)),
              ),
              IconButton(
                tooltip: 'Excluir',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await confirmar(
                    context,
                    'Excluir animal ${a['brinco']}?',
                    'Também serão apagadas as pesagens, reproduções e manejos sanitários deste animal. '
                        'Para venda ou morte, use "Saídas" em vez de excluir.',
                    ok: 'Excluir',
                  );
                  if (!ok || !context.mounted) return;
                  Navigator.pop(context);
                  await Db.excluir('animais', id);
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              FotoAnimal(animalId: id),
              ResumoAnimalCard(a),
              AlertasAnimal(a, aoTocar: (al) async {
                switch (al.acao) {
                  case 'categoria':
                    final c = categoriaSugerida(a, hojeIso());
                    if (c != null && await confirmar(context, 'Mudar a categoria para $c?', 'Hoje está como ${txt(a['categoria']).isEmpty ? 'sem categoria' : a['categoria']}.', ok: 'Mudar')) {
                      await Db.atualizar('animais', id, {'categoria': c});
                    }
                  case 'descarte':
                    if (context.mounted) await escolherDescarte(context, a);
                  case 'editar':
                    ir(AnimalFormPage(animal: a));
                  case 'andrologico':
                    ir(const AndrologicoPage());
                }
              }),
              GradeAtalhosAnimal(atalhos),
              Card(
                margin: const EdgeInsets.all(12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Info('Situação', txt(a['status'])),
                      if (antigos.isNotEmpty) Info('Brincos antigos', antigos.map((b) => txt(b['brinco'])).join(', ')),
                      Info('Brinco eletrônico', txt(a['rfid'])),
                      Info('Número oficial', txt(a['sisbov'])),
                      if (txt(a['pnib_dispositivo']).isNotEmpty)
                        Info('Identificação PNIB',
                            '${txt(a['pnib_dispositivo'])}${txt(a['pnib_data']).isEmpty ? '' : ' · ${br(a['pnib_data'])}'}'),
                      Info('Sexo', femea ? 'Fêmea' : 'Macho'),
                      Info('Categoria', txt(a['categoria'])),
                      Info('Raça', [txt(a['raca']), txt(a['grau_sangue'])].where((x) => x.isNotEmpty).join(' · ')),
                      Info('Pelagem', txt(a['pelagem'])),
                      Info('Nascimento',
                          a['nascimento'] == null ? '' : '${br(a['nascimento'])} (${idade(a['nascimento'])})'),
                      if (txt(a['dentes']).isNotEmpty)
                        Info('Dentição', '${a['dentes']} · ${idadePelosDentes(a['dentes'] as String?) ?? ''}'),
                      Info('Lote', txt(a['lote_nome'])),
                      Info('Piquete/Pasto', txt(a['piquete_nome'])),
                      Info(
                        'Mãe',
                        txt(a['mae_brinco']),
                        onTap: a['mae_id'] == null
                            ? null
                            : () => Navigator.push(context,
                                MaterialPageRoute(builder: (_) => FichaAnimalPage(a['mae_id'] as int))),
                      ),
                      Info('Pai', txt(a['pai'])),
                      Info('Registro (ABCZ)', [if (txt(a['rgn']).isNotEmpty) 'RGN ${a['rgn']}', if (txt(a['rgd']).isNotEmpty) 'RGD ${a['rgd']}'].join(' · ')),
                      Info('Marca a fogo', txt(a['marca'])),
                      Info('Origem', txt(a['origem'])),
                      if (a['data_entrada'] != null || a['peso_entrada'] != null || a['valor_entrada'] != null)
                        Info('Entrada', [
                          if (a['data_entrada'] != null) br(a['data_entrada']),
                          if (a['peso_entrada'] is num) kg(a['peso_entrada'] as num),
                          if (a['valor_entrada'] is num) moeda(a['valor_entrada'] as num),
                        ].join(' · ')),
                      if (femea && partosDaVaca(id).isNotEmpty)
                        Info(
                          'Partos',
                          '${partosDaVaca(id).length}'
                              '${intervaloEntrePartos(id) == null ? '' : ' · intervalo médio de ${intervaloEntrePartos(id)!.round()} dias'}',
                        ),
                      if (f.saida != null)
                        Info('Saída',
                            '${f.saida!['tipo']} em ${br(f.saida!['data'])}${txt(f.saida!['destino']).isEmpty ? '' : ' – ${f.saida!['destino']}'}'),
                      Info('Observações', txt(a['obs'])),
                    ],
                  ),
                ),
              ),
              _secaoPesagens(context, f),
              if (femea) ..._secaoIatf(context, f),
              if (femea) _secaoReproducao(context, f),
              _secaoOcorrencias(context, f),
              _secaoGenealogia(context, a),
              if (f.filhos.isNotEmpty) ...[
                Secao('Crias (${f.filhos.length})'),
                for (final c in f.filhos) AnimalTile({...c, 'mae_brinco': a['brinco']}),
              ],
              _secaoSanidade(context, f),
            ],
          ),
        );
      },
    );
  }

  Widget _secaoGenealogia(BuildContext context, Reg a) {
    final g = Genealogia(a);
    Widget linha(String titulo, Reg? animal, {String? pai}) => Info(
          titulo,
          animal != null ? rotulo(animal) : txt(pai),
          onTap: animal == null
              ? null
              : () => Navigator.push(context, MaterialPageRoute(builder: (_) => FichaAnimalPage(animal['id'] as int))),
        );
    final parentes = g.tourosParentes;
    if (g.mae == null && parentes.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Secao('Genealogia'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(children: [
          linha('Pai', null, pai: a['pai'] as String?),
          linha('Mãe', g.mae),
          linha('Avô materno', null, pai: g.mae?['pai'] as String?),
          linha('Avó materna', g.avo),
          linha('Bisavó materna', g.bisavo),
          if (a['sexo'] == 'F' && parentes.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
              child: Text('Para evitar consanguinidade, não use sêmen de: '
                  '${parentes.entries.map((e) => '${e.key} (${e.value})').join(', ')}.'),
            ),
        ]),
      ),
    ]);
  }

  Widget _secaoPesagens(BuildContext context, _Ficha f) {
    final ps = [...f.pesagens]..sort((x, y) => txt(x['data']).compareTo(txt(y['data'])));
    String? resumo;
    if (ps.length >= 2) {
      final dias = diasEntre(txt(ps.first['data']), txt(ps.last['data']));
      if (dias > 0) {
        final ganho = (ps.last['peso'] as num) - (ps.first['peso'] as num);
        resumo = 'Ganho total ${kg(ganho)} em $dias dias · GMD ${gmd(ganho / dias)}';
      }
    }
    final desc = ps.reversed.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Secao(
          'Pesagens',
          acao: TextButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Pesar'),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => PesagemFormPage(animal: f.a))),
          ),
        ),
        if (resumo != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(resumo)),
        if (desc.isEmpty) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Sem pesagens.')),
        for (var i = 0; i < desc.length; i++)
          ListTile(
            dense: true,
            leading: const Icon(Icons.monitor_weight_outlined),
            title: Text(kg(desc[i]['peso'] as num)),
            subtitle: Text('${br(desc[i]['data'])} · ${txt(desc[i]['evento'])}'),
            trailing: i + 1 < desc.length ? Text(_gmdEntre(desc[i + 1], desc[i])) : null,
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => PesagemFormPage(registro: desc[i]))),
          ),
      ],
    );
  }

  String _gmdEntre(Reg anterior, Reg atual) {
    final dias = diasEntre(txt(anterior['data']), txt(atual['data']));
    if (dias <= 0) return '';
    return gmd(((atual['peso'] as num) - (anterior['peso'] as num)) / dias);
  }

  Widget _secaoReproducao(BuildContext context, _Ficha f) {
    final aberta = f.reproducoes.where((r) => r['parto_data'] == null && r['diagnostico'] != 'Vazia');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Secao(
          'Reprodução',
          acao: TextButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Serviço'),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => ReproducaoFormPage(femea: f.a))),
          ),
        ),
        if (aberta.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.child_friendly_outlined),
              label: const Text('Registrar parto'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => NascimentoFormPage(mae: f.a, reproducao: aberta.first)),
              ),
            ),
          ),
        if (f.reproducoes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(iatfDaVaca(id, hojeIso()).isEmpty
                ? 'Sem registros.'
                : 'Nenhum serviço lançado ainda. A inseminação entra aqui quando for lançada no Modo Inseminação.'),
          ),
        for (final r in f.reproducoes) ReproducaoTile(r, mostrarFemea: false),
      ],
    );
  }

  /// Lotes de IATF da vaca: protocolo, etapas, inseminação, DG, parto e o próximo passo.
  List<Widget> _secaoIatf(BuildContext context, _Ficha f) {
    final lotes = iatfDaVaca(id, hojeIso());
    if (lotes.isEmpty) return const [];
    final estacoes = {for (final l in lotes) l.estacao};
    return [
      Secao('Inseminação (IATF)${estacoes.length > 1 ? ' · ${estacoes.length} estações' : ''}'),
      for (final l in lotes) _CartaoIatfVaca(l),
    ];
  }

  Widget _secaoOcorrencias(BuildContext context, _Ficha f) {
    final lista = ocorrenciasDoAnimal(id);
    if (lista.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Secao('Ocorrências (${lista.length})',
          acao: TextButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Ocorrência'),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OcorrenciaAnimalPage(animal: f.a))),
          )),
      for (final o in lista)
        ListTile(
          dense: true,
          leading: Icon(Icons.report_outlined, color: o['resolvida'] == false ? Cores.alerta : Colors.grey),
          title: Text('${o['tipo']}${o['resolvida'] == false ? ' · em tratamento' : ''}'),
          subtitle: Text([br(o['data']), if (txt(o['descricao']).isNotEmpty) txt(o['descricao'])].join(' · ')),
          onTap: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => OcorrenciaAnimalPage(animal: f.a, ocorrencia: o))),
        ),
    ]);
  }

  Widget _secaoSanidade(BuildContext context, _Ficha f) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Secao(
          'Sanidade',
          acao: TextButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Manejo'),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => SanidadeFormPage(animal: f.a))),
          ),
        ),
        if (f.sanidade.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Sem registros.')),
        for (final s in f.sanidade)
          ListTile(
            dense: true,
            leading: const Icon(Icons.vaccines_outlined),
            title: Text('${s['produto']} (${txt(s['tipo'])})'),
            subtitle: Text([
              br(s['data']),
              if (txt(s['dose']).isNotEmpty) 'Dose ${s['dose']}',
              if (s['proxima'] != null) 'Próxima ${br(s['proxima'])}',
            ].join(' · ')),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirmar(context, 'Excluir registro?', 'Remove só deste animal.', ok: 'Excluir')) {
                  await Db.excluir('sanidade', s['id'] as int);
                }
              },
            ),
          ),
      ],
    );
  }
}

class _CartaoIatfVaca extends StatelessWidget {
  const _CartaoIatfVaca(this.l);
  final IatfDaVaca l;

  Color get _cor => switch (l.situacao) {
        SituacaoIatf.prenhe => Cores.sucesso,
        SituacaoIatf.vazia => l.repasse != null ? Cores.sucesso : Cores.alerta,
        SituacaoIatf.perda || SituacaoIatf.descartada => Cores.alerta,
        SituacaoIatf.aguardando => Colors.orange.shade800,
        SituacaoIatf.semIa => Cores.azul,
      };

  @override
  Widget build(BuildContext context) {
    final p = l.protocolo, s = l.servico, hoje = hojeIso();
    final linhas = <(String, String)>[
      for (final e in l.etapas) (e.nome, br(e.data)),
      if (s != null) ...[
        ('Inseminação', '${br(s['data'])} · ${txt(s['tipo'])}'),
        if (txt(s['touro']).isNotEmpty)
          ('Touro/sêmen', [txt(s['touro']), if (txt(s['partida']).isNotEmpty) 'partida ${s['partida']}'].join(' · ')),
        if (txt(s['inseminador']).isNotEmpty) ('Inseminador', txt(s['inseminador'])),
        if (s['ecc'] is num) ('ECC na IA', (s['ecc'] as num).toString().replaceAll('.', ',')),
        if (txt(s['categoria_ia']).isNotEmpty) ('Categoria', txt(s['categoria_ia'])),
      ],
      if (s?['data_diagnostico'] != null)
        ('DG', '${br(s!['data_diagnostico'])} · ${l.repasse != null ? 'vazia da IATF' : txt(s['diagnostico'])}')
      else if (l.dgPrevisto != null && l.situacao != SituacaoIatf.descartada)
        ('DG previsto', br(l.dgPrevisto)),
      if (s?['data_confirmacao'] != null) ('2º DG', br(s!['data_confirmacao'])),
      if (l.repasse != null) ('Repasse', '${txt(l.repasse!['touro'])} · prenhe no DG'),
      if (txt((l.repasse ?? s)?['sexo_feto']).isNotEmpty) ('Sexo do feto', txt((l.repasse ?? s)!['sexo_feto'])),
      if (l.partoPrevisto != null) ('Parto previsto', br(l.partoPrevisto)),
    ];
    final proxima = l.situacao == SituacaoIatf.semIa
        ? l.etapas.where((e) => e.data.compareTo(hoje) >= 0).firstOrNull
        : null;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => ProtocoloResultadoPage(p['id'] as int))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.vaccines_outlined, color: _cor),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(txt(p['nome']), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  Text('Estação ${l.estacao} · D0 ${br(p['inicio'])}',
                      style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: _cor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Text(l.rotulo, style: TextStyle(color: _cor, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ]),
            const SizedBox(height: 8),
            for (final (rot, valor) in linhas)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 130,
                    child: Text(rot,
                        style: TextStyle(
                            color: proxima != null && rot == proxima.nome ? _cor : Colors.grey.shade700,
                            fontWeight: proxima != null && rot == proxima.nome ? FontWeight.w700 : null)),
                  ),
                  Expanded(child: Text(valor)),
                ]),
              ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: _cor.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)),
              child: Row(children: [
                Icon(Icons.event_outlined, size: 18, color: _cor),
                const SizedBox(width: 8),
                Expanded(child: Text(l.proximo, style: const TextStyle(fontWeight: FontWeight.w600))),
              ]),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.groups_outlined, size: 18),
                label: const Text('Ver o lote'),
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => ProtocoloResultadoPage(p['id'] as int))),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
