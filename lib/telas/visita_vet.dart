import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/db.dart';
import '../dados/dia_a_dia.dart' show apagarDoDiario, salvarNoDiario;
import '../dados/equipe.dart';
import '../dados/visita_vet.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/microfone.dart';
import 'funcionarios.dart' show FuncionarioFormPage;

const _roxo = Color(0xFF6A1B9A);

void _abrir(BuildContext context, Widget p) => Navigator.push(context, MaterialPageRoute(builder: (_) => p));

/// Visitas do veterinário: as marcadas e as que já foram.
class VisitaVetPage extends StatelessWidget {
  const VisitaVetPage({super.key});

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    return Scaffold(
      appBar: AppBar(title: const Text('Visita do veterinário')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        backgroundColor: _roxo,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Marcar visita'),
        onPressed: () => _abrir(context, const VisitaVetFormPage()),
      ),
      body: AoMudar<(List<Reg>, List<Reg>)>(
        carregar: () async => (visitasVet(feitas: false), visitasVet(feitas: true)),
        builder: (context, d) {
          final (marcadas, feitas) = d;
          if (marcadas.isEmpty && feitas.isEmpty) {
            return const Vazio(
                'Nenhuma visita marcada.\nMarque a data e o Eito junta o que há para o veterinário fazer: diagnósticos, brucelose, touros e IATF.',
                icone: Icons.medical_services_outlined);
          }
          Widget item(Reg v) {
            final atrasada = v['feito'] != true && txt(v['data']).compareTo(hoje) < 0;
            return ListTile(
              leading: CircleAvatar(
                backgroundColor: _roxo.withValues(alpha: 0.14),
                child: Icon(v['feito'] == true ? Icons.check : Icons.medical_services_outlined, color: _roxo),
              ),
              title: Text('${br(v['data'])}${txt(v['hora']).isEmpty ? '' : ' às ${v['hora']}'}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                  [
                    txt(v['veterinario']),
                    if (atrasada) 'A data passou: marque como feita ou mude o dia',
                    txt(v[v['feito'] == true ? 'resultado' : 'pedido']),
                  ].where((x) => x.isNotEmpty).join('\n'),
                  style: TextStyle(color: atrasada ? Cores.alerta : null)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _abrir(context, VisitaVetDetalhePage(id: v['id'] as int)),
            );
          }

          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            if (marcadas.isNotEmpty) const Secao('Marcadas'),
            for (final v in marcadas) item(v),
            if (feitas.isNotEmpty) const Secao('Já feitas'),
            for (final v in feitas) item(v),
          ]);
        },
      ),
    );
  }
}

/// A visita com a lista do serviço, para mandar ao veterinário e dar baixa.
class VisitaVetDetalhePage extends StatelessWidget {
  const VisitaVetDetalhePage({super.key, required this.id});
  final int id;

  Future<void> _feita(BuildContext context) async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Visita feita'),
        content: TextField(
          controller: c,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: 'O que ele fez ou recomendou', suffixIcon: BotaoMicrofone(c)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Salvar')),
        ],
      ),
    );
    if (r == null) return;
    await Db.atualizar('diario', id, {'feito': true, 'feito_em': hojeIso(), 'resultado': r});
    if (context.mounted) avisar(context, 'Visita feita. Lance os diagnósticos e as vacinas nas fichas.');
  }

  @override
  Widget build(BuildContext context) {
    return AoMudar<Reg?>(
      carregar: () async => Db.registro('diario', id),
      builder: (context, v) {
        if (v == null) return Scaffold(appBar: AppBar(), body: const Vazio('Esta visita foi apagada.'));
        final feita = v['feito'] == true;
        final grupos = feita ? const <GrupoVisita>[] : servicoDaVisita(txt(v['data']));
        return Scaffold(
          appBar: AppBar(title: Text('Visita de ${br(v['data'])}'), actions: [
            IconButton(
                tooltip: 'Mudar',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _abrir(context, VisitaVetFormPage(visita: v))),
            IconButton(
              tooltip: 'Apagar',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmar(context, 'Apagar esta visita?', '', ok: 'Apagar', lixeira: true) || !context.mounted) return;
                Navigator.pop(context);
                await apagarDoDiario(v);
              },
            ),
          ]),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
            if (txt(v['veterinario']).isNotEmpty)
              Text(txt(v['veterinario']), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            if (feita) ...[
              Text('Feita em ${br(v['feito_em'])}'),
              if (txt(v['resultado']).isNotEmpty) ...[gap, Text(txt(v['resultado']), style: const TextStyle(fontSize: 16))],
            ],
            if (txt(v['pedido']).isNotEmpty) ...[gap, Text('Também: ${v['pedido']}', style: const TextStyle(fontSize: 16))],
            if (!feita) ...[
              if (grupos.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('O Eito não achou diagnóstico, brucelose, andrológico nem IATF para este dia.'),
                ),
              for (final g in grupos)
                Card(
                  margin: const EdgeInsets.only(top: 12),
                  child: ExpansionTile(
                    initiallyExpanded: g.linhas.length <= 10,
                    title: Text('${g.titulo} · ${g.linhas.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    expandedAlignment: Alignment.centerLeft,
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [for (final l in g.linhas) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(l))],
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1B7F3B), foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Icons.send),
                label: const Text('Mandar a lista pelo WhatsApp'),
                onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(textoVisitaVet(v))}'),
                    mode: LaunchMode.externalApplication),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('visita-feita'),
                style: FilledButton.styleFrom(
                    backgroundColor: _roxo, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Icons.check),
                label: const Text('Visita feita'),
                onPressed: () => _feita(context),
              ),
            ],
          ]),
        );
      },
    );
  }
}

