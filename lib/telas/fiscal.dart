import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/agenda_sanitaria.dart' show agendaSanitariaDef;
import '../dados/fiscal.dart';
import '../dados/negocio.dart' show funruralPfNovo, funruralPfNovoDesde;
import '../dados/pnib.dart' show SituacaoPnib, situacaoPnib, orgaoDefesa;
import '../dados/reforma_tributaria.dart' show limiteProdutorRural;
import '../dados/sanidade_oficial.dart' show SituacaoBrucelose, situacaoBrucelose, datasDeclaracao;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart';
import 'calendario_fiscal.dart' show CalendarioAnoView, ChecklistMesView;
import 'agendas_extras.dart';
import 'calendario_sanitario.dart' show CalendarioSanitarioPage;
import 'imposto_renda.dart' show ImpostoRendaPage;
import 'pnib.dart' show PnibPage;
import 'reforma_tributaria.dart' show ReformaTributariaPage;
import 'sanidade_oficial.dart' show SanidadeOficialPage;

/// Agenda Fiscal: agenda de prazos, calendário do ano, checklist do mês e impostos.
class FiscalPage extends StatelessWidget {
  const FiscalPage({super.key, this.aba = 0});

  /// Aba que abre primeiro (0 Próximos prazos, 1 Calendário, 2 Checklist, 3 Impostos).
  final int aba;

  @override
  Widget build(BuildContext context) => _PaginaAbas(
        titulo: 'Agenda Fiscal',
        aba: aba,
        abas: const ['Próximos prazos', 'Calendário do ano', 'Checklist do mês', 'Impostos'],
        telas: (context, d) => [
          _Agenda(d, tema: TemaNorma.impostos),
          CalendarioAnoView(hoje: d.hoje),
          ChecklistMesView(hoje: d.hoje),
          _Impostos(d),
        ],
      );
}

/// Agenda Sanitária: o que a lei manda e as boas práticas de manejo, mês a mês,
/// o checklist do mês e a situação da fazenda (PNIB, brucelose, atualização).
class AgendaSanitariaPage extends StatelessWidget {
  const AgendaSanitariaPage({super.key, this.aba = 0});

  /// Aba que abre primeiro (0 Próximos, 1 Calendário, 2 Checklist, 3 Situação).
  final int aba;

  @override
  Widget build(BuildContext context) => _PaginaAbas(
        titulo: 'Agenda Sanitária',
        aba: aba,
        abas: const ['Próximos manejos', 'Calendário do ano', 'Checklist do mês', 'Situação da fazenda'],
        telas: (context, d) => [
          _Agenda(d, tema: TemaNorma.sanitario),
          CalendarioAnoView(hoje: d.hoje, agenda: agendaSanitariaDef),
          ChecklistMesView(hoje: d.hoje, agenda: agendaSanitariaDef),
          _Sanitario(d),
        ],
      );
}

/// Normas e Regulamentações: o arquivo das normas em vigor, fiscais e sanitárias (com o link de cada uma).
class NormasPage extends StatelessWidget {
  const NormasPage({super.key});

  @override
  Widget build(BuildContext context) => _PaginaAbas(
        titulo: 'Normas e Regulamentações',
        abas: const ['Normas em vigor'],
        baixarNormas: true,
        telas: (context, d) => [
          _Normas(onBaixar: () => _baixarNormas(context)),
        ],
      );
}

void _baixarNormas(BuildContext context) {
  if (!baixarArquivo('normas_vigentes_${hojeIso()}.html', arquivoNormasHtml(), tipo: 'text/html')) {
    avisar(context, 'O download só funciona no navegador.');
  }
}

