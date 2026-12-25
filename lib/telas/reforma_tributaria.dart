import 'package:material_ui/material_ui.dart';

import '../dados/reforma_tributaria.dart';
import '../tema.dart';
import '../util/util.dart';
import 'reforma_2027.dart' show BotaoReforma2027;

/// Faturamento perto do limite de R$ 3,6 milhões e despesas com nota fiscal.
class ReformaTributariaPage extends StatelessWidget {
  const ReformaTributariaPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reforma Tributária')),
      body: AoMudar<PainelReforma>(
        carregar: () async => painelReforma(hojeIso()),
        builder: (context, p) {
          final pct = p.percentualLimite;
          return ListView(padding: const EdgeInsets.all(16), children: [
            const BotaoReforma2027(),
            const SizedBox(height: 12),
            const Text(
              'Com o IBS e a CBS, a nota fiscal vira o centro da conta. A CBS começa em 01/01/2027. O produtor com '
              'faturamento acima de R\$ 3,6 milhões por ano (valor corrigido pelo IPCA) é contribuinte; abaixo disso pode escolher '
              'entrar ou não no regime. Quem fica fora está dispensado do CNPJ até 31/12/2028 (Ato Conjunto RFB/CGIBS nº 8/2026). '
              'E só o que é comprado com nota fiscal pode gerar crédito. Confira sempre com o seu contador.',
              style: TextStyle(fontSize: 15, height: 1.35),
            ),
            const SizedBox(height: 16),
            Text('Faturamento dos últimos 12 meses: ${moeda(p.faturamento12m)}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: pct.clamp(0, 1).toDouble(),
              minHeight: 14,
              color: pct >= 1 ? Cores.alerta : (pct >= 0.8 ? Colors.amber.shade800 : Cores.sucesso),
            ),
            Text('${numeroBr(pct * 100)}% do limite de ${moeda(limiteProdutorRural)}'),
            const SizedBox(height: 20),
            Text('Despesas com nota fiscal: ${p.percentualComNota == null ? '-' : '${numeroBr(p.percentualComNota! * 100)}%'}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text('${moeda(p.despesasComNota)} com nota · ${moeda(p.despesasSemNota)} sem nota ou sem o número lançado '
                '(a folha de pagamento não entra).'),
            if (p.semNota.isNotEmpty) ...[
              const Secao('Maiores despesas sem nota'),
              for (final m in p.semNota)
                ListTile(
                  dense: true,
                  title: Text('${txt(m['categoria'])}${txt(m['descricao']).isEmpty ? '' : ' · ${m['descricao']}'}'),
                  subtitle: Text(br(m['pago_em'] ?? m['vencimento'])),
                  trailing: Text(moeda(m['valor'] as num?)),
                ),
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Peça a nota ao fornecedor e lance o número da nota na conta (Contas a pagar e receber).',
                    style: TextStyle(color: Colors.black54)),
              ),
            ],
          ]);
        },
      ),
    );
  }
}
