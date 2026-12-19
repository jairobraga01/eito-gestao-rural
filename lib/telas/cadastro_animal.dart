// Partes da ficha do animal: resumo, alertas, linha do tempo, desempenho com
// gráfico, avaliação (EPMURAS, dentição, temperamento, medidas), ocorrências,
// fotos e documentos, descarte, editar vários e a ficha em PDF/WhatsApp.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/cadastro_animal.dart';
import '../dados/db.dart';
import '../dados/documentos_fazenda.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../dispositivos/voz_stub.dart' if (dart.library.js_interop) '../dispositivos/voz_web.dart';
import '../tema.dart';
import '../util/util.dart';

String _n(num v, [int casas = 1]) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(casas).replaceAll('.', ',');

// ======================= Resumo no topo =======================

class ResumoAnimalCard extends StatelessWidget {
  const ResumoAnimalCard(this.a, {super.key});
  final Reg a;

  @override
  Widget build(BuildContext context) {
    final r = resumoAnimal(a, hojeIso());
    Widget item(IconData i, String valor, String rotulo, {Color? cor}) => Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: (cor ?? Cores.oliva).withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            Icon(i, color: cor ?? Cores.oliva, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(valor, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15), maxLines: 2),
                Text(rotulo, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700)),
              ]),
            ),
          ]),
        );
    final itens = <Widget>[
      if (r.idade.isNotEmpty) item(Icons.cake_outlined, r.idade, r.idadeEstimada ? 'idade (pelos dentes)' : 'idade'),
      if (r.peso != null)
        item(Icons.monitor_weight_outlined, '${_n(r.peso!)} kg', 'peso em ${br(r.dataPeso)}')
      else if (a['status'] == 'Ativo')
        item(Icons.monitor_weight_outlined, 'Sem pesagem', 'último peso', cor: Colors.grey),
      if (r.gmd != null) item(Icons.trending_up, '${_n(r.gmd!, 3)} kg', 'GMD da última pesagem', cor: r.gmd! < 0 ? Cores.alerta : null),
      if (txt(a['lote_nome']).isNotEmpty || txt(a['piquete_nome']).isNotEmpty)
        item(Icons.place_outlined, txt(a['lote_nome']).isNotEmpty ? txt(a['lote_nome']) : txt(a['piquete_nome']),
            txt(a['lote_nome']).isNotEmpty ? 'lote' : 'piquete/pasto', cor: Colors.brown),
      if (r.categoriaReprodutiva != null) item(Icons.female, r.categoriaReprodutiva!, 'categoria reprodutiva', cor: Colors.pink),
      if (r.valorHoje != null) item(Icons.attach_money, moeda(r.valorHoje), 'vale hoje (peso × @)', cor: Cores.azul),
      if (r.custo != null) item(Icons.receipt_long_outlined, moeda(r.custo), 'custo acumulado', cor: Colors.brown),
      if (r.margem != null)
        item(Icons.savings_outlined, moeda(r.margem), 'margem', cor: r.margem! < 0 ? Cores.alerta : Cores.sucesso),
    ];
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (r.situacao != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: (r.situacao!.startsWith('Prenhe') ? Cores.sucesso : Cores.azul).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(children: [
                Icon(Icons.favorite, color: r.situacao!.startsWith('Prenhe') ? Cores.sucesso : Cores.azul),
                const SizedBox(width: 8),
                Expanded(child: Text(r.situacao!, style: const TextStyle(fontWeight: FontWeight.w700))),
              ]),
            ),
          LayoutBuilder(builder: (context, c) {
            final colunas = c.maxWidth >= 520 ? 3 : 2;
            final w = (c.maxWidth - (colunas - 1) * 8) / colunas;
            return Wrap(spacing: 8, runSpacing: 8, children: [for (final x in itens) SizedBox(width: w, child: x)]);
          }),
        ]),
      ),
    );
  }
}

// ======================= Alertas =======================

class AlertasAnimal extends StatelessWidget {
  const AlertasAnimal(this.a, {super.key, required this.aoTocar});
  final Reg a;
  final void Function(AlertaAnimal) aoTocar;

  @override
  Widget build(BuildContext context) {
    final lista = alertasAnimal(a, hojeIso());
    if (lista.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(children: [
        for (final al in lista)
          ListTile(
            dense: true,
            leading: Icon(
              switch (al.nivel) {
                NivelAlerta.grave => Icons.error_outline,
                NivelAlerta.atencao => Icons.warning_amber_rounded,
                NivelAlerta.info => Icons.info_outline,
              },
              color: switch (al.nivel) {
                NivelAlerta.grave => Cores.alerta,
                NivelAlerta.atencao => Colors.orange.shade800,
                NivelAlerta.info => Cores.azul,
              },
            ),
            title: Text(al.texto),
            trailing: al.acao == null ? null : const Icon(Icons.chevron_right),
            onTap: al.acao == null ? null : () => aoTocar(al),
          ),
      ]),
    );
  }
}

