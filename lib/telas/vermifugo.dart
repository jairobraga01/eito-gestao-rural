import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/dia_a_dia.dart' show apagarDoDiario, salvarNoDiario;
import '../dados/vermifugo.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/formulario.dart';

const _cor = Color(0xFF558B2F);

int? _id(Object? v) => (v as num?)?.toInt();

/// Rodízio do vermífugo por lote, e os exames de fezes.
class VermifugoPage extends StatefulWidget {
  const VermifugoPage({super.key});

  @override
  State<VermifugoPage> createState() => _VermifugoPageState();
}

class _VermifugoPageState extends State<VermifugoPage> {
  int? lote;

  Future<void> _exame(BuildContext context, List<Reg> lotes, [Reg? r]) => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FormularioPage(
          titulo: 'Exame de fezes',
          inicial: r ?? {'data': hojeIso(), 'lote_id': lote},
          campos: [
            const Campo('data', 'Dia da coleta, antes do vermífugo', tipo: TipoCampo.data, obrigatorio: true),
            Campo('lote_id', 'Lote', tipo: TipoCampo.registro, itens: lotes),
            const Campo('produto', 'Vermífugo usado'),
            const Campo('opg_antes', 'Ovos por grama (OPG) antes', tipo: TipoCampo.numero, obrigatorio: true, ajuda: 'O laboratório ou o veterinário dá este número.'),
            const Campo('depois_em', 'Dia da segunda coleta', tipo: TipoCampo.data),
            const Campo('opg_depois', 'OPG depois', tipo: TipoCampo.numero, ajuda: 'Colha de novo uns 14 dias depois do vermífugo, nos mesmos animais.'),
          ],
          validar: (v) => (v['opg_antes'] as num) < 0 || ((v['opg_depois'] as num?) ?? 0) < 0 ? 'O OPG não pode ser negativo.' : null,
          salvar: (v) => salvarNoDiario('exame_fezes', v, id: _id(r?['id'])),
        ),
      ));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Rodízio do vermífugo')),
        body: AoMudar<List<Reg>>(
          carregar: () => Db.lotes(soAtivos: true),
          builder: (context, lotes) {
            final ids = <int>{
              for (final a in Db.registros('animais'))
                if (a['status'] == 'Ativo' && _id(a['propriedade_id']) == Db.pid && (lote == null || _id(a['lote_id']) == lote)) _id(a['id'])!,
            };
            final usos = usosDeVermifugo(ids), sem = produtosSemGrupo(), exames = examesDeFezes(), ultimo = usos.firstOrNull;
            final repetiu = usos.length > 1 && ultimo!.grupo != null && usos[1].grupo == ultimo.grupo;
            return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
              escolhaId('Lote', lote, lotes, (v) => setState(() => lote = v), vazio: 'Rebanho todo'),
              gap,
              if (ultimo?.grupo != null)
                Card(
                  color: repetiu ? Cores.alerta : _cor,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                        '${repetiu ? 'As duas últimas doses foram do mesmo grupo. ' : ''}Na próxima, use um que não seja: ${ultimo!.grupo}.',
                        style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                ),
              const Secao('Vermífugos dados'),
              if (usos.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Nenhum antiparasitário lançado na Sanidade para este gado.')),
              for (final u in usos.take(8))
                ListTile(
                  leading: iconeRedondo(Icons.medication_liquid_outlined, _cor),
                  title: Text('${u.produto} · ${br(u.data)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${u.animais} ${u.animais == 1 ? 'animal' : 'animais'}\n${u.grupo ?? 'Grupo não informado'}'),
                ),
              if (sem.isNotEmpty && Db.podeGravar('config')) ...[
                const Secao('Diga o grupo destes'),
                const Padding(padding: EdgeInsets.fromLTRB(8, 0, 8, 8), child: Text('O princípio ativo está no rótulo do frasco.')),
                for (final p in sem)
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: escolha(p, null, gruposVermifugo, (g) => g == null ? null : dizerGrupo(p, g))),
              ],
              const Secao('Exame de fezes'),
              if (Db.podeGravar('diario')) botaoCor(Icons.biotech_outlined, 'Lançar exame de fezes', const Color(0xFF6A1B9A), () => _exame(context, lotes)),
              for (final e in exames)
                Builder(builder: (context) {
                  final red = reducaoOpg(e), ruim = red != null && red < reducaoMinima;
                  final nome = txt(Db.registro('lotes', e['lote_id'])?['nome']);
                  return Card(
                    child: ListTile(
                      leading: iconeRedondo(Icons.biotech_outlined, ruim ? Cores.alerta : const Color(0xFF6A1B9A)),
                      title: Text([br(e['data']), nome, txt(e['produto'])].where((x) => x.isNotEmpty).join(' · '), style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(red == null
                          ? 'OPG ${e['opg_antes']}. ${(e['opg_antes'] as num) > 0 ? 'Colher de novo uns 14 dias depois do vermífugo.' : ''}'
                          : 'OPG de ${e['opg_antes']} para ${e['opg_depois']}: baixou ${red.clamp(0, 100).toStringAsFixed(0)}%. '
                              '${ruim ? 'Menos de 95%: o verme pode estar resistente. Confirme com o veterinário.' : 'O vermífugo funcionou.'}'),
                      onTap: Db.podeGravar('diario') ? () => _exame(context, lotes, e) : null,
                      trailing: !Db.podeGravar('diario')
                          ? null
                          : IconButton(
                              tooltip: 'Apagar',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                if (await confirmar(context, 'Apagar este exame?', '', ok: 'Apagar', lixeira: true)) await apagarDoDiario(e);
                              }),
                    ),
                  );
                }),
              nota('Conta o vermífugo dado a pelo menos um terço do gado escolhido. Quando a dose nova é do mesmo grupo da última, o Eito avisa antes de salvar na Sanidade.'),
            ]);
          },
        ),
      );
}
