import 'package:material_ui/material_ui.dart';

import '../dados/clima.dart' show coordenadaValida, lerCoordenadas;
import '../dados/db.dart';
import '../dados/documentos_fazenda.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../dispositivos/gps.dart';
import '../util/util.dart';
import 'base.dart';

const atividadesPropriedade = ['Cria', 'Recria', 'Engorda', 'Ciclo completo', 'Leite', 'Agricultura'];

class PropriedadesPage extends StatelessWidget {
  const PropriedadesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Minhas fazendas',
      fab: FloatingActionButton(
        heroTag: null,
        tooltip: 'Adicionar propriedade',
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PropriedadeFormPage())),
        child: const Icon(Icons.add),
      ),
      corpo: AoMudar<List<Reg>>(
        carregar: Db.propriedades,
        builder: (context, lista) => ListView.separated(
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: lista.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (c, i) {
            final p = lista[i];
            final atual = p['id'] == Db.pid;
            final area = [p['area_pastagem'], p['area_benfeitoria'], p['area_app'], p['area_agricultura']]
                .whereType<num>()
                .fold<num>(0, (a, b) => a + b);
            final dados = [
              if (area > 0) ('Área total', '${num1(area)} ha'),
              if (p['area_pastagem'] is num) ('Pastagem', '${num1(p['area_pastagem'] as num)} ha'),
              if (txt(p['car']).isNotEmpty) ('CAR', txt(p['car'])),
              if (txt(p['matricula']).isNotEmpty) ('Matrícula', txt(p['matricula'])),
              if (txt(p['lcdpr_cod_itr']).isNotEmpty) ('NIRF / CIB', txt(p['lcdpr_cod_itr'])),
              if (txt(p['ccir']).isNotEmpty) ('CCIR', txt(p['ccir'])),
              if (txt(p['codigo_incra']).isNotEmpty) ('Código INCRA', txt(p['codigo_incra'])),
              if (txt(p['lcdpr_ie']).isNotEmpty) ('Inscrição estadual', txt(p['lcdpr_ie'])),
              if (p['sede_lat'] is num && p['sede_lng'] is num)
                ('Sede (lat, long)',
                    '${(p['sede_lat'] as num).toStringAsFixed(5)}, ${(p['sede_lng'] as num).toStringAsFixed(5)}'),
            ];
            final cor = Theme.of(context).colorScheme.primary;
            void editar() => Navigator.push(
                context, MaterialPageRoute(builder: (_) => PropriedadeFormPage(propriedade: p)));
            return InkWell(
              onTap: editar,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2, right: 14),
                      child: Icon(Icons.home_work_outlined, color: atual ? cor : null),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(txt(p['nome']).toUpperCase(), style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 2),
                          Text(
                            [
                              '${p['qtd']} animal(is)',
                              if (txt(p['uf']).isNotEmpty) txt(p['uf']),
                              if (txt(p['atividades']).isNotEmpty) txt(p['atividades']),
                            ].join(' · '),
                            style: TextStyle(color: Theme.of(context).hintColor),
                          ),
                          if (dados.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 20,
                              runSpacing: 6,
                              children: [
                                for (final (rotulo, valor) in dados)
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(rotulo,
                                          style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                                      SelectableText(valor,
                                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (atual)
                          const Chip(label: Text('Atual'))
                        else
                          TextButton(
                            onPressed: () => Db.selecionarPropriedade(p['id'] as int),
                            child: const Text('Usar'),
                          ),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: editar,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Editar dados'),
                        ),
                        const SizedBox(height: 6),
                        TextButton.icon(
                          onPressed: () => Navigator.push(context,
                              MaterialPageRoute(builder: (_) => DocumentosFazendaPage(propriedade: p))),
                          icon: const Icon(Icons.folder_copy_outlined, size: 18),
                          label: const Text('Documentos'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class PropriedadeFormPage extends StatefulWidget {
  const PropriedadeFormPage({super.key, this.propriedade});
  final Reg? propriedade;

  @override
  State<PropriedadeFormPage> createState() => _PropriedadeFormPageState();
}

class _PropriedadeFormPageState extends State<PropriedadeFormPage> {
  late final p = widget.propriedade;
  late final nome = TextEditingController(text: txt(p?['nome']));
  late final pastagem = TextEditingController(text: _n(p?['area_pastagem']));
  late final benfeitoria = TextEditingController(text: _n(p?['area_benfeitoria']));
  late final app = TextEditingController(text: _n(p?['area_app']));
  late final agricultura = TextEditingController(text: _n(p?['area_agricultura']));
  late final obs = TextEditingController(text: txt(p?['obs']));
  late final telefone = TextEditingController(text: txt(p?['telefone']));
  // Dados legais; NIRF e IE são os mesmos campos usados no LCDPR.
  late final car = TextEditingController(text: txt(p?['car']));
  late final matricula = TextEditingController(text: txt(p?['matricula']));
  late final nirf = TextEditingController(text: txt(p?['lcdpr_cod_itr']));
  late final ccir = TextEditingController(text: txt(p?['ccir']));
  late final incra = TextEditingController(text: txt(p?['codigo_incra']));
  late final ie = TextEditingController(text: txt(p?['lcdpr_ie']));
  // Coordenadas da sede: usadas na previsão do tempo e na chuva do painel.
  late final sedeLat = TextEditingController(text: _coord(p?['sede_lat']));
  late final sedeLng = TextEditingController(text: _coord(p?['sede_lng']));
  bool _buscandoGps = false;
  late String? uf = p?['uf'] as String?;
  late final atividades = txt(p?['atividades']).split(', ').where((x) => x.isNotEmpty).toSet();

  static String _n(Object? v) => v is num ? num1(v) : '';
  static String _coord(Object? v) => v is num ? v.toStringAsFixed(6) : '';

  /// Colou "-15.31, -49.12" num campo só: separa latitude e longitude.
  void _separarColado(String v) {
    final (a, b) = lerCoordenadas(v);
    if (a == null || b == null) return;
    sedeLat.text = a.toStringAsFixed(6);
    sedeLng.text = b.toStringAsFixed(6);
  }

  Future<void> _usarGps() async {
    setState(() => _buscandoGps = true);
    String? erro;
    final pos = await minhaPosicao(erro: (e) => erro = e);
    if (!mounted) return;
    setState(() => _buscandoGps = false);
    if (pos == null) {
      avisar(context, erro ?? 'Não foi possível pegar a posição.');
      return;
    }
    sedeLat.text = pos.lat.toStringAsFixed(6);
    sedeLng.text = pos.lng.toStringAsFixed(6);
  }

  @override
  void dispose() {
    for (final c in [nome, telefone, pastagem, benfeitoria, app, agricultura, obs, car, matricula, nirf, ccir, incra, ie, sedeLat, sedeLng]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> salvar() async {
    if (nome.text.trim().isEmpty) {
      avisar(context, 'Informe o nome da propriedade.');
      return;
    }
    if (uf == null) {
      avisar(context, 'Escolha a UF.');
      return;
    }
    if (atividades.isEmpty) {
      avisar(context, 'Escolha ao menos uma atividade.');
      return;
    }
    final lat = lerCoordenadas(sedeLat.text).$1, lng = lerCoordenadas(sedeLng.text).$1;
    final semSede = sedeLat.text.trim().isEmpty && sedeLng.text.trim().isEmpty;
    if (!semSede && !coordenadaValida(lat, lng)) {
      avisar(context, 'Latitude ou longitude da sede inválida. Ex.: -15.312345 e -49.123456');
      return;
    }
    await Db.salvarPropriedade({
      'nome': nome.text.trim(),
      'area_pastagem': lerNumero(pastagem.text),
      'area_benfeitoria': lerNumero(benfeitoria.text),
      'area_app': lerNumero(app.text),
      'area_agricultura': lerNumero(agricultura.text),
      'uf': uf,
      'atividades': [for (final a in atividadesPropriedade) if (atividades.contains(a)) a].join(', '),
      'obs': nulo(obs.text),
      'telefone': nulo(telefone.text),
      'car': nulo(car.text),
      'matricula': nulo(matricula.text),
      'lcdpr_cod_itr': nulo(nirf.text),
      'ccir': nulo(ccir.text),
      'codigo_incra': nulo(incra.text),
      'lcdpr_ie': nulo(ie.text),
      'sede_lat': semSede ? null : lat,
      'sede_lng': semSede ? null : lng,
    }, id: p?['id'] as int?);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> excluir() async {
    final todas = await Db.propriedades();
    if (!mounted) return;
    if (todas.length <= 1) {
      avisar(context, 'É preciso ter ao menos uma propriedade.');
      return;
    }
    final ok = await confirmar(
      context,
      'Excluir ${p!['nome']}?',
      'Todos os animais, lotes, piquetes e registros desta propriedade serão apagados. Isso não pode ser desfeito.',
      ok: 'Excluir tudo',
    );
    if (!ok) return;
    await Db.excluirPropriedade(p!['id'] as int);
    try {
      await apagarDocumentosDaPropriedade(p!['id'] as int);
    } catch (_) {}
    if (mounted) Navigator.pop(context);
  }

  Widget _area(TextEditingController c, String label) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, suffixText: 'ha', prefixIcon: const Icon(Icons.open_in_full)),
      );

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(
        title: Text(p == null ? 'ADICIONAR PROPRIEDADE' : 'EDITAR PROPRIEDADE'),
        actions: [
          if (p != null) IconButton(tooltip: 'Excluir', icon: const Icon(Icons.delete_outline), onPressed: excluir),
        ],
      ),
      bottomNavigationBar: BotaoSalvar(onPressed: salvar),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: nome,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome da propriedade *', prefixIcon: Icon(Icons.home_work_outlined)),
          ),
          gap,
          TextField(
            controller: telefone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
                labelText: 'Telefone de contato',
                helperText: 'Vai na mensagem de cotação enviada aos fornecedores',
                prefixIcon: Icon(Icons.phone_outlined)),
          ),
          gap,
          _area(pastagem, 'Área de pastagem'),
          gap,
          _area(benfeitoria, 'Área de benfeitoria'),
          gap,
          _area(app, 'Área de reserva / APP'),
          gap,
          _area(agricultura, 'Área de agricultura'),
          gap,
          escolha('UF *', uf, ufs, (v) => setState(() => uf = v)),
          const Secao('Localização da sede'),
          Text('Usada na previsão do tempo e na chuva do Painel. No Google Maps, toque e segure na sede '
              'e copie os números (ex.: -15.312345, -49.123456); pode colar os dois juntos no primeiro campo.',
              style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
          gap,
          Row(children: [
            Expanded(
              child: TextField(
                controller: sedeLat,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                onChanged: _separarColado,
                decoration: const InputDecoration(labelText: 'Latitude', prefixIcon: Icon(Icons.place_outlined)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: sedeLng,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                onChanged: _separarColado,
                decoration: const InputDecoration(labelText: 'Longitude'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _buscandoGps ? null : _usarGps,
              icon: _buscandoGps
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location),
              label: const Text('Usar minha posição (estando na sede)'),
            ),
          ),
          const Secao('Dados legais do imóvel'),
          campoTexto(car, 'CAR (Cadastro Ambiental Rural)'),
          gap,
          campoTexto(matricula, 'Matrícula do imóvel (cartório / DCR)'),
          gap,
          campoTexto(nirf, 'NIRF / CIB (Receita Federal / CAFIR)'),
          gap,
          campoTexto(ccir, 'Número do CCIR (INCRA)'),
          gap,
          campoTexto(incra, 'Código do imóvel no INCRA (SNCR)'),
          gap,
          campoTexto(ie, 'Inscrição estadual de produtor'),
          const SizedBox(height: 16),
          Text('Atividades *', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final a in atividadesPropriedade)
                FilterChip(
                  label: Text(a),
                  selected: atividades.contains(a),
                  onSelected: (v) => setState(() => v ? atividades.add(a) : atividades.remove(a)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          campoTexto(obs, 'Anotações', linhas: 3),
          const Secao('Documentos da fazenda'),
          if (p == null)
            Text('Salve a propriedade para anexar ADA, CAR, CCIR, ITR e os demais documentos.',
                style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13))
          else
            Card(
              child: ListTile(
                leading: Icon(Icons.folder_copy_outlined, color: Theme.of(context).colorScheme.primary),
                title: const Text('Documentos anexados'),
                subtitle: const Text('ADA, CAR, CCIR, ITR, CAFIR, CNIR, DCR, certidão, MAPA e SEMAD-SISBI, por ano'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => DocumentosFazendaPage(propriedade: p!))),
              ),
            ),
        ],
      ),
    ));
  }
}

/// Documentos da fazenda anexados por ano (um ano pode ter vários arquivos).
class DocumentosFazendaPage extends StatefulWidget {
  const DocumentosFazendaPage({super.key, required this.propriedade});
  final Reg propriedade;

  @override
  State<DocumentosFazendaPage> createState() => _DocumentosFazendaPageState();
}

class _DocumentosFazendaPageState extends State<DocumentosFazendaPage> {
  Map<String, List<DocumentoFazenda>> anexos = {};
  String? enviando;
  bool carregando = true;

  @override
  void initState() {
    super.initState();
    _carregarAnexos();
  }

  Future<void> _carregarAnexos() async {
    final id = widget.propriedade['id'] as int;
    try {
      final r = await documentosDaPropriedade(id);
      if (mounted) setState(() => anexos = r);
    } catch (_) {
      if (mounted) avisar(context, 'Não deu para carregar os documentos. Confira a internet.');
    } finally {
      if (mounted) setState(() => carregando = false);
    }
  }

  Future<int?> _perguntarAno(String campo) async {
    final atual = DateTime.now().year;
    return showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('${camposDocumento[campo]}: de que ano?'),
        children: [
          for (var a = atual + 1; a >= atual - 6; a--)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, a),
              child: Text('$a'),
            ),
        ],
      ),
    );
  }

  Future<void> _anexar(String campo) async {
    final id = widget.propriedade['id'] as int;
    final ano = await _perguntarAno(campo);
    if (ano == null || !mounted) return;
    final f = await escolherArquivoBytes(aceitar: '.pdf,image/*');
    if (f == null || !mounted) return;
    setState(() => enviando = campo);
    try {
      await guardarDocumento(id, campo, ano, nome: f.nome, tipo: f.tipo, bytes: f.bytes);
      await _carregarAnexos();
      if (mounted) avisar(context, '${camposDocumento[campo]} $ano anexado.');
    } on FormatException catch (e) {
      if (mounted) avisar(context, e.message);
    } catch (_) {
      if (mounted) avisar(context, 'Não deu para anexar. Confira a internet e tente de novo.');
    } finally {
      if (mounted) setState(() => enviando = null);
    }
  }

  Future<void> _abrir(DocumentoFazenda d) async {
    setState(() => enviando = d.campo);
    try {
      final f = await lerDocumento(d.id);
      if (f == null || !mounted) return;
      if (!abrirArquivo(f.nome, f.bytes, f.tipo)) avisar(context, 'Não deu para abrir o arquivo neste aparelho.');
    } catch (_) {
      if (mounted) avisar(context, 'Não deu para abrir. Confira a internet e tente de novo.');
    } finally {
      if (mounted) setState(() => enviando = null);
    }
  }

  Future<void> _tirar(DocumentoFazenda d) async {
    final ok = await confirmar(context, 'Tirar o anexo de ${d.ano}?', 'O arquivo "${d.nome}" sai do cadastro.', ok: 'Tirar');
    if (!ok || !mounted) return;
    setState(() => enviando = d.campo);
    try {
      await apagarDocumento(d.id);
      await _carregarAnexos();
    } catch (_) {
      if (mounted) avisar(context, 'Não deu para tirar. Confira a internet e tente de novo.');
    } finally {
      if (mounted) setState(() => enviando = null);
    }
  }

  /// Anexos do campo por ano (mais novo em cima) e o botão de anexar.
  Widget _anexo(String campo) {
    final lista = anexos[campo] ?? const <DocumentoFazenda>[];
    final ocupado = enviando == campo;
    final cor = Theme.of(context).colorScheme.primary;
    final dica = Theme.of(context).hintColor;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final d in lista)
            Row(
              children: [
                Icon(Icons.picture_as_pdf_outlined, size: 18, color: cor),
                const SizedBox(width: 6),
                Text('${d.ano}  ', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Expanded(
                  child: InkWell(
                    onTap: ocupado ? null : () => _abrir(d),
                    child: Text(d.nome,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: cor, decoration: TextDecoration.underline)),
                  ),
                ),
                IconButton(
                    tooltip: 'Tirar anexo de ${d.ano}',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: ocupado ? null : () => _tirar(d)),
              ],
            ),
          Row(
            children: [
              if (lista.isEmpty) ...[
                Icon(Icons.attach_file, size: 18, color: dica),
                const SizedBox(width: 6),
                Expanded(child: Text('Sem documento anexado', style: TextStyle(color: dica, fontSize: 13))),
              ] else
                const Spacer(),
              if (ocupado)
                const Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
              else
                TextButton.icon(
                  onPressed: () => _anexar(campo),
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(lista.isEmpty ? 'Anexar' : 'Anexar mais'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = anexos.values.fold<int>(0, (a, l) => a + l.length);
    return Scaffold(
      appBar: AppBar(title: const Text('DOCUMENTOS DA FAZENDA')),
      body: carregando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                  child: Text(
                      '${txt(widget.propriedade['nome']).toUpperCase()} · $total arquivo(s). '
                      'Toque no nome para abrir. Cada documento aceita vários arquivos por ano.',
                      style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                ),
                for (final c in camposDocumento.keys)
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 6, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                  (anexos[c] ?? const []).isEmpty
                                      ? Icons.description_outlined
                                      : Icons.check_circle,
                                  size: 20,
                                  color: (anexos[c] ?? const []).isEmpty
                                      ? Theme.of(context).hintColor
                                      : Theme.of(context).colorScheme.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: Text(camposDocumento[c]!,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(fontWeight: FontWeight.w600))),
                            ],
                          ),
                          _anexo(c),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
