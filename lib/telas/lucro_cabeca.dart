// Lucro por cabeça: quanto cada animal vendido deixou. O cartão com a média
// fica no alto de "Lucro e prejuízo"; a lista mostra um por um, com busca.
import 'package:material_ui/material_ui.dart';

import '../dados/resultado.dart';
import '../tema.dart';
import '../util/util.dart';
import 'animais.dart' show FichaAnimalPage;
import 'base.dart';
import 'grafico_lucro.dart';

Color _cor(double v) => v < 0 ? GraficoLucro.vermelho : GraficoLucro.verde;

/// Botão que abre a lista cabeça por cabeça.
class BotaoLucroCabeca extends StatelessWidget {
  const BotaoLucroCabeca(this.periodo, {super.key});
  final Periodo periodo;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          key: const Key('ver-cabeca-por-cabeca'),
          style: FilledButton.styleFrom(backgroundColor: Cores.azul, foregroundColor: Colors.white),
          icon: const Icon(Icons.format_list_numbered),
          label: const Text('Ver cabeça por cabeça'),
          onPressed: () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => LucroCabecaPage(periodo: periodo))),
        ),
      );
}

/// Média por cabeça vendida, com o recebido e o custo de cada uma.
class CartaoLucroCabeca extends StatelessWidget {
  const CartaoLucroCabeca(this.vendidos, {super.key, required this.semConta, required this.periodo});
  final List<AnimalVendido> vendidos;
  final int semConta;
  final Periodo periodo;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            MediaPorCabeca(vendidos, semConta: semConta),
            if (vendidos.isNotEmpty) ...[
              const SizedBox(height: 10),
              BotaoLucroCabeca(periodo),
            ],
          ]),
        ),
      );
}

class MediaPorCabeca extends StatelessWidget {
  const MediaPorCabeca(this.vendidos, {super.key, required this.semConta});
  final List<AnimalVendido> vendidos;
  final int semConta;

  @override
  Widget build(BuildContext context) {
    final m = mediaPorCabeca(vendidos);
    if (m == null) {
      return Text(semConta == 0
          ? 'Lucro por cabeça: nenhuma venda neste período.'
          : 'Lucro por cabeça: falta o custo ou o valor dos animais vendidos. '
              'Lance a compra ou os custos do gado para ver quanto cada um deixou.');
    }
    final cor = _cor(m.porCabeca);
    final perderam = vendidos.where((v) => v.lucro < 0).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(m.porCabeca < 0 ? 'Prejuízo por cabeça vendida' : 'Lucro por cabeça vendida',
          style: TextStyle(color: cor, fontWeight: FontWeight.w700)),
      Text(moeda(m.porCabeca), style: TextStyle(color: cor, fontSize: 28, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Info('Recebido', '${moeda(m.receita / m.cabecas)} por cabeça'),
      Info('Custo', '${moeda(m.custo / m.cabecas)} por cabeça'),
      Info('Vendidos', '${m.cabecas} cab. · $perderam no prejuízo'),
      if (semConta > 0)
        Text('Fora da conta: $semConta cab. sem custo, sem valor ou sem brinco na venda.',
            style: const TextStyle(fontSize: 13)),
    ]);
  }
}

/// Na ficha do animal vendido: quanto ele deixou.
class LucroDoAnimalCard extends StatelessWidget {
  const LucroDoAnimalCard(this.v, {super.key});
  final AnimalVendido v;

  @override
  Widget build(BuildContext context) => Card(
        key: const Key('lucro-do-animal'),
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        color: Color.alphaBlend(_cor(v.lucro).withValues(alpha: 0.08), Colors.white),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.lucro < 0 ? 'Este animal deu prejuízo' : 'Este animal deu lucro',
                style: TextStyle(color: _cor(v.lucro), fontWeight: FontWeight.w700)),
            Text(moeda(v.lucro), style: TextStyle(color: _cor(v.lucro), fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Info('Recebido', moeda(v.receita)),
            Info('Custo', moeda(v.custo)),
          ]),
        ),
      );
}

enum _Filtro { todos, lucro, prejuizo }

/// Todos os vendidos do período, um por linha.
class LucroCabecaPage extends StatefulWidget {
  const LucroCabecaPage({super.key, required this.periodo});
  final Periodo periodo;

