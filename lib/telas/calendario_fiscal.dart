// Calendário do ano (prazos mês a mês, PDF, agenda do celular) e o checklist
// do fim do mês que o dono marca, da Agenda Fiscal e da Agenda Sanitária.
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/calendario_fiscal.dart';
import '../dados/db.dart';
import '../dados/fiscal.dart' show TemaNorma;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';
import 'agendas_extras.dart' show mostrarPost, imprimirFechamento;

/// Anos com PDF e agenda (.ics) prontos no site (web/marketing e web/).
const anosComPdf = {2027};

/// Cores do cartão do topo de cada agenda.
List<Color> _coresTopo(Agenda a) =>
    a.id == 'sanitaria' ? const [Color(0xFF004D40), Color(0xFF00897B)] : const [Cores.olivaEscuro, Cores.oliva];

/// Cor de cada mês no calendário (ciclo verde, azul, amarelo da marca).
const _corMes = [
  Color(0xFF00602A),
  Color(0xFF002776),
  Color(0xFF8A6D00),
  Color(0xFF009C3B),
  Color(0xFF0B4AA8),
  Color(0xFF7A5C00),
  Color(0xFF1E8449),
  Color(0xFF002776),
  Color(0xFF8A6D00),
  Color(0xFF00602A),
  Color(0xFF0B4AA8),
  Color(0xFF7A5C00),
];

/// Ano que o calendário abre: o seguinte a partir de novembro.
int anoDoCalendario(String hoje) {
  final d = DateTime.parse(hoje);
  return d.month >= 11 ? d.year + 1 : d.year;
}

void _abrirNoSite(String caminho) => launchUrl(Uri.base.resolve(caminho), webOnlyWindowName: '_blank');

class CalendarioAnoView extends StatefulWidget {
  const CalendarioAnoView({super.key, required this.hoje, this.agenda = agendaFiscalDef});
  final String hoje;
  final Agenda agenda;

  @override
  State<CalendarioAnoView> createState() => _CalendarioAnoViewState();
}

class _CalendarioAnoViewState extends State<CalendarioAnoView> {
  late int ano = anoDoCalendario(widget.hoje);

  Agenda get ag => widget.agenda;

  void _agenda() {
    if (anosComPdf.contains(ano)) return _abrirNoSite('/${ag.arquivo}-$ano.ics');
    if (!baixarArquivo('${ag.arquivo}-$ano.ics', calendarioIcs(ano, agenda: ag), tipo: 'text/calendar')) {
      avisar(context, 'O arquivo da agenda só sai pelo navegador.');
    }
  }

