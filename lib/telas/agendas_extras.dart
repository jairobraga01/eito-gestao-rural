// Telas das melhorias das Agendas: simulador do ITR, Funrural na venda ou na
// folha, pasta do Imposto de Renda, cartões de documentos, datas do estado e
// estoque antes do manejo, post pronto por prazo e atestado da brucelose.
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/agendas_extras.dart';
import '../dados/calendario_fiscal.dart';
import '../dados/cotacao_compra.dart' show tipoMedicamentos;
import '../dados/db.dart';
import '../dados/documentos_fazenda.dart' show guardarDocumento;
import '../dados/gestao.dart' show ligarCalendario;
import '../dados/patrimonio.dart' show areaPropriedade;
import '../dados/sanidade_oficial.dart' show Semestre, marcarComprovado, salvarConfigSanidadeOficial, configSanidadeOficial;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';
import 'cotacao_compra.dart' show NovaCotacaoPage;
import 'imposto_renda.dart' show ImpostoRendaPage;
import 'reforma_2027.dart' show Reforma2027Page, editarDecisao;

String _num(double v, [int casas = 0]) => v.toStringAsFixed(casas).replaceAll('.', ',');

Widget _campo(TextEditingController c, String rotulo, {String? ajuda, VoidCallback? mudou}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: rotulo, helperText: ajuda, border: const OutlineInputBorder()),
        onChanged: (_) => mudou?.call(),
      ),
    );

Widget _linha(String a, String b, {bool forte = false, Color? cor}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(a)),
        Text(b, style: TextStyle(fontWeight: forte ? FontWeight.w900 : FontWeight.w600, color: cor, fontSize: forte ? 17 : 14.5)),
      ]),
    );

// ---------- 1. Simulador do ITR ----------

class SimuladorItrPage extends StatefulWidget {
  const SimuladorItrPage({super.key});

  @override
  State<SimuladorItrPage> createState() => _SimuladorItrPageState();
}

class _SimuladorItrPageState extends State<SimuladorItrPage> {
  late final total = TextEditingController(), preservada = TextEditingController(), pastagem = TextEditingController(),
      ua = TextEditingController(), lotacao = TextEditingController(text: '0,25'), vtn = TextEditingController();

  @override
  void initState() {
    super.initState();
    final p = Db.prop.value ?? const {};
    double n(Object? v) => v is num ? v.toDouble() : 0;
    final area = areaPropriedade(p);
    if (area > 0) total.text = _num(area, 2);
    if (n(p['area_app']) > 0) preservada.text = _num(n(p['area_app']), 2);
    if (n(p['area_pastagem']) > 0) pastagem.text = _num(n(p['area_pastagem']), 2);
    ua.text = _num(uaDaFazenda());
  }

  double _v(TextEditingController c) => lerNumero(c.text) ?? 0;

  @override
  Widget build(BuildContext context) {
    final pronto = _v(total) > 0 && _v(vtn) > 0;
    final s = pronto
        ? simularItr(
            areaTotal: _v(total),
            preservada: _v(preservada),
            pastagem: _v(pastagem),
            cabecasUa: _v(ua),
            lotacaoMinima: _v(lotacao),
            vtnHa: _v(vtn),
          )
        : null;
    void m() => setState(() {});
    return Scaffold(
      appBar: AppBar(title: const Text('Simulador do ITR')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Quanto mais a área é usada (grau de utilização, GU), menor a alíquota. Os números vêm do cadastro '
              'da fazenda e do rebanho; ajuste e confira com o contador antes de entregar a declaração.'),
        ),
        _campo(total, 'Área total (ha)', mudou: m),
        _campo(preservada, 'APP, reserva legal e outras áreas não tributáveis (ha)', mudou: m),
        _campo(pastagem, 'Pastagem (ha)', mudou: m),
        _campo(ua, 'Rebanho médio do ano (UA)', ajuda: 'Do app: vaca/boi = 1, garrote = 0,75, bezerro = 0,4', mudou: m),
        _campo(lotacao, 'Lotação mínima da região (UA/ha)',
            ajuda: 'Índice de rendimento mínimo da Receita para o seu município (veja no programa do ITR)', mudou: m),
        _campo(vtn, 'Valor da terra nua por hectare (R\$)', ajuda: 'VTN da prefeitura ou o seu levantamento', mudou: m),
        if (s != null)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _linha('Área tributável', '${_num(s.areaTributavel, 1)} ha'),
                _linha('Área utilizada pelo gado', '${_num(s.areaUtilizada, 1)} ha'),
                _linha('Grau de utilização (GU)', '${_num(s.gu, 1)}%', cor: s.gu > 80 ? Cores.sucesso : Cores.alerta),
                _linha('Alíquota', '${pctBr(s.aliquota)}%'),
                _linha('Valor da terra nua tributável', reais(s.vtnTributavel)),
                const Divider(),
                _linha('ITR estimado', reais(s.imposto), forte: true),
                if (s.gu <= 80 && s.uaPara80 > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Com ${_num(s.uaPara80)} UA na média do ano o GU passa de 80% e o imposto cai para '
                      '${reais(s.impostoCom80)}.',
                      style: const TextStyle(color: Cores.sucesso, fontWeight: FontWeight.w700),
                    ),
                  ),
              ]),
            ),
          ),
      ]),
    );
  }
}

