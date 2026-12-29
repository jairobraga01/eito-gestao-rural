import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/dia_a_dia.dart' show apagarDoDiario;
import '../dados/tropa.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/tela_escura.dart';
import 'mapa.dart' show tirarFoto;

const _marrom = Color(0xFF795548);

void _abrir(BuildContext context, Widget p) => Navigator.push(context, MaterialPageRoute(builder: (_) => p));

int? _id(Object? v) => (v as num?)?.toInt();

String quandoVence(String data, String hoje) {
  final d = diasEntre(hoje, data);
  return d < 0 ? 'venceu em ${br(data)}' : d == 0 ? 'vence hoje' : d == 1 ? 'vence amanhã' : d <= 30 ? 'vence em $d dias' : 'até ${br(data)}';
}

/// Cavalos e burros da fazenda, com o que vence primeiro.
class TropaPage extends StatelessWidget {
  const TropaPage({super.key});

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso(), pode = Db.podeGravar('diario');
    return Scaffold(
      appBar: AppBar(title: const Text('Cavalos e burros')),
      floatingActionButton: !pode
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              backgroundColor: _marrom,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Cadastrar'),
              onPressed: () => _abrir(context, const CavaloFormPage()),
            ),
      body: AoMudar<(List<Reg>, List<Reg>)>(
        carregar: () async {
          // O que vence antes fica em cima; quem não tem data, no fim.
          final l = [for (final c in tropa()) (c, txt(proximosDe(_id(c['id'])!).firstOrNull?['proxima'] ?? '9999'))]..sort((a, b) => a.$2.compareTo(b.$2));
          return ([for (final x in l) x.$1], tropa(fora: true));
        },
        builder: (context, d) {
          final (l, fora) = d;
          if (l.isEmpty && fora.isEmpty) {
            return const Vazio('Cadastre os cavalos, éguas, burros e mulas da fazenda.\nO Eito avisa a ferradura, a vacina, o vermífugo e o exame que vencem.',
                icone: Icons.bedroom_baby_outlined);
          }
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
            if (pode && l.isNotEmpty)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF00695C), foregroundColor: Colors.white),
                icon: const Icon(Icons.playlist_add_check),
                label: const Text('Lançar para vários (ferrador, vacina…)'),
                onPressed: () => _abrir(context, const CuidadoFormPage()),
              ),
            const SizedBox(height: 8),
            for (final c in l)
              Builder(builder: (context) {
                final prox = proximosDe(_id(c['id'])!).firstOrNull;
                final urgente = prox != null && diasEntre(hoje, txt(prox['proxima'])) <= 7;
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(backgroundColor: _marrom, child: Icon(Icons.bedroom_baby_outlined, color: Colors.white)),
                    title: Text(txt(c['nome']), style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(
                      [
                        [txt(c['especie']), txt(c['pelagem'])].where((x) => x.isNotEmpty).join(' · '),
                        if (prox != null) '${prox['cuidado']}: ${quandoVence(txt(prox['proxima']), hoje)}',
                      ].join('\n'),
                      style: TextStyle(color: urgente ? Cores.alerta : null),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _abrir(context, CavaloPage(id: _id(c['id'])!)),
                  ),
                );
              }),
            if (fora.isNotEmpty) const Secao('Já saíram'),
            for (final c in fora)
              ListTile(
                leading: const Icon(Icons.bedroom_baby_outlined, color: Colors.grey),
                title: Text(txt(c['nome'])),
                subtitle: Text('${txt(c['saiu_por'])} em ${br(c['saiu_em'])}'),
                onTap: () => _abrir(context, CavaloPage(id: _id(c['id'])!)),
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
              child: Text('Não entram na conta do rebanho. Para sair da fazenda, confirme no órgão do seu estado quais exames a GTA pede.',
                  style: TextStyle(fontSize: 13, color: Colors.black54)),
            ),
          ]);
        },
      ),
    );
  }
}

