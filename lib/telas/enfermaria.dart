import 'package:material_ui/material_ui.dart';

import '../dados/cadastro_animal.dart' show tiposOcorrenciaAnimal;
import '../dados/db.dart';
import '../dados/dia_a_dia.dart' show apagarDoDiario;
import '../dados/enfermaria.dart';
import '../dados/estoque.dart' show categoriasMedicamento;
import '../tema.dart';
import '../util/util.dart';
import '../widgets/microfone.dart';
import 'animais.dart' show FichaAnimalPage;

const _vinho = Color(0xFFAD1457);

void _abrir(BuildContext context, Widget p) => Navigator.push(context, MaterialPageRoute(builder: (_) => p));

/// Enfermaria do gado: a dose de hoje, quem ainda está em tratamento e quem já saiu.
class EnfermariaPage extends StatelessWidget {
  const EnfermariaPage({super.key});

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso(), pode = Db.podeGravar('sanidade') && Db.podeGravar('diario');
    return Scaffold(
      appBar: AppBar(title: const Text('Enfermaria do gado')),
      floatingActionButton: !pode
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              backgroundColor: _vinho,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Animal doente'),
              onPressed: () => _abrir(context, const TratamentoFormPage()),
            ),
      body: AoMudar<(List<Tratamento>, List<Tratamento>)>(
        carregar: () async => (tratamentos(), tratamentos(encerrados: true)),
        builder: (context, d) {
          final (abertos, fora) = d;
          if (abertos.isEmpty && fora.isEmpty) {
            return const Vazio('Nenhum animal em tratamento.\nPonha aqui o animal doente e o remédio: o Eito mostra a dose de cada dia para marcar.',
                icone: Icons.medical_services_outlined);
          }
          final agora = [for (final t in abertos) if (t.paraHoje(hoje)) t];
          final decidir = [for (final t in abertos) if (t.dosesFeitas) t];
          final depois = [for (final t in abertos) if (!t.paraHoje(hoje) && !t.dosesFeitas) t];
          return ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 96), children: [
            if (agora.isNotEmpty) Secao('Dar hoje (${agora.length})'),
            for (final t in agora) _CartaoTratamento(t, pode: pode),
            if (agora.isEmpty && abertos.isNotEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 16, 4, 4),
                child: Text('Nenhuma dose para dar hoje.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
            if (decidir.isNotEmpty) const Secao('Tomou tudo: sarou?'),
            for (final t in decidir) _CartaoTratamento(t, pode: pode),
            if (depois.isNotEmpty) const Secao('Próximos dias'),
            for (final t in depois) _CartaoTratamento(t, pode: pode),
            if (fora.isNotEmpty) const Secao('Já saíram'),
            for (final t in fora.take(50)) _CartaoTratamento(t, pode: pode),
          ]);
        },
      ),
    );
  }
}

class _CartaoTratamento extends StatelessWidget {
  const _CartaoTratamento(this.t, {required this.pode});
  final Tratamento t;
  final bool pode;

  Future<void> _encerrar(BuildContext context) async {
    final r = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(title: Text('Como ficou o ${txt(t.animal['brinco'])}?'), children: [
        for (final x in resultadosTratamento)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, x),
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(x, style: const TextStyle(fontSize: 18))),
          ),
      ]),
    );
    if (r == null) return;
    await encerrarTratamento(t.id, hojeIso(), r);
    if (r == 'Trocou o remédio' && context.mounted) _abrir(context, TratamentoFormPage(animal: t.animal, doenca: txt(t.reg['doenca'])));
  }

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso(), feitas = t.aplicadas.length, aberto = !t.encerrado && t.animal['status'] == 'Ativo';
    final pasto = txt(Db.registro('piquetes', t.animal['piquete_id'])?['nome']);
    final atrasada = aberto && t.atrasada(hoje);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('${rotulo(t.animal)}${pasto.isEmpty ? '' : ' · $pasto'}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              onSelected: (v) async {
                if (v == 'ficha') _abrir(context, FichaAnimalPage(t.animal['id'] as int));
                if (v == 'mudar') _abrir(context, TratamentoFormPage(tratamento: t));
                if (v == 'encerrar') await _encerrar(context);
                if (v == 'reabrir') await reabrirTratamento(t.id);
                if (v == 'desfazer') {
                  final foi = await desfazerDose(t, t.aplicadas.last);
                  if (!foi && context.mounted) avisar(context, 'Só quem deu a dose, o dono ou o gerente pode desfazer.');
                }
                if (v == 'apagar' &&
                    context.mounted &&
                    await confirmar(context, 'Apagar o tratamento?', 'As doses já dadas continuam na Sanidade do animal.', ok: 'Apagar', lixeira: true)) {
                  await apagarDoDiario(t.reg);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'ficha', child: Text('Ficha do animal')),
                if (pode && aberto) const PopupMenuItem(value: 'mudar', child: Text('Mudar o tratamento')),
                if (pode && feitas > 0) const PopupMenuItem(value: 'desfazer', child: Text('Desfazer a última dose')),
                if (pode && aberto && !t.dosesFeitas) const PopupMenuItem(value: 'encerrar', child: Text('Encerrar')),
                if (pode && t.encerrado && t.animal['status'] == 'Ativo') const PopupMenuItem(value: 'reabrir', child: Text('Voltar para o tratamento')),
                if (pode) const PopupMenuItem(value: 'apagar', child: Text('Apagar')),
              ],
            ),
          ]),
          Text([txt(t.reg['doenca']), txt(t.reg['produto']), txt(t.reg['dose'])].where((x) => x.isNotEmpty).join(' · '), style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: (feitas / t.total).clamp(0, 1).toDouble(), minHeight: 10, color: _vinho, backgroundColor: _vinho.withValues(alpha: .14)),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            [
              '$feitas de ${t.total} dose${t.total == 1 ? '' : 's'}',
              if (!aberto) t.encerrado ? '${txt(t.reg['resultado'])} em ${br(t.reg['encerrado_em'])}' : txt(t.animal['status'])
              else if (atrasada) 'atrasada desde ${br(t.proxima)}'
              else if (t.proxima == hoje) 'dose de hoje'
              else if (t.proxima != null) 'próxima em ${br(t.proxima)}',
            ].join(' · '),
            style: TextStyle(color: atrasada ? Cores.alerta : Colors.black54, fontWeight: FontWeight.w600),
          ),
          if (txt(t.reg['obs']).isNotEmpty) Text(txt(t.reg['obs'])),
          if (pode && aberto && (t.paraHoje(hoje) || t.dosesFeitas)) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: t.dosesFeitas ? Cores.sucesso : _vinho, foregroundColor: Colors.white),
                  icon: Icon(t.dosesFeitas ? Icons.favorite : Icons.check),
                  label: Text(t.dosesFeitas ? 'Dizer como ficou' : 'Dei a dose ${feitas + 1} de ${t.total}'),
                  onPressed: () async {
                    if (t.dosesFeitas) return _encerrar(context);
                    await darDose(t, hoje);
                    if (context.mounted) avisar(context, 'Dose lançada na Sanidade do ${txt(t.animal['brinco'])}.');
                  },
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

