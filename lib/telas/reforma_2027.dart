// Telas da Reforma 2027 (ideias da "Maleta do Imposto do Agro"): um painel
// com botões coloridos para simular a venda, ver o limite, conferir o
// Funrural, gerar a declaração e o aditivo, preço mínimo, cenários, tabela
// de compradores, decisões, perguntas ao contador, fechamento do ano, cartas
// prontas e as alíquotas com a fonte.
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/contatos.dart' show contatosPara;
import '../dados/contratos.dart' show contratos;
import '../dados/db.dart';
import '../dados/negocio.dart' show comissaoPadrao, funruralPfNaData;
import '../dados/reforma_2027.dart';
import '../dados/reforma_tributaria.dart' show limiteProdutorRural, painelReforma;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';

String _num(double v, [int casas = 2]) {
  final p = v.toStringAsFixed(casas).split('.');
  final inteiro = p[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return p.length == 1 ? inteiro : '$inteiro,${p[1]}';
}
String _pct(double v) {
  final s = v.toStringAsFixed(2).replaceAll('.', ',');
  return s.endsWith(',00') ? s.substring(0, s.length - 3) : (s.endsWith('0') ? s.substring(0, s.length - 1) : s);
}

String _idNovo() => DateTime.now().microsecondsSinceEpoch.toString();

void _abrir(BuildContext context, Widget p) => Navigator.push(context, MaterialPageRoute(builder: (_) => p));

void _pdf(BuildContext context, String html) {
  if (!imprimirHtml(html)) avisar(context, 'O PDF só sai pelo navegador.');
}

Future<void> _copiar(BuildContext context, String texto) async {
  await Clipboard.setData(ClipboardData(text: texto));
  if (context.mounted) avisar(context, 'Texto copiado.');
}

void _whats(String texto) =>
    launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}'), webOnlyWindowName: '_blank');

Widget _botoesTexto(BuildContext context, String texto) => Wrap(spacing: 8, runSpacing: 8, children: [
      OutlinedButton.icon(onPressed: () => _copiar(context, texto), icon: const Icon(Icons.copy), label: const Text('COPIAR')),
      FilledButton.icon(onPressed: () => _whats(texto), icon: const Icon(Icons.send), label: const Text('WHATSAPP')),
    ]);

Widget _campo(TextEditingController c, String rotulo, {String? ajuda, VoidCallback? mudou, bool numero = true}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: TextField(
        controller: c,
        keyboardType: numero ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        decoration: InputDecoration(labelText: rotulo, helperText: ajuda, helperMaxLines: 3, border: const OutlineInputBorder()),
        onChanged: (_) => mudou?.call(),
      ),
    );

Widget _linha(String a, String b, {bool forte = false, Color? cor}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(a)),
        const SizedBox(width: 6),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(b, style: TextStyle(fontWeight: forte ? FontWeight.w900 : FontWeight.w600, color: cor, fontSize: forte ? 17 : 14.5)),
          ),
        ),
      ]),
    );

Widget _cartao({required Widget child, Color? cor}) => Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      color: cor,
      child: Padding(padding: const EdgeInsets.all(14), child: child),
    );

const _aviso = Padding(
  padding: EdgeInsets.all(16),
  child: Text('Estimativa com as alíquotas da tela "Alíquotas e fontes". Não substitui o contador.',
      style: TextStyle(fontSize: 13, color: Colors.black54)),
);

// ---------- Painel com os botões ----------

class _Atalho {
  const _Atalho(this.titulo, this.sub, this.icone, this.cor, this.pagina);
  final String titulo, sub;
  final IconData icone;
  final Color cor;
  final Widget Function() pagina;
}

final _atalhos = <_Atalho>[
  _Atalho('Simular a venda', 'Contribuinte ou não', Icons.compare_arrows, const Color(0xFF1B5E20), () => const SimularVenda2027Page()),
  _Atalho('Limite de R\$ 3,6 mi', 'Mês em que passa e grupo', Icons.speed, const Color(0xFFB71C1C), () => const LimiteReceitaPage()),
  _Atalho('Conferir as vendas', 'Funrural e nota', Icons.fact_check_outlined, const Color(0xFF0D47A1), () => const ConferirVendasPage()),
  _Atalho('Preço por comprador', 'Quem paga mais', Icons.storefront_outlined, const Color(0xFF4A148C), () => const PrecosCompradoresPage()),
  _Atalho('Preço mínimo da @', 'Com os impostos', Icons.price_check, const Color(0xFFE65100), () => const PrecoMinimoPage()),
  _Atalho('Cenários 2026–2029', 'Ano a ano', Icons.timeline, const Color(0xFF006064), () => const Cenarios2027Page()),
  _Atalho('Declaração ao comprador', 'PDF para assinar', Icons.badge_outlined, const Color(0xFF33691E), () => const DeclaracaoCompradorPage()),
  _Atalho('Tributos nos contratos', 'Cláusula e aditivo', Icons.handshake_outlined, const Color(0xFF5D4037), () => const ContratosTributosPage()),
  _Atalho('Minhas decisões', 'O que decidi e por quê', Icons.gavel, const Color(0xFF283593), () => const DecisoesFiscaisPage()),
  _Atalho('Perguntas ao contador', 'Lista pronta', Icons.help_outline, const Color(0xFF00695C), () => const PerguntasContadorPage()),
  _Atalho('Fechamento do ano', 'Checklist de 31/12', Icons.event_available, const Color(0xFFAD1457), () => const FechamentoAnoPage()),
  _Atalho('Cartas prontas', 'Comprador, contador...', Icons.mail_outline, const Color(0xFF1565C0), () => const CartasProntasPage()),
  _Atalho('Alíquotas e fontes', 'Mude os números', Icons.tune, const Color(0xFF37474F), () => const Aliquotas2027Page()),
  _Atalho('As 10 regras de 2027', 'E o glossário', Icons.menu_book_outlined, const Color(0xFF827717), () => const Regras2027Page()),
];

