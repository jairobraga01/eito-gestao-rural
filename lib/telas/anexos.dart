import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/documentos_fazenda.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';

/// Tela de fotos e PDFs anexados (do animal, da venda): lista, abre, anexa e tira.
class AnexosPage extends StatefulWidget {
  const AnexosPage({
    super.key,
    required this.titulo,
    required this.campos,
    required this.carregar,
    required this.guardar,
    required this.vazio,
    this.icone,
  });
  final String titulo;

  /// Tipos de anexo: chave gravada → nome mostrado.
  final Map<String, String> campos;
  final Future<List<DocumentoFazenda>> Function() carregar;
  final Future<String> Function(String campo, {required String nome, required String tipo, required Uint8List bytes}) guardar;
  final String vazio;

  /// Ícone de cada tipo na escolha (padrão: documento).
  final IconData Function(String campo)? icone;

  @override
  State<AnexosPage> createState() => _AnexosPageState();
}

class _AnexosPageState extends State<AnexosPage> {
  late Future<List<DocumentoFazenda>> docs = widget.carregar();
  bool ocupado = false;

  Future<void> _anexar([String? campo]) async {
    campo ??= await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final e in widget.campos.entries)
            ListTile(
              key: Key('anexo-${e.key}'),
              leading: Icon(widget.icone?.call(e.key) ?? Icons.description_outlined),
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
      await widget.guardar(campo, nome: f.nome, tipo: f.tipo, bytes: f.bytes);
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
      docs = widget.carregar();
    });
  }

  Future<void> _abrir(DocumentoFazenda d) async {
    final f = await lerDocumento(d.id);
    if (f == null || !mounted) return;
    if (!abrirArquivo(f.nome, f.bytes, f.tipo)) avisar(context, 'Não deu para abrir o arquivo neste aparelho.');
  }

  @override
  Widget build(BuildContext context) {
    final grava = Db.podeGravar('documentos');
    return Scaffold(
      appBar: AppBar(title: Text(widget.titulo)),
      // Quem não grava documentos (peão) não vê o Anexar: a nuvem recusaria.
      floatingActionButton: !grava ? null : FloatingActionButton.extended(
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
          if (s.data!.isEmpty) return Vazio(widget.vazio, icone: Icons.photo_library_outlined);
          return ListView(padding: const EdgeInsets.only(bottom: 90), children: [
            for (final d in s.data!)
              ListTile(
                leading: Icon(d.tipo.startsWith('image') ? Icons.image_outlined : Icons.picture_as_pdf_outlined, color: Cores.oliva),
                title: Text(widget.campos[d.campo] ?? d.campo),
                subtitle: Text('${d.nome} · ${(d.tamanho / 1024).round()} KB'),
                onTap: () => _abrir(d),
                trailing: !grava ? null : IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (!await confirmar(context, 'Tirar este anexo?', d.nome, ok: 'Tirar')) return;
                    await apagarDocumento(d.id);
                    if (mounted) setState(() => docs = widget.carregar());
                  },
                ),
              ),
          ]);
        },
      ),
    );
  }
}

/// GTA, nota fiscal e romaneio da venda.
class DocumentosVendaPage extends StatelessWidget {
  const DocumentosVendaPage({super.key, required this.saidaId, this.titulo = 'Documentos da venda', this.morte = false});
  final int saidaId;
  final String titulo;

  /// Morte: foto do animal e laudo do veterinário.
  final bool morte;

  @override
  Widget build(BuildContext context) => AnexosPage(
        titulo: titulo,
        campos: morte ? camposDocumentoMorte : camposDocumentoVenda,
        icone: (k) => k == 'foto' ? Icons.photo_camera_outlined : Icons.description_outlined,
        carregar: () => documentosDaVenda(saidaId),
        guardar: (campo, {required nome, required tipo, required bytes}) =>
            guardarDocumentoVenda(saidaId, campo, nome: nome, tipo: tipo, bytes: bytes),
        vazio: morte
            ? 'Anexe a foto do animal e o laudo do veterinário.'
            : 'Anexe a foto ou o PDF da GTA, da nota fiscal e do romaneio.',
      );
}

/// GTA, nota fiscal e romaneio da compra.
class DocumentosCompraPage extends StatelessWidget {
  const DocumentosCompraPage({super.key, required this.entradaId, this.titulo = 'Documentos da compra'});
  final int entradaId;
  final String titulo;

  @override
  Widget build(BuildContext context) => AnexosPage(
        titulo: titulo,
        campos: camposDocumentoVenda,
        carregar: () => documentosDaCompra(entradaId),
        guardar: (campo, {required nome, required tipo, required bytes}) =>
            guardarDocumentoCompra(entradaId, campo, nome: nome, tipo: tipo, bytes: bytes),
        vazio: 'Anexe a foto ou o PDF da GTA, da nota fiscal e do romaneio desta compra.',
      );
}

/// Recibo, boleto e comprovante de uma conta a pagar ou a receber.
class DocumentosContaPage extends StatelessWidget {
  const DocumentosContaPage({super.key, required this.contaId});
  final int contaId;

  @override
  Widget build(BuildContext context) => AnexosPage(
        titulo: 'Recibos da conta',
        campos: camposDocumentoConta,
        icone: (k) => k == 'comprovante' ? Icons.check_circle_outline : Icons.receipt_long_outlined,
        carregar: () => documentosDaConta(contaId),
        guardar: (campo, {required nome, required tipo, required bytes}) =>
            guardarDocumentoConta(contaId, campo, nome: nome, tipo: tipo, bytes: bytes),
        vazio: 'Anexe a foto ou o PDF do recibo, da nota, do boleto ou do comprovante.',
      );
}