class CavaloPage extends StatelessWidget {
  const CavaloPage({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context) => AoMudar<Reg?>(
        carregar: () async => Db.registro('diario', id),
        builder: (context, c) {
          if (c == null) return Scaffold(appBar: AppBar(), body: const Vazio('Este cadastro foi apagado.'));
          final hoje = hojeIso(), pode = Db.podeGravar('diario');
          final proximos = proximosDe(id), l = cuidadosDe(id);
          return Scaffold(
            appBar: AppBar(title: Text(txt(c['nome'])), actions: [
              if (pode) IconButton(tooltip: 'Mudar', icon: const Icon(Icons.edit), onPressed: () => _abrir(context, CavaloFormPage(cavalo: c))),
              if (pode)
                IconButton(
                  tooltip: 'Apagar',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (!await confirmar(context, 'Apagar ${c['nome']}?', 'Os cuidados lançados também saem. Se foi vendido ou morreu, mude o cadastro e marque que saiu.',
                            ok: 'Apagar') ||
                        !context.mounted) {
                      return;
                    }
                    Navigator.pop(context);
                    await apagarCavalo(id);
                  },
                ),
            ]),
            floatingActionButton: !pode || txt(c['saiu_em']).isNotEmpty
                ? null
                : FloatingActionButton.extended(
                    heroTag: null,
                    backgroundColor: const Color(0xFF00695C),
                    foregroundColor: Colors.white,
                    icon: const Icon(Icons.add),
                    label: const Text('Lançar cuidado'),
                    onPressed: () => _abrir(context, CuidadoFormPage(cavalos: [id])),
                  ),
            body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
              if (c['tem_foto'] == true)
                FutureBuilder<String?>(
                  future: Db.foto(id),
                  builder: (_, s) => s.data == null
                      ? const SizedBox.shrink()
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SemEscurecer(child: Image.memory(base64Decode(s.data!), height: 200, width: double.infinity, fit: BoxFit.cover)),
                        ),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(children: [
                    Info('Espécie', txt(c['especie'])),
                    Info('Pelagem', txt(c['pelagem'])),
                    if (txt(c['nascimento']).isNotEmpty) Info('Idade', idade(c['nascimento'])),
                    Info('Chip ou registro', txt(c['chip'])),
                    Info('Observação', txt(c['obs'])),
                    if (txt(c['saiu_em']).isNotEmpty) Info('Saiu', '${txt(c['saiu_por'])} em ${br(c['saiu_em'])}'),
                  ]),
                ),
              ),
              if (proximos.isNotEmpty) const Secao('O que vence'),
              for (final x in proximos)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.event, color: diasEntre(hoje, txt(x['proxima'])) <= 7 ? Cores.alerta : Cores.sucesso),
                  title: Text(txt(x['cuidado']), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  subtitle: Text(quandoVence(txt(x['proxima']), hoje)),
                ),
              const Secao('Histórico'),
              if (l.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Nenhum cuidado lançado.')),
              for (final x in l)
                ListTile(
                  leading: const Icon(Icons.check_circle_outline, color: _marrom),
                  title: Text('${x['cuidado']} · ${br(x['data'])}'),
                  subtitle: txt(x['obs']).isEmpty ? null : Text(txt(x['obs'])),
                  trailing: !pode
                      ? null
                      : IconButton(
                          tooltip: 'Apagar',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            if (await confirmar(context, 'Apagar o cuidado?', '', ok: 'Apagar', lixeira: true)) await apagarDoDiario(x);
                          },
                        ),
                ),
            ]),
          );
        },
      );
}

class CavaloFormPage extends StatefulWidget {
  const CavaloFormPage({super.key, this.cavalo});
  final Reg? cavalo;

  @override
  State<CavaloFormPage> createState() => _CavaloFormPageState();
}

class _CavaloFormPageState extends State<CavaloFormPage> {
  late final c = widget.cavalo;
  late final nome = TextEditingController(text: txt(c?['nome']));
  late final pelagem = TextEditingController(text: txt(c?['pelagem']));
  late final chip = TextEditingController(text: txt(c?['chip']));
  late final obs = TextEditingController(text: txt(c?['obs']));
  late String especie = especiesTropa.contains(c?['especie']) ? c!['especie'] as String : especiesTropa.first;
  late String? nascimento = nulo(txt(c?['nascimento']));
  late String? saiuEm = nulo(txt(c?['saiu_em']));
  late String saiuPor = txt(c?['saiu_por']).isEmpty ? 'Vendido' : txt(c!['saiu_por']);
  String? foto;
  bool fotoMudou = false;

  @override
  void initState() {
    super.initState();
    if (c?['tem_foto'] == true) {
      Db.foto(_id(c!['id'])!).then((f) {
        if (mounted && !fotoMudou) setState(() => foto = f);
      });
    }
  }

  @override
  void dispose() {
    for (final x in [nome, pelagem, chip, obs]) {
      x.dispose();
    }
    super.dispose();
  }