/// Painel "Reforma 2027: simular e decidir".
class Reforma2027Page extends StatelessWidget {
  const Reforma2027Page({super.key});

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;
    final colunas = largura >= 900 ? 4 : (largura >= 560 ? 3 : 2);
    return Scaffold(
      appBar: AppBar(title: const Text('Reforma 2027: simular e decidir')),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text('Ferramentas para decidir 2027 com os números da sua fazenda: se fica fora ou entra no IBS/CBS, '
              'quanto sobra em cada venda e o que levar ao contador.',
              style: TextStyle(fontSize: 15, height: 1.35)),
        ),
        GridView.count(
          crossAxisCount: colunas,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.45,
          children: [
            for (final a in _atalhos)
              Material(
                color: a.cor,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _abrir(context, a.pagina()),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(a.icone, color: Colors.white, size: 28),
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.bottomLeft,
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                              Text(a.titulo,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
                              Text(a.sub, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                            ]),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
          ],
        ),
      ]),
    );
  }
}

/// Botão para abrir o painel (na tela Reforma Tributária e na Agenda Fiscal).
class BotaoReforma2027 extends StatelessWidget {
  const BotaoReforma2027({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E20), minimumSize: const Size.fromHeight(52), textStyle: const TextStyle(fontSize: 16)),
          onPressed: () => _abrir(context, const Reforma2027Page()),
          icon: const Icon(Icons.calculate_outlined),
          label: const Text('REFORMA 2027: SIMULAR E DECIDIR'),
        ),
      );
}

// ---------- 1 e 7. Simular a venda ----------

class SimularVenda2027Page extends StatefulWidget {
  const SimularVenda2027Page({super.key});

  @override
  State<SimularVenda2027Page> createState() => _SimularVenda2027PageState();
}

class _SimularVenda2027PageState extends State<SimularVenda2027Page> {
  final valor = TextEditingController(), credito = TextEditingController(), presumido = TextEditingController();
  final hoje = hojeIso();
  late final a = aliquotas2027();
  var usarCredito = true;

  @override
  void initState() {
    super.initState();
    final vendas = [for (final s in Db.registros('saidas')) if (s['tipo'] == 'Venda') s]
      ..sort((x, y) => '${y['data']}'.compareTo('${x['data']}'));
    final ultima = vendas.isEmpty ? null : (vendas.first['bruto'] ?? vendas.first['valor_total']);
    final v = ultima is num && ultima > 0 ? ultima.toDouble() : 100000.0;
    valor.text = _num(v);
    _recalcularCredito();
    if (a.creditoPresumido > 0) presumido.text = _pct(a.creditoPresumido);
  }

  void _recalcularCredito() {
    final v = lerNumero(valor.text) ?? 0;
    credito.text = _num(creditoProporcional(v, hoje, aliquotas: a));
  }

