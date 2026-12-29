import 'package:material_ui/material_ui.dart';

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
import '../dados/cria.dart';
import '../dados/resultado.dart' show vendaDoAnimal;
import '../dados/sem_brinco.dart' show proximoProvisorio;
import '../dados/tropa.dart' show tropa;
import 'base.dart';
import 'ficha_animal.dart' show FichaCurral;
import 'lucro_cabeca.dart' show LucroDoAnimalCard;
import 'mover.dart';
import 'andrologico.dart' show AndrologicoPage;
import 'cadastro_animal.dart';
import 'cria.dart';
import 'dia_a_dia.dart' show mandarFichaPeloWhats;
import 'edicao_rapida.dart';
import 'peso_fita.dart';
import 'protocolos.dart' show ProtocoloResultadoPage;
import 'rastreio.dart';
import 'reproducao.dart';
import 'sanidade.dart';
import 'sem_brinco.dart' show escolherProtocoloDaVaca;
import 'tropa.dart' show CavaloFormPage, TropaPage;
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
                      isExpanded: true,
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
          // A tropa de serviço fica à parte: não entra na contagem do rebanho.
          if (!buscando)
            ValueListenableBuilder<int>(
              valueListenable: Db.changes,
              builder: (context, _, __) => ListTile(
                key: const Key('animais-tropa'),
                dense: true,
                leading: const Icon(Icons.bedroom_baby_outlined, color: Color(0xFF795548)),
                title: const Text('Cavalos e burros', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                subtitle: Text(tropa().isEmpty ? 'Nenhum cadastrado' : '${tropa().length} na fazenda'),
                trailing: Db.podeGravar('diario')
                    ? TextButton.icon(
                        icon: const Icon(Icons.add),
                        label: const Text('Cadastrar'),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CavaloFormPage())),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TropaPage())),
              ),
            ),
          Expanded(
            child: AoMudar<List<Reg>>(
              carregar: () => Db.animais(
                  busca: busca, sexo: sexo, soAtivos: soAtivos, ordem: Db.ordens[ordem] ?? 'numero'),
              builder: (context, lista) {
                if (lista.isEmpty) {
                  return Vazio('Nenhum animal nesta propriedade.',
                      icone: Icons.pets,
                      botao: Db.podeGravar('animais') && busca.isEmpty ? 'Cadastrar o primeiro animal' : null,
                      onBotao: () => menuNovoAnimal(context));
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
                    return AnimalTile(lista[i - 1], lista: lista);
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
          if (Db.podeGravar('diario'))
            ListTile(
              leading: const Icon(Icons.bedroom_baby_outlined),
              title: const Text('Cadastrar cavalo ou burro'),
              subtitle: const Text('Cavalo, égua, potro, burro, mula ou jumento'),
              onTap: () => Navigator.pop(c, 3),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted || op == null) return;
  Navigator.push(
    context,
    MaterialPageRoute(
        builder: (_) => switch (op) {
              1 => const AnimalFormPage(),
              2 => const NascimentoFormPage(),
              _ => const CavaloFormPage(),
            }),
  );
}

class AnimalTile extends StatelessWidget {
  const AnimalTile(this.a, {super.key, this.lista});
  final Reg a;

  /// Lista mostrada na tela: a ficha aberta daqui passa para o próximo desta lista.
  final List<Reg>? lista;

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
        MaterialPageRoute(
            builder: (_) => FichaAnimalPage(a['id'] as int,
                ordem: lista == null ? null : [for (final x in lista!) x['id'] as int])),
      ),
    );
  }
}

// ======================= Cadastro / edição =======================

class AnimalFormPage extends StatefulWidget {
  const AnimalFormPage({super.key, this.animal, this.codigoLido, this.modelo});
  final Reg? animal;

  /// Cadastro novo copiando os dados de outro animal (sexo, raça, categoria,
  /// lote, origem...): só falta o brinco. Usado em "Cadastrar outro igual".
  final Reg? modelo;

  /// Código lido pelo bastão (ou digitado) que não foi encontrado no rebanho.
  final String? codigoLido;

  @override
  State<AnimalFormPage> createState() => _AnimalFormPageState();
}

class _AnimalFormPageState extends State<AnimalFormPage> {
  /// Animal editado ou, no cadastro novo, o modelo copiado.
  Reg? get _base => widget.animal ?? widget.modelo;

  /// Cadastrar vários animais com os mesmos dados (só o brinco muda).
  bool varios = false;
  final brincosVarios = TextEditingController();

