import 'package:material_ui/material_ui.dart';

import '../dados/genetica.dart';
import '../util/util.dart';
import 'animais.dart' show FichaAnimalPage;

Color _corClasse(String c) => switch (c) {
      'Reposição' => Colors.green.shade700,
      'Descarte' => Colors.red.shade700,
      'Média' => Colors.blueGrey,
      _ => Colors.grey,
    };

String _n0(double? v) => v == null ? '-' : v.round().toString();

/// Pesos ajustados (205, 365 e 550 dias), índice de seleção e média das crias por touro.
class GeneticaPage extends StatefulWidget {
  const GeneticaPage({super.key});

  @override
  State<GeneticaPage> createState() => _GeneticaPageState();
}

class _GeneticaPageState extends State<GeneticaPage> {
  String sexo = 'Todos';
  String classe = 'Todas';

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Genética e seleção'),
          bottom: const TabBar(tabs: [Tab(text: 'Animais'), Tab(text: 'Touros'), Tab(text: 'Como funciona')]),
        ),
        body: AoMudar<List<AvaliacaoAnimal>>(
          carregar: () async => avaliarRebanho(soAtivos: false),
          builder: (context, todos) {
            final ativos = todos.where((a) => a.animal['status'] == 'Ativo').toList();
            final lista = ativos
                .where((a) => sexo == 'Todos' || a.animal['sexo'] == (sexo == 'Machos' ? 'M' : 'F'))
                .where((a) => classe == 'Todas' || a.classe == classe)
                .toList();
            final touros = mediaPorTouro(todos);
            return TabBarView(children: [
              ListView(padding: const EdgeInsets.only(bottom: 32), children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final s in const ['Todos', 'Fêmeas', 'Machos'])
                      ChoiceChip(label: Text(s), selected: sexo == s, onSelected: (_) => setState(() => sexo = s)),
                    const SizedBox(width: 12),
                    for (final c in const ['Todas', 'Reposição', 'Média', 'Descarte'])
                      ChoiceChip(label: Text(c), selected: classe == c, onSelected: (_) => setState(() => classe = c)),
                  ]),
                ),
                if (lista.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Vazio(
                        'Nenhum animal avaliado. É preciso a data de nascimento e uma pesagem entre 150 e 270 dias de idade '
                        '(de preferência marcada como Desmama).',
                        icone: Icons.science_outlined),
                  ),
                for (final av in lista)
                  ListTile(
                    title: Text(rotulo(av.animal), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([
                      'P205 ${_n0(av.p205)} kg',
                      if (av.p365 != null) 'P365 ${_n0(av.p365)} kg',
                      if (av.p550 != null) 'P550 ${_n0(av.p550)} kg',
                      if (av.gmdPre != null) 'GMD pré-desmama ${numeroBr(av.gmdPre!, casas: 3)}',
                      if (txt(av.animal['pai']).isNotEmpty) 'pai ${av.animal['pai']}',
                      '${av.grupo} no grupo',
                      if (av.pnEstimado) 'PN estimado',
                    ].join(' · ')),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(_n0(av.indice), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _corClasse(av.classe))),
                      Text(av.classe, style: TextStyle(fontSize: 12, color: _corClasse(av.classe))),
                    ]),
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => FichaAnimalPage(av.animal['id'] as int))),
                  ),
              ]),
              ListView(padding: const EdgeInsets.only(bottom: 32), children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Média do índice das crias de cada touro (campo "Pai" do animal). '
                      'Acima de 100, as crias dele crescem mais que as do mesmo grupo. Só entram touros com 2 crias avaliadas ou mais.'),
                ),
                if (touros.isEmpty) const Vazio('Nenhum touro com 2 crias avaliadas ainda.', icone: Icons.male),
                for (final (i, t) in touros.indexed)
                  ListTile(
                    leading: CircleAvatar(child: Text('${i + 1}')),
                    title: Text(t.touro, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${t.filhos} crias avaliadas'),
                    trailing: Text(_n0(t.media),
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: t.media >= 103 ? Colors.green.shade700 : (t.media <= 97 ? Colors.red.shade700 : null))),
                  ),
              ]),
              ListView(padding: const EdgeInsets.all(16), children: const [
                Text('Pesos ajustados', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                SizedBox(height: 6),
                Text('Para comparar bezerros pesados em idades diferentes, o peso é levado para a mesma idade:\n'
                    '• P205 (desmama) = (peso na desmama − peso ao nascer) ÷ idade × 205 + peso ao nascer\n'
                    '• P365 (ano) = ganho diário depois da desmama × 160 + P205\n'
                    '• P550 (sobreano) = ganho diário depois da desmama × 345 + P205\n'
                    'Vale a pesagem mais perto da idade certa: desmama de 150 a 270 dias, ano de 300 a 430, sobreano de 480 a 620. '
                    'Sem peso ao nascer, usa a média do rebanho.'),
                SizedBox(height: 16),
                Text('Índice de seleção', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                SizedBox(height: 6),
                Text('Cada peso ajustado é comparado com a média do grupo de contemporâneos (mesmo sexo e mesmo ano de nascimento). '
                    '100 é a média; 110 é 10% acima. O índice junta desmama (40%), ano (30%) e sobreano (30%), com os pesos que existirem.\n\n'
                    'Em grupos com 3 animais ou mais, os 25% melhores ficam como "Reposição" e os 25% piores como "Descarte".'),
                SizedBox(height: 16),
                Text('Importante', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                SizedBox(height: 6),
                Text('É uma avaliação do desempenho dentro da fazenda, não uma DEP oficial: o ambiente (pasto, mãe, manejo) '
                    'também pesa. Use junto com a avaliação visual e o ranking de matrizes.'),
              ]),
            ]);
          },
        ),
      ),
    );
  }
}