// ======================= Atalhos com legenda =======================

class AtalhoAnimal {
  const AtalhoAnimal(this.icone, this.rotulo, this.cor, this.acao);
  final IconData icone;
  final String rotulo;
  final Color cor;
  final VoidCallback acao;
}

class GradeAtalhosAnimal extends StatelessWidget {
  const GradeAtalhosAnimal(this.atalhos, {super.key});
  final List<AtalhoAnimal> atalhos;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: LayoutBuilder(builder: (context, c) {
        final colunas = c.maxWidth >= 520 ? 6 : 4;
        final w = (c.maxWidth - (colunas - 1) * 8) / colunas;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final at in atalhos)
            SizedBox(
              width: w,
              height: 92,
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: at.acao,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                    child: Column(children: [
                      CircleAvatar(
                        radius: 19,
                        backgroundColor: at.cor.withValues(alpha: 0.12),
                        child: Icon(at.icone, color: at.cor, size: 21),
                      ),
                      const SizedBox(height: 6),
                      Text(at.rotulo,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.15)),
                    ]),
                  ),
                ),
              ),
            ),
        ]);
      }),
    );
  }
}

// ======================= Descarte =======================

Future<void> escolherDescarte(BuildContext context, Reg a) async {
  final sugeridos = motivosDescarteSugerido(a, hojeIso());
  final m = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Marcar para descarte', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          if (sugeridos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Sugerido pela Embrapa: ${sugeridos.join('; ')}.', style: TextStyle(color: Colors.orange.shade900)),
            ),
          for (final mot in motivosDescarte)
            ListTile(
              leading: Icon(Icons.radio_button_unchecked, color: a['descarte_motivo'] == mot ? Cores.oliva : null),
              title: Text(mot),
              onTap: () => Navigator.pop(c, mot),
            ),
          if (a['descarte'] == true)
            ListTile(
              leading: const Icon(Icons.undo, color: Cores.sucesso),
              title: const Text('Tirar do descarte'),
              onTap: () => Navigator.pop(c, ''),
            ),
        ]),
      ),
    ),
  );
  if (m == null) return;
  await marcarDescarte(a['id'] as int, m.isEmpty ? null : m, hojeIso());
}

/// Animais marcados para descarte, com o botão de vender todos.
class ParaDescartePage extends StatelessWidget {
  const ParaDescartePage({super.key, required this.vender, required this.abrir});
  final void Function(BuildContext, List<Reg>) vender;
  final void Function(BuildContext, Reg) abrir;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Para descarte')),
      body: AoMudar<List<Reg>>(
        carregar: () async => paraDescarte(),
        builder: (context, lista) {
          if (lista.isEmpty) return const Vazio('Nenhum animal marcado para descarte.', icone: Icons.outbox_outlined);
          return ListView(padding: const EdgeInsets.only(bottom: 90), children: [
            // Só quem lança vendas vê o botão (o peão marcaria os animais como
            // vendidos sem a venda).
            if (Db.podeGravar('saidas'))
              Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  icon: const Icon(Icons.sell_outlined),
                  label: Text('Vender os ${lista.length}'),
                  onPressed: () => vender(context, lista),
                ),
              ),
            for (final a in lista)
              ListTile(
                leading: const Icon(Icons.outbox_outlined, color: Cores.alerta),
                title: Text(rotulo(a)),
                subtitle: Text([txt(a['categoria']), txt(a['descarte_motivo']), if (a['descarte_data'] != null) 'desde ${br(a['descarte_data'])}']
                    .where((x) => x.isNotEmpty)
                    .join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => abrir(context, a),
              ),
          ]);
        },
      ),
    );
  }
}

// ======================= Ocorrência =======================

class OcorrenciaAnimalPage extends StatefulWidget {
  const OcorrenciaAnimalPage({super.key, required this.animal, this.ocorrencia});
  final Reg animal;
  final Reg? ocorrencia;

  @override
  State<OcorrenciaAnimalPage> createState() => _OcorrenciaAnimalPageState();
}