  late final brinco = TextEditingController(text: txt(widget.animal?['brinco']));
  late final nome = TextEditingController(text: txt(widget.animal?['nome']));
  late final raca = TextEditingController(text: txt(_base?['raca']));
  late final pai = TextEditingController(text: txt(_base?['pai']));
  late final obs = TextEditingController(text: txt(_base?['obs']));
  late final rfid = TextEditingController(text: txt(widget.animal?['rfid']));
  late final sisbov = TextEditingController(text: txt(widget.animal?['sisbov']));
  late String? pnibDispositivo = widget.animal?['pnib_dispositivo'] as String?;
  late String? pnibData = widget.animal?['pnib_data'] as String?;
  late bool importado = widget.animal?['importado'] == true;
  final peso = TextEditingController();
  late final rgn = TextEditingController(text: txt(widget.animal?['rgn']));
  late final rgd = TextEditingController(text: txt(widget.animal?['rgd']));
  late final marca = TextEditingController(text: txt(_base?['marca']));
  late final pesoEntrada = TextEditingController(text: txt(_base?['peso_entrada']).replaceAll('.', ','));
  late final valorEntrada = TextEditingController(text: txt(_base?['valor_entrada']).replaceAll('.', ','));
  late String? pelagem = _base?['pelagem'] as String?;
  late String? grauSangue = _base?['grau_sangue'] as String?;
  late String? dentes = _base?['dentes'] as String?;
  late String? dataEntrada = _base?['data_entrada'] as String?;
  late bool quarentena = !editando;
  late bool maisDados = [pelagem, grauSangue, dentes, widget.animal?['rgn'], widget.animal?['rgd'], _base?['marca'],
    _base?['data_entrada']].any((x) => txt(x).isNotEmpty);
  VoidCallback? _cancelarLeitor;

  late String sexo = txt(_base?['sexo']).isEmpty ? 'F' : txt(_base?['sexo']);
  late String? nascimento = _base?['nascimento'] as String?;
  late String? categoria = _base?['categoria'] as String?;
  /// DG escolhido no cadastro (Prenha 1/2 ... Vazia); em branco não muda nada.
  String? gestacao;
  late String? origem = (_base?['origem'] as String?) ?? 'Compra';
  late String status = (widget.animal?['status'] as String?) ?? 'Ativo';
  Reg? mae;
  late int? loteId = _base?['lote_id'] as int?;
  late int? piqueteId = _base?['piquete_id'] as int?;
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

  /// [outro]: salva e deixa a tela aberta com os mesmos dados para o próximo animal.
  Future<void> salvar({bool outro = false}) async {
    final antes = (widget.animal?['status'] as String?) ?? 'Ativo';
    // Vários de uma vez: a lista de brincos ("101-120" ou "101, 105, 110").
    final lista = !editando && varios ? brincosDaLista(brincosVarios.text) : null;
    if (!editando && varios) {
      if (lista == null || lista.isEmpty) {
        avisar(context, 'Informe os brincos: uma faixa (101-120) ou separados por vírgula (101, 105, 110). No máximo $maxBrincosDeUmaVez.');
        return;
      }
      final ativos = {
        for (final x in Db.registros('animais'))
          if (x['status'] == 'Ativo' && x['propriedade_id'] == Db.pid) Db.codigoBrinco(txt(x['brinco'])): txt(x['brinco']),
      };
      final vistos = <String>{};
      for (final b in lista) {
        final k = Db.codigoBrinco(b);
        if (ativos[k] != null) {
          avisar(context, 'O brinco $b já é do animal ${ativos[k]}.');
          return;
        }
        if (!vistos.add(k)) {
          avisar(context, 'O brinco $b está repetido na lista.');
          return;
        }
      }
      brinco.text = lista.first;
    }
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
    final trava = editando && !(status == 'Ativo' && antes != 'Ativo') ? null : bloqueioDeAnimais(hojeIso(), novos: lista?.length ?? 1);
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
        final reg = Db.registro('animais', a['id']) ?? a;
        final antigos = trocaDeBrinco(reg, brinco.text.trim(), hojeIso());
        // Chip trocado: o antigo também fica guardado (e continua achando o animal).
        final comChip = trocaDeChip({...reg, if (antigos != null) 'brincos_antigos': antigos}, rfid.text, hojeIso());
        if (comChip ?? antigos case final l?) v['brincos_antigos'] = l;
        // Trocou de piquete: como Mover, registra a saída e a entrada no
        // histórico de pastagem (rodízio, mapa de pastejo, "ocupado desde").
        final atual = Db.registro('animais', a['id']) ?? a;
        if ((atual['piquete_id'] as num?)?.toInt() != piqueteId) {
          await Db.moverAnimais([atual], {'piquete_id': piqueteId}, hojeIso());
          v.remove('piquete_id');
        }
        v.addAll(Db.movimentoAoEditar(Db.registro('animais', a['id']) ?? a, v, hojeIso()) ?? const {});
        await Db.atualizar('animais', a['id'] as int, v);
        if (sexo == 'F' && gestacao != null) await lancarGestacao(a['id'] as int, gestacao!, hojeIso());
      } else {
        for (final b in lista ?? [brinco.text.trim()]) {
          v['brinco'] = b;
          if (lista != null) {
            // Os dados individuais não se repetem entre os animais.
            for (final c in ['rfid', 'sisbov', 'pnib_dispositivo', 'pnib_data', 'nome']) {
              v[c] = null;
            }
          }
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
          if (sexo == 'F' && gestacao != null) await lancarGestacao(id, gestacao!, hojeIso());
          if (piqueteId != null) {
            await Db.inserir('pastagens', {
              'piquete_id': piqueteId,
              'data': dataEntrada ?? hojeIso(),
              'tipo': 'Entrada de animais',
              'quantidade': '1 cab.',
              'descricao': b,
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
      }
      if (!mounted) return;
      if (outro && !editando) {
        // Fica na tela com os mesmos dados: só troca o brinco.
        final feito = lista == null ? 'Animal ${brinco.text.trim()} salvo' : '${lista.length} animais salvos';
        setState(() {
          salvando = false;
          for (final c in [brinco, rfid, sisbov, nome, peso, brincosVarios]) {
            c.clear();
          }
          pnibDispositivo = null;
          pnibData = null;
        });
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('$feito. Cadastre o próximo.'), duration: const Duration(seconds: 2)));
        return;
      }
      Navigator.pop(context, true);
    } on RegistroDuplicado catch (e) {
      setState(() => salvando = false);
      if (!mounted) return;
      avisar(context, e.mensagem);
    }
  }