class _PaginaAbas extends StatelessWidget {
  const _PaginaAbas({required this.titulo, required this.abas, required this.telas, this.aba = 0, this.baixarNormas = false});
  final String titulo;
  final List<String> abas;
  final List<Widget> Function(BuildContext, _Dados) telas;
  final int aba;
  final bool baixarNormas;

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: titulo,
      acoes: [
        if (baixarNormas)
          IconButton(
            tooltip: 'Baixar o arquivo das normas',
            icon: const Icon(Icons.download_outlined),
            onPressed: () => _baixarNormas(context),
          ),
      ],
      corpo: DefaultTabController(
        length: abas.length,
        initialIndex: aba.clamp(0, abas.length - 1),
        child: Column(children: [
          Material(
            color: Colors.white,
            child: TabBar(isScrollable: true, tabs: [for (final a in abas) Tab(text: a)]),
          ),
          Expanded(
            child: AoMudar<_Dados>(
              carregar: () async {
                final hoje = hojeIso();
                // O financeiro só é lido por quem vê a Agenda Fiscal (peão e veterinário não).
                final fiscal =
                    podeVer(secFiscal) ? situacaoFiscal(hoje: hoje) : SituacaoFiscal(0, 0, int.parse(hoje.substring(0, 4)), 0);
                return _Dados(hoje, agendaFiscal(hoje: hoje, recomendadas: true), fiscal, situacaoPnib(hoje: hoje),
                    situacaoBrucelose(hoje));
              },
              builder: (context, d) => TabBarView(children: telas(context, d)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Dados {
  _Dados(this.hoje, this.agenda, this.fiscal, this.pnib, this.brucelose);
  final String hoje;
  final List<PrazoFiscal> agenda;
  final SituacaoFiscal fiscal;
  final SituacaoPnib pnib;
  final SituacaoBrucelose brucelose;
}

String _pct(double v) => numeroBr(v, casas: 2);

IconData _icone(TemaNorma t) => t == TemaNorma.impostos ? Icons.receipt_long_outlined : Icons.health_and_safety_outlined;

class _Cartao extends StatelessWidget {
  const _Cartao({required this.titulo, required this.texto, this.icone, this.cor, this.acao});
  final String titulo, texto;
  final IconData? icone;
  final Color? cor;
  final Widget? acao;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (icone != null) ...[Icon(icone, color: cor ?? Cores.oliva), const SizedBox(width: 8)],
              Expanded(child: Text(titulo, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cor))),
            ]),
            const SizedBox(height: 6),
            Text(texto, style: const TextStyle(fontSize: 14.5, height: 1.35)),
            if (acao != null) Align(alignment: Alignment.centerRight, child: acao),
          ]),
        ),
      );
}

Widget _abrir(BuildContext context, String texto, Widget pagina) =>
    TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => pagina)), child: Text(texto));

Widget _barra(double pct) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: LinearProgressIndicator(
        value: pct.clamp(0, 1).toDouble(),
        minHeight: 10,
        color: pct >= 1 ? Cores.alerta : (pct >= 0.8 ? Colors.orange : Cores.oliva),
        backgroundColor: Colors.black12,
      ),
    );

// ---------- Agenda ----------

class _Agenda extends StatelessWidget {
  const _Agenda(this.d, {required this.tema});
  final _Dados d;
  final TemaNorma tema;

  @override
  Widget build(BuildContext context) {
    final lista = d.agenda.where((p) => p.tema == tema).toList();
    if (lista.isEmpty) return const Vazio('Nenhum prazo nos próximos meses.', icone: Icons.event_available);
    final fiscal = tema == TemaNorma.impostos;
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(
            fiscal
                ? 'Prazos fiscais dos próximos 14 meses. "Estimada": a norma do ano ainda não saiu.'
                : 'Obrigações sanitárias e boas práticas de manejo dos próximos 14 meses. "Boa prática" não é lei: '
                    'ajuste com o seu veterinário.',
            style: const TextStyle(color: Colors.black54)),
      ),
      if (fiscal) DocumentosAgendaCard(hoje: d.hoje),
      if (!fiscal) ...[DatasEstadoCard(hoje: d.hoje), EstoqueManejoCard(hoje: d.hoje)],
      if (!fiscal)
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: _abrir(context, 'CALENDÁRIO PRONTO NA FILA DO DIA', const CalendarioSanitarioPage()),
          ),
        ),
      for (final p in lista) ...[
        ListTile(
          leading: CircleAvatar(
            backgroundColor:
                fiscal ? const Color(0xFFE3E9F7) : (p.recomendada ? const Color(0xFFE0F2F1) : const Color(0xFFE8F5E9)),
            child: Icon(p.recomendada ? Icons.tips_and_updates_outlined : _icone(p.tema),
                color: fiscal ? Cores.azul : (p.recomendada ? const Color(0xFF00695C) : Cores.oliva), size: 20),
          ),
          title: Text(p.titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${br(p.data)}${p.estimada ? ' (estimada)' : ''}${p.recomendada ? ' · boa prática' : ''}'
              ' · faltam ${diasEntre(d.hoje, p.data)} dia(s)\n${p.detalhe}'),
          isThreeLine: true,
        ),
        if (!fiscal) AcoesPrazoSanitario(titulo: p.titulo, data: p.data, hoje: d.hoje),
      ],
    ]);
  }
}

