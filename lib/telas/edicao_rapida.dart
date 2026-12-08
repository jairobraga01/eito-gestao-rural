import 'package:flutter/material.dart';

import '../dados/cadastro_animal.dart';
import '../dados/db.dart';
import '../dados/sem_brinco.dart' show brincoProvisorio;
import '../util/util.dart';
import 'sanidade.dart' show PesagemFormPage, SanidadeFormPage;

/// Um campo da edição rápida da ficha do animal: texto, lista de opções,
/// lista de registros (lote, piquete) ou data.
class CampoRapido {
  const CampoRapido.texto(this.chave, this.rotulo, {this.linhas = 1, this.opcoes = const []})
      : tipo = 'texto',
        itens = const [],
        vazio = '';
  const CampoRapido.lista(this.chave, this.rotulo, this.opcoes)
      : tipo = 'lista',
        linhas = 1,
        itens = const [],
        vazio = '';
  const CampoRapido.registro(this.chave, this.rotulo, this.itens, {this.vazio = 'Nenhum'})
      : tipo = 'registro',
        linhas = 1,
        opcoes = const [];
  const CampoRapido.data(this.chave, this.rotulo)
      : tipo = 'data',
        linhas = 1,
        opcoes = const [],
        itens = const [],
        vazio = '';

  final String chave, rotulo, tipo, vazio;
  final int linhas;
  final List<String> opcoes;
  final List<Reg> itens;
}

/// Abre um quadro para alterar um ou mais dados do animal sem abrir o
/// cadastro inteiro. Devolve true se gravou.
Future<bool> editarRapido(
  BuildContext context,
  Reg animal,
  String titulo,
  List<CampoRapido> campos, {
  Future<void> Function(Reg novos)? gravar,
}) async {
  final valores = <String, Object?>{for (final c in campos) c.chave: animal[c.chave]};
  final textos = <String, TextEditingController>{
    for (final c in campos)
      if (c.tipo == 'texto') c.chave: TextEditingController(text: txt(animal[c.chave])),
  };
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text('$titulo · ${txt(animal['brinco'])}'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final c in campos) ...[
                switch (c.tipo) {
                  'texto' when c.opcoes.isNotEmpty => campoComLista(textos[c.chave]!, c.rotulo, c.opcoes,
                      foco: campos.first == c, grupos: c.chave == 'raca' ? racasPorGrupo : null),
                  'texto' => TextField(
                      controller: textos[c.chave],
                      autofocus: campos.first == c,
                      maxLines: c.linhas,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(labelText: c.rotulo),
                    ),
                  'lista' => escolha(c.rotulo, valores[c.chave] as String?, c.opcoes,
                      (v) => setState(() => valores[c.chave] = v)),
                  'registro' => escolhaId(c.rotulo, (valores[c.chave] as num?)?.toInt(), c.itens,
                      (v) => setState(() => valores[c.chave] = v),
                      vazio: c.vazio),
                  _ => DateField(
                      label: c.rotulo,
                      value: valores[c.chave] as String?,
                      permitirFuturo: false,
                      onChanged: (v) => setState(() => valores[c.chave] = v),
                    ),
                },
                const SizedBox(height: 12),
              ],
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salvar')),
        ],
      ),
    ),
  );
  for (final t in textos.values) {
    Future.delayed(const Duration(seconds: 1), t.dispose);
  }
  if (ok != true) return false;
  final novos = <String, Object?>{
    for (final c in campos) c.chave: c.tipo == 'texto' ? nulo(textos[c.chave]!.text) : valores[c.chave],
  };
  // Nada mudou: não grava.
  if (campos.every((c) => txt(novos[c.chave]) == txt(animal[c.chave]))) return false;
  final hoje = hojeIso();
  if (novos['nascimento'] case final String n when n.compareTo(hoje) > 0) {
    if (context.mounted) avisar(context, 'A data de nascimento está no futuro.');
    return false;
  }
  try {
    if (gravar != null) {
      await gravar(novos);
    } else {
      await Db.atualizar('animais', animal['id'] as int, novos);
    }
    if (context.mounted) avisar(context, 'Salvo.');
    return true;
  } catch (e) {
    if (context.mounted) avisar(context, 'Não foi possível salvar: $e');
    return false;
  }
}