  @override
  Widget build(BuildContext context) {
    final listaVarios = varios && !editando ? brincosDaLista(brincosVarios.text) : null;
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text(editando ? 'Editar animal' : 'Cadastrar animal')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!editando)
            SwitchListTile(
              key: const Key('cadastro-varios'),
              value: varios,
              onChanged: (v) => setState(() => varios = v),
              contentPadding: EdgeInsets.zero,
              title: const Text('Cadastrar vários de uma vez'),
              subtitle: const Text('Mesmos dados para todos; só o brinco muda'),
            ),
          if (varios && !editando) ...[
            TextField(
              key: const Key('cadastro-brincos'),
              controller: brincosVarios,
              autofocus: true,
              minLines: 1,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Brincos *',
                helperText: listaVarios != null && listaVarios.isNotEmpty
                    ? '${listaVarios.length} ${listaVarios.length == 1 ? 'animal' : 'animais'}: '
                        '${listaVarios.length <= 6 ? listaVarios.join(', ') : '${listaVarios.take(3).join(', ')} … ${listaVarios.last}'}'
                    : 'Faixa (101-120) ou separados por vírgula (101, 105, 110)',
              ),
            ),
          ] else ...[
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
          ],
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
          if (sexo == 'F' && Db.podeGravar('reproducoes')) ...[
            gap,
            escolha('DG (gestação)', gestacao, opcoesGestacao, (v) => setState(() => gestacao = v)),
            if (editando)
              if (situacaoReprodutiva(widget.animal!, hojeIso()) case final sit?)
              Padding(padding: const EdgeInsets.only(top: 4, left: 12), child: Text('Hoje: $sit')),
          ],
          gap,
          campoRaca(raca),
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
          escolha('Origem', origem, const ['Compra', 'Nascimento', 'Rebanho existente', 'Outro'], (v) => setState(() => origem = v)),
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
            key: const Key('cadastro-salvar'),
            onPressed: salvando ? null : salvar,
            icon: const Icon(Icons.save),
            label: Text(listaVarios != null && listaVarios.length > 1 ? 'Salvar ${listaVarios.length} animais' : 'Salvar'),
          ),
          if (!editando) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('cadastro-salvar-outro'),
              onPressed: salvando ? null : () => salvar(outro: true),
              icon: const Icon(Icons.playlist_add),
              label: const Text('Salvar e cadastrar outro igual'),
            ),
          ],
        ],
      ),
    ));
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
            return ListView(children: [
              const AtalhosCria(),
              SizedBox(
                  height: 220,
                  child: Vazio('Nenhum nascimento registrado.',
                      icone: Icons.child_friendly_outlined,
                      botao: 'Lançar nascimento',
                      onBotao: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NascimentoFormPage())),)),
            ]);
          }
          final machos = lista.where((a) => a['sexo'] == 'M').length;
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 88),
            itemCount: lista.length + 1,
            separatorBuilder: (_, i) => i == 0 ? const SizedBox.shrink() : const Divider(height: 1),
            itemBuilder: (c, i) => i == 0
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const AtalhosCria(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Text('${lista.length} nascimento(s) · ${lista.length - machos} fêmea(s) · $machos macho(s)'),
                    ),
                  ])
                : AnimalTile(lista[i - 1], lista: lista),
          );
        },
      ),
    );
  }
}


class NascimentoFormPage extends StatefulWidget {
  const NascimentoFormPage({super.key, this.mae, this.reproducao, this.gemeoDe});
  final Reg? mae;
  final Reg? reproducao;

  /// Cria já lançada deste parto: abre o formulário para o gêmeo (mesma mãe e data).
  final Reg? gemeoDe;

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
  final ecc = TextEditingController();
  final pesoMae = TextEditingController();
  int? loteId;
  List<Reg> lotes = [];
  bool salvando = false;
  int dificuldade = 1;
  int vigor = 1;
  bool gemeo = false, natimorto = false, umbigo = false, colostro = false;
  int? habilidade, ubere;
  bool maisDaMae = false;