// ---------- 2. Funrural: venda ou folha ----------

class FunruralFolhaPage extends StatefulWidget {
  const FunruralFolhaPage({super.key});

  @override
  State<FunruralFolhaPage> createState() => _FunruralFolhaPageState();
}

class _FunruralFolhaPageState extends State<FunruralFolhaPage> {
  final receita = TextEditingController(), folha = TextEditingController(), rat = TextEditingController(text: '3');

  @override
  void initState() {
    super.initState();
    final (r, f) = receitaEFolha12Meses(hojeIso());
    if (r > 0) receita.text = _num(r, 2);
    if (f > 0) folha.text = _num(f, 2);
  }

  @override
  Widget build(BuildContext context) {
    final r = lerNumero(receita.text) ?? 0, f = lerNumero(folha.text) ?? 0;
    final c = compararFunrural(r, f, ratPct: lerNumero(rat.text) ?? 3);
    void m() => setState(() {});
    return Scaffold(
      appBar: AppBar(title: const Text('Funrural: venda ou folha?')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('O produtor pessoa física escolhe uma vez por ano, em janeiro, se recolhe a previdência sobre a '
              'venda da produção ou sobre a folha dos empregados. Os valores dos últimos 12 meses vêm das vendas e dos '
              'pagamentos lançados no Eito.'),
        ),
        _campo(receita, 'Receita bruta das vendas no ano (R\$)', mudou: m),
        _campo(folha, 'Folha de salários no ano (R\$)', mudou: m),
        _campo(rat, 'RAT (%)', ajuda: 'Risco de acidente do trabalho: 1, 2 ou 3%', mudou: m),
        if (r > 0)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _linha('Sobre a venda', reais(c.naVenda), forte: !c.folhaCompensa),
                _linha('Sobre a folha (20% + RAT, mais 0,2% Senar na venda)', reais(c.naFolha), forte: c.folhaCompensa),
                const Divider(),
                Text(
                  c.diferenca < 1
                      ? 'Dá praticamente o mesmo.'
                      : (c.folhaCompensa
                          ? 'Pela folha você economiza ${reais(c.diferenca)} por ano.'
                          : 'Pela venda você economiza ${reais(c.diferenca)} por ano.'),
                  style: const TextStyle(fontWeight: FontWeight.w900, color: Cores.sucesso, fontSize: 16),
                ),
                const SizedBox(height: 6),
                const Text('A opção vale para o ano todo. Confirme com o contador antes de janeiro.',
                    style: TextStyle(color: Colors.black54)),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => editarDecisao(context,
                      tema: 'Funrural: venda ou folha',
                      decisao: c.folhaCompensa ? 'Recolher pela folha' : 'Recolher pela venda',
                      motivo: 'Venda: ${reais(c.naVenda)} · folha: ${reais(c.naFolha)} por ano.'),
                  icon: const Icon(Icons.gavel),
                  label: const Text('REGISTRAR A DECISÃO'),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

// ---------- 5. Pasta do Imposto de Renda ----------

class PastaIrPage extends StatefulWidget {
  const PastaIrPage({super.key});

  @override
  State<PastaIrPage> createState() => _PastaIrPageState();
}

class _PastaIrPageState extends State<PastaIrPage> {
  late int ano;

  @override
  void initState() {
    super.initState();
    final h = DateTime.parse(hojeIso());
    ano = h.month <= 6 ? h.year - 1 : h.year;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pasta do Imposto de Renda')),
      body: AoMudar<(Set<String>, Map<String, String>)>(
        carregar: () async => (pastaIrFeitos(ano), pastaIrPeloApp(ano)),
        builder: (context, d) {
          final (feitos, app) = d;
          final pode = Db.podeGravar('config');
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(children: [
                IconButton(onPressed: () => setState(() => ano--), icon: const Icon(Icons.chevron_left)),
                Text('Ano-calendário $ano', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                IconButton(onPressed: () => setState(() => ano++), icon: const Icon(Icons.chevron_right)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('${feitos.length} de ${pastaIr.length} documentos juntos para a declaração de ${ano + 1}.'),
            ),
            for (final i in pastaIr)
              CheckboxListTile(
                value: feitos.contains(i.id),
                onChanged: pode ? (v) => marcarPastaIr(ano, i.id, v == true) : null,
                title: Text(i.titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text([i.detalhe, if (app[i.id] != null) 'No Eito: ${app[i.id]}'].join('\n')),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ImpostoRendaPage())),
                icon: const Icon(Icons.description_outlined),
                label: const Text('ABRIR O RESUMO DA ATIVIDADE RURAL'),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// Botões das ferramentas da Agenda Fiscal (aba Impostos).
class FerramentasFiscais extends StatelessWidget {
  const FerramentasFiscais({super.key});

  @override
  Widget build(BuildContext context) {
    Widget b(String t, IconData i, Widget p) => OutlinedButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => p)),
          icon: Icon(i),
          label: Text(t),
        );
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Simular e organizar', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Cores.azul)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            b('SIMULAR O ITR', Icons.landscape_outlined, const SimuladorItrPage()),
            b('FUNRURAL: VENDA OU FOLHA?', Icons.compare_arrows, const FunruralFolhaPage()),
            b('PASTA DO IMPOSTO DE RENDA', Icons.folder_open, const PastaIrPage()),
            b('REFORMA 2027: SIMULAR E DECIDIR', Icons.calculate_outlined, const Reforma2027Page()),
          ]),
        ]),
      ),
    );
  }
}

// ---------- 6. Documentos da fazenda ----------

class DocumentosAgendaCard extends StatelessWidget {
  const DocumentosAgendaCard({super.key, required this.hoje});
  final String hoje;

