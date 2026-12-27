// Telas da área de nascimentos: Modo Maternidade (ronda do pasto), Painel
// Cria, ajustes da cria, ocorrências da maternidade, aborto, previsão de
// desmama, agenda do bezerro e as escolhas por nota do parto.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../dados/cadastro_animal.dart' show marcarDescarte;
import '../dados/cria.dart';
import '../dados/db.dart';
import '../dados/estacao.dart' show MesPartos;
import '../dispositivos/leitor_teclado.dart';
import '../tema.dart';
import '../util/util.dart';
import 'animais.dart' show FichaAnimalPage, NascimentoFormPage;

const _roxo = Color(0xFF6A1B9A);
const _rosa = Color(0xFFAD1457);
const _azulClaro = Color(0xFF1565C0);
const _laranja = Color(0xFFE65100);
const _verde = Color(0xFF2E7D32);
const _marrom = Color(0xFF6D4C41);

const coresDificuldade = <int, Color>{1: _verde, 2: Color(0xFF9E9D24), 3: _laranja, 4: Cores.alerta, 5: Color(0xFF880E4F)};
const coresVigor = <int, Color>{1: _verde, 2: _laranja, 3: Cores.alerta};
const coresNota = <int, Color>{1: Cores.alerta, 2: _laranja, 3: Color(0xFF9E9D24), 4: Color(0xFF558B2F), 5: _verde};

String _pct(double? v) => v == null ? '-' : '${(v * 100).toStringAsFixed(0)}%';

/// Escolha de uma nota por botões coloridos (toque para marcar; toque de novo para limpar, se opcional).
class EscolhaNota extends StatelessWidget {
  const EscolhaNota(this.titulo, this.valor, this.opcoes, this.aoMudar,
      {super.key, this.detalhes, this.cores, this.opcional = false});
  final String titulo;
  final int? valor;
  final Map<int, String> opcoes;
  final Map<int, String>? detalhes;
  final Map<int, Color>? cores;
  final ValueChanged<int> aoMudar;
  final bool opcional;

  @override
  Widget build(BuildContext context) {
    final det = valor == null ? null : detalhes?[valor];
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in opcoes.entries)
            ChoiceChip(
              label: Text('${e.key} · ${e.value}'),
              selected: valor == e.key,
              selectedColor: (cores?[e.key] ?? Cores.oliva).withValues(alpha: 0.85),
              labelStyle: TextStyle(
                color: valor == e.key ? Colors.white : Cores.tinta,
                fontWeight: valor == e.key ? FontWeight.w700 : null,
              ),
              showCheckmark: false,
              onSelected: (_) => aoMudar(e.key),
            ),
        ]),
        if (det != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(det, style: const TextStyle(color: Colors.black54))),
        if (opcional && valor == null)
          const Padding(padding: EdgeInsets.only(top: 4), child: Text('Opcional', style: TextStyle(color: Colors.black54))),
      ]),
    );
  }
}

/// Tira (ou escolhe) a foto do animal. Devolve true se salvou.
Future<bool> tirarFotoAnimal(BuildContext context, int animalId, {bool camera = true}) async {
  final img = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 800,
    maxHeight: 800,
    imageQuality: 70,
  );
  if (img == null) return false;
  final bytes = await img.readAsBytes();
  if (bytes.length > 700 * 1024) {
    if (context.mounted) avisar(context, 'Foto grande demais. Tente de novo mais de longe ou com menos luz.');
    return false;
  }
  await Db.salvarFoto(animalId, base64Encode(bytes));
  return true;
}

/// Depois de salvar o parto: foto do bezerro e, se forem gêmeos, o segundo.
Future<void> depoisDoParto(BuildContext context, int criaId, {bool gemeo = false, bool natimorto = false}) async {
  final cria = Db.registro('animais', criaId);
  if (cria == null || !context.mounted) return;
  final op = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(title: Text('Parto salvo · ${txt(cria['brinco'])}', style: const TextStyle(fontWeight: FontWeight.w800))),
        if (gemeo)
          ListTile(
            leading: const Icon(Icons.child_friendly_outlined, color: _roxo),
            title: const Text('Registrar o gêmeo'),
            onTap: () => Navigator.pop(c, 'gemeo'),
          ),
        if (!natimorto)
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined, color: _azulClaro),
            title: const Text('Tirar foto do bezerro'),
            onTap: () => Navigator.pop(c, 'foto'),
          ),
        ListTile(leading: const Icon(Icons.check), title: const Text('Pronto'), onTap: () => Navigator.pop(c)),
      ]),
    ),
  );
  if (!context.mounted) return;
  if (op == 'foto') {
    await tirarFotoAnimal(context, criaId);
    if (gemeo && context.mounted) return depoisDoParto(context, criaId, gemeo: true);
  }
  if (op == 'gemeo' && context.mounted) {
    final mae = Db.registro('animais', cria['mae_id']);
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => NascimentoFormPage(mae: mae, gemeoDe: cria)));
  }
}

void _ir(BuildContext context, Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

class _Atalho extends StatelessWidget {
  const _Atalho(this.texto, this.icone, this.cor, this.onTap);
  final String texto;
  final IconData icone;
  final Color cor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: cor,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icone, color: Colors.white, size: 30),
              const SizedBox(height: 6),
              Text(texto,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
            ]),
          ),
        ),
      );
}

