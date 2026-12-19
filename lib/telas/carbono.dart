import 'package:material_ui/material_ui.dart';

import '../dados/carbono.dart';
import '../util/util.dart';

/// Pegada de carbono do rebanho (metano entérico, estimativa).
class CarbonoPage extends StatelessWidget {
  const CarbonoPage({super.key});

  Future<void> _ajustes(BuildContext context) async {
    final a = ajustesCarbono();
    final ym = TextEditingController(text: numeroBr(a.ym)), cons = TextEditingController(text: numeroBr(a.consumoPv));
    final gwp = TextEditingController(text: numeroBr(a.gwp, casas: 0));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ajustes do cálculo'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          campoTexto(ym, 'Ym: energia perdida como metano (%)', numero: true, sufixo: '%'),
          gap,
          campoTexto(cons, 'Consumo de matéria seca (% do peso vivo)', numero: true, sufixo: '%'),
          gap,
          campoTexto(gwp, 'Potencial de aquecimento do metano (GWP)', numero: true),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) {
      await salvarAjustesCarbono(lerNumero(ym.text) ?? a.ym, lerNumero(cons.text) ?? a.consumoPv, lerNumero(gwp.text) ?? a.gwp);
    }
    for (final x in [ym, cons, gwp]) {
      x.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pegada de carbono'), actions: [
        IconButton(tooltip: 'Ajustes do cálculo', icon: const Icon(Icons.tune), onPressed: () => _ajustes(context)),
      ]),
      body: AoMudar<PegadaCarbono>(
        carregar: () async => pegadaCarbono(hojeIso()),
        builder: (context, p) => ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(child: Kpi('Emissão do rebanho', '${numeroBr(p.co2eT)} t CO₂e/ano', icone: Icons.cloud_outlined)),
              Expanded(
                  child: Kpi('Por kg de peso ganho',
                      p.intensidade == null ? '-' : '${numeroBr(p.intensidade!)} kg CO₂e', icone: Icons.trending_down)),
            ]),
          ),
          ListTile(dense: true, title: const Text('Metano entérico'), trailing: Text('${numeroBr(p.metanoT)} t/ano')),
          ListTile(dense: true, title: const Text('Cabeças ativas'), trailing: Text('${p.cabecas}')),
          ListTile(dense: true, title: const Text('Peso vivo ganho em 12 meses (pesagens)'), trailing: Text(kg(p.ganhoKg))),
          if (p.porHectare != null)
            ListTile(dense: true, title: const Text('Por hectare de pasto'), trailing: Text('${numeroBr(p.porHectare!)} t CO₂e/ha')),
          const Secao('Por categoria (t CO₂e/ano)'),
          for (final e in p.porCategoria.entries) ListTile(dense: true, title: Text(e.key), trailing: Text(numeroBr(e.value))),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Estimativa do metano da digestão (fermentação entérica), que é a maior parte das emissões da pecuária de corte, '
              'pelo método simplificado do IPCC com o peso de cada animal. Não entra o esterco, o solo nem o carbono que o pasto '
              'bem manejado guarda. O mais útil é acompanhar a emissão por kg de peso ganho: ela cai quando o gado ganha mais peso '
              'e sai mais cedo. Não substitui um inventário certificado.',
              style: TextStyle(color: Colors.black54),
            ),
          ),
        ]),
      ),
    );
  }
}
