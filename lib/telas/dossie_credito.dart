import 'package:material_ui/material_ui.dart';

import '../dados/dossie_credito.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';

/// Dossiê para pedir crédito rural: resumo na tela e página para imprimir ou salvar em PDF.
class DossieCreditoPage extends StatefulWidget {
  const DossieCreditoPage({super.key});

  @override
  State<DossieCreditoPage> createState() => _DossieCreditoPageState();
}

class _DossieCreditoPageState extends State<DossieCreditoPage> {
  final finalidade = TextEditingController();
  final valor = TextEditingController();

  @override
  void dispose() {
    finalidade.dispose();
    valor.dispose();
    super.dispose();
  }

  void _gerar() {
    final html = htmlDossieCredito(hojeIso(), finalidade: finalidade.text, valorPedido: lerNumero(valor.text));
    if (!imprimirHtml(html)) avisar(context, 'A impressão só funciona no navegador.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dossiê para crédito rural')),
      body: AoMudar<ResumoCredito>(
        carregar: () async => resumoCredito(hojeIso()),
        builder: (context, r) {
          Widget linha(String t, String v, {Color? cor}) => ListTile(
                dense: true,
                title: Text(t),
                trailing: Text(v, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: cor)),
              );
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Junta numa página o que o banco costuma pedir para o crédito rural: propriedades, rebanho e valor, bens, '
                'dívidas, patrimônio líquido, resultado dos dois últimos anos, fluxo de caixa previsto e índices do rebanho. '
                'Salve em PDF e mande para o gerente ou o técnico que faz o projeto.',
                style: TextStyle(fontSize: 16, height: 1.35),
              ),
            ),
            const Secao('Resumo'),
            linha('Patrimônio bruto', moeda(r.patrimonioBruto)),
            linha('Dívidas em aberto', moeda(r.dividas)),
            linha('Patrimônio líquido', moeda(r.liquido), cor: r.liquido < 0 ? Cores.alerta : Cores.sucesso),
            linha('Endividamento', r.endividamento == null ? '-' : '${numeroBr(r.endividamento! * 100)}%',
                cor: (r.endividamento ?? 0) > 0.5 ? Cores.alerta : null),
            linha('Rebanho', '${r.cabecas} cab. · ${moeda(r.valorRebanho)}'),
            linha('Área total', '${numeroBr(r.area)} ha'),
            linha('Resultado deste ano', moeda(r.resultadoAno), cor: r.resultadoAno < 0 ? Cores.alerta : null),
            linha('Resultado do ano passado', moeda(r.resultadoAnterior), cor: r.resultadoAnterior < 0 ? Cores.alerta : null),
            linha('Parcelas nos próximos 12 meses', moeda(r.parcelas12)),
            if (r.coberturaRebanho != null) linha('O rebanho cobre as parcelas', '${numeroBr(r.coberturaRebanho!)} vezes'),
            if (r.faltando.isNotEmpty) ...[
              const Secao('Para ficar completo, preencha'),
              for (final f in r.faltando)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.warning_amber, color: Cores.alerta),
                  title: Text(f),
                ),
            ],
            const Secao('Pedido (opcional)'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(children: [
                TextField(textCapitalization: TextCapitalization.sentences, 
                  controller: finalidade,
                  decoration: const InputDecoration(
                      labelText: 'Finalidade', hintText: 'Ex.: custeio da recria, compra de matrizes, reforma de pasto'),
                ),
                gap,
                TextField(
                  controller: valor,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Valor pedido', prefixText: r'R$ '),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
                  onPressed: _gerar,
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('GERAR DOSSIÊ (PDF OU IMPRIMIR)'),
                ),
              ]),
            ),
          ]);
        },
      ),
    );
  }
}
