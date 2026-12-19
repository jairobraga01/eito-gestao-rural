// Planilhas da IATF num lugar só: os modelos em branco (inseminação e
// orçamento/despesas) e as do lote já preenchidas (vacas, orçamento e
// despesas), cada uma em Excel (.xlsx) ou LibreOffice Calc (.ods).
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../dados/custos_iatf.dart';
import '../dados/db.dart';
import '../dados/iatf.dart' show linhasModeloIatf, tabelaProtocolo, tituloModeloIatf;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart' show baixarBytes;
import '../tema.dart';
import '../util/planilha_escrita.dart';
import '../util/planilha_modelo.dart';
import '../util/util.dart';
import 'importar_iatf.dart';

/// Modelos em branco publicados no site (web/modelos), sem a extensão.
const modeloInseminacaoBase = 'modelos/modelo-inseminacao-eito';
const modeloCustosBase = 'modelos/modelo-despesas-iatf-eito';

Future<void> baixarModelo(String base, FormatoPlanilha f) =>
    launchUrl(Uri.base.resolve('$base.${f.extensao}'), mode: LaunchMode.externalApplication);

String _nomeArquivo(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9à-ú]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');

void baixarTabela(BuildContext context, TabelaPlanilha t, String nome, FormatoPlanilha f) {
  final arquivo = '${_nomeArquivo(nome)}.${f.extensao}';
  if (baixarBytes(arquivo, gerarPlanilha(t, f), f.mime)) {
    avisar(context, 'Planilha $arquivo baixada.');
  } else {
    avisar(context, 'A planilha baixa pelo navegador (app web).');
  }
}

/// Planilha do lote no formato do modelo de inseminação (mesmas colunas,
/// cores, abas e listas). Sem conseguir o modelo (sem sinal), baixa a tabela
/// simples do lote.
Future<void> baixarLoteNoModelo(BuildContext context, Reg p, String nome, FormatoPlanilha f) async {
  final arquivo = '${_nomeArquivo(nome)}.${f.extensao}';
  try {
    final r = await http.get(Uri.base.resolve('$modeloInseminacaoBase.${f.extensao}'));
    if (r.statusCode != 200) throw StateError('modelo ${r.statusCode}');
    final bytes = preencherModelo(r.bodyBytes, linhasModeloIatf(p), titulo: tituloModeloIatf(p));
    if (!context.mounted) return;
    avisar(context, baixarBytes(arquivo, bytes, f.mime) ? 'Planilha $arquivo baixada.' : 'A planilha baixa pelo navegador (app web).');
  } catch (_) {
    if (context.mounted) baixarTabela(context, tabelaProtocolo(p), nome, f);
  }
}

/// Dois botões lado a lado: Excel e Calc.
class BotoesFormato extends StatelessWidget {
  const BotoesFormato({super.key, required this.aoTocar});
  final void Function(FormatoPlanilha) aoTocar;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1D6F42)),
          onPressed: () => aoTocar(FormatoPlanilha.xlsx),
          icon: const Icon(Icons.table_chart_outlined, size: 20),
          label: const Text('Excel'),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0369A3)),
          onPressed: () => aoTocar(FormatoPlanilha.ods),
          icon: const Icon(Icons.grid_on, size: 20),
          label: const Text('Calc'),
        ),
      ),
    ]);
  }
}

/// Cartão de uma planilha: o que é, para que serve e os botões Excel e Calc.
class CartaoPlanilha extends StatelessWidget {
  const CartaoPlanilha(
      {super.key, required this.icone, required this.cor, required this.titulo, required this.texto, required this.aoTocar, this.extra});
  final IconData icone;
  final Color cor;
  final String titulo, texto;
  final void Function(FormatoPlanilha) aoTocar;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(backgroundColor: cor.withValues(alpha: 0.12), child: Icon(icone, color: cor)),
            const SizedBox(width: 12),
            Expanded(child: Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 6),
          Text(texto, style: TextStyle(color: Colors.grey.shade700)),
          const SizedBox(height: 10),
          BotoesFormato(aoTocar: aoTocar),
          if (extra != null) ...[const SizedBox(height: 6), extra!],
        ]),
      ),
    );
  }
}