// ---------- Impostos ----------

class _Impostos extends StatelessWidget {
  const _Impostos(this.d);
  final _Dados d;

  @override
  Widget build(BuildContext context) {
    final f = d.fiscal;
    final usado = f.funruralUsado;
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      const FerramentasFiscais(),
      _Cartao(
        icone: Icons.percent,
        titulo: 'Funrural: ${_pct(funruralPfVigente(hoje: d.hoje))}% desde ${br(funruralVigenteDesde(hoje: d.hoje))}',
        cor: funruralDesatualizado(hoje: d.hoje) || funruralVaiSubir(hoje: d.hoje) ? Cores.alerta : null,
        texto: funruralDesatualizado(hoje: d.hoje)
            ? 'Suas vendas ainda descontam ${_pct(usado)}%. O Funrural da pessoa física agora é ${_pct(funruralPfVigente(hoje: d.hoje))}%. '
                'Confira com o contador e atualize as próximas vendas.'
            : 'As vendas descontam ${_pct(usado)}% (pessoa física: previdência + RAT + 0,2% Senar).'
                '${d.hoje.compareTo(funruralPfNovoDesde) < 0 ? ' Em ${br(funruralPfNovoDesde)} sobe para ${_pct(funruralPfNovo)}% (LC nº 239/2026; pessoa jurídica: 2,41%).' : ' Pessoa jurídica: 2,41%.'}',
        acao: funruralDesatualizado(hoje: d.hoje)
            ? FilledButton(
                onPressed: () async {
                  await atualizarFunrural(hoje: d.hoje);
                  if (context.mounted) avisar(context, 'Funrural das próximas vendas: ${_pct(funruralPfVigente(hoje: d.hoje))}%.');
                },
                child: Text('USAR ${_pct(funruralPfVigente(hoje: d.hoje))}%'),
              )
            : null,
      ),
      _Cartao(
        icone: Icons.account_balance_outlined,
        titulo: f.contribuinteIbsCbs ? 'IBS e CBS: passou do limite' : 'IBS e CBS: não contribuinte',
        cor: f.contribuinteIbsCbs ? Cores.alerta : null,
        texto: 'Faturamento dos últimos 12 meses: ${moeda(f.faturamento12m)} de ${moeda(limiteProdutorRural)} '
            '(${(f.pctLimiteIbs * 100).round()}%). Abaixo do limite o produtor não é contribuinte, mas pode optar. '
            'CBS começa em 01/01/2027; IBS a 0,1% em 2027–2028. Sem opção pelo regime regular, o CNPJ fica dispensado até 31/12/2028.',
        acao: _abrir(context, 'REFORMA TRIBUTÁRIA', const ReformaTributariaPage()),
      ),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 26), child: _barra(f.pctLimiteIbs)),
      _Cartao(
        icone: Icons.menu_book_outlined,
        titulo: f.obrigadoLcdpr ? 'LCDPR obrigatório em ${f.ano}' : 'LCDPR: abaixo do limite em ${f.ano}',
        cor: f.obrigadoLcdpr ? Cores.alerta : null,
        texto: 'Receita lançada em ${f.ano}: ${moeda(f.receitaAno)} de ${moeda(limiteLcdpr)} '
            '(${(f.pctLimiteLcdpr * 100).round()}%). Acima disso, o Livro Caixa Digital vai junto com o Imposto de Renda, assinado com certificado digital.',
        acao: _abrir(context, 'IMPOSTO DE RENDA RURAL', const ImpostoRendaPage()),
      ),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 26), child: _barra(f.pctLimiteLcdpr)),
      const _Cartao(
        icone: Icons.description_outlined,
        titulo: 'Nota fiscal eletrônica',
        texto: 'Desde 05/01/2026 todo produtor emite NF-e (ou NFC-e) no emissor do seu estado; o talão de papel acabou. '
            'Venda para outro estado sempre com NF-e. Lance o número da nota no Eito para ter crédito de IBS/CBS nas compras.',
      ),
      const _Cartao(
        icone: Icons.landscape_outlined,
        titulo: 'ITR',
        texto: 'Declaração todo ano entre agosto e setembro (em 2026: 10/08 a 30/09), com o recibo do CAR. '
            'Atraso: multa de 1% ao mês sobre o imposto, mínimo R\$ 50.',
      ),
      const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Números do financeiro de todas as propriedades. Confira sempre com o seu contador.',
            style: TextStyle(fontSize: 13, color: Colors.black54)),
      ),
    ]);
  }
}