  @override
  Widget build(BuildContext context) {
    final v = lerNumero(valor.text) ?? 0;
    final al = Aliquotas2027(
      cbs: a.cbs,
      ibs: a.ibs,
      reducao: a.reducao,
      creditoPresumido: lerNumero(presumido.text) ?? 0,
      ibsReferencia: a.ibsReferencia,
      taxaMes: a.taxaMes,
    );
    final s = simularVenda(v, aliquotas: al, creditosCompras: usarCredito ? (lerNumero(credito.text) ?? 0) : 0, hoje: hoje);
    void m() => setState(() {});
    Widget coluna(String titulo, CenarioVenda c, Color cor) => Expanded(
          child: Card(
            color: cor.withValues(alpha: 0.08),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: TextStyle(fontWeight: FontWeight.w900, color: cor, fontSize: 15)),
                const SizedBox(height: 6),
                _linha('Nota', moeda(c.precoCobrado)),
                _linha('Funrural', '- ${moeda(c.funrural)}'),
                _linha('IBS/CBS a recolher', '- ${moeda(c.impostoDevido)}'),
                const Divider(),
                _linha('Você fica', moeda(c.produtorFica), forte: true, cor: cor),
                const SizedBox(height: 6),
                _linha('Crédito do comprador', moeda(c.creditoComprador)),
                _linha('Custo do comprador', moeda(c.custoComprador)),
              ]),
            ),
          ),
        );
    final dif = s.diferencaProdutor;
    return Scaffold(
      appBar: AppBar(title: const Text('Simular a venda')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('A mesma venda de gado em pé como não contribuinte e no regime regular do IBS/CBS. '
              'Começa com o valor da sua última venda.'),
        ),
        _campo(valor, 'Valor da venda, sem imposto (R\$)', mudou: () {
          _recalcularCredito();
          m();
        }),
        _campo(presumido, 'Crédito presumido do comprador (%)',
            ajuda: 'O governo ainda vai fixar. Pergunte ao comprador ou ao contador e digite aqui.', mudou: m),
        SwitchListTile(
          value: usarCredito,
          onChanged: (x) => setState(() => usarCredito = x),
          title: const Text('Descontar o crédito das compras com nota'),
          subtitle: const Text('No regime regular, o IBS/CBS pago nos insumos com nota abate o imposto da venda.'),
        ),
        if (usarCredito)
          _campo(credito, 'Crédito das compras para esta venda (R\$)',
              ajuda: 'Estimado pelas despesas com nota dos últimos 12 meses, na proporção desta venda.', mudou: m),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            coluna('Fora do IBS/CBS', s.naoContribuinte, const Color(0xFF1B5E20)),
            coluna('Regime regular', s.regular, const Color(0xFF0D47A1)),
          ]),
        ),
        _cartao(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              dif.abs() < 1
                  ? 'Para você dá praticamente o mesmo.'
                  : (dif > 0
                      ? 'No regime regular você fica com ${moeda(dif)} a mais.'
                      : 'Fora do IBS/CBS você fica com ${moeda(-dif)} a mais.'),
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Cores.sucesso),
            ),
            const SizedBox(height: 6),
            Text(s.vantagemComprador > 0
                ? 'Comprando de quem está fora, o comprador tem ${moeda(s.vantagemComprador)} a menos de crédito. '
                    'Se ele exigir desconto maior do que isso, pode valer a pena entrar no regime regular.'
                : 'Com o crédito presumido digitado, o comprador não perde nada comprando de quem está fora. '
                    'Use isso para negociar: ele ganha ${moeda(s.naoContribuinte.creditoComprador)} de crédito nesta venda.'),
            const SizedBox(height: 4),
            Text('Alíquota na venda: ${_pct(al.efetiva)}% (CBS ${_pct(al.cbs)}% + IBS ${_pct(al.ibs)}%, com redução de ${_pct(al.reducao)}%). '
                'Funrural ${_pct(funruralPfNaData(hoje))}%.',
                style: const TextStyle(color: Colors.black54)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: OutlinedButton.icon(
            onPressed: () => editarDecisao(context,
                tema: temasDecisao[1],
                decisao: dif > 0 ? 'Avaliar o regime regular' : 'Ficar fora do IBS/CBS',
                motivo: 'Simulação de ${moeda(v)}: fora fico com ${moeda(s.naoContribuinte.produtorFica)}, '
                    'no regular com ${moeda(s.regular.produtorFica)}.'),
            icon: const Icon(Icons.gavel),
            label: const Text('REGISTRAR A DECISÃO'),
          ),
        ),
        _aviso,
      ]),
    );
  }
}

// ---------- 2 e 3. Limite e grupo ----------

class LimiteReceitaPage extends StatelessWidget {
  const LimiteReceitaPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Limite de R\$ 3,6 milhões')),
      body: AoMudar<ProjecaoLimite>(
        carregar: () async => projetarLimite(hojeIso()),
        builder: (context, p) {
          final cor = switch (p.semaforo) {
            'vermelho' => Cores.alerta,
            'amarelo' => Colors.amber.shade800,
            _ => Cores.sucesso,
          };
          final outras = outrasReceitasGrupo();
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            _cartao(
              cor: cor.withValues(alpha: 0.10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.circle, color: cor, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Previsão de ${p.ano}: ${moeda(p.totalPrevisto)}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  ),
                ]),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: (p.totalPrevisto / limiteProdutorRural).clamp(0, 1).toDouble(), minHeight: 12, color: cor),
                const SizedBox(height: 8),
                Text(p.resumo, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Já recebido: ${moeda(p.realizado)}. Os meses que faltam repetem o mesmo mês do ano passado.',
                    style: const TextStyle(color: Colors.black54)),
              ]),
            ),
            const Secao('Mês a mês (todas as fazendas)'),
            for (final m in p.meses)
              ListTile(
                dense: true,
                leading: Icon(m.previsto ? Icons.schedule : Icons.check_circle_outline,
                    color: m.acumulado + p.grupo > limiteProdutorRural ? Cores.alerta : Colors.black45),
                title: Text('${nomesMesCurto[m.mes - 1]}${m.previsto ? ' (previsto)' : ''}'),
                subtitle: Text('No mês: ${moeda(m.receita)}'),
                trailing: Text(moeda(m.acumulado + p.grupo), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            Secao('Receita do grupo',
                acao: TextButton.icon(
                    onPressed: Db.podeGravar('config') ? () => _editarOutra(context, outras) : null,
                    icon: const Icon(Icons.add),
                    label: const Text('ADICIONAR'))),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Some aqui a receita do ano de quem trabalha junto (cônjuge, sócio, parceiro na mesma terra), '
                  'se o contador disser que entra na conta do limite.',
                  style: TextStyle(color: Colors.black54)),
            ),
            if (outras.isEmpty) const ListTile(dense: true, title: Text('Nenhuma receita de fora lançada.')),
            for (var i = 0; i < outras.length; i++)
              ListTile(
                title: Text(outras[i].nome),
                subtitle: Text(outras[i].documento.isEmpty ? 'Receita do ano' : outras[i].documento),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(moeda(outras[i].valor)),
                  IconButton(
                    tooltip: 'Tirar',
                    onPressed: Db.podeGravar('config') ? () => salvarOutrasReceitas([...outras]..removeAt(i)) : null,
                    icon: const Icon(Icons.delete_outline),
                  ),
                ]),
              ),
          ]);
        },
      ),
    );
  }

  Future<void> _editarOutra(BuildContext context, List<OutraReceita> outras) async {
    final nome = TextEditingController(), doc = TextEditingController(), valor = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Receita de outra pessoa do grupo'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nome, decoration: const InputDecoration(labelText: 'Nome')),
          TextField(controller: doc, decoration: const InputDecoration(labelText: 'CPF ou CNPJ (opcional)')),
          TextField(
              controller: valor,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Receita do ano (R\$)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('CANCELAR')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('SALVAR')),
        ],
      ),
    );
    final v = lerNumero(valor.text);
    if (ok != true || nome.text.trim().isEmpty || v == null) return;
    await salvarOutrasReceitas([...outras, OutraReceita(nome.text.trim(), doc.text.trim(), v)]);
  }
}

