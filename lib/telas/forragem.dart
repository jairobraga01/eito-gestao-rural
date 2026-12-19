import 'package:material_ui/material_ui.dart';

import '../dados/forragem.dart';
import '../tema.dart';
import '../util/util.dart';

/// Orçamento forrageiro: o pasto aguenta o rebanho nas águas e na seca?
class ForragemPage extends StatelessWidget {
  const ForragemPage({super.key});

  Future<void> _ajustes(BuildContext context) async {
    final a = ajustesForragem();
    final pct = TextEditingController(text: numeroBr(a.pctSeca, casas: 0));
    final meses = TextEditingController(text: '${a.mesesSeca}');
    final consumo = TextEditingController(text: numeroBr(a.consumoPv));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ajustes da seca'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          campoTexto(pct, 'Capacidade do pasto na seca (% das águas)', numero: true, sufixo: '%'),
          gap,
          campoTexto(meses, 'Meses de seca', numero: true),
          gap,
          campoTexto(consumo, 'Consumo de matéria seca (% do peso vivo)', numero: true, sufixo: '%'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) {
      await salvarAjustesForragem(
        (lerNumero(pct.text) ?? a.pctSeca).clamp(0, 100).toDouble(),
        (lerNumero(meses.text) ?? a.mesesSeca).round().clamp(1, 12).toInt(),
        (lerNumero(consumo.text) ?? a.consumoPv).clamp(0.5, 5).toDouble(),
      );
    }
    for (final c in [pct, meses, consumo]) {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Orçamento forrageiro'), actions: [
        IconButton(tooltip: 'Ajustes da seca', icon: const Icon(Icons.tune), onPressed: () => _ajustes(context)),
      ]),
      body: AoMudar<OrcamentoForrageiro>(
        carregar: () async => orcamentoForrageiro(),
        builder: (context, o) {
          Widget linha(String t, String v, {Color? cor}) => ListTile(
                dense: true,
                title: Text(t),
                trailing: Text(v, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: cor)),
              );
          String ua(double v) => '${numeroBr(v)} UA';
          final falta = o.sobraSeca < 0;
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Compara o rebanho de hoje (em UA de 450 kg) com a capacidade de suporte cadastrada em cada piquete. '
                'Na seca, usa o percentual dos ajustes (botão no alto), que você acerta pela realidade da sua fazenda.',
                style: TextStyle(fontSize: 15, height: 1.35),
              ),
            ),
            if (o.capacidadeAguas <= 0)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text('Cadastre a área e a capacidade de suporte (UA/ha) dos piquetes para fazer a conta.',
                    style: TextStyle(color: Cores.alerta, fontSize: 16)),
              ),
            linha('Rebanho hoje', ua(o.uaAtual)),
            if (o.uaForaDePiquete > 0) linha('… dos quais fora de piquete', ua(o.uaForaDePiquete)),
            linha('Área com capacidade cadastrada', '${numeroBr(o.areaComCapacidade)} ha'),
            linha('Capacidade nas águas', ua(o.capacidadeAguas)),
            linha('Sobra nas águas', ua(o.sobraAguas), cor: o.sobraAguas < 0 ? Cores.alerta : Cores.sucesso),
            linha('Capacidade na seca', ua(o.capacidadeSeca)),
            linha('Sobra na seca', ua(o.sobraSeca), cor: falta ? Cores.alerta : Cores.sucesso),
            if (o.capacidadeAguas > 0)
              Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: falta ? Cores.alerta.withValues(alpha: 0.1) : Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14)),
                child: Text(
                  falta
                      ? 'Na seca faltam ${ua(-o.sobraSeca)}. Para segurar todo mundo, seriam cerca de '
                          '${numeroBr(o.toneladasMsSeca)} t de matéria seca de volumoso (silagem, feno, cana) nos '
                          '${o.mesesSeca} meses, consumo de ${numeroBr(o.consumoPv)}% do peso vivo. '
                          '${o.msEstoque > 0 ? 'Você tem ${numeroBr(o.msEstoque)} t em estoque (Volumoso): ${o.faltaMs > 0 ? 'faltam ${numeroBr(o.faltaMs)} t. ' : 'dá conta. '}' : ''}'
                          'Outra saída: vender, confinar ou arrendar pasto para ${ua(-o.sobraSeca)} antes da seca.'
                      : 'O pasto cadastrado segura o rebanho de hoje também na seca, com sobra de ${ua(o.sobraSeca)}.',
                  style: const TextStyle(fontSize: 16, height: 1.35),
                ),
              ),
            if (o.piquetesSemCapacidade.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Sem área ou capacidade (ficaram fora da conta): ${o.piquetesSemCapacidade.join(', ')}.',
                    style: const TextStyle(color: Colors.black54)),
              ),
          ]);
        },
      ),
    );
  }
}