  @override
  void initState() {
    super.initState();
    servico = widget.reproducao;
    mae = widget.mae;
    final g = widget.gemeoDe;
    if (g != null) {
      data = txt(g['nascimento']).length >= 10 ? txt(g['nascimento']).substring(0, 10) : data;
      gemeo = true;
      pai.text = txt(g['pai']);
      dificuldade = (g['parto_dificuldade'] as num?)?.toInt() ?? 1;
    }
    if (mae != null) _completarMae(mae!);
    Db.lotes(soAtivos: true).then((v) {
      if (mounted) setState(() => lotes = v);
    });
  }

  @override
  void dispose() {
    for (final c in [brinco, nome, raca, pai, peso, obs, ecc, pesoMae]) {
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
    if (data.compareTo(hojeIso()) > 0) {
      avisar(context, 'A data do parto está no futuro.');
      return;
    }
    final pn = lerNumero(peso.text);
    if (pn != null && pn > 0 && (pn < 10 || pn > 80)) {
      avisar(context, 'Peso ao nascer de ${numeroBr(pn)} kg fora do normal (10 a 80 kg). Confira a vírgula.');
      return;
    }
    final eccMae = lerNumero(ecc.text);
    if (eccMae != null && (eccMae < 1 || eccMae > 5)) {
      avisar(context, 'O ECC da vaca vai de 1 a 5.');
      return;
    }
    final pm = lerNumero(pesoMae.text);
    if (pm != null && pm > 0 && (pm < 150 || pm > 1200)) {
      avisar(context, 'Peso da vaca de ${numeroBr(pm)} kg fora do normal (150 a 1.200 kg).');
      return;
    }
    // Sem brinco: o bezerro entra com número provisório (SN-01...) e recebe o brinco depois.
    final numero = brinco.text.trim().isNotEmpty
        ? brinco.text.trim()
        : natimorto
            ? 'NM-${txt(mae!['brinco'])}-${data.substring(8, 10)}${data.substring(5, 7)}${data.substring(2, 4)}${gemeo ? '-${DateTime.now().millisecond}' : ''}'
            : proximoProvisorio();
    setState(() => salvando = true);
    try {
      final id = await registrarParto(
        maeId: mae!['id'] as int,
        data: data,
        brinco: numero,
        sexo: sexo,
        nome: nulo(nome.text),
        raca: nulo(raca.text),
        pai: nulo(pai.text),
        peso: lerNumero(peso.text),
        loteId: loteId,
        obs: nulo(obs.text),
        reproducaoId: widget.gemeoDe != null ? null : servico?['id'] as int?,
        dificuldade: dificuldade,
        vigor: natimorto ? null : vigor,
        gemeo: gemeo,
        natimorto: natimorto,
        umbigo: umbigo,
        colostro: colostro,
        habilidade: habilidade,
        ubere: ubere,
        eccMae: eccMae,
        pesoMae: pm != null && pm > 0 ? pm : null,
      );
      if (!mounted) return;
      avisar(context, natimorto ? 'Parto registrado (nasceu morto).' : 'Nascimento registrado · brinco $numero.');
      await depoisDoParto(context, id, gemeo: gemeo && widget.gemeoDe == null, natimorto: natimorto);
      if (mounted) Navigator.pop(context, true);
    } on RegistroDuplicado catch (e) {
      setState(() => salvando = false);
      if (!mounted) return;
      avisar(context, e.mensagem);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text(widget.gemeoDe != null ? 'Registrar o gêmeo' : 'Registrar parto')),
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
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'F', label: Text('Fêmea'), icon: Icon(Icons.female)),
              ButtonSegment(value: 'M', label: Text('Macho'), icon: Icon(Icons.male)),
            ],
            selected: {sexo},
            onSelectionChanged: (s) => setState(() => sexo = s.first),
          ),
          EscolhaNota('Como foi o parto', dificuldade, escoresParto, (v) => setState(() => dificuldade = v),
              cores: coresDificuldade),
          if (!natimorto)
            EscolhaNota('Vigor do bezerro', vigor, escoresVigor, (v) => setState(() => vigor = v),
                detalhes: detalheVigor, cores: coresVigor),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Nasceu morto'),
            value: natimorto,
            onChanged: (v) => setState(() => natimorto = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Gêmeos'),
            subtitle: Text(widget.gemeoDe != null ? 'Este é o segundo bezerro do parto' : 'Depois de salvar, o app abre o segundo'),
            value: gemeo,
            onChanged: widget.gemeoDe != null ? null : (v) => setState(() => gemeo = v),
          ),
          gap,
          campoTexto(brinco, 'Brinco (vazio = provisório SN)'),
          gap,
          campoTexto(peso, 'Peso ao nascer', numero: true, sufixo: 'kg'),
          if (!natimorto) ...[
            const Secao('Cuidados do recém-nascido'),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Cura do umbigo feita'),
              subtitle: const Text('Iodo 10% no umbigo, logo após o parto'),
              value: umbigo,
              onChanged: (v) => setState(() => umbigo = v ?? false),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mamou o colostro'),
              subtitle: const Text('Nas primeiras 6 horas de vida'),
              value: colostro,
              onChanged: (v) => setState(() => colostro = v ?? false),
            ),
          ],
          const Secao('A mãe neste parto'),
          EscolhaNota('Habilidade materna', habilidade, notasHabilidade, (v) => setState(() => habilidade = v),
              opcional: true, cores: coresNota),
          EscolhaNota('Úbere e tetos', ubere, notasUbere, (v) => setState(() => ubere = v), opcional: true, cores: coresNota),
          TextButton.icon(
            onPressed: () => setState(() => maisDaMae = !maisDaMae),
            icon: Icon(maisDaMae ? Icons.expand_less : Icons.expand_more),
            label: Text(maisDaMae ? 'Menos campos' : 'ECC, peso da vaca, raça, pai, lote, nome'),
          ),
          if (maisDaMae) ...[
            campoTexto(ecc, 'ECC da vaca no parto (1 a 5)', numero: true),
            gap,
            campoTexto(pesoMae, 'Peso da vaca no parto', numero: true, sufixo: 'kg'),
            gap,
            campoRaca(raca),
            gap,
            campoTexto(pai, 'Pai (touro ou sêmen)'),
            gap,
            escolhaId('Lote', loteId, lotes, (v) => setState(() => loteId = v), vazio: 'Sem lote'),
            gap,
            campoTexto(nome, 'Nome (opcional)'),
          ],
          gap,
          campoTexto(obs, 'Observações', linhas: 3),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: salvando ? null : salvar,
            icon: const Icon(Icons.save),
            label: const Text('Salvar parto'),
          ),
        ],
      ),
    ));
  }
}