/// Atalhos coloridos da área de nascimentos (topo da tela Nascimentos).
class AtalhosCria extends StatelessWidget {
  const AtalhosCria({super.key});

  @override
  Widget build(BuildContext context) {
    final largo = MediaQuery.sizeOf(context).width >= 700;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: GridView.count(
        crossAxisCount: largo ? 6 : 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: (largo ? 1.6 : 1.05) / MediaQuery.textScalerOf(context).scale(1),
        children: [
          _Atalho('Modo Maternidade', Icons.baby_changing_station_outlined, _roxo, () => _ir(context, const ModoMaternidadePage())),
          _Atalho('Painel Cria', Icons.insights_outlined, _azulClaro, () => _ir(context, const PainelCriaPage())),
          _Atalho('Previsão de desmama', Icons.event_available_outlined, _verde, () => _ir(context, const PrevisaoDesmamaPage())),
          if (Db.podeGravar('ocorrencias'))
            _Atalho('Ocorrência', Icons.report_problem_outlined, _laranja, () => _ir(context, const OcorrenciaMaternidadePage())),
          if (Db.podeGravar('reproducoes'))
            _Atalho('Aborto', Icons.heart_broken_outlined, _rosa, () => _ir(context, const AbortoPage())),
          _Atalho('Ajustes da cria', Icons.tune, _marrom, () => _ir(context, const ConfigCriaPage())),
        ],
      ),
    );
  }
}

// ======================= Modo Maternidade =======================

/// Ronda do pasto maternidade: recém-nascidos com o checklist, vacas para parir
/// (novilhas à parte) e as ocorrências. Funciona sem sinal, como o resto do app.
class ModoMaternidadePage extends StatefulWidget {
  const ModoMaternidadePage({super.key});

  @override
  State<ModoMaternidadePage> createState() => _ModoMaternidadePageState();
}

class _ModoMaternidadePageState extends State<ModoMaternidadePage> {
  /// 'todas', 'novilhas' ou 'vacas'.
  String filtro = 'todas';
  VoidCallback? _cancelarLeitor;

  @override
  void initState() {
    super.initState();
    // Bastão no brinco: vaca para parir abre o registro do parto; as outras, a ficha.
    _cancelarLeitor = LeitorTeclado.instancia.assinar((codigo) {
      if (!(ModalRoute.of(context)?.isCurrent ?? false) || parecePeso(codigo)) return;
      _abrirPeloBrinco(codigo);
    });
  }

  @override
  void dispose() {
    _cancelarLeitor?.call();
    super.dispose();
  }

  Future<void> _abrirPeloBrinco(String codigo) async {
    final a = await Db.buscarPorCodigo(codigo.trim(), soDestaFazenda: true);
    if (!mounted) return;
    if (a == null) return avisar(context, 'Nenhum animal com o brinco $codigo nesta propriedade.');
    final parir = vacasParaParir(hojeIso(), ate: 3650).where((v) => v.vaca['id'] == a['id']).firstOrNull;
    if (parir != null && Db.podeGravar('animais')) {
      _ir(context, NascimentoFormPage(mae: parir.vaca, reproducao: parir.servico));
    } else {
      _ir(context, FichaAnimalPage(a['id'] as int));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    final pode = Db.podeGravar('animais');
    return Scaffold(
      appBar: AppBar(title: const Text('Modo Maternidade')),
      floatingActionButton: !pode
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              backgroundColor: _roxo,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Registrar parto'),
              onPressed: () => _ir(context, const NascimentoFormPage()),
            ),
      body: AoMudar<(List<Reg>, List<VacaParir>, List<Reg>)>(
        carregar: () async => (recemNascidos(hoje), vacasParaParir(hoje, ate: 60), ocorrenciasMaternidade(hoje, dias: 15)),
        builder: (context, d) {
          final (nascidos, parir, ocorr) = d;
          final lista = parir.where((v) => filtro == 'todas' || (filtro == 'novilhas') == v.novilha).toList();
          final atrasadas = lista.where((v) => v.falta < 0).toList();
          final semana = lista.where((v) => v.falta >= 0 && v.falta <= 7).toList();
          final mes = lista.where((v) => v.falta > 7 && v.falta <= 30).toList();
          final depois = lista.where((v) => v.falta > 30).toList();
          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            Container(
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: _roxo.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
              child: Text(
                'Ronda do pasto: ${nascidos.length} recém-nascido(s) nos últimos 7 dias · '
                '${parir.where((v) => v.falta <= 7).length} vaca(s) para parir nesta semana'
                '${parir.where((v) => v.falta < 0).isEmpty ? '' : ' · ${parir.where((v) => v.falta < 0).length} atrasada(s)'}.\n'
                'Passe no pasto de manhã e à tarde. Não mexa no bezerro nas primeiras horas, a não ser que haja problema.\n'
                'Com o bastão: encoste no brinco da vaca e o registro do parto abre sozinho.',
                style: const TextStyle(fontSize: 15),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.report_problem_outlined, color: _laranja),
                    label: const Text('Ocorrência'),
                    onPressed: () => _ir(context, const OcorrenciaMaternidadePage()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.heart_broken_outlined, color: _rosa),
                    label: const Text('Aborto'),
                    onPressed: () => _ir(context, const AbortoPage()),
                  ),
                ),
              ]),
            ),
            Secao('Recém-nascidos (${nascidos.length})'),
            if (nascidos.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Nenhum bezerro nos últimos 7 dias.')),
            for (final c in nascidos) ChecklistBezerro(c),
            Secao('Vacas para parir (${lista.length})'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'todas', label: Text('Todas (${parir.length})')),
                  ButtonSegment(value: 'novilhas', label: Text('Novilhas (${parir.where((v) => v.novilha).length})')),
                  ButtonSegment(value: 'vacas', label: Text('Vacas (${parir.where((v) => !v.novilha).length})')),
                ],
                selected: {filtro},
                onSelectionChanged: (s) => setState(() => filtro = s.first),
              ),
            ),
            if (parir.any((v) => v.novilha))
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text('Novilhas de primeira cria ficam num pasto separado das vacas e pedem mais atenção no parto.',
                    style: TextStyle(color: Colors.black54)),
              ),
            if (lista.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Nenhuma prenhe com parto previsto nos próximos 60 dias. Os partos previstos vêm do diagnóstico de gestação.')),
            for (final (titulo, grupo, cor) in [
              ('Atrasadas', atrasadas, Cores.alerta),
              ('Próximos 7 dias', semana, _laranja),
              ('De 8 a 30 dias', mes, _azulClaro),
              ('De 31 a 60 dias', depois, Colors.black54),
            ])
              if (grupo.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
                  child: Text('$titulo (${grupo.length})', style: TextStyle(color: cor, fontWeight: FontWeight.w800)),
                ),
                for (final v in grupo) _VacaParirTile(v, pode: pode),
              ],
            if (ocorr.isNotEmpty) ...[
              const Secao('Ocorrências dos últimos 15 dias'),
              for (final o in ocorr)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.report_problem_outlined, color: _laranja),
                  title: Text('${o['tipo']} · ${txt(o['brinco'])}'),
                  subtitle: Text([
                    br(o['data']),
                    if (txt(o['descricao']).isNotEmpty) txt(o['descricao']),
                    if (o['veterinario'] == true) 'veterinário chamado',
                  ].join(' · ')),
                  onTap: o['animal_id'] == null ? null : () => _ir(context, FichaAnimalPage(o['animal_id'] as int)),
                ),
            ],
          ]);
        },
      ),
    );
  }
}