/// Edição rápida do lote ou do piquete: grava como "Mudar de lote", para
/// ficar no histórico de movimentos e no rodízio de pastagem.
Future<bool> editarLocalRapido(BuildContext context, Reg animal, {required bool piquete}) async {
  final chave = piquete ? 'piquete_id' : 'lote_id';
  final atual = (animal[chave] as num?)?.toInt();
  final itens = piquete
      ? await Db.piquetes()
      : (await Db.lotes()).where((l) => Db.loteAtivo(l) || l['id'] == atual).toList();
  if (!context.mounted) return false;
  return editarRapido(
    context,
    animal,
    piquete ? 'Piquete/Pasto' : 'Lote',
    [CampoRapido.registro(chave, piquete ? 'Piquete/Pasto' : 'Lote', itens, vazio: piquete ? 'Nenhum' : 'Sem lote')],
    gravar: (v) async {
      final reg = Db.registro('animais', animal['id']) ?? animal;
      await Db.moverAnimais([reg], {chave: v[chave]}, hojeIso());
    },
  );
}

/// Trocar o sexo: a categoria antiga (ex.: Vaca) deixa de valer e é
/// trocada pela sugerida pela idade, quando houver.
Future<bool> editarSexoRapido(BuildContext context, Reg animal) {
  return editarRapido(
    context,
    {...animal, 'sexo': animal['sexo'] == 'M' ? 'Macho' : 'Fêmea'},
    'Sexo',
    const [CampoRapido.lista('sexo', 'Sexo', ['Fêmea', 'Macho'])],
    gravar: (v) async {
      final sexo = v['sexo'] == 'Macho' ? 'M' : 'F';
      final lista = sexo == 'F' ? categoriasF : categoriasM;
      final mud = <String, Object?>{'sexo': sexo};
      if (!lista.contains(animal['categoria'])) {
        mud['categoria'] = categoriaSugerida({...animal, 'sexo': sexo, 'categoria': null}, hojeIso());
      }
      await Db.atualizar('animais', animal['id'] as int, mud);
    },
  );
}

/// DG pela ficha: escolhe Prenha 1/2 ... Prenha 9 ou Vazia e a data do toque;
/// o parto previsto sai dos meses (mesmo cálculo da planilha da IATF).
Future<bool> editarGestacaoRapido(BuildContext context, Reg animal) async {
  String? opcao;
  var data = hojeIso();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) => AlertDialog(
        title: Text('Gestação (DG) · ${txt(animal['brinco'])}'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (situacaoReprodutiva(animal, hojeIso()) case final sit?) ...[
              Text('Hoje: $sit', style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 12),
            ],
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final o in opcoesGestacao)
                ChoiceChip(
                  key: Key('dg-$o'),
                  label: Text(o),
                  selected: opcao == o,
                  onSelected: (_) => setState(() => opcao = o),
                ),
            ]),
            const SizedBox(height: 12),
            DateField(label: 'Data do DG', value: data, permitirFuturo: false, obrigatorio: true,
                onChanged: (v) => setState(() => data = v ?? data)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: opcao == null ? null : () => Navigator.pop(d, true), child: const Text('Salvar')),
        ],
      ),
    ),
  );
  if (ok != true || opcao == null) return false;
  try {
    final feito = await lancarGestacao(animal['id'] as int, opcao!, data);
    if (context.mounted) avisar(context, feito);
    return true;
  } catch (e) {
    if (context.mounted) avisar(context, 'Não foi possível salvar: $e');
    return false;
  }
}