  Future<void> _salvar() async {
    if (nome.text.trim().isEmpty) return avisar(context, 'Informe o nome.');
    final id = await salvarCavalo({
      'data': txt(c?['data']).isEmpty ? hojeIso() : c!['data'],
      'nome': nome.text.trim(),
      'especie': especie,
      'pelagem': nulo(pelagem.text),
      'chip': nulo(chip.text),
      'nascimento': nascimento,
      'obs': nulo(obs.text),
      'saiu_em': saiuEm,
      'saiu_por': saiuEm == null ? null : saiuPor,
      // Sem trocar a foto, vale o que já estava (ela pode nem ter carregado, sem sinal).
      'tem_foto': fotoMudou ? foto != null : c?['tem_foto'] == true,
    }, id: _id(c?['id']));
    if (fotoMudou) await Db.salvarFoto(id, foto);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AvisoSairSemSalvar(
        child: Scaffold(
          appBar: AppBar(title: Text(c == null ? 'Cavalo ou burro' : 'Mudar cadastro')),
          bottomNavigationBar: BotaoSalvar(onPressed: _salvar),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            campoTexto(nome, 'Nome *', foco: c == null),
            gap,
            Wrap(spacing: 8, children: [
              for (final e in especiesTropa) ChoiceChip(label: Text(e), selected: especie == e, onSelected: (_) => setState(() => especie = e)),
            ]),
            gap,
            campoTexto(pelagem, 'Pelagem (tordilho, baio, alazão…)'),
            gap,
            DateField(label: 'Nascimento', value: nascimento, permitirFuturo: false, onChanged: (v) => setState(() => nascimento = v)),
            gap,
            campoTexto(chip, 'Chip ou registro'),
            gap,
            campoTexto(obs, 'Observação', linhas: 2),
            gap,
            if (foto != null)
              ClipRRect(borderRadius: BorderRadius.circular(10), child: SemEscurecer(child: Image.memory(base64Decode(foto!), height: 200, fit: BoxFit.cover))),
            OutlinedButton.icon(
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(foto == null ? 'Pôr foto' : 'Trocar foto'),
              onPressed: () async {
                final f = await tirarFoto(context);
                if (f != null && mounted) setState(() => (foto = f, fotoMudou = true));
              },
            ),
            if (c != null) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: saiuEm != null,
                onChanged: (v) => setState(() => saiuEm = v ? hojeIso() : null),
                title: const Text('Saiu da fazenda'),
              ),
              if (saiuEm != null) ...[
                Wrap(spacing: 8, children: [
                  for (final m in const ['Vendido', 'Morreu', 'Doado', 'Emprestado'])
                    ChoiceChip(label: Text(m), selected: saiuPor == m, onSelected: (_) => setState(() => saiuPor = m)),
                ]),
                gap,
                DateField(label: 'Quando', value: saiuEm, obrigatorio: true, permitirFuturo: false, onChanged: (v) => setState(() => saiuEm = v ?? saiuEm)),
              ],
            ],
          ]),
        ),
      );
}

/// Lança um cuidado para um ou vários.
class CuidadoFormPage extends StatefulWidget {
  const CuidadoFormPage({super.key, this.cavalos});

  /// null: escolhe na tela, com todos marcados.
  final List<int>? cavalos;

  @override
  State<CuidadoFormPage> createState() => _CuidadoFormPageState();
}

class _CuidadoFormPageState extends State<CuidadoFormPage> {
  final todos = tropa();
  late final Set<int> marcados = {...?widget.cavalos, if (widget.cavalos == null) for (final c in todos) _id(c['id'])!};
  String cuidado = cuidadosTropa.keys.first;
  String data = hojeIso();
  late String? proxima = _sugestao();
  final obs = TextEditingController();

  String? _sugestao() {
    final d = cuidadosTropa[cuidado];
    return d == null ? null : somaDias(data, d);
  }

  @override
  void dispose() {
    obs.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (marcados.isEmpty) return avisar(context, 'Marque pelo menos um.');
    if (cuidado == 'Outro' && obs.text.trim().isEmpty) return avisar(context, 'Escreva o que foi feito.');
    if (proxima != null && proxima!.compareTo(data) <= 0) return avisar(context, 'A próxima data tem de ser depois do dia do cuidado.');
    await lancarCuidado(marcados.toList(), {'cuidado': cuidado, 'data': data, 'proxima': proxima, 'obs': nulo(obs.text)});
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AvisoSairSemSalvar(
        child: Scaffold(
          appBar: AppBar(title: const Text('Lançar cuidado')),
          bottomNavigationBar: BotaoSalvar(onPressed: _salvar),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            escolha('O que foi feito', cuidado, cuidadosTropa.keys.toList(), (v) => setState(() {
                  cuidado = v ?? cuidado;
                  proxima = _sugestao();
                })),
            gap,
            DateField(label: 'Quando', value: data, obrigatorio: true, permitirFuturo: false, onChanged: (v) => setState(() {
                  data = v ?? data;
                  proxima = _sugestao();
                })),
            gap,
            DateField(
                label: ehExame(cuidado) ? 'Vale até (está no laudo)' : 'Próximo em (sugestão, pode mudar)',
                value: proxima,
                agenda: true,
                onChanged: (v) => setState(() => proxima = v)),
            gap,
            campoTexto(obs, cuidado == 'Outro' ? 'O que foi feito *' : 'Observação (produto, ferrador, nº do laudo)'),
            if (widget.cavalos == null) ...[
              const Secao('Para quais'),
              for (final c in todos)
                CheckboxListTile(
                  value: marcados.contains(_id(c['id'])),
                  onChanged: (v) => setState(() => v == true ? marcados.add(_id(c['id'])!) : marcados.remove(_id(c['id']))),
                  title: Text(txt(c['nome'])),
                  subtitle: Text(txt(c['especie'])),
                ),
            ],
          ]),
        ),
      );
}