class _VacaParirTile extends StatelessWidget {
  const _VacaParirTile(this.v, {required this.pode});
  final VacaParir v;
  final bool pode;

  @override
  Widget build(BuildContext context) {
    final quando = v.falta < 0
        ? 'previsto há ${-v.falta} dia(s)'
        : (v.falta == 0 ? 'previsto para hoje' : 'previsto em ${v.falta} dia(s)');
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: (v.novilha ? _rosa : _roxo).withValues(alpha: 0.15),
        child: Icon(v.novilha ? Icons.female : Icons.pets, color: v.novilha ? _rosa : _roxo),
      ),
      title: Text('${txt(v.vaca['brinco'])}${txt(v.vaca['nome']).isEmpty ? '' : ' · ${v.vaca['nome']}'}',
          style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text([
        '${br(v.previsto)} · $quando',
        if (v.novilha) 'novilha',
        if (v.sexoFeto != null) 'feto ${v.sexoFeto!.toLowerCase()}',
        if (txt(v.servico['touro']).isNotEmpty) 'pai ${v.servico['touro']}',
      ].join(' · ')),
      onTap: () => _ir(context, FichaAnimalPage(v.vaca['id'] as int)),
      trailing: !pode
          ? null
          : FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _roxo),
              onPressed: () => _ir(context, NascimentoFormPage(mae: v.vaca, reproducao: v.servico)),
              child: const Text('Pariu'),
            ),
    );
  }
}

/// Bezerro com o checklist do recém-nascido: toque no item para marcar.
class ChecklistBezerro extends StatelessWidget {
  const ChecklistBezerro(this.cria, {super.key});
  final Reg cria;

