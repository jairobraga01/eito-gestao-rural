import 'package:material_ui/material_ui.dart';

import '../dados/barimetria.dart';
import '../dados/db.dart';
import '../tema.dart';
import '../util/util.dart';

/// Peso estimado pela fita (perímetro do tórax e comprimento do corpo).
class PesoFitaPage extends StatefulWidget {
  const PesoFitaPage({super.key, this.animal});
  final Reg? animal;

  @override
  State<PesoFitaPage> createState() => _PesoFitaPageState();
}

class _PesoFitaPageState extends State<PesoFitaPage> {
  late Reg? animal = widget.animal;
  final perimetro = TextEditingController();
  final comprimento = TextEditingController();
  String data = hojeIso();
  final ajuste = ajusteFita();

  @override
  void dispose() {
    perimetro.dispose();
    comprimento.dispose();
    super.dispose();
  }

  double? get _estimado => pesoPorFita(lerNumero(perimetro.text) ?? 0, lerNumero(comprimento.text), ajuste);

  Future<void> _salvar() async {
    final a = animal, p = _estimado;
    if (a == null || p == null) return;
    final per = lerNumero(perimetro.text)!;
    if (per < 50 || per > 300 || p < 30 || p > 2000) {
      avisar(context, 'Medida fora do normal (perímetro de 50 a 300 cm, peso de 30 a 2.000 kg). Confira o número.');
      return;
    }
    await lancarPesoFita(a['id'] as int, data, p, lerNumero(perimetro.text)!, lerNumero(comprimento.text));
    if (!mounted) return;
    avisar(context, 'Peso estimado de ${kg(p)} gravado para ${rotulo(a)}.');
    if (widget.animal != null) {
      Navigator.pop(context);
    } else {
      setState(() {
        animal = null;
        perimetro.clear();
        comprimento.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _estimado;
    return Scaffold(
      appBar: AppBar(title: const Text('Peso pela fita')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
          'Sem balança? Meça com fita métrica comum, com o animal parado e de cabeça reta:\n'
          '• Perímetro do tórax: a volta logo atrás da paleta (cm)\n'
          '• Comprimento do corpo: da ponta da paleta até a ponta do ísquio (cm)',
          style: TextStyle(fontSize: 16, height: 1.4),
        ),
        gap,
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
          child: Text(
            ajuste.pares == 0
                ? 'É uma estimativa. Quando um animal tiver medida de fita e pesagem na balança com até 7 dias de diferença, '
                    'o app compara e se ajusta à sua fazenda.'
                : 'Ajustado com ${ajuste.pares} ${ajuste.pares == 1 ? 'comparação' : 'comparações'} com a balança'
                    '${ajuste.fator != 1 ? ' (correção de ${numeroBr((ajuste.fator - 1) * 100, casas: 0)}%)' : ''}.'
                    '${ajuste.soPerimetro ? ' Já dá para estimar só pelo perímetro.' : ''}',
            style: const TextStyle(fontSize: 14),
          ),
        ),
        gap,
        AnimalField(
          label: 'Animal',
          animal: animal,
          onChanged: (a) => setState(() => animal = a),
        ),
        gap,
        DateField(label: 'Data', value: data, permitirFuturo: false, onChanged: (v) => setState(() => data = v ?? data)),
        gap,
        TextField(
          controller: perimetro,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Perímetro do tórax', suffixText: 'cm'),
          onChanged: (_) => setState(() {}),
        ),
        gap,
        TextField(
          controller: comprimento,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
              labelText: ajuste.soPerimetro ? 'Comprimento do corpo (opcional)' : 'Comprimento do corpo', suffixText: 'cm'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Cores.olivaEscuro, borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            const Text('PESO ESTIMADO', style: TextStyle(color: Colors.white70, letterSpacing: 1)),
            Text(p == null ? '—' : kg(p),
                style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w900)),
            if (p != null) Text('${numeroBr(p / 30, casas: 1)} @ vivas', style: const TextStyle(color: Colors.white70, fontSize: 16)),
            if (p == null && (lerNumero(perimetro.text) ?? 0) > 0 && !ajuste.soPerimetro)
              const Text('Informe também o comprimento.', style: TextStyle(color: Cores.laranja, fontSize: 15)),
          ]),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(60)),
          onPressed: animal == null || p == null ? null : _salvar,
          icon: const Icon(Icons.save),
          label: const Text('GRAVAR COMO PESAGEM ESTIMADA'),
        ),
      ]),
    );
  }
}
