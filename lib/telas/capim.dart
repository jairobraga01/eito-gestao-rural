import 'package:material_ui/material_ui.dart';

import '../dados/capim.dart';
import '../dados/db.dart';
import '../tema.dart';
import '../util/util.dart';
import 'mapa.dart' show MapaPage;
import 'piquetes.dart' show PiqueteDetalhePage;

/// "Verde · piorando" com a cor do nível.
class SeloCapim extends StatelessWidget {
  const SeloCapim(this.capim, {super.key});
  final CapimPiquete capim;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(color: capim.nivel.cor, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Flexible(child: Text(capim.nivel.nome)),
        if (capim.anterior != null) ...[
          const SizedBox(width: 8),
          Icon(capim.melhorou ? Icons.trending_up : (capim.piorou ? Icons.trending_down : Icons.trending_flat),
              size: 20, color: capim.melhorou ? Cores.sucesso : (capim.piorou ? Cores.alerta : Colors.grey)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(capim.tendencia,
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: capim.melhorou ? Cores.sucesso : (capim.piorou ? Cores.alerta : null))),
          ),
        ],
      ]);
}

/// Quais pastos estão melhorando ou piorando, pelas imagens gratuitas do
/// satélite Sentinel-2.
class CapimPage extends StatefulWidget {
  const CapimPage({super.key});

  @override
  State<CapimPage> createState() => _CapimPageState();
}

class _CapimPageState extends State<CapimPage> {
  String? status;

  Future<void> _buscar() async {
    setState(() => status = 'Procurando as imagens…');
    try {
      final n = await buscarCapim(hojeIso(), aviso: (s) {
        if (mounted) setState(() => status = s);
      });
      if (!mounted) return;
      final total = piquetesDesenhados().length;
      avisar(context, n == total ? 'Pronto: $n pasto(s) medido(s).'
          : n == 0 ? 'Só achei imagem com nuvem nos últimos meses. Tente de novo daqui a alguns dias.'
              : 'Medi $n de $total pastos. Nos outros havia nuvem.');
    } catch (_) {
      if (mounted) avisar(context, 'Não consegui buscar as imagens. Confira a internet e tente de novo.');
    } finally {
      if (mounted) setState(() => status = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Capim por satélite')),
        body: AoMudar<List<Reg>>(
          carregar: () async => piquetesDesenhados(),
          builder: (context, lista) {
            if (lista.isEmpty) {
              return Vazio('Desenhe os pastos no mapa para o satélite saber onde olhar.',
                  icone: Icons.satellite_alt_outlined,
                  botao: 'Abrir o mapa',
                  onBotao: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MapaPage())));
            }
            final medidos = [for (final p in lista) if (capimDe(p) case final c?) (p, c)]
              ..sort((a, b) => a.$2.mudanca.compareTo(b.$2.mudanca));
            final sem = [for (final p in lista) if (capimDe(p) == null) p];
            void abrir(Reg p) =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => PiqueteDetalhePage(p['id'] as int)));
            return ListView(padding: const EdgeInsets.all(16), children: [
              const Text('O satélite passa a cada 5 dias e mostra o quanto o pasto está verde. Não mede os quilos de capim: '
                  'mato e lavoura também aparecem verdes. Compara com a imagem de um mês antes, e nuvem pode atrasar.'),
              gap,
              if (Db.podeGravar('piquetes')) ...[
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF00695C), foregroundColor: Colors.white),
                  icon: const Icon(Icons.satellite_alt_outlined),
                  label: Text(medidos.isEmpty ? 'Buscar as imagens' : 'Buscar imagem nova'),
                  onPressed: status == null ? _buscar : null,
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Gasta uns 5 MB de internet e leva meio minuto.', style: TextStyle(color: Colors.black54)),
                ),
              ],
              if (status != null) ...[gap, const LinearProgressIndicator(), const SizedBox(height: 6), Text(status!)],
              if (medidos.isNotEmpty) const Secao('Pastos, do que mais piorou ao que mais melhorou'),
              for (final (p, c) in medidos)
                Card(
                  child: ListTile(
                    title: Text(txt(p['nome']), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SeloCapim(c),
                      Text('Imagem de ${br(c.atual.data)}${c.anterior == null ? '' : ', comparada com ${br(c.anterior!.data)}'}'),
                    ]),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => abrir(p),
                  ),
                ),
              if (sem.isNotEmpty && medidos.isNotEmpty) ...[
                const Secao('Ainda sem imagem'),
                for (final p in sem) ListTile(title: Text(txt(p['nome'])), onTap: () => abrir(p)),
              ],
              const SizedBox(height: 16),
              const Text('Imagens: Copernicus Sentinel-2.', style: TextStyle(fontSize: 13, color: Colors.black54)),
            ]);
          },
        ),
      );
}