  Future<void> _tocar(BuildContext context, String item, bool feito) async {
    final id = cria['id'] as int;
    switch (item) {
      case 'Cura do umbigo':
      case 'Colostro':
        await marcarCuidado(id, item, feito ? null : hojeIso());
      case 'Brinco':
        final c = TextEditingController(text: feito ? txt(cria['brinco']) : '');
        final b = await showDialog<String>(
          context: context,
          builder: (d) => AlertDialog(
            title: const Text('Brinco do bezerro'),
            content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Número do brinco')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Salvar')),
            ],
          ),
        );
        if (b == null || b.isEmpty) return;
        try {
          await Db.atualizar('animais', id, {'brinco': b, if (!feito) 'brinco_provisorio': cria['brinco']});
        } on RegistroDuplicado catch (e) {
          if (context.mounted) avisar(context, e.mensagem);
        }
      case 'Peso ao nascer':
        if (feito) return;
        final c = TextEditingController();
        final p = await showDialog<double>(
          context: context,
          builder: (d) => AlertDialog(
            title: const Text('Peso ao nascer'),
            content: TextField(
              controller: c,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Peso', suffixText: 'kg'),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(d, lerNumero(c.text)), child: const Text('Salvar')),
            ],
          ),
        );
        if (p == null) return;
        if (p < 10 || p > 80) {
          if (context.mounted) avisar(context, 'Peso de ${numeroBr(p)} kg fora do normal (10 a 80 kg).');
          return;
        }
        await Db.inserir('pesagens', {'animal_id': id, 'data': txt(cria['nascimento']).substring(0, 10), 'peso': p, 'evento': 'Nascimento'});
    }
  }

  @override
  Widget build(BuildContext context) {
    final feitos = cuidadosFeitos(cria);
    final pode = Db.podeGravar('animais');
    final dias = diasEntre(txt(cria['nascimento']).substring(0, 10), hojeIso());
    final mae = Db.registro('animais', cria['mae_id']);
    final vig = (cria['vigor'] as num?)?.toInt();
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            onTap: () => _ir(context, FichaAnimalPage(cria['id'] as int)),
            child: Row(children: [
              Icon(cria['sexo'] == 'F' ? Icons.female : Icons.male, color: cria['sexo'] == 'F' ? _rosa : _azulClaro),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${txt(cria['brinco'])} · ${dias == 0 ? 'nasceu hoje' : '$dias dia(s)'}'
                  '${mae == null ? '' : ' · mãe ${mae['brinco']}'}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              if (vig != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: (coresVigor[vig] ?? Colors.grey).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
                  child: Text('Vigor ${escoresVigor[vig] ?? vig}', style: TextStyle(color: coresVigor[vig], fontWeight: FontWeight.w700)),
                ),
            ]),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final item in cuidadosRecemNascido)
              FilterChip(
                label: Text(item, style: const TextStyle(color: Cores.tinta, fontWeight: FontWeight.w600)),
                selected: feitos.contains(item),
                selectedColor: _verde.withValues(alpha: 0.2),
                checkmarkColor: _verde,
                avatar: feitos.contains(item) ? null : const Icon(Icons.radio_button_unchecked, size: 18, color: Cores.alerta),
                onSelected: !pode ? null : (_) => _tocar(context, item, feitos.contains(item)),
              ),
          ]),
        ]),
      ),
    );
  }
}

// ======================= Ocorrência da maternidade =======================

class OcorrenciaMaternidadePage extends StatefulWidget {
  const OcorrenciaMaternidadePage({super.key, this.animal});
  final Reg? animal;

  @override
  State<OcorrenciaMaternidadePage> createState() => _OcorrenciaMaternidadePageState();
}

class _OcorrenciaMaternidadePageState extends State<OcorrenciaMaternidadePage> {
  Reg? animal;
  String tipo = tiposOcorrenciaMaternidade.first;
  String data = hojeIso();
  bool veterinario = false;
  final providencia = TextEditingController();

  @override
  void initState() {
    super.initState();
    animal = widget.animal;
  }

  @override
  void dispose() {
    providencia.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    if (animal == null) {
      avisar(context, 'Escolha a vaca ou o bezerro.');
      return;
    }
    if (tipo == 'Aborto') {
      await registrarAborto(animal!['id'] as int, data, obs: nulo(providencia.text));
    } else {
      await salvarOcorrenciaMaternidade(animal!, tipo, data, providencia: nulo(providencia.text), veterinario: veterinario);
    }
    if (!mounted) return;
    avisar(context, 'Ocorrência salva.');
    if (tipo == 'Morte do bezerro' && animal!['status'] == 'Ativo' && animal!['mae_id'] != null) {
      avisar(context, 'Lance também a saída por morte do bezerro (Mortes), com a causa.');
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ocorrência da maternidade')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        AnimalField(label: 'Vaca ou bezerro *', animal: animal, onChanged: (a) => setState(() => animal = a)),
        gap,
        DateField(label: 'Data', value: data, obrigatorio: true, onChanged: (v) => setState(() => data = v!)),
        const SizedBox(height: 14),
        const Text('O que aconteceu', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final t in tiposOcorrenciaMaternidade)
            ChoiceChip(
              label: Text(t),
              selected: tipo == t,
              selectedColor: _laranja.withValues(alpha: 0.85),
              labelStyle: TextStyle(color: tipo == t ? Colors.white : Cores.tinta),
              showCheckmark: false,
              onSelected: (_) => setState(() => tipo = t),
            ),
        ]),
        if (tipo == 'Aborto')
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('A prenhez da vaca é fechada como perda e sai dos partos previstos.', style: TextStyle(color: Colors.black54)),
          ),
        gap,
        campoTexto(providencia, 'O que foi feito (providência)', linhas: 3),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Veterinário chamado'),
          value: veterinario,
          onChanged: (v) => setState(() => veterinario = v),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: _salvar, icon: const Icon(Icons.save), label: const Text('Salvar ocorrência')),
      ]),
    );
  }
}

// ======================= Aborto =======================

class AbortoPage extends StatefulWidget {
  const AbortoPage({super.key});

  @override
  State<AbortoPage> createState() => _AbortoPageState();
}

class _AbortoPageState extends State<AbortoPage> {
  Reg? vaca;
  String data = hojeIso();
  final obs = TextEditingController();