// ======================= Ficha do animal =======================

class _Ficha {
  _Ficha(this.a, this.filhos, this.pesagens, this.reproducoes, this.sanidade, this.saida,
      {this.anterior, this.proxima, this.posicao = 0, this.total = 0});
  final Reg a;
  final List<Reg> filhos, pesagens, reproducoes, sanidade;
  final Reg? saida;

  /// Animais vizinhos na lista (mesma ordem da tela Animais: ativos por número).
  final Reg? anterior, proxima;
  final int posicao, total;
}

/// Acha o animal anterior e o próximo na ordem do número do brinco.
/// Animal ativo navega entre os ativos; animal fora do rebanho navega entre todos.
/// Com [ordem] (os ids da lista de onde a ficha foi aberta, já filtrada), segue essa lista.
Future<({Reg? anterior, Reg? proxima, int posicao, int total})> vizinhosDoAnimal(Reg a, {List<int>? ordem}) async {
  final daLista = ordem == null || !ordem.contains(a['id'])
      ? null
      : [for (final i in ordem) Db.registro('animais', i)].whereType<Reg>().toList();
  final lista = daLista ?? await Db.animais(soAtivos: a['status'] == 'Ativo');
  final i = lista.indexWhere((x) => x['id'] == a['id']);
  if (i < 0) return (anterior: null, proxima: null, posicao: 0, total: 0);
  return (
    anterior: i > 0 ? lista[i - 1] : null,
    proxima: i < lista.length - 1 ? lista[i + 1] : null,
    posicao: i + 1,
    total: lista.length,
  );
}

class FichaAnimalPage extends StatelessWidget {
  const FichaAnimalPage(this.id, {super.key, this.ordem});
  final int id;

  /// Ids da lista (filtrada) de onde a ficha foi aberta: a próxima segue essa lista.
  final List<int>? ordem;

  /// Seções da ficha que o usuário fechou (vale para as próximas fichas).
  static final secoesFechadas = <String>{'Ocorrências', 'Genealogia', 'Crias', 'Sanidade'};