  void _whatsapp(List<PrazoDoAno> prazos) {
    final b = StringBuffer('*${ag.titulo} $ano* · ${ag.lema.toLowerCase()}\n');
    for (final p in prazos) {
      b.write('\n${br(p.data).substring(0, 5)} · ${p.titulo}${p.fonte == Fonte.estimada ? ' (estimada)' : ''}');
    }
    b.write('\n\nPDF para imprimir: https://eitogestao.com.br/${ag.pagina}');
    launchUrl(
      Uri.parse('https://wa.me/?text=${Uri.encodeComponent(b.toString())}'),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final prazos = ag.prazos(ano);
    final atual = DateTime.parse(widget.hoje).year;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: _coresTopo(ag)),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${ag.titulo} $ano',
                          style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900),
                        ),
                        Text(
                          ag.lema,
                          style: const TextStyle(color: Cores.laranja, fontWeight: FontWeight.w800),
                        ),
                        Text(ag.assuntos, style: const TextStyle(color: Color(0xFFDFF3E4))),
                      ],
                    ),
                  ),
                  SegmentedButton<int>(
                    style: SegmentedButton.styleFrom(
                      backgroundColor: Colors.white24,
                      foregroundColor: Colors.white,
                      selectedBackgroundColor: Cores.laranja,
                      selectedForegroundColor: Cores.azul,
                    ),
                    showSelectedIcon: false,
                    segments: [
                      for (final a in {atual, atual + 1}) ButtonSegment(value: a, label: Text('$a')),
                    ],
                    selected: {ano},
                    onSelectionChanged: (s) => setState(() => ano = s.first),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (anosComPdf.contains(ano))
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Cores.laranja, foregroundColor: Cores.azul),
                      onPressed: () => _abrirNoSite('/marketing/${ag.arquivo}-$ano.pdf'),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('PDF PARA IMPRIMIR'),
                    ),
                  FilledButton.tonalIcon(
                    onPressed: _agenda,
                    icon: const Icon(Icons.event_outlined),
                    label: const Text('PÔR NA AGENDA DO CELULAR'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _whatsapp(prazos),
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text('WHATSAPP'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Text(
            widget.agenda.id == 'sanitaria'
                ? 'A agenda do celular avisa 7 dias antes e na véspera de cada prazo. "Muda por estado": confira a data '
                      'no órgão de defesa do seu estado. "Boa prática": manejo recomendado, não é lei; ajuste com o seu '
                      'veterinário à região e ao rebanho.'
                : 'A agenda do celular avisa 7 dias antes e na véspera de cada prazo. "Estimada": a Receita ou o Incra '
                      'ainda não publicaram a data do ano; vale o costume dos anos anteriores.',
            style: const TextStyle(color: Colors.black54, fontSize: 13),
          ),
        ),
        for (var m = 1; m <= 12; m++)
          if (prazos.any((p) => p.mes == m))
            _Mes(ano: ano, mes: m, prazos: prazos.where((p) => p.mes == m).toList(), hoje: widget.hoje, agenda: ag),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Não substitui o contador, o veterinário nem o órgão de defesa do seu estado.',
            style: TextStyle(fontSize: 13, color: Colors.black54),
          ),
        ),
      ],
    );
  }
}

class _Mes extends StatelessWidget {
  const _Mes({required this.ano, required this.mes, required this.prazos, required this.hoje, required this.agenda});
  final Agenda agenda;
  final int ano, mes;
  final List<PrazoDoAno> prazos;
  final String hoje;

  @override
  Widget build(BuildContext context) {
    final cor = _corMes[mes - 1];
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: cor,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              '${nomesMes[mes - 1][0].toUpperCase()}${nomesMes[mes - 1].substring(1)} de $ano',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
            ),
          ),
          for (final p in prazos)
            _Prazo(p,
                cor: cor,
                passou: p.data.compareTo(hoje) < 0,
                faltam: diasEntre(hoje, p.data),
                onPost: () => mostrarPost(context, p, hoje, agenda)),
        ],
      ),
    );
  }
}

class _Prazo extends StatelessWidget {
  const _Prazo(this.p, {required this.cor, required this.passou, required this.faltam, this.onPost});
  final VoidCallback? onPost;
  final PrazoDoAno p;
  final Color cor;
  final bool passou;
  final int faltam;