class _OcorrenciaAnimalPageState extends State<OcorrenciaAnimalPage> {
  late String tipo = (widget.ocorrencia?['tipo'] as String?) ?? tiposOcorrenciaAnimal.first;
  late String data = (widget.ocorrencia?['data'] as String?) ?? hojeIso();
  late final descricao = TextEditingController(text: txt(widget.ocorrencia?['descricao']));
  late bool resolvida = widget.ocorrencia?['resolvida'] != false;

  /// Foto do curral (JPEG em base64), guardada com o id da ocorrência.
  String? foto;
  bool fotoMudou = false, ouvindo = false;

  @override
  void initState() {
    super.initState();
    final id = widget.ocorrencia?['id'] as int?;
    if (id != null) {
      Db.foto(id).then((f) {
        if (mounted && !fotoMudou) setState(() => foto = f);
      });
    }
  }

  @override
  void dispose() {
    descricao.dispose();
    super.dispose();
  }

  Future<void> _tirarFoto(bool camera) async {
    final img = await ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 800, maxHeight: 800, imageQuality: 70);
    if (img == null) return;
    final bytes = await img.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 700 * 1024) return avisar(context, 'Foto grande demais. Tente de novo mais de longe.');
    setState(() {
      foto = base64Encode(bytes);
      fotoMudou = true;
    });
  }

  /// Fala o que aconteceu e o texto entra na descrição.
  Future<void> _ditar() async {
    setState(() => ouvindo = true);
    final (frase, erro) = await ouvirFrase();
    if (!mounted) return;
    setState(() => ouvindo = false);
    if (frase == null || frase.trim().isEmpty) return avisar(context, erro ?? 'Não entendi. Fale de novo, mais perto do celular.');
    final atual = descricao.text.trim();
    descricao.text = atual.isEmpty ? frase.trim() : '$atual ${frase.trim()}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Ocorrência · ${rotulo(widget.animal)}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in tiposOcorrenciaAnimal)
            ChoiceChip(label: Text(t), selected: tipo == t, onSelected: (_) => setState(() => tipo = t)),
        ]),
        const SizedBox(height: 16),
        DateField(label: 'Data', value: data, obrigatorio: true, permitirFuturo: false, onChanged: (v) => setState(() => data = v!)),
        const SizedBox(height: 12),
        campoTexto(descricao, 'O que aconteceu, tratamento', linhas: 3),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (vozDisponivel)
            OutlinedButton.icon(
              key: const Key('ocorrencia-falar'),
              onPressed: ouvindo ? null : _ditar,
              icon: Icon(ouvindo ? Icons.hearing : Icons.mic),
              label: Text(ouvindo ? 'Ouvindo…' : 'Falar'),
            ),
          OutlinedButton.icon(
              onPressed: () => _tirarFoto(true), icon: const Icon(Icons.photo_camera), label: const Text('Foto')),
          OutlinedButton.icon(
              onPressed: () => _tirarFoto(false), icon: const Icon(Icons.photo_library_outlined), label: const Text('Galeria')),
        ]),
        if (foto != null) ...[
          const SizedBox(height: 8),
          Stack(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(base64Decode(foto!), height: 220, width: double.infinity, fit: BoxFit.cover),
            ),
            Positioned(
              right: 4,
              top: 4,
              child: IconButton.filled(
                tooltip: 'Tirar a foto',
                onPressed: () => setState(() {
                  foto = null;
                  fotoMudou = true;
                }),
                icon: const Icon(Icons.close),
              ),
            ),
          ]),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: !resolvida,
          onChanged: (v) => setState(() => resolvida = !v),
          title: const Text('Ainda em tratamento'),
          subtitle: const Text('Aparece no mapa como ocorrência aberta'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.save),
          label: const Text('Salvar'),
          onPressed: () async {
            final id = await salvarOcorrenciaAnimal(widget.animal,
                {'tipo': tipo, 'data': data, 'descricao': nulo(descricao.text), 'resolvida': resolvida,
                  if (fotoMudou) 'tem_foto': foto != null},
                id: widget.ocorrencia?['id'] as int?);
            if (fotoMudou) await Db.salvarFoto(id, foto);
            if (context.mounted) Navigator.pop(context);
          },
        ),
        if (widget.ocorrencia != null)
          TextButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: const Text('Excluir'),
            onPressed: () async {
              await Db.excluir('ocorrencias', widget.ocorrencia!['id'] as int);
              if (context.mounted) Navigator.pop(context);
            },
          ),
      ]),
    );
  }
}

// ======================= Avaliação =======================

class AvaliacaoAnimalPage extends StatefulWidget {
  const AvaliacaoAnimalPage({super.key, required this.animal});
  final Reg animal;

  @override
  State<AvaliacaoAnimalPage> createState() => _AvaliacaoAnimalPageState();
}