/// Linha da ficha que se altera tocando nela (lápis à direita).
/// Vazia, mostra "—" para o usuário poder preencher ali mesmo.
class InfoEditavel extends StatelessWidget {
  const InfoEditavel(this.rotulo, this.valor, {super.key, required this.onTap});
  final String rotulo;
  final String valor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (onTap == null) return Info(rotulo, valor);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 120, child: Text(rotulo, style: TextStyle(color: cs.onSurfaceVariant))),
            Expanded(
              child: Text(valor.isEmpty ? '—' : valor, style: valor.isEmpty ? TextStyle(color: cs.outline) : null),
            ),
            Icon(Icons.edit_outlined, size: 16, color: cs.outline),
          ],
        ),
      ),
    );
  }
}

/// Seção da ficha que abre e fecha tocando no título. [filhos] começa pela
/// [Secao] (título e botão de ação); o resto só aparece com a seção aberta.
/// [fechadas] guarda a escolha para as próximas fichas.
class SecaoRecolhivel extends StatefulWidget {
  const SecaoRecolhivel(this.nome, {super.key, required this.filhos, required this.fechadas});
  final String nome;
  final List<Widget> filhos;
  final Set<String> fechadas;

  @override
  State<SecaoRecolhivel> createState() => _SecaoRecolhivelState();
}

class _SecaoRecolhivelState extends State<SecaoRecolhivel> {
  @override
  Widget build(BuildContext context) {
    final aberta = !widget.fechadas.contains(widget.nome);
    final cab = widget.filhos.first;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        key: Key('secao-${widget.nome}'),
        onTap: () => setState(() => aberta ? widget.fechadas.add(widget.nome) : widget.fechadas.remove(widget.nome)),
        child: Row(children: [
          Expanded(
            child: cab is Secao
                ? Secao(cab.titulo, acao: aberta ? cab.acao : null)
                : cab,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 14),
            child: Icon(aberta ? Icons.expand_less : Icons.expand_more, color: Theme.of(context).colorScheme.outline),
          ),
        ]),
      ),
      if (aberta) ...widget.filhos.skip(1),
    ]);
  }
}

/// Toque no número do animal no topo da ficha: ir para outro brinco ou
/// alterar o brinco e o nome.
Future<void> menuDoTitulo(BuildContext context, Reg a,
    {required bool podeEditar, required void Function(Reg? outro) irPara}) async {
  final op = await showModalBottomSheet<int>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.search),
          title: const Text('Ir para outro brinco'),
          subtitle: const Text('Digite o número e abra a ficha dele'),
          onTap: () => Navigator.pop(c, 1),
        ),
        if (podeEditar)
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Alterar brinco e nome'),
            onTap: () => Navigator.pop(c, 2),
          ),
        if (podeEditar && a['status'] == 'Ativo')
          ListTile(
            leading: const Icon(Icons.style_outlined),
            title: const Text('Brinco novo (perdeu o anterior)'),
            subtitle: const Text('Guarda o antigo ligado ao novo, com o motivo'),
            onTap: () => Navigator.pop(c, 3),
          ),
      ]),
    ),
  );
  if (!context.mounted || op == null) return;
  if (op == 1) {
    final c = TextEditingController();
    final codigo = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Ir para o brinco'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Número do brinco'),
          onSubmitted: (v) => Navigator.pop(d, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Abrir')),
        ],
      ),
    );
    if (codigo == null || codigo.trim().isEmpty || !context.mounted) return;
    final achado = await Db.buscarPorCodigo(codigo, soDestaFazenda: true);
    if (!context.mounted) return;
    if (achado == null) {
      avisar(context, 'Nenhum animal com o brinco ${codigo.trim()}.');
      return;
    }
    irPara(achado);
    return;
  }
  if (op == 3) {
    await trocarBrincoPerdido(context, a);
    return;
  }
  await editarBrincoRapido(context, a);
}