  @override
  void dispose() {
    obs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prenhes = vacasParaParir(hojeIso(), ate: 400);
    return Scaffold(
      appBar: AppBar(title: const Text('Registrar aborto')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        AnimalField(label: 'Vaca *', animal: vaca, sexo: 'F', onChanged: (a) => setState(() => vaca = a)),
        if (vaca == null && prenhes.isNotEmpty) ...[
          const Padding(padding: EdgeInsets.only(top: 8), child: Text('Ou toque numa prenhe:')),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final v in prenhes.take(40))
              ActionChip(label: Text(txt(v.vaca['brinco'])), onPressed: () => setState(() => vaca = v.vaca)),
          ]),
        ],
        gap,
        DateField(label: 'Data do aborto', value: data, obrigatorio: true, onChanged: (v) => setState(() => data = v!)),
        gap,
        campoTexto(obs, 'Observações (causa provável, feto, exames)', linhas: 3),
        const SizedBox(height: 8),
        const Text('A prenhez é fechada como perda, sai dos partos previstos e a vaca volta para as vazias. '
            'Abortos repetidos entram nos motivos de descarte. Avise o veterinário: brucelose e outras doenças causam aborto.',
            style: TextStyle(color: Colors.black54)),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _rosa),
          icon: const Icon(Icons.save),
          label: const Text('Salvar aborto'),
          onPressed: () async {
            if (vaca == null) {
              avisar(context, 'Escolha a vaca.');
              return;
            }
            await registrarAborto(vaca!['id'] as int, data, obs: nulo(obs.text));
            if (!context.mounted) return;
            avisar(context, 'Aborto registrado.');
            Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}

// ======================= Ajustes da cria =======================

class ConfigCriaPage extends StatefulWidget {
  const ConfigCriaPage({super.key});

  @override
  State<ConfigCriaPage> createState() => _ConfigCriaPageState();
}

class _ConfigCriaPageState extends State<ConfigCriaPage> {
  late ConfigCria c = configCria();

  Widget _numero(String titulo, String detalhe, int valor, int min, int max, int passo, ValueChanged<int> mudar, String unidade) =>
      ListTile(
        title: Text(titulo),
        subtitle: Text(detalhe),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(onPressed: valor - passo < min ? null : () => setState(() => mudar(valor - passo)), icon: const Icon(Icons.remove_circle_outline)),
          Text('$valor $unidade', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          IconButton(onPressed: valor + passo > max ? null : () => setState(() => mudar(valor + passo)), icon: const Icon(Icons.add_circle_outline)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final pode = Db.podeGravar('config');
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes da cria')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        _numero('Limite do intervalo entre partos', 'Acima disso a vaca entra na lista de descarte (meta da Embrapa: 12 a 13 meses).',
            c.iepLimiteMeses, 12, 24, 1, (v) => c.iepLimiteMeses = v, 'meses'),
        _numero('Idade da desmama', 'Usada na previsão de desmama e na agenda do bezerro.', c.desmamaDias, 150, 300, 15,
            (v) => c.desmamaDias = v, 'dias'),
        _numero('Pasto maternidade', 'Quantos dias antes do parto a Fila do dia avisa para levar a vaca.', c.maternidadeDias, 7, 60, 1,
            (v) => c.maternidadeDias = v, 'dias'),
        SwitchListTile(
          title: const Text('Mochar os bezerros'),
          subtitle: const Text('Avisa na Fila do dia entre 1 e 3 meses de idade.'),
          value: c.mochacao,
          onChanged: (v) => setState(() => c.mochacao = v),
        ),
        SwitchListTile(
          title: const Text('Castrar os machos'),
          subtitle: const Text('Avisa na Fila do dia na idade escolhida.'),
          value: c.castracao,
          onChanged: (v) => setState(() => c.castracao = v),
        ),
        if (c.castracao)
          _numero('Idade da castração', '', c.castracaoMeses, 2, 24, 1, (v) => c.castracaoMeses = v, 'meses'),
        SwitchListTile(
          title: const Text('Pesar por idade'),
          subtitle: const Text('Avisa na Fila do dia quando o animal faz a idade marcada e ainda não foi pesado.'),
          value: c.pesagem,
          onChanged: (v) => setState(() => c.pesagem = v),
        ),
        if (c.pesagem)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, children: [
              for (final m in ConfigCria.idadesPesagem)
                FilterChip(
                  label: Text('$m meses'),
                  selected: c.pesagemMeses.contains(m),
                  onSelected: (v) => setState(() => v ? c.pesagemMeses.add(m) : c.pesagemMeses.remove(m)),
                ),
            ]),
          ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text('As vacinas de brucelose, clostridiose e raiva seguem o Calendário sanitário (Fila do dia › calendário).',
              style: TextStyle(color: Colors.black54)),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            icon: const Icon(Icons.save),
            label: const Text('Salvar ajustes'),
            onPressed: !pode
                ? null
                : () async {
                    await salvarConfigCria(c);
                    if (!context.mounted) return;
                    avisar(context, 'Ajustes salvos.');
                    Navigator.pop(context);
                  },
          ),
        ),
      ]),
    );
  }
}

// ======================= Previsão de desmama =======================