class _AvaliacaoAnimalPageState extends State<AvaliacaoAnimalPage> {
  late final Reg? ultima = ultimaAvaliacao(widget.animal);
  String data = hojeIso();
  late final notas = <String, int?>{for (final k in notasAvaliacao.keys) k: null};
  late String? dentes = widget.animal['dentes'] as String?;
  final altura = TextEditingController(), pe = TextEditingController(), frame = TextEditingController();

  bool get femea => widget.animal['sexo'] == 'F';

  @override
  void dispose() {
    for (final c in [altura, pe, frame]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _notas(String chave) {
    final (nome, max) = notasAvaliacao[chave]!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(nome, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Wrap(spacing: 6, children: [
          for (var i = 1; i <= max; i++)
            ChoiceChip(
              label: Text('$i'),
              selected: notas[chave] == i,
              onSelected: (s) => setState(() => notas[chave] = s ? i : null),
            ),
        ]),
        if (chave == 'temperamento' && notas[chave] != null)
          Text(rotulosTemperamento[notas[chave]]!, style: TextStyle(color: Colors.grey.shade700)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.animal;
    return Scaffold(
      appBar: AppBar(title: Text('Avaliação · ${rotulo(a)}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (ultima != null)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: const Icon(Icons.history),
              title: Text('Última: ${epmuras(ultima!).isEmpty ? '-' : epmuras(ultima!)}'),
              subtitle: Text('em ${br(ultima!['data'])}'),
            ),
          ),
        DateField(label: 'Data da avaliação', value: data, obrigatorio: true, permitirFuturo: false, onChanged: (v) => setState(() => data = v!)),
        const SizedBox(height: 12),
        const Text('Avaliação visual (EPMURAS)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        Text('Notas maiores são melhores, como no Geneplus/ABCZ. Temperamento: 1 = muito calmo.',
            style: TextStyle(color: Colors.grey.shade700)),
        const SizedBox(height: 8),
        for (final k in ['estrutura', 'precocidade', 'musculatura', 'umbigo', 'aprumos', 'temperamento']) _notas(k),
        if (femea) _notas('ubere'),
        const Divider(height: 24),
        escolha('Dentição', dentes, [for (final d in denticoes) d.$1], (v) => setState(() => dentes = v)),
        if (idadePelosDentes(dentes) case final t?)
          Padding(padding: const EdgeInsets.only(top: 4, left: 12), child: Text('Idade pelos dentes: $t')),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: campoTexto(altura, 'Altura da garupa', numero: true, sufixo: 'cm')),
          const SizedBox(width: 12),
          Expanded(child: campoTexto(frame, 'Frame (1 a 9)', numero: true)),
        ]),
        if (!femea) ...[
          const SizedBox(height: 12),
          campoTexto(pe, 'Perímetro escrotal', numero: true, sufixo: 'cm'),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          icon: const Icon(Icons.save),
          label: const Text('Salvar avaliação'),
          onPressed: () async {
            final v = <String, Object?>{
              'data': data,
              for (final e in notas.entries)
                if (e.value != null) e.key: e.value,
              if (dentes != null) 'dentes': dentes,
              if (lerNumero(altura.text) case final x?) 'altura_garupa': x,
              if (lerNumero(pe.text) case final x?) 'perimetro_escrotal': x,
              if (lerNumero(frame.text) case final x?) 'frame': x,
            };
            if (v.length == 1) {
              avisar(context, 'Preencha ao menos uma nota, a dentição ou uma medida.');
              return;
            }
            await salvarAvaliacao(a['id'] as int, v);
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}

// ======================= Linha do tempo =======================

const _iconesEvento = <String, (IconData, Color)>{
  'nascimento': (Icons.cake_outlined, Colors.pink),
  'entrada': (Icons.login, Cores.azul),
  'pesagem': (Icons.monitor_weight_outlined, Cores.oliva),
  'sanidade': (Icons.vaccines_outlined, Colors.teal),
  'ecc': (Icons.straighten, Colors.brown),
  'servico': (Icons.science_outlined, Colors.purple),
  'dg': (Icons.favorite_outline, Colors.purple),
  'parto': (Icons.child_friendly_outlined, Colors.pink),
  'protocolo': (Icons.event_note_outlined, Colors.purple),
  'ocorrencia': (Icons.report_outlined, Cores.alerta),
  'avaliacao': (Icons.grading, Colors.indigo),
  'brinco': (Icons.local_offer_outlined, Colors.orange),
  'movimento': (Icons.swap_horiz, Colors.blueGrey),
  'descarte': (Icons.outbox_outlined, Cores.alerta),
  'saida': (Icons.logout, Colors.grey),
};

class LinhaDoTempoPage extends StatelessWidget {
  const LinhaDoTempoPage(this.animalId, {super.key});
  final int animalId;

  @override
  Widget build(BuildContext context) {
    return AoMudar<Reg?>(
      carregar: () async => Db.registro('animais', animalId),
      builder: (context, a) {
        if (a == null) return Scaffold(appBar: AppBar(), body: const Vazio('Animal não encontrado.'));
        final hoje = hojeIso();
        final ev = linhaDoTempo(a, hoje);
        final movs = movimentosDo(a, hoje);
        return Scaffold(
          appBar: AppBar(title: Text('Histórico · ${rotulo(a)}')),
          body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            if (movs.isNotEmpty) ...[
              const Secao('Lotes e pastos'),
              for (final m in movs)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.swap_horiz, color: Colors.blueGrey),
                  title: Text([if (m.lote.isNotEmpty) 'Lote ${m.lote}', if (m.piquete.isNotEmpty) 'Pasto ${m.piquete}'].join(' · ').ifEmpty('Sem lote')),
                  subtitle: Text('${br(m.de)} a ${m.ate == null ? 'hoje' : br(m.ate)} · ${m.dias(hoje)} dias'
                      '${m.ganho == null ? '' : ' · ganhou ${_n(m.ganho!)} kg'}${m.gmd(hoje) == null ? '' : ' (GMD ${_n(m.gmd(hoje)!, 3)})'}'),
                ),
            ],
            if (brincosAntigos(a).isNotEmpty) ...[
              const Secao('Brincos antigos'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(brincosAntigos(a).map(textoBrincoAntigo).join('\n')),
              ),
            ],
            Secao('Linha do tempo (${ev.length})'),
            if (ev.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Nada lançado ainda.')),
            for (final e in ev)
              ListTile(
                dense: true,
                leading: Icon((_iconesEvento[e.tipo] ?? (Icons.circle, Colors.grey)).$1,
                    color: (_iconesEvento[e.tipo] ?? (Icons.circle, Colors.grey)).$2),
                title: Text(e.titulo),
                subtitle: Text([br(e.data), if (e.detalhe.isNotEmpty) e.detalhe].join(' · ')),
              ),
          ]),
        );
      },
    );
  }
}

extension on String {
  String ifEmpty(String outro) => isEmpty ? outro : this;
}

// ======================= Desempenho =======================

/// Gráfico simples de linha (peso em verde, ECC em marrom) com os partos marcados.
class _GraficoAnimal extends CustomPainter {
  _GraficoAnimal(this.pesos, this.eccs, this.partos, this.estilo);
  final List<(String, double)> pesos, eccs;
  final TextStyle estilo;
  final List<String> partos;

  @override
  void paint(Canvas canvas, Size size) {
    final datas = [...pesos.map((p) => p.$1), ...eccs.map((e) => e.$1), ...partos]..sort();
    if (datas.isEmpty) return;
    final t0 = DateTime.parse(datas.first), t1 = DateTime.parse(datas.last);
    final span = t1.difference(t0).inDays.clamp(1, 100000);
    const esq = 8.0, dir = 8.0, topo = 8.0, base = 18.0;
    final w = size.width - esq - dir, h = size.height - topo - base;
    double x(String d) => esq + w * DateTime.parse(d).difference(t0).inDays / span;
    final grade = Paint()..color = Colors.grey.shade300;
    for (var i = 0; i <= 4; i++) {
      canvas.drawLine(Offset(esq, topo + h * i / 4), Offset(esq + w, topo + h * i / 4), grade);
    }
    final parto = Paint()
      ..color = Colors.pink.withValues(alpha: 0.5)
      ..strokeWidth = 2;
    for (final p in partos) {
      canvas.drawLine(Offset(x(p), topo), Offset(x(p), topo + h), parto);
    }
    void linha(List<(String, double)> pts, Color cor, double min, double max) {
      if (pts.isEmpty) return;
      double y(double v) => topo + h - h * ((v - min) / (max - min == 0 ? 1 : max - min));
      final paint = Paint()
        ..color = cor
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;
      final path = Path()..moveTo(x(pts.first.$1), y(pts.first.$2));
      for (final p in pts.skip(1)) {
        path.lineTo(x(p.$1), y(p.$2));
      }
      canvas.drawPath(path, paint);
      for (final p in pts) {
        canvas.drawCircle(Offset(x(p.$1), y(p.$2)), 3.5, Paint()..color = cor);
      }
    }

    if (pesos.isNotEmpty) {
      final vs = pesos.map((p) => p.$2);
      final mn = vs.reduce((a, b) => a < b ? a : b), mx = vs.reduce((a, b) => a > b ? a : b);
      linha(pesos, Cores.oliva, mn * 0.95, mx * 1.05);
    }
    linha(eccs, Colors.brown, 1, 5);
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (final (d, al) in [(datas.first, 0.0), (datas.last, 1.0)]) {
      tp.text = TextSpan(text: br(d), style: estilo.copyWith(fontSize: 10, color: Colors.grey.shade700));
      tp.layout();
      tp.paint(canvas, Offset(esq + (w - tp.width) * al, size.height - 14));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class DesempenhoAnimalPage extends StatelessWidget {
  const DesempenhoAnimalPage(this.animalId, {super.key});
  final int animalId;

  @override
  Widget build(BuildContext context) {
    return AoMudar<Reg?>(
      carregar: () async => Db.registro('animais', animalId),
      builder: (context, a) {
        if (a == null) return Scaffold(appBar: AppBar(), body: const Vazio('Animal não encontrado.'));
        final d = desempenhoAnimal(a);
        final g = d.genetica;
        final av = ultimaAvaliacao(a);
        Widget linha(String r, String v) => Info(r, v);
        return Scaffold(
          appBar: AppBar(title: Text('Desempenho · ${rotulo(a)}')),
          body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            if (d.pesos.length + d.eccs.length >= 2) ...[
              const Secao('Peso e ECC ao longo do tempo'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(height: 180, child: CustomPaint(painter: _GraficoAnimal(d.pesos, d.eccs, d.partos, DefaultTextStyle.of(context).style), size: Size.infinite)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Wrap(spacing: 14, children: [
                  if (d.pesos.isNotEmpty) _legenda(Cores.oliva, 'Peso (de ${_n(d.pesos.first.$2)} a ${_n(d.pesos.last.$2)} kg)'),
                  if (d.eccs.isNotEmpty) _legenda(Colors.brown, 'ECC (1 a 5)'),
                  if (d.partos.isNotEmpty) _legenda(Colors.pink, 'Partos'),
                ]),
              ),
            ],
            const Secao('Pesos nas idades padrão (ABCZ/Embrapa)'),
            if (g?.p205 == null && g?.p365 == null && g?.p550 == null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Aparece quando houver a data de nascimento e pesagens perto dos 205, 365 e 550 dias de idade.',
                    style: TextStyle(color: Colors.grey.shade700)),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(children: [
                linha('Ao nascer', g?.pn == null ? '-' : '${_n(g!.pn!)} kg${g.pnEstimado ? ' (estimado)' : ''}'),
                linha('Aos 205 dias (desmama)', g?.p205 == null ? '-' : '${_n(g!.p205!)} kg${g.i205 == null ? '' : ' · índice ${_n(g.i205!, 0)}'}'),
                linha('Aos 365 dias (ano)', g?.p365 == null ? '-' : '${_n(g!.p365!)} kg${g.i365 == null ? '' : ' · índice ${_n(g.i365!, 0)}'}'),
                linha('Aos 550 dias (sobreano)', g?.p550 == null ? '-' : '${_n(g!.p550!)} kg${g.i550 == null ? '' : ' · índice ${_n(g.i550!, 0)}'}'),
                linha('Índice de seleção', g?.indice == null ? '-' : '${_n(g!.indice!, 0)} (100 = média) · ${g.classe}'),
                if (d.mediaPai != null) linha('Filhos do pai (${a['pai']})', 'índice médio ${_n(d.mediaPai!, 0)} em ${d.filhosPai} crias'),
              ]),
            ),
            if (a['sexo'] == 'F') ...[
              const Secao('Como matriz'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(children: [
                  linha('Partos', '${d.partos.length}'),
                  linha('Idade ao 1º parto', d.idadePrimeiroParto == null ? '-' : '${d.idadePrimeiroParto} meses'),
                  linha('Intervalo entre partos', d.matriz?.iep == null ? '-' : '${d.matriz!.iep!.round()} dias (meta: até 365 a 456)'),
                  linha('Taxa de prenhez', d.matriz?.taxaPrenhez == null ? '-' : '${(d.matriz!.taxaPrenhez! * 100).round()}%'),
                  linha('Peso das crias na desmama', d.matriz?.desmama == null ? '-' : '${_n(d.matriz!.desmama!)} kg'),
                  linha('Nota da matriz', d.matriz == null ? '-' : '${d.matriz!.nota.round()} de 100 · ${d.posicaoMatriz}ª de ${d.totalMatrizes}'),
                ]),
              ),
            ] else ...[
              const Secao('Como reprodutor'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(children: [
                  linha('Serviços com diagnóstico', '${d.servicosTouro}'),
                  linha('Prenhes', d.servicosTouro == 0 ? '-' : '${d.prenhesTouro} (${(d.prenhesTouro * 100 / d.servicosTouro).round()}%)'),
                  if (a['perimetro_escrotal'] != null) linha('Perímetro escrotal', '${_n(a['perimetro_escrotal'] as num)} cm'),
                ]),
              ),
            ],
            const Secao('Avaliação e medidas'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(children: [
                linha('EPMURAS', av == null || epmuras(av).isEmpty ? '-' : '${epmuras(av)} (${br(av['data'])})'),
                linha('Temperamento', av?['temperamento'] == null ? '-' : '${av!['temperamento']} · ${rotulosTemperamento[av['temperamento']]}'),
                if (a['sexo'] == 'F') linha('Úbere e tetos', av?['ubere'] == null ? '-' : '${av!['ubere']}'),
                linha('Dentição', txt(a['dentes']).isEmpty ? '-' : '${a['dentes']} (${idadePelosDentes(a['dentes'] as String?)})'),
                linha('Altura da garupa', a['altura_garupa'] == null ? '-' : '${_n(a['altura_garupa'] as num)} cm'),
                linha('Frame', a['frame'] == null ? '-' : _n(a['frame'] as num)),
              ]),
            ),
          ]),
        );
      },
    );
  }

  Widget _legenda(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 4, color: c),
        const SizedBox(width: 4),
        Text(t, style: const TextStyle(fontSize: 12)),
      ]);
}

// ======================= Fotos e documentos =======================

class DocumentosAnimalPage extends StatefulWidget {
  const DocumentosAnimalPage({super.key, required this.animal});
  final Reg animal;