  @override
  Widget build(BuildContext context) {
    final selo = switch (p.fonte) {
      Fonte.estimada => ('ESTIMADA', const Color(0xFFFFF3C4), const Color(0xFF7A5C00)),
      Fonte.doEstado => ('MUDA POR ESTADO', const Color(0xFFE3E9F7), Cores.azul),
      Fonte.recomendada => ('BOA PRÁTICA', const Color(0xFFE0F2F1), const Color(0xFF00695C)),
      Fonte.oficial => null,
    };
    return Opacity(
      opacity: passou ? 0.5 : 1,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(color: cor, width: 2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  Text(
                    p.data.substring(8, 10),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: cor),
                  ),
                  Text(
                    siglasMes[p.mes - 1],
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cor),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        p.tema == TemaNorma.impostos ? Icons.receipt_long_outlined : Icons.health_and_safety_outlined,
                        size: 16,
                        color: p.tema == TemaNorma.impostos ? Cores.azul : Cores.oliva,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(p.titulo, style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      if (!passou && onPost != null)
                        IconButton(
                          tooltip: 'Post pronto',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.share_outlined, size: 20),
                          onPressed: onPost,
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(p.detalhe, style: const TextStyle(fontSize: 13.5, height: 1.3)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (p.inicio != null)
                        _Selo(
                          'de ${br(p.inicio).substring(0, 5)} a ${br(p.data).substring(0, 5)}',
                          const Color(0xFFEFF5EC),
                          Cores.olivaEscuro,
                        ),
                      if (selo != null) _Selo(selo.$1, selo.$2, selo.$3),
                      if (!passou && faltam <= 60)
                        _Selo(faltam == 0 ? 'HOJE' : 'FALTAM $faltam DIAS', const Color(0xFFFDE7E5), Cores.alerta),
                      if (passou) const _Selo('JÁ PASSOU', Color(0xFFEEEEEE), Colors.black54),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Selo extends StatelessWidget {
  const _Selo(this.texto, this.fundo, this.cor);
  final String texto;
  final Color fundo, cor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(20)),
    child: Text(
      texto,
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cor),
    ),
  );
}

// ---------- Checklist do fim do mês ----------

class ChecklistMesView extends StatefulWidget {
  const ChecklistMesView({super.key, required this.hoje, this.agenda = agendaFiscalDef});
  final String hoje;
  final Agenda agenda;

  @override
  State<ChecklistMesView> createState() => _ChecklistMesViewState();
}

class _ChecklistMesViewState extends State<ChecklistMesView> {
  late int ano, mes;
  Agenda get ag => widget.agenda;

  @override
  void initState() {
    super.initState();
    final p = checklistPendente(widget.hoje, agenda: ag);
    final d = DateTime.parse(widget.hoje);
    ano = p?.$1 ?? d.year;
    mes = p?.$2 ?? d.month;
  }

  @override
  Widget build(BuildContext context) {
    final feitosMao = checklistFeitos(ano, agenda: ag), ignorados = checklistIgnorados(ano, agenda: ag);
    final por = checklistPor(ano, agenda: ag);
    final autoMes = checklistAutomatico(ano, mes, agenda: ag);
    final feitos = {...feitosMao, for (final id in autoMes) chaveChecklist(mes, id)};
    final itens = ag.checklist.where((i) => !ignorados.contains(i.id)).toList();
    final prazosAno = ag.prazos(ano);
    final prazosDoMes = prazosAno.where((p) => p.mes == mes).toList();
    final hojeD = DateTime.parse(widget.hoje);
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
          child: Row(
            children: [
              IconButton(onPressed: () => setState(() => ano--), icon: const Icon(Icons.chevron_left)),
              Text('$ano', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              IconButton(onPressed: () => setState(() => ano++), icon: const Icon(Icons.chevron_right)),
              const Spacer(),
              const Text('Todo fim de mês', style: TextStyle(color: Colors.black54)),
            ],
          ),
        ),
        // Os 12 meses com o andamento de cada um.
        SizedBox(
          height: 74,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            children: [
              for (var m = 1; m <= 12; m++)
                Builder(
                  builder: (context) {
                    final autoM = m == mes ? autoMes : checklistAutomatico(ano, m, agenda: ag);
                    final feitosMes = itens
                        .where((i) => feitosMao.contains(chaveChecklist(m, i.id)) || autoM.contains(i.id))
                        .length;
                    final completo = itens.isNotEmpty && feitosMes == itens.length;
                    final futuro = DateTime(ano, m).isAfter(DateTime(hojeD.year, hojeD.month));
                    final sel = m == mes;
                    final temPrazo = mesComPrazoOficial(prazosAno, m);
                    return GestureDetector(
                      onTap: () => setState(() => mes = m),
                      child: Container(
                        width: 58,
                        margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
                        decoration: BoxDecoration(
                          color: sel ? Cores.olivaEscuro : (completo ? const Color(0xFFE3F3E6) : Colors.white),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: temPrazo && !sel ? Cores.laranja : Colors.black12,
                            width: temPrazo ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              siglasMes[m - 1],
                              style: TextStyle(fontWeight: FontWeight.w900, color: sel ? Colors.white : Cores.tinta),
                            ),
                            completo
                                ? Icon(Icons.check_circle, size: 18, color: sel ? Cores.laranja : Cores.sucesso)
                                : Text(
                                    futuro ? '–' : '$feitosMes/${itens.length}',
                                    style: TextStyle(fontSize: 13, color: sel ? Colors.white70 : Colors.black54),
                                  ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Text('Borda amarela: mês com prazo oficial.', style: TextStyle(fontSize: 13, color: Colors.black54)),
        ),
        Card(
          margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: Column(
            children: [
              ListTile(
                title: Text(
                  'Fechamento de ${nomesMes[mes - 1]} de $ano',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                ),
                subtitle: Text(
                  '${itens.where((i) => feitos.contains(chaveChecklist(mes, i.id))).length} de ${itens.length} feitos',
                ),
                trailing: TextButton(
                  onPressed: !Db.podeGravar('config')
                      ? null
                      : () async {
                          final todos = itens.every((i) => feitos.contains(chaveChecklist(mes, i.id)));
                          await marcarVariosChecklist(ano, mes, [for (final i in itens) i.id], !todos, agenda: ag);
                          if (mounted) setState(() {});
                        },
                  child: Text(
                    itens.every((i) => feitos.contains(chaveChecklist(mes, i.id))) ? 'DESMARCAR' : 'MARCAR TUDO',
                  ),
                ),
              ),
              for (final i in ag.checklist)
                if (ignorados.contains(i.id))
                  ListTile(
                    dense: true,
                    title: Text(
                      i.titulo,
                      style: const TextStyle(color: Colors.black38, decoration: TextDecoration.lineThrough),
                    ),
                    subtitle: const Text('Não se aplica a esta fazenda'),
                    trailing: TextButton(
                      onPressed: () async {
                        await ignorarItemChecklist(ano, i.id, false, agenda: ag);
                        if (mounted) setState(() {});
                      },
                      child: const Text('VOLTAR'),
                    ),
                  )
                else
                  CheckboxListTile(
                    value: feitos.contains(chaveChecklist(mes, i.id)),
                    onChanged: !Db.podeGravar('config')
                        ? null
                        : (v) async {
                            await marcarChecklist(ano, mes, i.id, v == true, agenda: ag);
                            if (mounted) setState(() {});
                          },
                    title: Text(i.titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text([
                          '${i.detalhe}${i.quem.isEmpty ? '' : ' (só para ${i.quem})'}',
                          if (por[chaveChecklist(mes, i.id)] != null)
                            'Marcado por ${por[chaveChecklist(mes, i.id)]!.split(' · ').first} em '
                                '${br(por[chaveChecklist(mes, i.id)]!.split(' · ').last)}'
                          else if (autoMes.contains(i.id))
                            'Feito pelos lançamentos do mês',
                        ].join('\n')),
                        if (i.quem.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: Cores.azul,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 40),
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                              ),
                              onPressed: () async {
                                await ignorarItemChecklist(ano, i.id, true, agenda: ag);
                                if (mounted) setState(() {});
                              },
                              child: const Text('NÃO SE APLICA'),
                            ),
                          ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        if (ag.id == 'fiscal')
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: OutlinedButton.icon(
              onPressed: () => imprimirFechamento(context, ano, mes),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text('PDF DO FECHAMENTO DE ${nomesMes[mes - 1].toUpperCase()} PARA O CONTADOR'),
            ),
          ),
        if (prazosDoMes.isNotEmpty)
          Card(
            color: const Color(0xFFFFF8D6),
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Prazos de ${nomesMes[mes - 1]}',
                    style: const TextStyle(fontWeight: FontWeight.w900, color: Cores.azul),
                  ),
                  const SizedBox(height: 4),
                  for (final p in prazosDoMes)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${br(p.data).substring(0, 5)} · ${p.titulo}${p.fonte == Fonte.estimada ? ' (estimada)' : ''}'
                        '${p.fonte == Fonte.recomendada ? ' (boa prática)' : ''}',
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
