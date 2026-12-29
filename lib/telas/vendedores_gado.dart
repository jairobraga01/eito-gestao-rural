import 'package:material_ui/material_ui.dart';

import '../dados/vendedores_gado.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart' show podeVer, secLucro;

/// De quem vale a pena comprar gado: os vendedores comparados pelo que o gado deles rendeu.
class VendedoresGadoPage extends StatefulWidget {
  const VendedoresGadoPage({super.key});

  @override
  State<VendedoresGadoPage> createState() => _VendedoresGadoPageState();
}

class _VendedoresGadoPageState extends State<VendedoresGadoPage> {
  OrdemVendedor ordem = OrdemVendedor.gmd;

  @override
  Widget build(BuildContext context) {
    final comLucro = podeVer(secLucro);
    return Scaffold(
      appBar: AppBar(title: const Text('De quem comprar gado')),
      body: AoMudar<List<Vendedor>>(
        carregar: () async => compararVendedores(ordem: ordem, comLucro: comLucro),
        builder: (context, l) {
          if (l.isEmpty) {
            return const Vazio('Nenhuma compra de gado lançada.\nLance as compras com o nome do vendedor e o Eito compara o ganho de peso, as mortes e o lucro.',
                icone: Icons.handshake_outlined);
          }
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final (o, nome, cor) in [
                (OrdemVendedor.gmd, 'Ganho de peso', const Color(0xFF1565C0)),
                if (comLucro) (OrdemVendedor.lucro, 'Lucro', const Color(0xFF2E7D32)),
                (OrdemVendedor.mortes, 'Menos mortes', const Color(0xFFBF5B00)),
              ])
                ChoiceChip(
                  label: Text(nome),
                  selected: ordem == o,
                  selectedColor: cor,
                  checkmarkColor: Colors.white,
                  labelStyle: TextStyle(color: ordem == o ? Colors.white : cor, fontWeight: FontWeight.w700),
                  side: BorderSide(color: cor),
                  onSelected: (_) => setState(() => ordem = o),
                ),
            ]),
            const SizedBox(height: 8),
            for (final (i, v) in l.indexed) _cartao(v, i),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
              child: Text(
                  'O ganho de peso vai da pesagem de entrada até a última. O lucro é a venda menos a compra e as despesas de cada animal. '
                  'Gado de idade e época diferentes ganha peso diferente: compare compras parecidas.',
                  style: TextStyle(fontSize: 13, color: Colors.black54)),
            ),
          ]);
        },
      ),
    );
  }

  Widget _cartao(Vendedor v, int i) {
    final (medida, titulo) = switch (ordem) {
      OrdemVendedor.gmd => (v.gmd == null ? null : '${(v.gmd! * 1000).round()} g', 'por dia'),
      OrdemVendedor.lucro => (v.lucroCabeca == null ? null : moeda(v.lucroCabeca), 'por cabeça'),
      OrdemVendedor.mortes => (v.mortesPct == null ? null : '${num1(v.mortesPct!)}%', 'de mortes'),
    };
    final ruim = ordem == OrdemVendedor.lucro && (v.lucroCabeca ?? 0) < 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: i == 0 && medida != null && !v.poucos && v.nome != semVendedor ? Cores.sucesso : Colors.grey.shade300,
              child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w800, color: i == 0 && medida != null && !v.poucos && v.nome != semVendedor ? Colors.white : Colors.black87)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(v.nome, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                Text('${v.cabecas} cab. em ${v.compras} ${v.compras == 1 ? 'compra' : 'compras'} · última ${br(v.ultima)}',
                    style: const TextStyle(color: Colors.black54, fontSize: 13)),
              ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(medida ?? 'sem dados',
                  style: TextStyle(fontSize: medida == null ? 14 : 18, fontWeight: FontWeight.w900, color: medida == null ? Colors.black45 : (ruim ? Cores.alerta : Cores.olivaEscuro))),
              if (medida != null) Text(titulo, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ]),
          ]),
          const Divider(),
          if (v.precoCabeca != null) Info('Preço pago', '${moeda(v.precoCabeca)} por cabeça'),
          if (v.gmd != null) Info('Ganho de peso', '${gmd(v.gmd!)} (${v.pesados} pesados)'),
          if (v.animais > 0) Info('Mortes', '${v.mortos} de ${v.animais} (${num1(v.mortesPct!)}%)'),
          if (v.lucroCabeca != null) Info(v.lucroCabeca! < 0 ? 'Prejuízo' : 'Lucro', '${moeda(v.lucroCabeca!.abs())} por cabeça (${v.vendidos} vendidos)'),
          if (v.poucos)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Poucos animais para comparar (${v.animais}).', style: const TextStyle(color: Color(0xFFBF5B00), fontWeight: FontWeight.w600)),
            ),
        ]),
      ),
    );
  }
}