  @override
  State<DocumentosAnimalPage> createState() => _DocumentosAnimalPageState();
}

class _DocumentosAnimalPageState extends State<DocumentosAnimalPage> {
  late Future<List<DocumentoFazenda>> docs = documentosDoAnimal(widget.animal['id'] as int);
  bool ocupado = false;

  Future<void> _anexar() async {
    final campo = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final e in camposDocumentoAnimal.entries)
            ListTile(
              leading: Icon(e.key.startsWith('foto') || e.key == 'marca' ? Icons.photo_camera_outlined : Icons.description_outlined),
              title: Text(e.value),
              onTap: () => Navigator.pop(c, e.key),
            ),
        ]),
      ),
    );
    if (campo == null) return;
    final f = await escolherArquivoBytes(aceitar: '.pdf,image/*');
    if (f == null || !mounted) return;
    setState(() => ocupado = true);
    try {
      await guardarDocumentoAnimal(widget.animal['id'] as int, campo, nome: f.nome, tipo: f.tipo, bytes: f.bytes);
    } on FormatException catch (e) {
      if (mounted) avisar(context, e.message);
    } on SemSinalAnexo {
      if (mounted) avisar(context, 'Sem sinal agora: o anexo fica no aparelho e sobe quando a internet voltar.');
    } catch (_) {
      if (mounted) avisar(context, 'Não deu para guardar. Confira a internet e tente de novo.');
    }
    if (!mounted) return;
    setState(() {
      ocupado = false;
      docs = documentosDoAnimal(widget.animal['id'] as int);
    });
  }

  Future<void> _abrir(DocumentoFazenda d) async {
    final f = await lerDocumento(d.id);
    if (f == null || !mounted) return;
    if (!abrirArquivo(f.nome, f.bytes, f.tipo)) avisar(context, 'Não deu para abrir o arquivo neste aparelho.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Fotos e documentos · ${rotulo(widget.animal)}')),
      // Quem não grava documentos (peão) não vê o Anexar: a nuvem recusaria.
      floatingActionButton: !Db.podeGravar('documentos') ? null : FloatingActionButton.extended(
        onPressed: ocupado ? null : _anexar,
        icon: ocupado ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.attach_file),
        label: const Text('Anexar'),
      ),
      body: FutureBuilder<List<DocumentoFazenda>>(
        future: docs,
        builder: (context, s) {
          if (!s.hasData) {
            return s.hasError
                ? const Vazio('Sem internet para ver os anexos.', icone: Icons.cloud_off)
                : const Center(child: CircularProgressIndicator());
          }
          if (s.data!.isEmpty) {
            return const Vazio('Anexe fotos (lateral, frente, marca a fogo), GTA, registro da ABCZ, exames e nota fiscal.',
                icone: Icons.photo_library_outlined);
          }
          return ListView(padding: const EdgeInsets.only(bottom: 90), children: [
            for (final d in s.data!)
              ListTile(
                leading: Icon(d.tipo.startsWith('image') ? Icons.image_outlined : Icons.picture_as_pdf_outlined, color: Cores.oliva),
                title: Text(camposDocumentoAnimal[d.campo] ?? d.campo),
                subtitle: Text('${d.nome} · ${(d.tamanho / 1024).round()} KB'),
                onTap: () => _abrir(d),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (!await confirmar(context, 'Tirar este anexo?', d.nome, ok: 'Tirar')) return;
                    await apagarDocumento(d.id);
                    if (mounted) setState(() => docs = documentosDoAnimal(widget.animal['id'] as int));
                  },
                ),
              ),
          ]);
        },
      ),
    );
  }
}

