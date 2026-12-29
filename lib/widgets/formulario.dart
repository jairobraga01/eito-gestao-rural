// Formulário montado por uma lista de campos, para os cadernos simples.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../telas/mapa.dart' show tirarFoto;
import '../util/util.dart';
import 'tela_escura.dart';

/// Número como a pessoa digita, sem arredondar: 0,25 · 50 · 1,5.
String numeroCampo(num n) => n % 1 == 0 ? n.toStringAsFixed(0) : '$n'.replaceAll('.', ',');

enum TipoCampo { texto, linhas, numero, data, escolha, sugestao, registro }

class Campo {
  const Campo(this.chave, this.rotulo,
      {this.tipo = TipoCampo.texto, this.obrigatorio = false, this.opcoes = const [], this.itens = const [], this.ajuda, this.sufixo, this.futuro = false});

  final String chave, rotulo;
  final TipoCampo tipo;
  final bool obrigatorio;

  /// Da escolha ou da sugestão.
  final List<String> opcoes;

  /// Do registro (pasto, lote).
  final List<Reg> itens;
  final String? ajuda, sufixo;

  /// Data que é um prazo (aceita o futuro).
  final bool futuro;
}

class FormularioPage extends StatefulWidget {
  const FormularioPage(
      {super.key, required this.titulo, required this.campos, required this.salvar, this.inicial = const {}, this.foto, this.validar, this.aviso});

  final String titulo;
  final List<Campo> campos;
  final Reg inicial;

  /// Grava e devolve o id (para guardar a foto).
  final Future<int?> Function(Reg v) salvar;

  /// Texto do botão da foto. null: sem foto.
  final String? foto;

  /// Mensagem do erro, ou null se está certo.
  final String? Function(Reg v)? validar;
  final String? aviso;

  @override
  State<FormularioPage> createState() => _FormularioPageState();
}

class _FormularioPageState extends State<FormularioPage> {
  late final Reg v = {for (final c in widget.campos) c.chave: widget.inicial[c.chave]};
  late final textos = <String, TextEditingController>{
    for (final c in widget.campos)
      if (const {TipoCampo.texto, TipoCampo.linhas, TipoCampo.numero, TipoCampo.sugestao}.contains(c.tipo))
        c.chave: TextEditingController(text: v[c.chave] is num ? numeroCampo(v[c.chave] as num) : txt(v[c.chave])),
  };
  String? foto;
  bool fotoMudou = false, salvando = false;

  int? get _id => (widget.inicial['id'] as num?)?.toInt();

  @override
  void initState() {
    super.initState();
    if (widget.foto != null && widget.inicial['tem_foto'] == true) {
      Db.foto(_id!).then((f) {
        if (mounted && !fotoMudou) setState(() => foto = f);
      });
    }
  }

