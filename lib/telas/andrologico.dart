import 'package:material_ui/material_ui.dart';

import '../dados/andrologico.dart';
import '../dados/db.dart';
import '../tema.dart';
import '../util/util.dart';

/// Exame andrológico dos touros: lançamento, validade e relação vaca/touro.
class AndrologicoPage extends StatelessWidget {
  const AndrologicoPage({super.key});

  Future<void> _lancar(BuildContext context, Reg touro) async {
    var data = hojeIso();
    var resultado = resultadosAndrologico.first;
    final ce = TextEditingController(), mot = TextEditingController(), vigor = TextEditingController();
    final defeitos = TextEditingController(), vet = TextEditingController(), obs = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('Exame · ${rotulo(touro)}'),
          content: SizedBox(
            width: 440,
            child: ListView(shrinkWrap: true, children: [
              DateField(label: 'Data', value: data, onChanged: (v) => set(() => data = v ?? data)),
              gap,
              escolha('Resultado', resultado, resultadosAndrologico, (v) => set(() => resultado = v ?? resultado)),
              gap,
              campoTexto(ce, 'Circunferência escrotal', numero: true, sufixo: 'cm'),
              gap,
              Row(children: [
                Expanded(child: campoTexto(mot, 'Motilidade', numero: true, sufixo: '%')),
                const SizedBox(width: 8),
                Expanded(child: campoTexto(vigor, 'Vigor (1 a 5)', numero: true)),
              ]),
              gap,
              campoTexto(defeitos, 'Defeitos espermáticos totais', numero: true, sufixo: '%'),
              gap,
              campoTexto(vet, 'Veterinário (nome e CRMV)'),
              gap,
              campoTexto(obs, 'Observação', linhas: 2),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Gravar')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await lancarAndrologico(touro['id'] as int, {
        'data': data,
        'resultado': resultado,
        'ce_cm': lerNumero(ce.text),
        'motilidade': lerNumero(mot.text),
        'vigor': lerNumero(vigor.text),
        'defeitos_pct': lerNumero(defeitos.text),
        'veterinario': nulo(vet.text),
        'obs': nulo(obs.text),
      });
    }
    for (final x in [ce, mot, vigor, defeitos, vet, obs]) {
      x.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    return Scaffold(
      appBar: AppBar(title: const Text('Exame andrológico')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Lançar exame'),
        onPressed: () async {
          final a = await pickAnimal(context, sexo: 'M', titulo: 'Touro examinado');
          if (a != null && context.mounted) await _lancar(context, a);
        },
      ),
      body: AoMudar<List<SituacaoTouro>>(
        carregar: () async => situacaoTouros(),
        builder: (context, l) {
          final est = proximaEstacao(hoje);
          final data = est == null ? hoje : txt(est['inicio']).substring(0, 10);
          final aptos = l.where((t) => t.aptoEm(data)).length;
          final femeas = femeasParaMonta(data);
          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                est == null
                    ? 'Nenhuma estação de monta cadastrada para os próximos 90 dias. O exame vale ${validadeMesesAndrologico()} meses.'
                    : 'Estação de monta a partir de ${br(data)}: $aptos ${aptos == 1 ? 'touro apto' : 'touros aptos'} para '
                        '$femeas fêmeas${aptos == 0 ? '' : ' (${(femeas / aptos).round()} por touro)'}. '
                        'O exame vale ${validadeMesesAndrologico()} meses.',
                style: const TextStyle(fontSize: 15, height: 1.35),
              ),
            ),
            if (l.isEmpty) const Vazio('Nenhum touro. Cadastre o animal com a categoria Touro ou lance um exame.', icone: Icons.male),
            for (final t in l)
              ListTile(
                leading: Icon(t.aptoEm(data) ? Icons.check_circle : Icons.warning_amber,
                    color: t.aptoEm(data) ? Cores.sucesso : Cores.alerta, size: 30),
                title: Text(rotulo(t.touro), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(t.ultimo == null
                    ? 'Sem exame'
                    : [
                        '${txt(t.ultimo!['resultado'])} em ${br(t.ultimo!['data'])}',
                        if (t.ultimo!['ce_cm'] is num) 'CE ${numeroBr((t.ultimo!['ce_cm'] as num).toDouble())} cm',
                        if (t.validoAte != null) 'vale até ${br(t.validoAte)}',
                      ].join(' · ')),
                trailing: TextButton(onPressed: () => _lancar(context, t.touro), child: const Text('EXAME')),
              ),
          ]);
        },
      ),
    );
  }
}