// ======================= Editar vários =======================

class EditarVariosPage extends StatefulWidget {
  const EditarVariosPage({super.key, required this.animais});
  final List<Reg> animais;

  @override
  State<EditarVariosPage> createState() => _EditarVariosPageState();
}

class _EditarVariosPageState extends State<EditarVariosPage> {
  final raca = TextEditingController();
  String? categoria, pelagem, grau;
  int? loteId;
  List<Reg> lotes = [];

  @override
  void initState() {
    super.initState();
    Db.lotes(soAtivos: true).then((v) {
      if (mounted) setState(() => lotes = v);
    });
  }

  @override
  void dispose() {
    raca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.animais.length;
    return Scaffold(
      appBar: AppBar(title: Text('Editar $n animais')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Só muda o que você preencher. Os outros dados de cada animal ficam como estão.',
            style: TextStyle(color: Colors.grey.shade700)),
        const SizedBox(height: 12),
        campoRaca(raca),
        const SizedBox(height: 12),
        escolha('Categoria', categoria, const [...categoriasF, ...categoriasM], (v) => setState(() => categoria = v)),
        const SizedBox(height: 12),
        escolha('Pelagem', pelagem, pelagens, (v) => setState(() => pelagem = v)),
        const SizedBox(height: 12),
        escolha('Grau de sangue', grau, grausSangue, (v) => setState(() => grau = v)),
        const SizedBox(height: 12),
        escolhaId('Lote', loteId, lotes, (v) => setState(() => loteId = v), vazio: 'Não mudar'),
        const SizedBox(height: 20),
        FilledButton.icon(
          icon: const Icon(Icons.done_all),
          label: Text('Aplicar nos $n'),
          onPressed: () async {
            final ids = [for (final a in widget.animais) a['id'] as int];
            final c = await editarVarios(ids, {'raca': nulo(raca.text), 'categoria': categoria, 'pelagem': pelagem, 'grau_sangue': grau});
            if (loteId != null) {
              await Db.moverAnimais([for (final id in ids) Db.registro('animais', id)!], {'lote_id': loteId}, hojeIso());
            }
            if (!context.mounted) return;
            avisar(context, loteId != null ? '$n animais atualizados.' : '$c animais atualizados.');
            Navigator.pop(context);
          },
        ),
        if (categoria != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('A categoria só muda nos animais do sexo certo (ex.: Vaca só nas fêmeas).',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
          ),
      ]),
    );
  }
}

// ======================= PDF e WhatsApp =======================

Future<void> compartilharFicha(BuildContext context, Reg a) async {
  final op = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.picture_as_pdf_outlined, color: Cores.alerta),
          title: const Text('Ficha em PDF'),
          subtitle: const Text('Abre a impressão: escolha "Salvar como PDF"'),
          onTap: () => Navigator.pop(c, 'pdf'),
        ),
        ListTile(
          leading: const Icon(Icons.chat_outlined, color: Cores.sucesso),
          title: const Text('Enviar pelo WhatsApp'),
          subtitle: const Text('Resumo do animal em texto'),
          onTap: () => Navigator.pop(c, 'whats'),
        ),
      ]),
    ),
  );
  if (op == null || !context.mounted) return;
  if (op == 'pdf') {
    final foto = await Db.foto(a['id'] as int);
    if (!imprimirHtml(fichaAnimalHtml(a, hojeIso(), foto: foto)) && context.mounted) {
      avisar(context, 'A ficha em PDF abre no navegador (app web).');
    }
  } else {
    await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(textoFichaAnimal(a, hojeIso()))}'),
        mode: LaunchMode.externalApplication);
  }
}