const nomesMesCurto = ['Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun', 'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez'];

// ---------- 4. Conferir as vendas ----------

class ConferirVendasPage extends StatelessWidget {
  const ConferirVendasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Conferir as vendas')),
      body: AoMudar<List<ConferenciaVenda>>(
        carregar: () async => conferirVendas(hojeIso()),
        builder: (context, l) {
          final ruins = l.where((c) => !c.ok).toList();
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            _cartao(
              cor: ruins.isEmpty ? Cores.sucesso.withValues(alpha: 0.08) : Cores.alerta.withValues(alpha: 0.08),
              child: Text(
                l.isEmpty
                    ? 'Nenhuma venda de gado nos últimos 12 meses.'
                    : (ruins.isEmpty
                        ? 'As ${l.length} vendas dos últimos 12 meses estão com nota e Funrural certo.'
                        : '${ruins.length} de ${l.length} vendas dos últimos 12 meses precisam de conferência.'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('Confere se o comprador descontou o Funrural na alíquota da data (1,63% até 28/02/2027 e 1,76% depois) '
                  'e se cada venda tem o número da nota. Corrija em Gado vendido.',
                  style: TextStyle(color: Colors.black54)),
            ),
            for (final c in [...ruins, ...l.where((c) => c.ok)])
              ListTile(
                leading: Icon(c.ok ? Icons.check_circle : Icons.error_outline, color: c.ok ? Cores.sucesso : Cores.alerta),
                title: Text('${br(c.venda['data'])} · ${txt(c.venda['destino']).isEmpty ? 'Venda' : txt(c.venda['destino'])}'),
                subtitle: Text(c.ok ? 'Bruto ${moeda(c.bruto)} · Funrural ${moeda(c.funruralLancado)}' : c.problemas.join('\n')),
                trailing: Text(moeda(c.bruto)),
              ),
          ]);
        },
      ),
    );
  }
}

// ---------- 5. Declaração ao comprador ----------

class DeclaracaoCompradorPage extends StatefulWidget {
  const DeclaracaoCompradorPage({super.key});

  @override
  State<DeclaracaoCompradorPage> createState() => _DeclaracaoCompradorPageState();
}

class _DeclaracaoCompradorPageState extends State<DeclaracaoCompradorPage> {
  final comprador = TextEditingController();
  final hoje = hojeIso();
  late int ano = int.parse(hoje.substring(0, 4)) + (hoje.substring(5, 7) == '12' ? 1 : 0);
  late bool contribuinte = projetarLimite(hoje).totalPrevisto > limiteProdutorRural;

  @override
  Widget build(BuildContext context) {
    final compradores = [for (final c in contatosPara('Comprador')) txt(c['nome'])]..removeWhere((x) => x.isEmpty);
    return Scaffold(
      appBar: AppBar(title: const Text('Declaração ao comprador')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Frigoríficos e compradores vão pedir para saber se você é contribuinte do IBS/CBS. '
              'O PDF sai com o seu nome, CPF e inscrição estadual (Dados do produtor e cadastro da fazenda).'),
        ),
        _campo(comprador, 'Comprador', numero: false, mudou: () => setState(() {})),
        if (compradores.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in compradores.take(12))
                ActionChip(label: Text(c), onPressed: () => setState(() => comprador.text = c)),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(children: [
            const Text('Ano: '),
            IconButton(onPressed: () => setState(() => ano--), icon: const Icon(Icons.chevron_left)),
            Text('$ano', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            IconButton(onPressed: () => setState(() => ano++), icon: const Icon(Icons.chevron_right)),
          ]),
        ),
        RadioGroup<bool>(
          groupValue: contribuinte,
          onChanged: (v) => setState(() => contribuinte = v ?? false),
          child: const Column(children: [
            RadioListTile<bool>(value: false, title: Text('Não sou contribuinte do IBS/CBS')),
            RadioListTile<bool>(value: true, title: Text('Sou contribuinte (passei do limite ou optei)')),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: comprador.text.trim().isEmpty
                ? null
                : () => _pdf(context, htmlDeclaracaoComprador(comprador: comprador.text.trim(), contribuinte: contribuinte, ano: ano)),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('GERAR O PDF'),
          ),
        ),
      ]),
    );
  }
}

// ---------- 6. Tributos nos contratos ----------