class PlanilhasIatfPage extends StatelessWidget {
  const PlanilhasIatfPage({super.key, this.protocoloId});
  final int? protocoloId;

  @override
  Widget build(BuildContext context) {
    return AoMudar<Reg?>(
      carregar: () async => protocoloId == null ? null : Db.registro('protocolos', protocoloId),
      builder: (context, p) {
        final (_, orc) = p == null ? (0, const <ItemCustoIatf>[]) : orcamentoDo(p);
        final desp = p == null ? const <ItemCustoIatf>[] : despesasDo(p);
        final nome = p == null ? '' : '${txt(p['nome'])} ${br(p['inicio']).replaceAll('/', '-')}';
        void ir(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
        return Scaffold(
          appBar: AppBar(title: const Text('Planilhas da IATF')),
          body: ListView(padding: const EdgeInsets.only(top: 4, bottom: 32), children: [
            Container(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Cores.oliva.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
              child: const Text('Excel abre no Microsoft Excel. Calc abre no LibreOffice e no OpenOffice. '
                  'As duas também abrem no Google Planilhas e no celular.'),
            ),
            if (p != null) ...[
              Secao('Do lote ${txt(p['nome'])} (preenchidas)'),
              CartaoPlanilha(
                icone: Icons.table_view_outlined,
                cor: Cores.oliva,
                titulo: 'Vacas do lote',
                texto: 'No formato do modelo: uma linha por vaca, com as fases D0, IATF, DG1, DG2 e os detalhes da IA. '
                    'Dá para completar e importar de volta.',
                aoTocar: (f) => baixarLoteNoModelo(context, p, 'iatf $nome', f),
              ),
              if (orc.isNotEmpty)
                CartaoPlanilha(
                  icone: Icons.request_quote_outlined,
                  cor: const Color(0xFF6A3FA0),
                  titulo: 'Orçamento (${orc.length} itens)',
                  texto: 'No formato do modelo: dá para mudar e importar de volta no Orçamento.',
                  aoTocar: (f) => baixarTabela(context, tabelaCustosIatf(p, orcamento: true), 'orcamento iatf $nome', f),
                ),
              if (desp.isNotEmpty)
                CartaoPlanilha(
                  icone: Icons.receipt_long_outlined,
                  cor: const Color(0xFF8E5A1F),
                  titulo: 'Despesas (${desp.length} itens)',
                  texto: 'Tudo o que foi gasto, com prestador/fornecedor, total e custo por animal.',
                  aoTocar: (f) => baixarTabela(context, tabelaCustosIatf(p, orcamento: false), 'despesas iatf $nome', f),
                ),
            ],
            const Secao('Modelos em branco'),
            CartaoPlanilha(
              icone: Icons.vaccines_outlined,
              cor: const Color(0xFFB0367C),
              titulo: 'Planilha da inseminação',
              texto: 'Uma linha por vaca, com D0, retirada, IATF, DG1, DG2 e descarte. '
                  'É a base do relatório da IATF: preencha a cada manejo e importe de novo.',
              aoTocar: (f) => baixarModelo(modeloInseminacaoBase, f),
              extra: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => ir(const ImportarIatfPage()),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Importar a planilha preenchida'),
                ),
              ),
            ),
            CartaoPlanilha(
              icone: Icons.request_quote_outlined,
              cor: const Color(0xFF6A3FA0),
              titulo: 'Planilha de orçamento e despesas',
              texto: 'Uma linha por item: hormônios, materiais, sêmen, serviço do veterinário e deslocamento. '
                  'Importe no Orçamento (antes) ou nas Despesas (depois).',
              aoTocar: (f) => baixarModelo(modeloCustosBase, f),
            ),
          ]),
        );
      },
    );
  }
}