  @override
  Widget build(BuildContext context) {
    if (Db.pid < 0) return const SizedBox.shrink();
    return FutureBuilder<List<SituacaoDocumento>>(
      future: situacaoDocumentos(hoje),
      builder: (context, s) {
        final l = s.data;
        if (l == null) return const SizedBox.shrink();
        return Card(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Documentos da fazenda',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Cores.azul)),
              for (final d in l)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(
                      d.ok ? Icons.check_circle : (d.atrasado ? Icons.error : Icons.schedule),
                      size: 18,
                      color: d.ok ? Cores.sucesso : (d.atrasado ? Cores.alerta : Colors.orange),
                    ),
                    const SizedBox(width: 6),
                    Expanded(child: Text('${d.nome}: ${d.texto}')),
                  ]),
                ),
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Anexe em Propriedades › Documentos da fazenda.',
                    style: TextStyle(fontSize: 13.5, color: Colors.black54)),
              ),
            ]),
          ),
        );
      },
    );
  }
}

// ---------- 7. Datas do estado ----------

class DatasEstadoCard extends StatelessWidget {
  const DatasEstadoCard({super.key, required this.hoje});
  final String hoje;

  @override
  Widget build(BuildContext context) {
    final uf = ufDaFazenda();
    if (!podeSugerirDatasDoEstado(hoje) || !Db.podeGravar('config')) return const SizedBox.shrink();
    final datas = datasDoEstado(hoje, uf);
    return Card(
      color: const Color(0xFFE0F2F1),
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Atualização do rebanho em $uf', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Prazos da ${orgaoPorUf[uf]}: ${datas.map(br).join(', ')}. Confira no site do órgão, que pode prorrogar.'),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () async {
                await salvarConfigSanidadeOficial({'declaracao': datas});
                if (context.mounted) avisar(context, 'Datas de $uf postas na agenda.');
              },
              child: const Text('USAR ESTAS DATAS'),
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------- 13. Estoque antes do manejo ----------

class EstoqueManejoCard extends StatelessWidget {
  const EstoqueManejoCard({super.key, required this.hoje});
  final String hoje;

  @override
  Widget build(BuildContext context) {
    final faltas = estoqueParaManejos(hoje);
    if (faltas.isEmpty) return const SizedBox.shrink();
    final ids = {for (final f in faltas) ...f.insumos};
    return Card(
      color: const Color(0xFFFFF3E0),
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.inventory_2_outlined, color: Cores.alerta),
            SizedBox(width: 8),
            Expanded(
              child: Text('Falta remédio para os próximos manejos',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Cores.alerta)),
            ),
          ]),
          for (final f in faltas) Padding(padding: const EdgeInsets.only(top: 6), child: Text('• ${textoFalta(f)}')),
          if (Db.podeGravar('cotacoes') || Db.ehDono)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => NovaCotacaoPage(tipo: tipoMedicamentos, itensIniciais: ids)),
                ),
                child: const Text('PEDIR COTAÇÃO'),
              ),
            ),
        ]),
      ),
    );
  }
}