class ContratosTributosPage extends StatelessWidget {
  const ContratosTributosPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tributos nos contratos')),
      body: AoMudar<List<Reg>>(
        carregar: () async => contratos(),
        builder: (context, l) => ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          _cartao(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Cláusula de tributos', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 6),
              const SelectableText(clausulaTributos),
              const SizedBox(height: 10),
              _botoesTexto(context, clausulaTributos),
            ]),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text('Use a cláusula nos contratos de venda de gado, arrendamento, parceria e pastoreio. '
                'Para os contratos que já estão no Eito, gere o aditivo pronto para assinar.',
                style: TextStyle(color: Colors.black54)),
          ),
          const Secao('Seus contratos'),
          if (l.isEmpty)
            const ListTile(title: Text('Nenhum contrato lançado. Cadastre em Arrendamento e aluguel de pasto.')),
          for (final c in l)
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text('${txt(c['tipo'])} · ${txt(c['parte'])}'),
              subtitle: Text('Desde ${br(c['inicio'])}${txt(c['fim']).isEmpty ? '' : ' até ${br(c['fim'])}'}'),
              trailing: TextButton(onPressed: () => _pdf(context, htmlAditivoTributos(c)), child: const Text('ADITIVO')),
            ),
        ]),
      ),
    );
  }
}

// ---------- 8. Preço mínimo da arroba ----------

class PrecoMinimoPage extends StatefulWidget {
  const PrecoMinimoPage({super.key});

  @override
  State<PrecoMinimoPage> createState() => _PrecoMinimoPageState();
}

class _PrecoMinimoPageState extends State<PrecoMinimoPage> {
  final custo = TextEditingController(), margem = TextEditingController(text: '10'), frete = TextEditingController(text: '0');
  late final comissao = TextEditingController(text: _pct(comissaoPadrao()));
  late final funrural = TextEditingController(text: _pct(funruralPfNaData(hojeIso())));
  var regular = false;

  @override
  Widget build(BuildContext context) {
    final a = aliquotas2027();
    final c = lerNumero(custo.text);
    // No regime regular o imposto vai por fora, mas o que não vira crédito pesa: usa a alíquota da venda menos ~metade de crédito.
    final imp = regular ? a.efetiva * 0.5 : 0.0;
    final p = c == null
        ? null
        : precoMinimoArroba(
            custoArroba: c,
            margemPct: lerNumero(margem.text) ?? 0,
            funruralPct: lerNumero(funrural.text) ?? 0,
            comissaoPct: lerNumero(comissao.text) ?? 0,
            freteArroba: lerNumero(frete.text) ?? 0,
            impostoLiquidoPct: imp,
          );
    void m() => setState(() {});
    return Scaffold(
      appBar: AppBar(title: const Text('Preço mínimo da arroba')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Quanto a arroba precisa valer para cobrir o custo, a margem que você quer e os descontos da venda. '
              'O custo por arroba sai de "Quanto custa cada cabeça".'),
        ),
        _campo(custo, 'Custo por arroba produzida (R\$/@)', mudou: m),
        _campo(margem, 'Margem que você quer (%)', mudou: m),
        _campo(frete, 'Frete e outros custos da venda (R\$/@)', mudou: m),
        _campo(funrural, 'Funrural (%)', mudou: m),
        _campo(comissao, 'Comissão do corretor (%)', mudou: m),
        SwitchListTile(
          value: regular,
          onChanged: (x) => setState(() => regular = x),
          title: const Text('Estou no regime regular do IBS/CBS'),
          subtitle: Text('Soma ${_pct(a.efetiva * 0.5)}% de imposto que não volta como crédito (estimativa).'),
        ),
        if (p != null)
          _cartao(
            cor: const Color(0xFFFFF3E0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Preço mínimo: ${p.isFinite ? moeda(p) : '-'} por arroba',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFFE65100))),
              const SizedBox(height: 4),
              const Text('Abaixo disso a venda não cobre o custo e a margem.'),
            ]),
          ),
        _aviso,
      ]),
    );
  }
}

// ---------- 9. Cenários 2026–2029 ----------

class Cenarios2027Page extends StatefulWidget {
  const Cenarios2027Page({super.key});

  @override
  State<Cenarios2027Page> createState() => _Cenarios2027PageState();
}

class _Cenarios2027PageState extends State<Cenarios2027Page> {
  final receita = TextEditingController();
  final hoje = hojeIso();

  @override
  void initState() {
    super.initState();
    final f = painelReforma(hoje).faturamento12m;
    receita.text = _num(f > 0 ? f : 500000);
  }

  @override
  Widget build(BuildContext context) {
    final r = lerNumero(receita.text) ?? 0;
    final credito = creditoDasCompras12m(hoje).credito;
    final l = cenariosTransicao(r, creditosCompras: credito);
    return Scaffold(
      appBar: AppBar(title: const Text('Cenários 2026–2029')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('A receita de um ano inteiro em cada ano da transição: quanto sobra fora do IBS/CBS e no regime regular.'),
        ),
        _campo(receita, 'Receita das vendas no ano (R\$)', ajuda: 'Começa com os últimos 12 meses.', mudou: () => setState(() {})),
        for (final c in l)
          _cartao(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${c.ano.ano}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Cores.azul)),
              Text(c.ano.texto, style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 6),
              _linha('CBS / IBS / Funrural', '${_pct(c.ano.cbs)}% / ${_pct(c.ano.ibs)}% / ${_pct(c.ano.funrural)}%'),
              _linha('Fora do IBS/CBS, você fica', moeda(c.simulacao.naoContribuinte.produtorFica), forte: true),
              _linha('No regime regular, você fica', moeda(c.simulacao.regular.produtorFica)),
              _linha('Crédito que o comprador perde com você fora', moeda(c.simulacao.vantagemComprador)),
            ]),
          ),
        _aviso,
      ]),
    );
  }
}