/// Brinco novo no lugar de um perdido, quebrado ou ilegível (visual ou chip).
/// O antigo fica em brincos_antigos com a data, o motivo e o número novo,
/// e a busca (e o bastão) pelo número antigo continua achando o animal.
Future<bool> trocarBrincoPerdido(BuildContext context, Reg a, {bool chip = false}) async {
  final numero = TextEditingController();
  var ehChip = chip;
  var motivo = 'Perdido';
  var data = hojeIso();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setState) {
        final atual = txt(ehChip ? a['rfid'] : a['brinco']);
        return AlertDialog(
          title: Text('Brinco novo · ${txt(a['brinco'])}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Brinco visual')),
                    ButtonSegment(value: true, label: Text('Chip (eletrônico)')),
                  ],
                  selected: {ehChip},
                  onSelectionChanged: (v) => setState(() => ehChip = v.first),
                ),
                const SizedBox(height: 12),
                Text(atual.isEmpty ? 'Sem ${ehChip ? 'chip' : 'brinco'} hoje.' : 'Atual: $atual'),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('brinco-novo-numero'),
                  controller: numero,
                  autofocus: true,
                  decoration: InputDecoration(labelText: ehChip ? 'Número do chip novo' : 'Número do brinco novo'),
                ),
                const SizedBox(height: 12),
                escolha('Motivo', motivo, motivosTrocaBrinco, (v) => setState(() => motivo = v ?? motivo)),
                const SizedBox(height: 12),
                DateField(label: 'Data da troca', value: data, obrigatorio: true, permitirFuturo: false,
                    onChanged: (v) => setState(() => data = v ?? data)),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salvar')),
          ],
        );
      },
    ),
  );
  final novo = numero.text.trim();
  Future.delayed(const Duration(seconds: 1), numero.dispose);
  if (ok != true || !context.mounted) return false;
  if (novo.isEmpty && !ehChip) {
    avisar(context, 'Informe o número do brinco novo.');
    return false;
  }
  final reg = Db.registro('animais', a['id']) ?? a;
  final outros = Db.registros('animais').where((x) => x['status'] == 'Ativo' && x['id'] != a['id']);
  if (novo.isNotEmpty) {
    final igual = ehChip
        ? outros.where((x) => txt(x['rfid']).trim().toLowerCase() == novo.toLowerCase()).firstOrNull
        : outros
            .where((x) => x['propriedade_id'] == Db.pid && Db.codigoBrinco(txt(x['brinco'])) == Db.codigoBrinco(novo))
            .firstOrNull;
    if (igual != null) {
      avisar(context, 'O ${ehChip ? 'chip' : 'brinco'} $novo já é do animal ${igual['brinco']}.');
      return false;
    }
  }
  final antigos = ehChip ? trocaDeChip(reg, novo, data, motivo: motivo) : trocaDeBrinco(reg, novo, data, motivo: motivo);
  final mud = <String, Object?>{ehChip ? 'rfid' : 'brinco': ehChip ? nulo(novo) : novo};
  if (antigos != null) mud['brincos_antigos'] = antigos;
  try {
    await Db.atualizar('animais', a['id'] as int, mud);
    if (context.mounted) {
      avisar(context, antigos == null ? 'Salvo.' : 'Salvo. O ${ehChip ? 'chip' : 'brinco'} antigo ficou guardado na ficha.');
    }
    return true;
  } catch (e) {
    if (context.mounted) avisar(context, 'Não foi possível salvar: $e');
    return false;
  }
}

/// Troca o brinco e o nome: o brinco antigo fica guardado (como no cadastro)
/// e não deixa repetir o número de outro animal ativo.
Future<bool> editarBrincoRapido(BuildContext context, Reg a) {
  return editarRapido(
    context,
    a,
    'Brinco e nome',
    const [CampoRapido.texto('brinco', 'Brinco / identificação'), CampoRapido.texto('nome', 'Nome (opcional)')],
    gravar: (v) async {
      final novo = txt(v['brinco']);
      if (novo.isEmpty) throw 'informe o número do brinco';
      final k = Db.codigoBrinco(novo);
      final igual = Db.registros('animais').where((x) =>
          x['status'] == 'Ativo' &&
          x['id'] != a['id'] &&
          x['propriedade_id'] == Db.pid &&
          Db.codigoBrinco(txt(x['brinco'])) == k).firstOrNull;
      if (igual != null && a['status'] == 'Ativo') throw 'o brinco $novo é o mesmo do animal ${igual['brinco']}';
      final mud = <String, Object?>{'brinco': novo, 'nome': v['nome']};
      // Número provisório (SN-01) não vira brinco antigo: fica em brinco_provisorio.
      if (brincoProvisorio(a['brinco'])) {
        if (txt(a['brinco']) != novo) mud['brinco_provisorio'] = a['brinco'];
      } else {
        final antigos = trocaDeBrinco(Db.registro('animais', a['id']) ?? a, novo, hojeIso());
        if (antigos != null) mud['brincos_antigos'] = antigos;
      }
      await Db.atualizar('animais', a['id'] as int, mud);
    },
  );
}