class VisitaVetFormPage extends StatefulWidget {
  const VisitaVetFormPage({super.key, this.visita});
  final Reg? visita;

  @override
  State<VisitaVetFormPage> createState() => _VisitaVetFormPageState();
}

class _VisitaVetFormPageState extends State<VisitaVetFormPage> {
  Reg? get v => widget.visita;
  late String? data = v == null ? somaDias(hojeIso(), 1) : txt(v!['data']);
  late final vet = TextEditingController(text: v == null ? _ultimoVet() : txt(v!['veterinario']));
  late final hora = TextEditingController(text: txt(v?['hora']));
  late final pedido = TextEditingController(text: txt(v?['pedido']));

  /// O da última visita; na primeira, o cadastrado, se for um só.
  static String _ultimoVet() {
    final ultimo = txt([...visitasVet(feitas: false), ...visitasVet(feitas: true)].firstOrNull?['veterinario']);
    final cadastrados = veterinariosCadastrados();
    return ultimo.isEmpty && cadastrados.length == 1 ? cadastrados.single : ultimo;
  }

  /// Veterinários com acesso pela Equipe (só o dono lê a lista).
  List<String> daEquipe = const [];

  @override
  void initState() {
    super.initState();
    _lerEquipe();
  }

  Future<void> _lerEquipe() async {
    final dono = Db.dono;
    if (!Db.ehDono || dono == null) return;
    try {
      final l = await Equipe.membros(dono);
      if (!mounted) return;
      setState(() => daEquipe = [
            for (final m in l)
              if (m.papel == 'veterinario' && !m.pausado && (m.fazendas == null || m.fazendas!.contains(Db.pid))) m.nome,
          ]);
    } catch (_) {} // sem internet: ficam os cadastrados na fazenda
  }

  /// Abre o cadastro de prestador já como veterinário e escolhe o que foi salvo.
  Future<void> _cadastrar() async {
    final antes = veterinariosCadastrados();
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const FuncionarioFormPage(prestador: true, funcao: 'Veterinário')));
    if (!mounted) return;
    final novo = veterinariosCadastrados().where((n) => !antes.contains(n)).firstOrNull;
    setState(() {
      if (novo != null) vet.text = novo;
    });
  }

  @override
  void dispose() {
    for (final c in [vet, hora, pedido]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _salvar() async {
    if (data == null) return avisar(context, 'Informe a data da visita.');
    await salvarNoDiario('visita_vet', {
      'data': data,
      'hora': nulo(hora.text),
      'veterinario': nulo(vet.text),
      'pedido': nulo(pedido.text),
      if (v == null) 'feito': false,
    }, id: v?['id'] as int?);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AvisoSairSemSalvar(
        child: Scaffold(
          appBar: AppBar(title: Text(v == null ? 'Marcar visita' : 'Mudar a visita')),
          bottomNavigationBar: BotaoSalvar(onPressed: _salvar),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            DateField(label: 'Dia da visita', value: data, obrigatorio: true, agenda: true, onChanged: (x) => setState(() => data = x)),
            gap,
            campoTexto(hora, 'Hora (se combinou)'),
            gap,
            AoMudar<List<String>>(
              carregar: () async => nomesDeVeterinario(daEquipe: daEquipe),
              builder: (context, nomes) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (nomes.isEmpty)
                  campoTexto(vet, 'Veterinário')
                else
                  campoComLista(vet, 'Veterinário', nomes,
                      key: const Key('visita-vet'), ajuda: 'Toque na seta para escolher ou digite outro nome'),
                if (Db.podeGravar('funcionarios'))
                  TextButton.icon(
                    key: const Key('cadastrar-vet'),
                    icon: const Icon(Icons.person_add_alt_1),
                    label: const Text('Cadastrar veterinário'),
                    onPressed: _cadastrar,
                  ),
              ]),
            ),
            gap,
            TextField(
              controller: pedido,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: 'O que mais pedir para ele', suffixIcon: BotaoMicrofone(pedido)),
            ),
            gap,
            const Text('Os diagnósticos, a brucelose, os touros e a IATF do dia entram sozinhos na lista.'),
          ]),
        ),
      );
}