// ---------- 14. Preço por comprador ----------

class PrecosCompradoresPage extends StatelessWidget {
  const PrecosCompradoresPage({super.key});

  @override
  Widget build(BuildContext context) {
    final pode = Db.podeGravar('config');
    return Scaffold(
      appBar: AppBar(title: const Text('Preço por comprador')),
      floatingActionButton: pode
          ? FloatingActionButton.extended(
              onPressed: () => _editar(context, null), icon: const Icon(Icons.add), label: const Text('OFERTA'))
          : null,
      body: AoMudar<List<OfertaComparada>>(
        carregar: () async => compararOfertas(precosCompradores()),
        builder: (context, l) => ListView(padding: const EdgeInsets.only(bottom: 90), children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Anote o que cada frigorífico ou comprador oferece. O Eito desconta o Funrural, traz o prazo para '
                'hoje pelo juro da tela "Alíquotas e fontes" e mostra o crédito que o comprador ganha com você.'),
          ),
          if (l.isEmpty) const ListTile(title: Text('Nenhuma oferta anotada ainda.')),
          for (var i = 0; i < l.length; i++)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              color: i == 0 ? Cores.sucesso.withValues(alpha: 0.08) : null,
              child: ListTile(
                onTap: pode ? () => _editar(context, l[i].oferta) : null,
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(l[i].oferta.nome, style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${moeda(l[i].oferta.precoArroba)}/@ · ${l[i].oferta.prazoDias == 0 ? 'à vista' : '${l[i].oferta.prazoDias} dias'}'
                    '${l[i].oferta.descontaFunrural ? ' · desconta Funrural' : ''}\n'
                    'Líquido ${moeda(l[i].liquidoArroba)}/@ · crédito do comprador ${moeda(l[i].creditoCompradorArroba)}/@'
                    '${l[i].oferta.obs.isEmpty ? '' : '\n${l[i].oferta.obs}'}'),
                isThreeLine: true,
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(moeda(l[i].valorHojeArroba), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                  const Text('hoje', style: TextStyle(fontSize: 11, color: Colors.black54)),
                ]),
              ),
            ),
        ]),
      ),
    );
  }

  Future<void> _editar(BuildContext context, PrecoComprador? o) async {
    final nome = TextEditingController(text: o?.nome ?? ''),
        preco = TextEditingController(text: o == null ? '' : _num(o.precoArroba)),
        prazo = TextEditingController(text: '${o?.prazoDias ?? 0}'),
        obs = TextEditingController(text: o?.obs ?? '');
    var desconta = o?.descontaFunrural ?? true, contrib = o?.contribuinte ?? true;
    final r = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(o == null ? 'Nova oferta' : 'Oferta'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: nome, decoration: const InputDecoration(labelText: 'Comprador')),
              TextField(
                  controller: preco,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Preço da arroba (R\$)')),
              TextField(
                  controller: prazo, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Prazo (dias)')),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: desconta,
                  onChanged: (x) => set(() => desconta = x),
                  title: const Text('Desconta o Funrural')),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: contrib,
                  onChanged: (x) => set(() => contrib = x),
                  title: const Text('Comprador é empresa contribuinte')),
              TextField(controller: obs, decoration: const InputDecoration(labelText: 'Observação')),
            ]),
          ),
          actions: [
            if (o != null) TextButton(onPressed: () => Navigator.pop(c, 'apagar'), child: const Text('APAGAR')),
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('CANCELAR')),
            FilledButton(onPressed: () => Navigator.pop(c, 'salvar'), child: const Text('SALVAR')),
          ],
        ),
      ),
    );
    final lista = [for (final x in precosCompradores()) if (x.id != o?.id) x];
    if (r == 'apagar') {
      await salvarPrecosCompradores(lista);
      return;
    }
    final p = lerNumero(preco.text);
    if (r != 'salvar' || nome.text.trim().isEmpty || p == null) return;
    await salvarPrecosCompradores([
      ...lista,
      PrecoComprador(
        id: o?.id ?? _idNovo(),
        nome: nome.text.trim(),
        precoArroba: p,
        prazoDias: int.tryParse(prazo.text.trim()) ?? 0,
        descontaFunrural: desconta,
        contribuinte: contrib,
        obs: obs.text.trim(),
      ),
    ]);
  }
}

// ---------- 11. Decisões ----------