class TratamentoFormPage extends StatefulWidget {
  const TratamentoFormPage({super.key, this.tratamento, this.animal, this.doenca});
  final Tratamento? tratamento;
  final Reg? animal;
  final String? doenca;

  @override
  State<TratamentoFormPage> createState() => _TratamentoFormPageState();
}

class _TratamentoFormPageState extends State<TratamentoFormPage> {
  late final r = widget.tratamento?.reg;
  late Reg? animal = widget.tratamento?.animal ?? widget.animal;
  late final doenca = TextEditingController(text: txt(r?['doenca'] ?? widget.doenca));
  late final produto = TextEditingController(text: txt(r?['produto']));
  late final dose = TextEditingController(text: txt(r?['dose']));
  late final carencia = TextEditingController(text: txt(r?['carencia']));
  late final total = TextEditingController(text: '${r?['total'] ?? 3}');
  late final obs = TextEditingController(text: txt(r?['obs']));
  late int intervalo = (r?['intervalo'] as num?)?.toInt() ?? 1;
  late String data = txt(r?['data']).isEmpty ? hojeIso() : txt(r!['data']);

  @override
  void dispose() {
    for (final c in [doenca, produto, dose, carencia, total, obs]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Remédios do estoque e os já usados em tratamento.
  List<String> get _remedios => {
        for (final i in Db.registros('insumos'))
          if (i['propriedade_id'] == Db.pid && categoriasMedicamento.contains(i['categoria'])) txt(i['nome']).trim(),
        for (final s in Db.registros('sanidade'))
          if (s['tipo'] == 'Tratamento') txt(s['produto']).trim(),
      }.where((x) => x.isNotEmpty).toList()
        ..sort();

  Future<void> _salvar() async {
    final n = int.tryParse(total.text.trim()), dias = carencia.text.trim().isEmpty ? null : int.tryParse(carencia.text.trim());
    final erro = animal == null
        ? 'Escolha o animal.'
        : produto.text.trim().isEmpty
            ? 'Informe o remédio.'
            : n == null || n < 1 || n > 60
                ? 'Informe quantas doses, de 1 a 60.'
                : carencia.text.trim().isNotEmpty && dias == null
                    ? 'A carência é em dias, só o número.'
                    : null;
    if (erro != null) return avisar(context, erro);
    await salvarTratamento({
      'animal_id': animal!['id'],
      'data': data,
      'doenca': nulo(doenca.text),
      'produto': produto.text.trim(),
      'dose': nulo(dose.text),
      'carencia': dias,
      'total': n,
      'intervalo': intervalo,
      'obs': nulo(obs.text),
    }, id: widget.tratamento?.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AvisoSairSemSalvar(
        child: Scaffold(
          appBar: AppBar(title: Text(r == null ? 'Animal doente' : 'Mudar o tratamento')),
          bottomNavigationBar: BotaoSalvar(onPressed: _salvar),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            AnimalField(label: 'Animal *', animal: animal, enabled: r == null, onChanged: (a) => setState(() => animal = a)),
            gap,
            campoTexto(doenca, 'O que ele tem'),
            Wrap(spacing: 8, children: [
              for (final x in tiposOcorrenciaAnimal)
                if (x != 'Aborto' && x != 'Parto difícil') ActionChip(label: Text(x), onPressed: () => setState(() => doenca.text = x)),
            ]),
            gap,
            campoComLista(produto, 'Remédio *', _remedios),
            gap,
            campoTexto(dose, 'Quanto por dose (ex.: 20 ml)'),
            gap,
            campoTexto(total, 'Quantas doses *', numero: true),
            gap,
            Wrap(spacing: 8, children: [
              for (final MapEntry(key: n, value: nome) in intervalosDose.entries)
                ChoiceChip(label: Text(nome), selected: intervalo == n, onSelected: (_) => setState(() => intervalo = n)),
            ]),
            gap,
            DateField(label: 'Primeira dose', value: data, obrigatorio: true, onChanged: (v) => setState(() => data = v ?? data)),
            gap,
            campoTexto(carencia, 'Carência (veja na bula)', numero: true, sufixo: 'dias'),
            gap,
            TextField(
              controller: obs,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: 'Observação', suffixIcon: BotaoMicrofone(obs)),
            ),
          ]),
        ),
      );
}