/// "Lançar e seguir": pesar, dar o DG ou aplicar vacina e já abrir a
/// ficha do próximo animal da lista (para passar o lote no curral).
class LancarESeguir extends StatelessWidget {
  const LancarESeguir({super.key, required this.animal, required this.reproducoes, required this.proxima, required this.irPara});
  final Reg animal;
  final List<Reg> reproducoes;
  final Reg? proxima;
  final void Function(Reg? outro) irPara;

  int _conta(String tabela) =>
      Db.registros(tabela).where((r) => (r['animal_id'] as num?)?.toInt() == animal['id']).length;

  void _seguir(BuildContext context) {
    if (!context.mounted) return;
    if (proxima == null) {
      avisar(context, 'Salvo. Este era o último animal da lista.');
      return;
    }
    irPara(proxima);
  }

  Future<void> _lancar(BuildContext context, String tabela, Widget tela) async {
    final antes = _conta(tabela);
    await Navigator.push(context, MaterialPageRoute(builder: (_) => tela));
    // Só segue se o lançamento foi salvo.
    if (_conta(tabela) > antes && context.mounted) _seguir(context);
  }

  Future<void> _dg(BuildContext context, Reg servico) async {
    var data = hojeIso();
    final r = await showDialog<String>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setState) => AlertDialog(
          title: Text('Diagnóstico · ${txt(animal['brinco'])}'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${txt(servico['tipo'])} em ${br(servico['data'])}'),
            const SizedBox(height: 12),
            DateField(label: 'Data do DG', value: data, permitirFuturo: false, obrigatorio: true,
                onChanged: (v) => setState(() => data = v ?? data)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
            OutlinedButton(onPressed: () => Navigator.pop(d, 'Vazia'), child: const Text('Vazia')),
            FilledButton(onPressed: () => Navigator.pop(d, 'Prenhe'), child: const Text('Prenhe')),
          ],
        ),
      ),
    );
    if (r == null || !context.mounted) return;
    await Db.lancarDiagnostico(servico['id'] as int, r, data);
    if (context.mounted) _seguir(context);
  }

  @override
  Widget build(BuildContext context) {
    final semDg = reproducoes
        .where((r) => r['parto_data'] == null && r['diagnostico'] != 'Prenhe' && r['diagnostico'] != 'Vazia')
        .lastOrNull;
    final botoes = <Widget>[
      if (Db.podeGravar('pesagens'))
        ActionChip(
          key: const Key('seguir-pesar'),
          avatar: const Icon(Icons.monitor_weight_outlined, size: 18),
          label: const Text('Pesar'),
          onPressed: () => _lancar(context, 'pesagens', PesagemFormPage(animal: animal)),
        ),
      if (semDg != null && Db.podeGravar('reproducoes'))
        ActionChip(
          key: const Key('seguir-dg'),
          avatar: const Icon(Icons.favorite_outline, size: 18),
          label: const Text('DG (prenhe/vazia)'),
          onPressed: () => _dg(context, semDg),
        ),
      if (Db.podeGravar('sanidade'))
        ActionChip(
          key: const Key('seguir-vacina'),
          avatar: const Icon(Icons.vaccines_outlined, size: 18),
          label: const Text('Vacina / remédio'),
          onPressed: () => _lancar(context, 'sanidade', SanidadeFormPage(animal: animal)),
        ),
    ];
    if (botoes.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(proxima == null ? 'Lançar' : 'Lançar e ir para a próxima (${txt(proxima!['brinco'])})',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: botoes),
        ]),
      ),
    );
  }
}