// ---------- Sanitário ----------

class _Sanitario extends StatelessWidget {
  const _Sanitario(this.d);
  final _Dados d;

  @override
  Widget build(BuildContext context) {
    final p = d.pnib, b = d.brucelose;
    final proxDecl = datasDeclaracao().where((x) => x.compareTo(d.hoje) >= 0).toList();
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      _Cartao(
        icone: Icons.verified_outlined,
        titulo: 'PNIB · etapa ${p.etapa.numero > 4 ? 'final' : p.etapa.numero} (${p.etapa.titulo})',
        cor: p.obrigatorios.isEmpty ? null : Cores.alerta,
        texto: '${p.identificados} de ${p.ativos} animais com número oficial (${(p.percentual * 100).round()}%).'
            '${p.obrigatorios.isNotEmpty ? ' ${p.obrigatorios.length} já são obrigados e estão sem número.' : ''}'
            '${p.femeasVacinadasSemNumero > 0 && p.etapa.numero == 2 ? ' ${p.femeasVacinadasSemNumero} fêmea(s) vacinada(s) contra brucelose precisarão de número a partir de 01/01/2027.' : ''}',
        acao: _abrir(context, 'IDENTIFICAÇÃO (PNIB)', const PnibPage()),
      ),
      _Cartao(
        icone: Icons.vaccines_outlined,
        titulo: 'Brucelose · ${b.semestre.nome}',
        cor: b.pendentes.isEmpty ? null : Cores.alerta,
        texto: '${b.pendentes.length} bezerra(s) de 3 a 8 meses para vacinar até ${br(b.semestre.fimVacinacao)} · '
            '${b.vacinadas.length} vacinada(s) no semestre${b.comprovado ? ' (comprovado)' : ', comprovar até ${br(b.semestre.prazoComprovacao)}'}.',
        acao: _abrir(context, 'SANIDADE OBRIGATÓRIA', const SanidadeOficialPage()),
      ),
      _Cartao(
        icone: Icons.assignment_outlined,
        titulo: 'Atualização do rebanho e GTA',
        texto: 'Com o Brasil livre de aftosa sem vacinação, a atualização do rebanho no ${orgaoDefesa()} é obrigatória; '
            'sem ela (ou sem comprovar a brucelose) a GTA pode ser negada. '
            '${proxDecl.isEmpty ? 'Cadastre as datas do seu estado em Vacinação obrigatória.' : 'Próxima: ${br(proxDecl.first)}.'}',
      ),
    ]);
  }
}

// ---------- Normas ----------

class _Normas extends StatefulWidget {
  const _Normas({required this.onBaixar});
  final VoidCallback onBaixar;

  @override
  State<_Normas> createState() => _NormasState();
}

class _NormasState extends State<_Normas> {
  TemaNorma? tema;

  @override
  Widget build(BuildContext context) {
    final lista = normasVigentes.where((n) => tema == null || n.tema == tema).toList();
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Wrap(spacing: 8, children: [
          ChoiceChip(label: const Text('Todas'), selected: tema == null, onSelected: (_) => setState(() => tema = null)),
          ChoiceChip(label: const Text('Impostos'), selected: tema == TemaNorma.impostos, onSelected: (_) => setState(() => tema = TemaNorma.impostos)),
          ChoiceChip(label: const Text('Sanitário'), selected: tema == TemaNorma.sanitario, onSelected: (_) => setState(() => tema = TemaNorma.sanitario)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
        child: Row(children: [
          Expanded(
            child: Text('${normasVigentes.length} normas em vigor, conferidas em ${br(normasConferidasEm)}.',
                style: const TextStyle(color: Colors.black54)),
          ),
          TextButton.icon(onPressed: widget.onBaixar, icon: const Icon(Icons.download_outlined), label: const Text('ARQUIVO')),
        ]),
      ),
      for (final n in lista)
        ExpansionTile(
          leading: Icon(_icone(n.tema), color: n.tema == TemaNorma.impostos ? Cores.azul : Cores.oliva),
          title: Text(n.assunto, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(n.numero),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(n.resumo, style: const TextStyle(fontSize: 14.5, height: 1.35)),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: Text(n.orgao, style: const TextStyle(color: Colors.black54))),
              TextButton.icon(
                onPressed: () => launchUrl(Uri.parse(n.url), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('VER A NORMA'),
              ),
            ]),
          ],
        ),
    ]);
  }
}