  @override
  State<LucroCabecaPage> createState() => _LucroCabecaPageState();
}

class _LucroCabecaPageState extends State<LucroCabecaPage> {
  late Periodo periodo = widget.periodo;
  _Filtro filtro = _Filtro.todos;
  final _busca = TextEditingController();

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  void _mudarAno(int n) => setState(() => periodo = Periodo(periodo.ano + n, safra: periodo.safra));

  @override
  Widget build(BuildContext context) => Pagina(
        titulo: 'Lucro por cabeça',
        corpo: AoMudar<(List<AnimalVendido>, int)>(
          carregar: () async {
            final v = animaisVendidos(periodo)..sort((a, b) => b.lucro.compareTo(a.lucro));
            return (v, vendidosSemConta(periodo, v));
          },
          builder: (context, d) {
            final (todos, semConta) = d;
            final comPrejuizo = todos.where((v) => v.lucro < 0).length;
            final q = semAcento(_busca.text.trim());
            var lista = [
              for (final v in todos)
                if (filtro == _Filtro.todos || (v.lucro < 0) == (filtro == _Filtro.prejuizo))
                  if (q.isEmpty || semAcento('${txt(v.animal['brinco'])} ${v.categoria} ${txt(v.venda['destino'])}').contains(q)) v,
            ];
            // No prejuízo, o que mais perdeu vem primeiro.
            if (filtro == _Filtro.prejuizo) lista = lista.reversed.toList();
            final topo = <Widget>[
              Row(children: [
                IconButton(tooltip: 'Anterior', icon: const Icon(Icons.chevron_left), onPressed: () => _mudarAno(-1)),
                Expanded(
                  child: Text(periodo.nome,
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                IconButton(tooltip: 'Próximo', icon: const Icon(Icons.chevron_right), onPressed: () => _mudarAno(1)),
              ]),
              Card(
                child: Padding(padding: const EdgeInsets.all(14), child: MediaPorCabeca(todos, semConta: semConta)),
              ),
              if (todos.isNotEmpty) ...[
                const SizedBox(height: 8),
                TextField(
                  key: const Key('busca-lucro-cabeca'),
                  controller: _busca,
                  decoration: const InputDecoration(
                      hintText: 'Brinco, categoria ou comprador', prefixIcon: Icon(Icons.search)),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  for (final (f, nome, n, cor) in [
                    (_Filtro.todos, 'Todos', todos.length, Cores.azul),
                    (_Filtro.lucro, 'Lucro', todos.length - comPrejuizo, GraficoLucro.verde),
                    (_Filtro.prejuizo, 'Prejuízo', comPrejuizo, GraficoLucro.vermelho),
                  ])
                    ChoiceChip(
                      label: Text('$nome ($n)'),
                      selected: filtro == f,
                      showCheckmark: false,
                      selectedColor: cor,
                      labelStyle: TextStyle(color: filtro == f ? Colors.white : cor, fontWeight: FontWeight.w700),
                      onSelected: (_) => setState(() => filtro = f),
                    ),
                ]),
                const SizedBox(height: 8),
                if (lista.isEmpty)
                  const Padding(padding: EdgeInsets.all(16), child: Text('Nenhum animal encontrado.')),
              ],
            ];
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 40),
              itemCount: topo.length + lista.length,
              itemBuilder: (context, i) => i < topo.length ? topo[i] : _linha(context, lista[i - topo.length]),
            );
          },
        ),
      );

  Widget _linha(BuildContext context, AnimalVendido v) {
    final brinco = txt(v.animal['brinco']);
    return Card(
      child: ListTile(
        leading: Icon(v.lucro < 0 ? Icons.trending_down : Icons.trending_up, color: _cor(v.lucro), size: 30),
        title: Text('Brinco ${brinco.isEmpty ? '?' : brinco} · ${v.categoria}'),
        subtitle: Text('Vendido em ${br(v.venda['data'])}\nRecebido ${moeda(v.receita)} · custo ${moeda(v.custo)}'),
        trailing: Text(moeda(v.lucro),
            style: TextStyle(color: _cor(v.lucro), fontSize: 16, fontWeight: FontWeight.w800)),
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => FichaAnimalPage(v.animal['id'] as int))),
      ),
    );
  }
}