/// Abre o formulário de decisão (também chamado pelos simuladores).
Future<void> editarDecisao(BuildContext context, {DecisaoFiscal? d, String? tema, String? decisao, String? motivo}) async {
  if (!Db.podeGravar('config')) {
    avisar(context, 'Seu acesso não permite gravar decisões.');
    return;
  }
  var t = d?.tema ?? tema ?? temasDecisao.first;
  if (!temasDecisao.contains(t)) t = 'Outro';
  final dec = TextEditingController(text: d?.decisao ?? decisao ?? ''), mot = TextEditingController(text: d?.motivo ?? motivo ?? '');
  final r = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Decisão fiscal'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: t,
              isExpanded: true,
              items: [for (final x in temasDecisao) DropdownMenuItem(value: x, child: Text(x, overflow: TextOverflow.ellipsis))],
              onChanged: (x) => set(() => t = x ?? t),
              decoration: const InputDecoration(labelText: 'Assunto'),
            ),
            TextField(controller: dec, decoration: const InputDecoration(labelText: 'O que decidi')),
            TextField(controller: mot, maxLines: 3, decoration: const InputDecoration(labelText: 'Por quê (números, conversa com o contador)')),
          ]),
        ),
        actions: [
          if (d != null) TextButton(onPressed: () => Navigator.pop(c, 'apagar'), child: const Text('APAGAR')),
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('CANCELAR')),
          FilledButton(onPressed: () => Navigator.pop(c, 'salvar'), child: const Text('SALVAR')),
        ],
      ),
    ),
  );
  if (r == 'apagar' && d != null) {
    await apagarDecisao(d.id);
    return;
  }
  if (r != 'salvar' || dec.text.trim().isEmpty) return;
  await salvarDecisao(DecisaoFiscal(d?.id ?? _idNovo(), d?.data ?? hojeIso(), t, dec.text.trim(), mot.text.trim()));
  if (context.mounted) avisar(context, 'Decisão registrada.');
}

class DecisoesFiscaisPage extends StatelessWidget {
  const DecisoesFiscaisPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Minhas decisões')),
      floatingActionButton: Db.podeGravar('config')
          ? FloatingActionButton.extended(
              onPressed: () => editarDecisao(context), icon: const Icon(Icons.add), label: const Text('DECISÃO'))
          : null,
      body: AoMudar<List<DecisaoFiscal>>(
        carregar: () async => decisoesFiscais(),
        builder: (context, l) => ListView(padding: const EdgeInsets.only(bottom: 90), children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Guarde o que decidiu, quando e por quê: a escolha do Funrural em janeiro, ficar fora ou entrar no IBS/CBS, '
                'contratos. Ajuda a explicar ao contador e a lembrar no ano seguinte.'),
          ),
          if (!decidiuFunrural(DateTime.parse(hojeIso()).year + (hojeIso().substring(5, 7).compareTo('10') >= 0 ? 1 : 0)))
            _cartao(
              cor: const Color(0xFFFFF8E1),
              child: const Text('Falta registrar a decisão do Funrural (venda ou folha) antes da folha de janeiro.',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          for (final d in l)
            ListTile(
              onTap: () => editarDecisao(context, d: d),
              leading: const Icon(Icons.gavel),
              title: Text(d.decisao, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${br(d.data)} · ${d.tema}${d.motivo.isEmpty ? '' : '\n${d.motivo}'}'),
            ),
        ]),
      ),
    );
  }
}

// ---------- 12. Perguntas ao contador ----------

class PerguntasContadorPage extends StatelessWidget {
  const PerguntasContadorPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Perguntas ao contador')),
      body: AoMudar<(Set<String>, Map<String, String>)>(
        carregar: () async => (perguntasFeitas(), notasPerguntas()),
        builder: (context, d) {
          final (feitas, notas) = d;
          final pode = Db.podeGravar('config');
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('${feitas.length} de ${perguntasContador.length} respondidas. Marque as respondidas e anote a resposta; '
                  'as que faltam vão numa mensagem pronta.'),
            ),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _botoesTexto(context, mensagemPerguntas())),
            for (final p in perguntasContador)
              CheckboxListTile(
                value: feitas.contains(p.id),
                onChanged: pode ? (v) => marcarPergunta(p.id, v == true) : null,
                title: Text(p.texto),
                subtitle: notas[p.id] == null
                    ? (pode
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(onPressed: () => _anotar(context, p, ''), child: const Text('ANOTAR A RESPOSTA')))
                        : null)
                    : InkWell(
                        onTap: pode ? () => _anotar(context, p, notas[p.id]!) : null,
                        child: Text('Resposta: ${notas[p.id]}', style: const TextStyle(color: Cores.sucesso)),
                      ),
              ),
          ]);
        },
      ),
    );
  }

  Future<void> _anotar(BuildContext context, PerguntaContador p, String atual) async {
    final c = TextEditingController(text: atual);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Resposta do contador'),
        content: TextField(controller: c, maxLines: 4, decoration: InputDecoration(helperText: p.texto, helperMaxLines: 3)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('CANCELAR')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('SALVAR')),
        ],
      ),
    );
    if (ok == true) await anotarResposta(p.id, c.text);
  }
}

// ---------- 13. Fechamento do ano rural ----------

class FechamentoAnoPage extends StatefulWidget {
  const FechamentoAnoPage({super.key});

  @override
  State<FechamentoAnoPage> createState() => _FechamentoAnoPageState();
}

class _FechamentoAnoPageState extends State<FechamentoAnoPage> {
  late int ano;

  @override
  void initState() {
    super.initState();
    final h = DateTime.parse(hojeIso());
    ano = h.month <= 3 ? h.year - 1 : h.year;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fechamento do ano rural')),
      body: AoMudar<(Set<String>, Map<String, String>)>(
        carregar: () async => (fechamentoFeitos(ano), fechamentoPeloApp(ano)),
        builder: (context, d) {
          final (feitos, app) = d;
          final pode = Db.podeGravar('config');
          return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(children: [
                IconButton(onPressed: () => setState(() => ano--), icon: const Icon(Icons.chevron_left)),
                Text('Ano $ano', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                IconButton(onPressed: () => setState(() => ano++), icon: const Icon(Icons.chevron_right)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('${feitos.length} de ${itensFechamentoAno.length} itens prontos.'),
            ),
            for (final i in itensFechamentoAno)
              CheckboxListTile(
                value: feitos.contains(i.id),
                onChanged: pode ? (v) => marcarFechamento(ano, i.id, v == true) : null,
                title: Text(i.titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text([i.detalhe, if (app[i.id] != null) 'No Eito: ${app[i.id]}'].join('\n')),
              ),
            const Secao('Mandar ao contador'),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: _botoesTexto(context, mensagemFechamento(ano))),
          ]);
        },
      ),
    );
  }
}

