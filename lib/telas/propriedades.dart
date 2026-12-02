import 'package:flutter/material.dart';

import '../dados/db.dart';
import '../dados/documentos_fazenda.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../util/util.dart';
import 'base.dart';

const atividadesPropriedade = ['Cria', 'Recria', 'Engorda', 'Ciclo completo', 'Leite', 'Agricultura'];

class PropriedadesPage extends StatelessWidget {
  const PropriedadesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Propriedades',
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
            return ListTile(
              leading: Icon(Icons.home_work_outlined,
                  color: atual ? Theme.of(context).colorScheme.primary : null),
              title: Text(txt(p['nome']).toUpperCase()),
              subtitle: Text([
                '${p['qtd']} animal(is)',
                if (area > 0) '${num1(area)} ha',
                if (txt(p['uf']).isNotEmpty) txt(p['uf']),
                if (txt(p['atividades']).isNotEmpty) txt(p['atividades']),
              ].join(' · ')),
              trailing: atual
                  ? const Chip(label: Text('Atual'))
                  : TextButton(
                      onPressed: () => Db.selecionarPropriedade(p['id'] as int),
                      child: const Text('Usar'),
                    ),
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => PropriedadeFormPage(propriedade: p))),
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
  late String? uf = p?['uf'] as String?;
  late final atividades = txt(p?['atividades']).split(', ').where((x) => x.isNotEmpty).toSet();
  Map<String, List<DocumentoFazenda>> anexos = {};
  String? enviando;

  @override
  void initState() {
    super.initState();
    _carregarAnexos();
  }

  Future<void> _carregarAnexos() async {
    final id = p?['id'] as int?;
    if (id == null) return;
    try {
      final r = await documentosDaPropriedade(id);
      if (mounted) setState(() => anexos = r);
    } catch (_) {}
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
    final id = p!['id'] as int;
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
    if (p == null) return const SizedBox.shrink();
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

  static String _n(Object? v) => v is num ? num1(v) : '';

  @override
  void dispose() {
    for (final c in [nome, telefone, pastagem, benfeitoria, app, agricultura, obs, car, matricula, nirf, ccir, incra, ie]) {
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
    return Scaffold(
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
          const Secao('Documentos da fazenda'),
          if (p == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Salve a propriedade para anexar os PDFs de cada documento, por ano.',
                  style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
            ),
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
          if (p != null) ...[
            const Secao('Documentos anexados (por ano)'),
            for (final c in camposDocumento.keys) ...[
              Text(camposDocumento[c]!, style: Theme.of(context).textTheme.titleSmall),
              _anexo(c),
              const Divider(height: 16),
            ],
          ],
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
        ],
      ),
    );
  }
}
