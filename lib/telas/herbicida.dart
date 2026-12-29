import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/herbicida.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/formulario.dart';
import 'piquetes.dart' show PastagemFormPage;

const _cor = Color(0xFF6A1B9A);

/// Pastos que receberam herbicida e quando o gado pode voltar.
class PastoHerbicidaPage extends StatelessWidget {
  const PastoHerbicidaPage({super.key});

  void _form(BuildContext context, [Reg? r]) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => PastagemFormPage(registro: r, tipo: 'Herbicida')));

  @override
  Widget build(BuildContext context) {
    final pode = Db.podeGravar('pastagens');
    return FolhaCaderno(
      titulo: 'Pasto com herbicida',
      cor: _cor,
      icone: Icons.sanitizer_outlined,
      vazio: 'Aplicou herbicida? Lance o pasto e os dias sem gado que estão na bula.\nO Eito avisa se alguém puser gado lá antes.',
      botao: pode ? 'Lançar aplicação' : null,
      onBotao: () => _form(context),
      itens: (context) {
        final hoje = hojeIso(), l = pastosFechados(hoje);
        final fechados = {for (final p in l) p.manejo['id']};
        final outros = [
          for (final m in Db.registros('pastagens'))
            if (ehHerbicida(m['tipo']) && !fechados.contains(m['id']) && (Db.registro('piquetes', m['piquete_id'])?['propriedade_id'] as num?)?.toInt() == Db.pid) m,
        ]..sort((a, b) => txt(b['data']).compareTo(txt(a['data'])));
        return [
          for (final p in l)
            Card(
              color: p.cabecas > 0 ? Cores.alerta : _cor,
              child: ListTile(
                textColor: Colors.white,
                iconColor: Colors.white,
                leading: const Icon(Icons.block, size: 32),
                title: Text(txt(p.piquete['nome']), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                subtitle: Text([
                  'Gado só em ${br(p.liberadoEm)} (faltam ${diasEntre(hoje, p.liberadoEm)} dia${diasEntre(hoje, p.liberadoEm) == 1 ? '' : 's'})',
                  if (txt(p.manejo['descricao']).isNotEmpty) txt(p.manejo['descricao']),
                  if (p.cabecas > 0) 'TEM ${p.cabecas} CABEÇA${p.cabecas == 1 ? '' : 'S'} LÁ: TIRE',
                ].join('\n')),
                onTap: pode ? () => _form(context, p.manejo) : null,
              ),
            ),
          if (outros.isNotEmpty) const Secao('Outras aplicações'),
          for (final m in outros.take(20))
            ListTile(
              leading: iconeRedondo(Icons.sanitizer_outlined, _cor),
              title: Text('${txt(Db.registro('piquetes', m['piquete_id'])?['nome'])} · ${br(m['data'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([txt(m['descricao']), m['dias_sem_gado'] == null ? 'Faltam os dias sem gado da bula' : 'Prazo de ${m['dias_sem_gado']} dias'].where((x) => x.isNotEmpty).join(' · ')),
              onTap: pode ? () => _form(context, m) : null,
            ),
          if (l.isNotEmpty || outros.isNotEmpty) nota('O prazo vem da bula ou do receituário. Leite e abate podem ter prazo diferente: confira.'),
        ];
      },
    );
  }
}
