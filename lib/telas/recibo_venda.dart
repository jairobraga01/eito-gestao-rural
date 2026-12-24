import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/comercial.dart' show htmlDossieVenda, textoDadosNota;
import '../dados/db.dart';
import '../dados/financeiro.dart' show dadosLcdpr;
import '../dados/recibo_venda.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../util/util.dart';
import '../widgets/assinatura.dart';

/// Pergunta se o recibo vai em PDF (imprimir) ou pelo WhatsApp.
Future<void> compartilharReciboVenda(BuildContext context, Reg s) async {
  final l = dadosLcdpr();
  final produtor = txt(l['nome']), cpf = txt(l['cpf']);
  final fazenda = txt(Db.registro('propriedades', Db.pid)?['nome']);
  final como = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          key: const Key('recibo-pdf'),
          leading: const Icon(Icons.picture_as_pdf_outlined),
          title: const Text('PDF ou imprimir'),
          subtitle: const Text('Com espaço para as assinaturas'),
          onTap: () => Navigator.pop(c, 'pdf'),
        ),
        ListTile(
          key: const Key('recibo-assinar'),
          leading: const Icon(Icons.draw_outlined, color: Color(0xFF283593)),
          title: const Text('Assinar no celular e gerar o PDF'),
          subtitle: const Text('Vendedor e comprador assinam com o dedo'),
          onTap: () => Navigator.pop(c, 'assinar'),
        ),
        ListTile(
          key: const Key('recibo-whatsapp'),
          leading: const Icon(Icons.send, color: Color(0xFF25D366)),
          title: const Text('Mandar pelo WhatsApp'),
          onTap: () => Navigator.pop(c, 'zap'),
        ),
      ]),
    ),
  );
  if (como == null || !context.mounted) return;
  if (como == 'assinar') {
    final ass = await Navigator.push<Map<String, String>>(
        context, MaterialPageRoute(builder: (_) => const AssinaturaPage(quem: ['Vendedor', 'Comprador'], titulo: 'Assinar o recibo')));
    if (ass == null || !context.mounted) return;
    // Guarda junto da venda (fora das tabelas, como as fotos): o PDF de depois já sai assinado.
    if (s['id'] is int) await Db.salvarFoto(s['id'] as int, jsonEncode(ass));
    if (!context.mounted) return;
    if (!imprimirHtml(htmlRecibo(s, produtor: produtor, cpf: cpf, fazenda: fazenda, assinaturas: ass))) {
      avisar(context, 'Assinado e guardado. A impressão só funciona no navegador.');
    }
    return;
  }
  if (como == 'pdf') {
    final ass = s['id'] is int ? assinaturasGuardadas(await Db.foto(s['id'] as int)) : const <String, String>{};
    if (!context.mounted) return;
    if (!imprimirHtml(htmlRecibo(s, produtor: produtor, cpf: cpf, fazenda: fazenda, assinaturas: ass))) {
      avisar(context, 'A impressão só funciona no navegador.');
    }
    return;
  }
  await launchUrl(
      Uri.parse('https://wa.me/?text=${Uri.encodeComponent(textoRecibo(s, produtor: produtor, fazenda: fazenda))}'),
      mode: LaunchMode.externalApplication);
}

/// Assinaturas guardadas da venda (JSON com 'Vendedor' e 'Comprador').
Map<String, String> assinaturasGuardadas(String? guardado) {
  if (guardado == null || !guardado.startsWith('{')) return const {};
  try {
    return {for (final e in (jsonDecode(guardado) as Map).entries) '${e.key}': '${e.value}'};
  } catch (_) {
    return const {};
  }
}

/// Dossiê dos animais da venda para o comprador (PDF ou imprimir).
void abrirDossieVenda(BuildContext context, Reg s) {
  final fazenda = txt(Db.registro('propriedades', Db.pid)?['nome']);
  if (!imprimirHtml(htmlDossieVenda(s, fazenda: fazenda))) avisar(context, 'O dossiê só abre no navegador.');
}

/// Copia o que o emissor da nota precisa (o Eito ainda não emite a NF-e).
Future<void> copiarDadosNota(BuildContext context, Reg s) async {
  final l = dadosLcdpr();
  final texto = textoDadosNota(s,
      produtor: [txt(l['nome']), if (txt(l['cpf']).isNotEmpty) 'CPF ${txt(l['cpf'])}'].where((x) => x.isNotEmpty).join(' · '),
      fazenda: txt(Db.registro('propriedades', Db.pid)?['nome']));
  await Clipboard.setData(ClipboardData(text: texto));
  if (context.mounted) avisar(context, 'Dados copiados. Cole no emissor da nota ou mande ao contador.');
}
