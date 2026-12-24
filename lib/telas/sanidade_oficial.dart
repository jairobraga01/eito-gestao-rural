import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/sanidade_oficial.dart';
import '../tema.dart';
import '../util/util.dart';
import 'animais.dart' show FichaAnimalPage;
import 'base.dart';
import 'sanidade.dart' show SanidadeFormPage;

/// Brucelose (campanha nacional), raiva e declaração de rebanho do estado.
class SanidadeOficialPage extends StatelessWidget {
  const SanidadeOficialPage({super.key});

  Future<void> _ajustes(BuildContext context) async {
    final c = configSanidadeOficial();
    final p1 = TextEditingController(text: _ddmm(c['comprovacao_1']) ?? '10/07');
    final p2 = TextEditingController(text: _ddmm(c['comprovacao_2']) ?? '10/01');
    var raiva = raivaObrigatoria(txt(Db.prop.value?['uf']));
    final datas = [...datasDeclaracao()];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Regras do seu estado'),
          content: SizedBox(
            width: 440,
            child: ListView(shrinkWrap: true, children: [
              const Text('Prazo de comprovação da brucelose (dia/mês). O nacional é 10/07 e 10/01; '
                  'estados com campanha própria podem ter outro.'),
              gap,
              Row(children: [
                Expanded(child: campoTexto(p1, '1º semestre')),
                const SizedBox(width: 8),
                Expanded(child: campoTexto(p2, '2º semestre')),
              ]),
              gap,
              const Text('Raiva', style: TextStyle(fontWeight: FontWeight.w700)),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('Obrigatória')),
                  ButtonSegment(value: 0, label: Text('Não obrigatória')),
                  ButtonSegment(value: -1, label: Text('Não sei')),
                ],
                selected: {raiva == null ? -1 : (raiva! ? 1 : 0)},
                onSelectionChanged: (s) => set(() => raiva = s.first == -1 ? null : s.first == 1),
              ),
              gap,
              const Text('Prazos da declaração de rebanho', style: TextStyle(fontWeight: FontWeight.w700)),
              for (final (i, d) in datas.indexed)
                ListTile(
                  dense: true,
                  title: Text(br(d)),
                  trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => set(() => datas.removeAt(i))),
                ),
              TextButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                      context: ctx, initialDate: DateTime.now(), firstDate: DateTime(2024), lastDate: DateTime(2035));
                  if (d != null) set(() => datas.add(isoDe(d)));
                },
                icon: const Icon(Icons.add),
                label: const Text('Adicionar prazo'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salvar')),
          ],
        ),
      ),
    );
    if (ok == true) {
      String? mmdd(String t) {
        final m = RegExp(r'^(\d{1,2})/(\d{1,2})$').firstMatch(t.trim());
        if (m == null) return null;
        final dia = int.parse(m[1]!), mes = int.parse(m[2]!);
        if (mes < 1 || mes > 12 || dia < 1 || dia > DateTime(2024, mes + 1, 0).day) return null;
        return '${m[2]!.padLeft(2, '0')}-${m[1]!.padLeft(2, '0')}';
      }

      // Prazo digitado que não é dia/mês: avisa em vez de voltar ao nacional calado.
      final ruins = [for (final c in [p1, p2]) if (c.text.trim().isNotEmpty && mmdd(c.text) == null) c.text.trim()];
      if (ruins.isNotEmpty) {
        p1.dispose();
        p2.dispose();
        if (context.mounted) avisar(context, 'Prazo "${ruins.join('", "')}" não é dia/mês (ex.: 30/06). Nada foi salvo.');
        return;
      }
      await salvarConfigSanidadeOficial({
        'comprovacao_1': mmdd(p1.text),
        'comprovacao_2': mmdd(p2.text),
        'raiva_obrigatoria': raiva,
        'declaracao': datas..sort(),
      });
    }
    p1.dispose();
    p2.dispose();
  }

  static String? _ddmm(Object? mmdd) {
    final s = txt(mmdd);
    return RegExp(r'^\d\d-\d\d$').hasMatch(s) ? '${s.substring(3)}/${s.substring(0, 2)}' : null;
  }

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso();
    return Pagina(
      titulo: 'Vacinação obrigatória',
      acoes: [IconButton(tooltip: 'Regras do seu estado', icon: const Icon(Icons.tune), onPressed: () => _ajustes(context))],
      corpo: AoMudar<SituacaoBrucelose>(
        carregar: () async => situacaoBrucelose(hoje),
        builder: (context, s) {
          final uf = txt(Db.prop.value?['uf']);
          final raiva = raivaObrigatoria(uf);
          final decl = datasDeclaracao().where((d) => d.compareTo(hoje) >= 0).toList();
          Widget animal(Reg a, String detalhe) => ListTile(
                dense: true,
                leading: const Icon(Icons.female, color: Colors.pink),
                title: Text(rotulo(a)),
                subtitle: Text(detalhe),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FichaAnimalPage(a['id'] as int))),
              );
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
              child: Text(
                'Brucelose · ${s.semestre.nome}\n'
                'Vacinar as fêmeas de 3 a 8 meses até ${br(s.semestre.fimVacinacao)}, com veterinário cadastrado, e '
                'comprovar no órgão de defesa até ${br(s.semestre.prazoComprovacao)} (Portaria MAPA nº 1.633/2026).',
                style: const TextStyle(fontSize: 15, height: 1.35),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Expanded(child: Kpi('Para vacinar agora', '${s.pendentes.length}', cor: s.pendentes.isEmpty ? null : Cores.alerta)),
                Expanded(child: Kpi('Vacinadas no semestre', '${s.vacinadas.length}')),
                Expanded(child: Kpi('Entram na idade', '${s.vaoEntrar.length}')),
              ]),
            ),
            if (s.pendentes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: FilledButton.icon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SanidadeFormPage())),
                  icon: const Icon(Icons.vaccines_outlined),
                  label: const Text('LANÇAR A VACINAÇÃO'),
                ),
              ),
            if (s.vacinadas.isNotEmpty)
              SwitchListTile(
                value: s.comprovado,
                onChanged: (v) => marcarComprovado(s.semestre, v),
                title: const Text('Já comprovei a vacinação deste semestre no órgão de defesa'),
              ),
            if (s.pendentes.isNotEmpty) ...[
              const Secao('Para vacinar (saem da idade primeiro)'),
              for (final (a, sai) in s.pendentes) animal(a, 'Completa 8 meses em ${br(sai)}'),
            ],
            if (s.vaoEntrar.isNotEmpty) ...[
              const Secao('Entram na idade neste semestre'),
              for (final (a, entra) in s.vaoEntrar) animal(a, 'Completa 3 meses em ${br(entra)}'),
            ],
            if (s.perderam.isNotEmpty) ...[
              const Secao('Passaram dos 8 meses sem a vacina registrada'),
              for (final a in s.perderam) animal(a, 'Confira se foi vacinada; se não, fale com o veterinário (RB51)'),
            ],
            const Secao('Raiva'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(switch (raiva) {
                true => 'Marcada como obrigatória no seu estado: mantenha o calendário com o veterinário.',
                false => uf == 'GO'
                    ? 'Em Goiás deixou de ser obrigatória (IN Agrodefesa nº 01/2025), mas continua recomendada.'
                    : 'Marcada como não obrigatória no seu estado; continua recomendada em áreas de risco.',
                null => 'Confira com o órgão de defesa do seu estado e marque em "Regras do seu estado".',
              }),
            ),
            const Secao('Declaração de rebanho'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(decl.isEmpty
                  ? 'Cadastre os prazos do seu estado em "Regras do seu estado" para o Eito avisar. '
                      'O saldo por idade está em Relatórios › Declaração de rebanho.'
                  : 'Próximo prazo: ${br(decl.first)}. O saldo por idade está em Relatórios › Declaração de rebanho.'),
            ),
          ]);
        },
      ),
    );
  }
}