// ---------- 10. Cartas prontas ----------

class CartasProntasPage extends StatelessWidget {
  const CartasProntasPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = cartasProntas(hoje: hojeIso());
    return Scaffold(
      appBar: AppBar(title: const Text('Cartas prontas')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Mensagens já com o nome da fazenda e os números do Eito. Toque para ler, copie ou mande pelo WhatsApp.'),
        ),
        for (final c in l)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: ExpansionTile(
              leading: const Icon(Icons.mail_outline),
              title: Text(c.titulo, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('Para: ${c.para}'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [SelectableText(c.texto), const SizedBox(height: 10), _botoesTexto(context, c.texto)],
            ),
          ),
      ]),
    );
  }
}

// ---------- 15. Alíquotas e fontes ----------

class Aliquotas2027Page extends StatefulWidget {
  const Aliquotas2027Page({super.key});

  @override
  State<Aliquotas2027Page> createState() => _Aliquotas2027PageState();
}

class _Aliquotas2027PageState extends State<Aliquotas2027Page> {
  late final a = aliquotas2027();
  late final campos = {
    'cbs': TextEditingController(text: _pct(a.cbs)),
    'ibs': TextEditingController(text: _pct(a.ibs)),
    'reducao': TextEditingController(text: _pct(a.reducao)),
    'credito_presumido': TextEditingController(text: _pct(a.creditoPresumido)),
    'ibs_referencia': TextEditingController(text: _pct(a.ibsReferencia)),
    'taxa_mes': TextEditingController(text: _pct(a.taxaMes)),
  };

  static const _rotulos = {
    'cbs': 'CBS de referência (%)',
    'ibs': 'IBS em 2027–2028 (%)',
    'reducao': 'Redução do gado em pé e dos insumos (%)',
    'credito_presumido': 'Crédito presumido do comprador (%)',
    'ibs_referencia': 'IBS cheio, para 2029 em diante (%)',
    'taxa_mes': 'Juro ao mês para comparar prazos (%)',
  };

  double _v(String k, double padrao) => lerNumero(campos[k]!.text) ?? padrao;

  @override
  Widget build(BuildContext context) {
    final pode = Db.podeGravar('config');
    return Scaffold(
      appBar: AppBar(title: const Text('Alíquotas e fontes')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Os números que todas as ferramentas usam. Quando sair norma nova, mude aqui. Toque em "Fonte" para ver de onde veio.'),
        ),
        for (final e in campos.entries) ...[
          _campo(e.value, _rotulos[e.key]!, ajuda: Aliquotas2027.fontes[e.key]!.texto),
          if (Aliquotas2027.fontes[e.key]!.url.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => launchUrl(Uri.parse(Aliquotas2027.fontes[e.key]!.url), webOnlyWindowName: '_blank'),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: const Text('Fonte'),
                ),
              ),
            ),
        ],
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(
              onPressed: pode
                  ? () async {
                      await salvarAliquotas2027(Aliquotas2027(
                        cbs: _v('cbs', a.cbs),
                        ibs: _v('ibs', a.ibs),
                        reducao: _v('reducao', a.reducao),
                        creditoPresumido: _v('credito_presumido', a.creditoPresumido),
                        ibsReferencia: _v('ibs_referencia', a.ibsReferencia),
                        taxaMes: _v('taxa_mes', a.taxaMes),
                      ));
                      if (context.mounted) avisar(context, 'Alíquotas salvas.');
                    }
                  : null,
              child: const Text('SALVAR'),
            ),
            OutlinedButton(
              onPressed: pode
                  ? () async {
                      await salvarAliquotas2027(const Aliquotas2027());
                      if (context.mounted) Navigator.pop(context);
                    }
                  : null,
              child: const Text('VOLTAR AOS NÚMEROS DO EITO'),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ---------- As 10 regras e o glossário ----------

class Regras2027Page extends StatelessWidget {
  const Regras2027Page({super.key});

  @override
  Widget build(BuildContext context) {
    final texto = 'As 10 regras de 2027 para o produtor rural\n\n'
        '${[for (var i = 0; i < regras2027.length; i++) '${i + 1}. ${regras2027[i]}'].join('\n')}\n\nEito Gestão Rural';
    return Scaffold(
      appBar: AppBar(title: const Text('As 10 regras de 2027')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        for (var i = 0; i < regras2027.length; i++)
          ListTile(
            leading: CircleAvatar(backgroundColor: const Color(0xFF827717), foregroundColor: Colors.white, child: Text('${i + 1}')),
            title: Text(regras2027[i]),
          ),
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: _botoesTexto(context, texto)),
        const Secao('Glossário'),
        for (final (termo, explica) in glossario2027)
          ListTile(dense: true, title: Text(termo, style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text(explica)),
        _aviso,
      ]),
    );
  }
}