// ---------- 12 e 14. Ações de cada prazo sanitário ----------

/// Botões embaixo do prazo: pôr na fila do dia e anexar o atestado da brucelose.
class AcoesPrazoSanitario extends StatelessWidget {
  const AcoesPrazoSanitario({super.key, required this.titulo, required this.data, required this.hoje});
  final String titulo, data, hoje;

  @override
  Widget build(BuildContext context) {
    final item = itemFilaDoPrazo(titulo);
    final atestado = titulo.startsWith('Comprovar a vacinação da brucelose');
    if (item == null && !atestado) return const SizedBox.shrink();
    final pode = Db.podeGravar('config');
    final out = <Widget>[];
    if (item != null) {
      final (ligado, n) = filaDoPrazo(item, hoje);
      out.add(ligado
          ? Text(n > 0 ? 'Na Fila do dia: $n animal(is) hoje' : 'Na Fila do dia: ninguém pendente hoje',
              style: const TextStyle(color: Cores.sucesso, fontWeight: FontWeight.w700))
          : TextButton.icon(
              onPressed: pode ? () => ligarCalendario(item, true) : null,
              icon: const Icon(Icons.playlist_add),
              label: const Text('PÔR NA FILA DO DIA'),
            ));
    }
    if (atestado) {
      // Prazo de julho comprova o 1º semestre; o de janeiro, o 2º do ano anterior.
      final d = DateTime.parse(data);
      final sem = d.month >= 7 ? Semestre(d.year, 1) : Semestre(d.year - 1, 2);
      final feito = configSanidadeOficial()['comprovado_${sem.chave}'] == true;
      out.add(feito
          ? Text('Comprovado (${sem.nome})', style: const TextStyle(color: Cores.sucesso, fontWeight: FontWeight.w700))
          : TextButton.icon(
              onPressed: pode ? () => _anexar(context, sem) : null,
              icon: const Icon(Icons.attach_file),
              label: const Text('ANEXAR ATESTADO'),
            ));
    }
    return Padding(
      padding: const EdgeInsets.only(left: 64, right: 12),
      child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: out),
    );
  }

  Future<void> _anexar(BuildContext context, Semestre sem) async {
    final f = await escolherArquivoBytes(aceitar: '.pdf,image/*');
    if (f == null || !context.mounted) return;
    try {
      await guardarDocumento(Db.pid, 'atestado_brucelose', sem.ano, nome: f.nome, tipo: f.tipo, bytes: f.bytes);
      await marcarComprovado(sem, true);
      if (context.mounted) avisar(context, 'Atestado anexado e ${sem.nome} marcado como comprovado.');
    } on FormatException catch (e) {
      if (context.mounted) avisar(context, e.message);
    } catch (_) {
      if (context.mounted) avisar(context, 'Não deu para anexar. Confira a internet e tente de novo.');
    }
  }
}

// ---------- 10. Post pronto ----------

Future<void> mostrarPost(BuildContext context, PrazoDoAno p, String hoje, Agenda agenda) {
  final texto = postDoPrazo(p, hoje, agenda: agenda);
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Post pronto'),
      content: SingleChildScrollView(child: SelectableText(texto)),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: texto));
            if (c.mounted) {
              Navigator.pop(c);
              avisar(context, 'Texto copiado. Cole no Instagram, Facebook ou status.');
            }
          },
          child: const Text('COPIAR'),
        ),
        FilledButton(
          onPressed: () {
            launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}'), webOnlyWindowName: '_blank');
            Navigator.pop(c);
          },
          child: const Text('WHATSAPP'),
        ),
      ],
    ),
  );
}

// ---------- 4. PDF de fechamento ----------

void imprimirFechamento(BuildContext context, int ano, int mes) {
  if (!imprimirHtml(htmlFechamento(ano, mes))) avisar(context, 'O PDF só sai pelo navegador.');
}