class PrevisaoDesmamaPage extends StatelessWidget {
  const PrevisaoDesmamaPage({super.key});

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    return Scaffold(
      appBar: AppBar(title: const Text('Previsão de desmama')),
      body: AoMudar<List<PrevisaoDesmama>>(
        carregar: () async => previsaoDesmama(hoje),
        builder: (context, lista) {
          if (lista.isEmpty) {
            return const Vazio('Nenhum bezerro para desmamar.\nOs bezerros com data de nascimento aparecem aqui até a pesagem de Desmama.',
                icone: Icons.event_available_outlined);
          }
          final meses = <String, List<PrevisaoDesmama>>{};
          for (final p in lista) {
            meses.putIfAbsent(p.mes, () => []).add(p);
          }
          final semPeso = lista.where((p) => p.pesoProjetado == null).length;
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Desmama aos ${configCria().desmamaDias} dias. O peso projetado usa o ganho diário de cada bezerro '
                '(pesagens com 14 dias ou mais de distância).'
                '${semPeso == 0 ? '' : ' $semPeso bezerro(s) sem peso projetado: pese de novo para calcular.'}',
              ),
            ),
            for (final e in meses.entries) ...[
              Secao('${nomeMesAno(e.key)} · ${e.value.length} bezerro(s)'
                  '${_mediaProj(e.value) == null ? '' : ' · média ${kg(_mediaProj(e.value))}'}'),
              for (final p in e.value)
                ListTile(
                  dense: true,
                  leading: Icon(p.cria['sexo'] == 'F' ? Icons.female : Icons.male,
                      color: p.data.compareTo(hoje) < 0 ? Cores.alerta : (p.cria['sexo'] == 'F' ? _rosa : _azulClaro)),
                  title: Text('${txt(p.cria['brinco'])} · ${br(p.data)}${p.data.compareTo(hoje) < 0 ? ' (passou)' : ''}'),
                  subtitle: Text([
                    if (p.pesoAtual != null) 'último peso ${kg(p.pesoAtual)} em ${br(p.dataPeso)}',
                    if (p.gmd != null) 'GMD ${gmd(p.gmd!)}',
                  ].join(' · ')),
                  trailing: Text(p.pesoProjetado == null ? '-' : kg(p.pesoProjetado),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  onTap: () => _ir(context, FichaAnimalPage(p.cria['id'] as int)),
                ),
            ],
          ]);
        },
      ),
    );
  }
}

double? _mediaProj(List<PrevisaoDesmama> l) {
  final v = [for (final p in l) if (p.pesoProjetado != null) p.pesoProjetado!];
  return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
}

const _mesesNome = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
String nomeMesAno(String ym) => '${_mesesNome[int.parse(ym.substring(5, 7)) - 1]}/${ym.substring(0, 4)}';

// ======================= Agenda do bezerro =======================

/// Linhas da agenda do bezerro para a ficha.
List<Widget> agendaBezerroWidgets(BuildContext context, Reg cria) {
  final hoje = hojeIso();
  final ag = agendaBezerro(cria);
  if (ag.isEmpty) return const [];
  final escore = (cria['parto_dificuldade'] as num?)?.toInt();
  final vig = (cria['vigor'] as num?)?.toInt();
  final hab = (cria['mae_habilidade'] as num?)?.toInt();
  final ub = (cria['mae_ubere'] as num?)?.toInt();
  return [
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (escore != null) Info('Parto', '$escore · ${escoresParto[escore] ?? ''}${cria['gemeo'] == true ? ' · gêmeos' : ''}'),
        if (cria['natimorto'] == true) const Info('Situação', 'Nasceu morto'),
        if (vig != null) Info('Vigor', '${escoresVigor[vig] ?? vig} (${detalheVigor[vig] ?? ''})'),
        if (hab != null) Info('Mãe no parto', 'Habilidade ${notasHabilidade[hab] ?? hab}${ub == null ? '' : ' · úbere ${notasUbere[ub] ?? ub}'}'),
        if (hab == null && ub != null) Info('Mãe no parto', 'Úbere ${notasUbere[ub] ?? ub}'),
      ]),
    ),
    if (cria['natimorto'] != true)
      for (final e in ag)
        ListTile(
          dense: true,
          leading: Icon(e.feito ? Icons.check_circle : Icons.radio_button_unchecked,
              color: e.feito ? _verde : (e.data.compareTo(hoje) <= 0 ? Cores.alerta : Colors.black38)),
          title: Text(e.nome, style: TextStyle(decoration: e.feito ? TextDecoration.lineThrough : null)),
          trailing: Text(br(e.data)),
          onTap: !Db.podeGravar('animais') || (e.chave != 'Cura do umbigo' && e.chave != 'Colostro')
              ? null
              : () => marcarCuidado(cria['id'] as int, e.chave, e.feito ? null : hojeIso()),
        ),
  ];
}

// ======================= Painel Cria =======================

class PainelCriaPage extends StatefulWidget {
  const PainelCriaPage({super.key});

  @override
  State<PainelCriaPage> createState() => _PainelCriaPageState();
}

class _Dados {
  _Dados(this.atual, this.anterior, this.config, this.eficiencia, this.iep, this.touros, this.maes, this.previstos, this.desmama);
  final PainelCria atual, anterior;
  final ConfigCria config;
  final List<EficienciaVaca> eficiencia;
  final List<(Reg, double)> iep;
  final List<PartosTouro> touros;
  final List<NotaMae> maes;
  final List<MesPartos> previstos;
  final List<PrevisaoDesmama> desmama;
}