  Future<_Ficha?> _carregar() async {
    final a = await Db.animal(id);
    if (a == null) return null;
    final v = await vizinhosDoAnimal(a, ordem: ordem);
    return _Ficha(
      a,
      await Db.filhos(id),
      await Db.pesagens(animalId: id),
      a['sexo'] == 'F' ? await Db.reproducoes(femeaId: id) : <Reg>[],
      await Db.sanidadeDoAnimal(id),
      a['saida_id'] == null ? null : await Db.saida(a['saida_id'] as int),
      anterior: v.anterior,
      proxima: v.proxima,
      posicao: v.posicao,
      total: v.total,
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
        // Tocar num dado da ficha altera só ele, sem abrir o cadastro inteiro.
        final pode = Db.podeGravar('animais');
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
          if (ativo && pode) AtalhoAnimal(Icons.style_outlined, 'Brinco novo', Colors.deepOrange, () => trocarBrincoPerdido(context, a)),
          if (pode) AtalhoAnimal(Icons.copy_all_outlined, 'Cadastrar outro igual', Colors.teal.shade700, () => ir(AnimalFormPage(modelo: a))),
          AtalhoAnimal(Icons.qr_code_2, 'Rastreio (QR)', Colors.black87, () => ir(RastreioAnimalPage(animalId: id))),
          AtalhoAnimal(Icons.edit_outlined, 'Editar cadastro', Cores.olivaEscuro, () => ir(AnimalFormPage(animal: a))),
        ];
        final antigos = brincosAntigos(a);
        // Troca a ficha pela do vizinho sem empilhar telas (voltar continua indo para a lista).
        void irPara(Reg? outro) {
          if (outro == null) return;
          Navigator.pushReplacement(
            context,
            PageRouteBuilder(
              pageBuilder: (_, __, ___) => FichaAnimalPage(outro['id'] as int, ordem: ordem),
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
            ),
          );
        }

        return Scaffold(
          bottomNavigationBar: f.total < 2
              ? null
              : SafeArea(
                  child: Material(
                    elevation: 4,
                    color: Theme.of(context).colorScheme.surface,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Row(children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            heightFactor: 1,
                            child: TextButton.icon(
                              key: const Key('ficha-anterior'),
                              onPressed: f.anterior == null ? null : () => irPara(f.anterior),
                              icon: const Icon(Icons.chevron_left),
                              label: Text(f.anterior == null ? 'Anterior' : txt(f.anterior!['brinco']),
                                  overflow: TextOverflow.ellipsis),
                            ),
                          ),
                        ),
                        Text('${f.posicao} de ${f.total}${ordem != null && ordem!.contains(id) ? '\nna lista' : ''}',
                            textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            heightFactor: 1,
                            child: TextButton(
                              key: const Key('ficha-proxima'),
                              onPressed: f.proxima == null ? null : () => irPara(f.proxima),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Flexible(
                                  child: Text(f.proxima == null ? 'Próxima' : txt(f.proxima!['brinco']),
                                      overflow: TextOverflow.ellipsis),
                                ),
                                const Icon(Icons.chevron_right),
                              ]),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
          appBar: AppBar(
            title: InkWell(
              key: const Key('ficha-titulo'),
              onTap: () => menuDoTitulo(context, a, podeEditar: pode, irPara: irPara),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(rotulo(a), overflow: TextOverflow.ellipsis)),
                const Icon(Icons.arrow_drop_down),
              ]),
            ),
            actions: [
              if (f.total > 1) IconButton(
                tooltip: f.anterior == null ? 'Sem animal anterior' : 'Anterior: ${txt(f.anterior!['brinco'])}',
                icon: const Icon(Icons.chevron_left),
                onPressed: f.anterior == null ? null : () => irPara(f.anterior),
              ),
              if (f.total > 1) IconButton(
                tooltip: f.proxima == null ? 'Sem próximo animal' : 'Próxima: ${txt(f.proxima!['brinco'])}',
                icon: const Icon(Icons.chevron_right),
                onPressed: f.proxima == null ? null : () => irPara(f.proxima),
              ),
              IconButton(
                tooltip: 'Mandar a ficha pelo WhatsApp',
                icon: const Icon(Icons.send),
                onPressed: () => mandarFichaPeloWhats(a),
              ),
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
                        'Para venda ou morte, use "Gado que saiu" em vez de apagar.',
                    ok: 'Excluir',
                    lixeira: true,
                  );
                  if (!ok || !context.mounted) return;
                  Navigator.pop(context);
                  await Db.excluir('animais', id);
                },
              ),
            ],
          ),
          body: GestureDetector(
            // Deslizar o dedo para a esquerda vai para a próxima; para a direita, a anterior.
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -300) irPara(f.proxima);
              if (v > 300) irPara(f.anterior);
            },
            child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              FotoAnimal(animalId: id),
              ResumoAnimalCard(a),
              if (f.saida != null && podeVer(secLucro))
                if (vendaDoAnimal(a) case final v?) LucroDoAnimalCard(v),
              if (ativo) LancarESeguir(animal: a, reproducoes: f.reproducoes, proxima: f.proxima, irPara: irPara),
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
                      InfoEditavel('Situação', txt(a['status']),
                          onTap: !pode || (ativo && !Db.podeGravar('saidas'))
                              ? null
                              // Ativo: tirar do rebanho é pela saída (venda, morte), que tem data e valor.
                              : () => ir(ativo ? SaidaFormPage(animais: [a]) : AnimalFormPage(animal: a))),
                      InfoEditavel('Sexo', femea ? 'Fêmea' : 'Macho', onTap: !pode ? null : () => editarSexoRapido(context, a)),
                      InfoEditavel('Categoria', txt(a['categoria']),
                          onTap: !pode ? null : () => editarRapido(context, a, 'Categoria', [CampoRapido.lista('categoria', 'Categoria', femea ? categoriasF : categoriasM)])),
                      if (femea)
                        InfoEditavel('Gestação (DG)', situacaoReprodutiva(a, hojeIso()) ?? '',
                            onTap: !pode || !ativo || !Db.podeGravar('reproducoes') ? null : () => editarGestacaoRapido(context, a)),
                      InfoEditavel('Nascimento',
                          a['nascimento'] == null ? '' : '${br(a['nascimento'])} (${idade(a['nascimento'])})',
                          onTap: !pode ? null : () => editarRapido(context, a, 'Nascimento', const [CampoRapido.data('nascimento', 'Data de nascimento')])),
                      InfoEditavel('Lote', txt(a['lote_nome']),
                          onTap: !pode || !ativo ? null : () => editarLocalRapido(context, a, piquete: false)),
                      InfoEditavel('Piquete/Pasto', txt(a['piquete_nome']),
                          onTap: !pode || !ativo ? null : () => editarLocalRapido(context, a, piquete: true)),
                      InfoEditavel('Origem', txt(a['origem']),
                          onTap: !pode ? null : () => editarRapido(context, a, 'Origem', const [CampoRapido.lista('origem', 'Origem', ['Compra', 'Nascimento', 'Rebanho existente', 'Outro'])])),
                      if (txt(a['carencia_ate']).isNotEmpty && txt(a['carencia_ate']).compareTo(hojeIso()) >= 0)
                        Info('Carência (remédio na origem)', 'até ${br(a['carencia_ate'])}'),
                      if (f.saida != null)
                        Info('Saída',
                            '${f.saida!['tipo']} em ${br(f.saida!['data'])}${txt(f.saida!['destino']).isEmpty ? '' : ' – ${f.saida!['destino']}'}'),
                      // O resto dos dados fica guardado num toque, para a ficha não assustar.
                      Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: EdgeInsets.zero,
                          title: const Text('Mais dados do animal', style: TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: const Text('Raça, pelagem, dentição, mãe, pai, origem, brincos...'),
                          children: [
                            if (antigos.isNotEmpty) Info('Brincos antigos', antigos.map(textoBrincoAntigo).join('\n')),
                            if (txt(a['rfid']).isNotEmpty)
                              InfoEditavel('Brinco eletrônico', txt(a['rfid']),
                                  onTap: !pode ? null : () => trocarBrincoPerdido(context, a, chip: true)),
                            Info('Número oficial', txt(a['sisbov'])),
                            if (txt(a['pnib_dispositivo']).isNotEmpty)
                              Info('Identificação PNIB',
                                  '${txt(a['pnib_dispositivo'])}${txt(a['pnib_data']).isEmpty ? '' : ' · ${br(a['pnib_data'])}'}'),
                            InfoEditavel('Raça', [txt(a['raca']), txt(a['grau_sangue'])].where((x) => x.isNotEmpty).join(' · '),
                                onTap: !pode
                                    ? null
                                    : () => editarRapido(context, a, 'Raça', [
                                          const CampoRapido.texto('raca', 'Raça', opcoes: racasBovinas),
                                          const CampoRapido.lista('grau_sangue', 'Grau de sangue', grausSangue),
                                        ])),
                            InfoEditavel('Pelagem', txt(a['pelagem']),
                                onTap: !pode ? null : () => editarRapido(context, a, 'Pelagem', const [CampoRapido.lista('pelagem', 'Pelagem', pelagens)])),
                            InfoEditavel('Dentição',
                                txt(a['dentes']).isEmpty ? '' : '${a['dentes']} · ${idadePelosDentes(a['dentes'] as String?) ?? ''}',
                                onTap: !pode
                                    ? null
                                    : () => editarRapido(context, a, 'Dentição', [CampoRapido.lista('dentes', 'Dentição', [for (final d in denticoes) d.$1])])),
                            Info(
                              'Mãe',
                              txt(a['mae_brinco']),
                              onTap: a['mae_id'] == null
                                  ? null
                                  : () => Navigator.push(context,
                                      MaterialPageRoute(builder: (_) => FichaAnimalPage(a['mae_id'] as int))),
                            ),
                            InfoEditavel('Pai', txt(a['pai']),
                                onTap: !pode ? null : () => editarRapido(context, a, 'Pai', const [CampoRapido.texto('pai', 'Pai (touro ou sêmen)')])),
                            if (txt(a['rgn']).isNotEmpty || txt(a['rgd']).isNotEmpty)
                              InfoEditavel('Registro (ABCZ)', [if (txt(a['rgn']).isNotEmpty) 'RGN ${a['rgn']}', if (txt(a['rgd']).isNotEmpty) 'RGD ${a['rgd']}'].join(' · '),
                                  onTap: !pode
                                      ? null
                                      : () => editarRapido(context, a, 'Registro (ABCZ)', const [
                                            CampoRapido.texto('rgn', 'RGN (ABCZ)'),
                                            CampoRapido.texto('rgd', 'RGD (ABCZ)'),
                                          ])),
                            InfoEditavel('Marca a fogo', txt(a['marca']),
                                onTap: !pode ? null : () => editarRapido(context, a, 'Marca a fogo', const [CampoRapido.texto('marca', 'Marca a fogo / ferro')])),
                            if (a['data_entrada'] != null || a['peso_entrada'] != null || a['valor_entrada'] != null)
                              Info('Entrada', [
                                if (a['data_entrada'] != null) br(a['data_entrada']),
                                if (a['peso_entrada'] is num) kg(a['peso_entrada'] as num),
                                if (a['valor_entrada'] is num) moeda(a['valor_entrada'] as num),
                              ].join(' · ')),
                            if (a['entrada_id'] is num)
                              if (Db.registro('entradas', (a['entrada_id'] as num).toInt()) case final ent?)
                                Info('Comprado de', [
                                  if (txt(ent['origem']).isNotEmpty) txt(ent['origem']),
                                  if (txt(ent['municipio_origem']).isNotEmpty) txt(ent['municipio_origem']),
                                  if (txt(ent['car_origem']).isNotEmpty) 'CAR ${txt(ent['car_origem'])}',
                                  if (txt(ent['gta']).isNotEmpty) 'GTA ${txt(ent['gta'])}',
                                  br(ent['data']),
                                ].join(' · ')),
                            if (femea && partosDaVaca(id).isNotEmpty)
                              Info(
                                'Partos',
                                '${partosDaVaca(id).length}'
                                    '${intervaloEntrePartos(id) == null ? '' : ' · intervalo médio de ${intervaloEntrePartos(id)!.round()} dias'}',
                              ),
                            InfoEditavel('Observações', txt(a['obs']),
                                onTap: !pode ? null : () => editarRapido(context, a, 'Observações', const [CampoRapido.texto('obs', 'Observações', linhas: 3)])),

                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _secaoPesagens(context, f),
              if (femea && _secaoIatf(context, f).isNotEmpty)
                SecaoRecolhivel('Painel da Inseminação / Dados IATF', fechadas: secoesFechadas, filhos: _secaoIatf(context, f)),
              if (femea) _secaoReproducao(context, f),
              _secaoOcorrencias(context, f),
              if ((a['mae_id'] != null || a['origem'] == 'Nascimento') && (mesesDeIdade(a['nascimento']) ?? 99) < 18)
                SecaoRecolhivel('Nascimento e agenda do bezerro', fechadas: secoesFechadas, filhos: [
                  const Secao('Nascimento e agenda do bezerro'),
                  ...agendaBezerroWidgets(context, a),
                ]),
              _secaoGenealogia(context, a),
              if (f.filhos.isNotEmpty)
                SecaoRecolhivel('Crias', fechadas: secoesFechadas, filhos: [
                  Secao('Crias (${f.filhos.length})'),
                  for (final c in f.filhos) AnimalTile({...c, 'mae_brinco': a['brinco']}),
                ]),
              _secaoSanidade(context, f),
            ],
          ),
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
    return SecaoRecolhivel('Genealogia', fechadas: secoesFechadas, filhos: [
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
    return SecaoRecolhivel(
      'Pesagens',
      fechadas: secoesFechadas,
      filhos: [
        Secao(
          'Pesagens (${desc.length})',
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
    return SecaoRecolhivel(
      'Reprodução',
      fechadas: secoesFechadas,
      filhos: [
        Secao(
          'Reprodução (${f.reproducoes.length})',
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
    final pode = f.a['status'] == 'Ativo' && Db.podeGravar('protocolos');
    if (lotes.isEmpty && !pode) return const [];
    final estacoes = {for (final l in lotes) l.estacao};
    return [
      Secao('Painel da Inseminação / Dados IATF${estacoes.length > 1 ? ' · ${estacoes.length} estações' : ''}',
          acao: !pode
              ? null
              : TextButton.icon(
                  key: const Key('escolher-protocolo'),
                  icon: const Icon(Icons.event_note),
                  label: Text(lotes.isEmpty ? 'Pôr no protocolo' : 'Protocolo'),
                  onPressed: () => escolherProtocoloDaVaca(context, f.a),
                )),
      if (lotes.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text('Fora de protocolo de IATF. Toque em "Pôr no protocolo" para escolher o lote.'),
        ),
      for (final l in lotes) _CartaoIatfVaca(l),
    ];
  }

  Widget _secaoOcorrencias(BuildContext context, _Ficha f) {
    final lista = ocorrenciasDoAnimal(id);
    if (lista.isEmpty) return const SizedBox.shrink();
    return SecaoRecolhivel('Ocorrências', fechadas: secoesFechadas, filhos: [
      Secao('Ocorrências (${lista.length})',
          acao: TextButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Ocorrência'),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OcorrenciaAnimalPage(animal: f.a))),
          )),
      for (final o in lista)
        ListTile(
          dense: true,
          leading: Icon(o['tem_foto'] == true ? Icons.photo_camera_outlined : Icons.report_outlined,
              color: o['resolvida'] == false ? Cores.alerta : Colors.grey),
          title: Text('${o['tipo']}${o['resolvida'] == false ? ' · em tratamento' : ''}'),
          subtitle: Text([br(o['data']), if (txt(o['descricao']).isNotEmpty) txt(o['descricao'])].join(' · ')),
          onTap: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => OcorrenciaAnimalPage(animal: f.a, ocorrencia: o))),
        ),
    ]);
  }

  Widget _secaoSanidade(BuildContext context, _Ficha f) {
    return SecaoRecolhivel(
      'Sanidade',
      fechadas: secoesFechadas,
      filhos: [
        Secao(
          'Sanidade (${f.sanidade.length})',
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
        ...linhasFichaIa(s),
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