  @override
  void dispose() {
    for (final c in textos.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _salvar() async {
    final r = <String, Object?>{};
    for (final c in widget.campos) {
      final t = textos[c.chave]?.text;
      final valor = c.tipo == TipoCampo.numero ? lerNumero(t!) : t != null ? nulo(t) : v[c.chave];
      final nome = c.rotulo.replaceAll('*', '').trim();
      if (c.tipo == TipoCampo.numero && t!.trim().isNotEmpty && valor == null) return avisar(context, '$nome: número inválido.');
      if (c.obrigatorio && valor == null) return avisar(context, 'Preencha: $nome.');
      r[c.chave] = valor;
    }
    if (widget.validar?.call(r) case final erro?) return avisar(context, erro);
    if (widget.foto != null) r['tem_foto'] = fotoMudou ? foto != null : widget.inicial['tem_foto'] == true;
    setState(() => salvando = true);
    final id = await widget.salvar(r);
    if (fotoMudou && id != null) await Db.salvarFoto(id, foto);
    if (mounted) Navigator.pop(context, true);
  }

  Widget _campo(Campo c) {
    final rotulo = c.obrigatorio ? '${c.rotulo} *' : c.rotulo;
    return switch (c.tipo) {
      TipoCampo.texto => campoTexto(textos[c.chave]!, rotulo, sufixo: c.sufixo),
      TipoCampo.linhas => campoTexto(textos[c.chave]!, rotulo, linhas: 3),
      TipoCampo.numero => campoTexto(textos[c.chave]!, rotulo, numero: true, sufixo: c.sufixo),
      TipoCampo.sugestao => campoComLista(textos[c.chave]!, rotulo, c.opcoes, ajuda: 'Escreva ou toque na seta'),
      TipoCampo.data => DateField(
          label: rotulo,
          value: v[c.chave] as String?,
          obrigatorio: c.obrigatorio,
          permitirFuturo: c.futuro,
          agenda: c.futuro,
          onChanged: (x) => setState(() => v[c.chave] = x)),
      TipoCampo.escolha => escolha(rotulo, v[c.chave] as String?, c.opcoes, (x) => setState(() => v[c.chave] = x)),
      TipoCampo.registro => escolhaId(rotulo, (v[c.chave] as num?)?.toInt(), c.itens, (x) => setState(() => v[c.chave] = x)),
    };
  }

  @override
  Widget build(BuildContext context) => AvisoSairSemSalvar(
        child: Scaffold(
          appBar: AppBar(title: Text(widget.titulo)),
          bottomNavigationBar: BotaoSalvar(onPressed: salvando ? null : _salvar),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            for (final c in widget.campos) ...[
              _campo(c),
              if (c.ajuda != null) Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 0), child: Text(c.ajuda!, style: const TextStyle(fontSize: 13, color: Colors.black54))),
              gap,
            ],
            if (foto != null)
              ClipRRect(borderRadius: BorderRadius.circular(10), child: SemEscurecer(child: Image.memory(base64Decode(foto!), height: 200, fit: BoxFit.cover))),
            if (widget.foto != null)
              OutlinedButton.icon(
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(foto == null ? widget.foto! : 'Trocar a foto'),
                onPressed: () async {
                  final f = await tirarFoto(context);
                  if (f != null && mounted) setState(() => (foto = f, fotoMudou = true));
                },
              ),
            if (widget.aviso != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(widget.aviso!, style: const TextStyle(fontSize: 13, color: Colors.black54))),
          ]),
        ),
      );
}

/// Abre a foto guardada de um lançamento.
class BotaoVerFoto extends StatelessWidget {
  const BotaoVerFoto(this.id, {super.key});
  final int id;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Ver a foto',
        icon: const Icon(Icons.photo_outlined),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => Dialog(
            child: FutureBuilder<String?>(
              future: Db.foto(id),
              builder: (_, s) => s.data != null
                  ? InteractiveViewer(child: SemEscurecer(child: Image.memory(base64Decode(s.data!), fit: BoxFit.contain)))
                  : Padding(
                      padding: const EdgeInsets.all(32),
                      child: s.connectionState == ConnectionState.done
                          ? const Text('A foto não abriu. Tente de novo com sinal.')
                          : const SizedBox(height: 40, child: Center(child: CircularProgressIndicator()))),
            ),
          ),
        ),
      );
}

/// Ícone redondo colorido das listas.
Widget iconeRedondo(IconData i, Color cor) => CircleAvatar(backgroundColor: cor.withValues(alpha: 0.14), child: Icon(i, color: cor));

/// Botão largo colorido, com o texto branco.
Widget botaoCor(IconData i, String texto, Color cor, VoidCallback? acao) => FilledButton.icon(
      style: FilledButton.styleFrom(backgroundColor: cor, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)),
      icon: Icon(i),
      label: Text(texto, textAlign: TextAlign.center),
      onPressed: acao,
    );

/// Explicação miúda no fim da tela.
Widget nota(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: Text(t, style: const TextStyle(fontSize: 13, color: Colors.black54)));

/// Esqueleto dos cadernos: lista, botão de lançar e o texto de quando está vazio.
class FolhaCaderno extends StatelessWidget {
  const FolhaCaderno(
      {super.key, required this.titulo, required this.cor, required this.icone, required this.vazio, required this.itens, this.botao, this.onBotao, this.acoes});

  final String titulo, vazio;
  final Color cor;
  final IconData icone;
  final String? botao;
  final VoidCallback? onBotao;
  final List<Widget>? acoes;

  /// Lista vazia mostra [vazio].
  final List<Widget> Function(BuildContext context) itens;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(titulo), actions: acoes),
        floatingActionButton: botao == null || !Db.podeGravar('diario')
            ? null
            : FloatingActionButton.extended(
                heroTag: null,
                backgroundColor: cor,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add),
                label: Text(botao!),
                onPressed: onBotao),
        body: AoMudar<int>(
          carregar: () async => 0,
          builder: (context, _) {
            final l = itens(context);
            return l.isEmpty ? Vazio(vazio, icone: icone) : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: l);
          },
        ),
      );
}