class _PainelCriaPageState extends State<PainelCriaPage> {
  int ano = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Painel Cria'), actions: [
        IconButton(
          tooltip: 'Ajustes da cria',
          icon: const Icon(Icons.tune),
          onPressed: () => _ir(context, const ConfigCriaPage()),
        ),
      ]),
      body: AoMudar<_Dados>(
        carregar: () async {
          final c = configCria();
          return _Dados(
            painelCria(ano, config: c),
            painelCria(ano - 1, config: c),
            c,
            eficienciaVacaBezerro(),
            iepAcimaDoLimite(config: c),
            facilidadePorTouro(),
            notasDasMaes().where((m) => m.fraca).toList(),
            partosPrevistosPorMes(),
            previsaoDesmama(hojeIso(), config: c),
          );
        },
        builder: (context, d) => _corpo(context, d),
      ),
    );
  }

  Widget _corpo(BuildContext context, _Dados d) {
    final a = d.atual, b = d.anterior;
    final efic = {for (final k in ['Eficiente', 'Média', 'Baixa']) k: d.eficiencia.where((e) => e.classe == k).length};
    final baixas = d.eficiencia.where((e) => e.classe == 'Baixa').toList();
    final desmamaMes = <String, int>{};
    for (final p in d.desmama) {
      desmamaMes[nomeMesAno(p.mes)] = (desmamaMes[nomeMesAno(p.mes)] ?? 0) + 1;
    }
    return ListView(padding: const EdgeInsets.only(bottom: 40), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(onPressed: () => setState(() => ano--), icon: const Icon(Icons.chevron_left)),
          Text('Estação $ano', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          IconButton(onPressed: ano >= DateTime.now().year ? null : () => setState(() => ano++), icon: const Icon(Icons.chevron_right)),
        ]),
      ),
      Center(child: Text('Comparando com ${ano - 1}', style: const TextStyle(color: Colors.black54))),
      const Secao('Indicadores da estação'),
      _Comparacao('Natalidade', a.base.natalidade, b.base.natalidade, _pct, maiorMelhor: true, meta: 'meta 80% ou mais'),
      _Comparacao('Taxa de desmame', a.base.taxaDesmame, b.base.taxaDesmame, _pct, maiorMelhor: true, meta: 'meta 75% ou mais'),
      _Comparacao('Kg de bezerro por matriz', a.base.kgPorMatriz, b.base.kgPorMatriz, (v) => v == null ? '-' : kg(v),
          maiorMelhor: true),
      _Comparacao('Peso médio à desmama', a.base.pesoMedioDesmama, b.base.pesoMedioDesmama, (v) => v == null ? '-' : kg(v),
          maiorMelhor: true),
      _Comparacao('Peso ajustado aos 205 dias', a.p205Medio, b.p205Medio, (v) => v == null ? '-' : kg(v), maiorMelhor: true),
      _Comparacao('Intervalo entre partos', a.iepMedio, b.iepMedio,
          (v) => v == null ? '-' : '${(v / 30.4).toStringAsFixed(1)} meses', maiorMelhor: false, meta: 'meta 12 a 13 meses'),
      _Comparacao('Partos nos primeiros 60 dias', a.concentracao60, b.concentracao60, _pct,
          maiorMelhor: true, meta: 'parição concentrada: meta 60% ou mais'),
      _Comparacao('Mortalidade até 7 dias', a.mortalidade0a7, b.mortalidade0a7, _pct, maiorMelhor: false),
      _Comparacao('Mortalidade até a desmama', a.mortalidadeAteDesmama, b.mortalidadeAteDesmama, _pct,
          maiorMelhor: false, meta: 'meta abaixo de 4%'),
      _Comparacao('Partos difíceis', a.taxaDificil, b.taxaDificil, _pct, maiorMelhor: false),
      _Comparacao('Checklist do recém-nascido completo', a.taxaChecklist, b.taxaChecklist, _pct, maiorMelhor: true),
      const Secao('Partos'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          _Etiqueta('${a.partos} partos', _roxo),
          _Etiqueta('${a.natimortos} nascidos mortos', Cores.alerta),
          _Etiqueta('${a.gemeos} gêmeos', _azulClaro),
          _Etiqueta('${a.abortos} abortos', _rosa),
          _Etiqueta('Peso ao nascer ${a.pesoNascerMedio == null ? '-' : kg(a.pesoNascerMedio)}', _verde),
        ]),
      ),
      if (a.comEscore > 0) ...[
        const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('Como foram os partos', style: TextStyle(fontWeight: FontWeight.w700))),
        Barras({for (final e in a.porDificuldade.entries) '${e.key} · ${escoresParto[e.key]}': e.value}),
      ],
      if (a.porVigor.values.any((v) => v > 0)) ...[
        const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('Vigor dos bezerros', style: TextStyle(fontWeight: FontWeight.w700))),
        Barras({for (final e in a.porVigor.entries) escoresVigor[e.key]!: e.value}),
      ],
      if (a.base.mortesPorCausa.isNotEmpty) ...[
        const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('Mortes do ano por causa', style: TextStyle(fontWeight: FontWeight.w700))),
        Barras(a.base.mortesPorCausa),
      ],
      Secao('Partos previstos por mês', acao: TextButton(onPressed: () => _ir(context, const ModoMaternidadePage()), child: const Text('MATERNIDADE'))),
      if (d.previstos.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Nenhuma prenhe com parto previsto.'))
      else
        Barras({for (final m in d.previstos) nomeMesAno(m.mes): m.total}),
      Secao('Previsão de desmama (${d.desmama.length})',
          acao: TextButton(onPressed: () => _ir(context, const PrevisaoDesmamaPage()), child: const Text('VER BEZERROS'))),
      if (d.desmama.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Nenhum bezerro para desmamar.'))
      else
        Barras(desmamaMes),
      const Secao('Eficiência vaca × bezerro'),
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Text('Peso do bezerro aos 205 dias ÷ peso da vaca. Eficiente: 45% ou mais · Média: 40 a 45% · Baixa: menos de 40%.',
            style: TextStyle(color: Colors.black54)),
      ),
      if (d.eficiencia.isEmpty)
        const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Sem dados ainda. Pese as vacas junto com os bezerros na desmama (ou no parto).'))
      else ...[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, children: [
            _Etiqueta('${efic['Eficiente']} eficientes', _verde),
            _Etiqueta('${efic['Média']} médias', _laranja),
            _Etiqueta('${efic['Baixa']} baixas', Cores.alerta),
          ]),
        ),
        for (final e in baixas.take(30))
          ListTile(
            dense: true,
            leading: const Icon(Icons.trending_down, color: Cores.alerta),
            title: Text('Vaca ${txt(e.vaca['brinco'])} · ${_pct(e.razao)}'),
            subtitle: Text('Cria ${txt(e.cria['brinco'])}: ${kg(e.p205)} aos 205 dias · vaca ${kg(e.pesoVaca)} em ${br(e.dataPesoVaca)}'),
            onTap: () => _ir(context, FichaAnimalPage(e.vaca['id'] as int)),
          ),
      ],
      Secao('Intervalo entre partos acima de ${d.config.iepLimiteMeses} meses (${d.iep.length})',
          acao: TextButton(onPressed: () => _ir(context, const ConfigCriaPage()), child: const Text('LIMITE'))),
      if (d.iep.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Nenhuma vaca acima do limite.'))
      else
        for (final (v, dias) in d.iep)
          ListTile(
            dense: true,
            leading: const Icon(Icons.schedule, color: Cores.alerta),
            title: Text('${txt(v['brinco'])} · ${(dias / 30.4).toStringAsFixed(1)} meses'),
            subtitle: Text(v['descarte'] == true ? 'Já marcada para descarte' : 'Sugestão: descarte'),
            onTap: () => _ir(context, FichaAnimalPage(v['id'] as int)),
            trailing: v['descarte'] == true || !Db.podeGravar('animais')
                ? null
                : TextButton(
                    onPressed: () => marcarDescarte(v['id'] as int, 'Intervalo entre partos longo', hojeIso()),
                    child: const Text('DESCARTE'),
                  ),
          ),
      const Secao('Facilidade de parto por touro'),
      if (d.touros.isEmpty)
        const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Aparece quando os partos tiverem o escore e o pai (touro ou sêmen) lançados.'))
      else
        for (final t in d.touros)
          ListTile(
            dense: true,
            leading: Icon(t.evitarEmNovilhas ? Icons.warning_amber : Icons.check_circle_outline,
                color: t.evitarEmNovilhas ? Cores.alerta : _verde),
            title: Text('${t.touro} · ${t.partos} parto(s) · ${_pct(t.taxaDificil)} difíceis'),
            subtitle: Text([
              if (t.novilhas > 0) '${t.novilhas} em novilhas (${t.dificeisNovilhas} difíceis)',
              if (t.pesoNascer != null) 'peso ao nascer ${kg(t.pesoNascer)}',
              if (t.evitarEmNovilhas) 'evitar em novilhas',
            ].join(' · ')),
          ),
      Secao('Mães fracas (${d.maes.length})'),
      if (d.maes.isEmpty)
        const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Nenhuma vaca com nota de habilidade materna ou de úbere 2 ou menos, nem rejeição de cria.'))
      else
        for (final m in d.maes)
          ListTile(
            dense: true,
            leading: const Icon(Icons.pets, color: _laranja),
            title: Text(txt(m.vaca['brinco'])),
            subtitle: Text([
              if (m.habilidade != null) 'habilidade ${m.habilidade!.toStringAsFixed(1)}',
              if (m.ubere != null) 'úbere ${m.ubere!.toStringAsFixed(1)}',
              if (m.rejeicoes > 0) 'rejeitou cria ${m.rejeicoes}×',
            ].join(' · ')),
            onTap: () => _ir(context, FichaAnimalPage(m.vaca['id'] as int)),
          ),
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 20, 16, 0),
        child: Text(
            'Natalidade, desmame e kg por matriz contam as matrizes (fêmeas com 24 meses ou mais) em 1º de janeiro. '
            'Metas de referência da Embrapa Gado de Corte.',
            style: TextStyle(color: Colors.black54, fontSize: 13)),
      ),
    ]);
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.texto, this.cor);
  final String texto;
  final Color cor;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: cor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
        child: Text(texto, style: TextStyle(color: cor, fontWeight: FontWeight.w700)),
      );
}

/// Indicador com o valor desta estação, o da anterior e a seta (verde se melhorou).
class _Comparacao extends StatelessWidget {
  const _Comparacao(this.titulo, this.atual, this.anterior, this.formato, {required this.maiorMelhor, this.meta});
  final String titulo;
  final double? atual, anterior;
  final String Function(double?) formato;
  final bool maiorMelhor;
  final String? meta;

  @override
  Widget build(BuildContext context) {
    Widget? seta;
    if (atual != null && anterior != null && (atual! - anterior!).abs() > 1e-9) {
      final subiu = atual! > anterior!;
      final melhor = subiu == maiorMelhor;
      seta = Icon(subiu ? Icons.arrow_upward : Icons.arrow_downward, color: melhor ? _verde : Cores.alerta, size: 20);
    }
    return ListTile(
      dense: true,
      title: Text(titulo, style: const TextStyle(fontSize: 15)),
      subtitle: Text(['antes: ${formato(anterior)}', if (meta != null) meta!].join(' · ')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(formato(atual), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        if (seta != null) Padding(padding: const EdgeInsets.only(left: 4), child: seta),
      ]),
    );
  }
}
