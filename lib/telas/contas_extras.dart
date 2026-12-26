// Telas de apoio das contas: lançar várias de uma vez, calendário, cartão
// de crédito, saldos e transferências, orçamento, resultado por atividade,
// categorias e fechamento do mês, aprovação do dono e comprovante do Pix.
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../dados/cadastro_participante.dart';
import '../dados/caixa.dart' show precisaAssistenteSaldo;
import '../dados/contas_extras.dart';
import '../dados/db.dart';
import '../dados/documentos_fazenda.dart' show guardarDocumentoConta;
import '../dados/financeiro.dart';
import '../dados/lista_contas.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart' show lerNotaDeArquivo;
import '../util/util.dart';
import 'base.dart' show Pagina;
import 'conta_colada.dart';
import 'financeiro.dart' show ContaFormPage;
import 'caixa.dart' show AtalhosDoCaixa, AvisosDoCaixa, assistenteSaldoInicial;
import 'grafico_lucro.dart';

const _meses = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

String _nomeMes(String mes) => '${_meses[int.parse(mes.substring(5)) - 1]} de ${mes.substring(0, 4)}';

String _mesMais(String mes, int n) {
  final d = DateTime(int.parse(mes.substring(0, 4)), int.parse(mes.substring(5)) + n);
  return '${d.year}-${d.month.toString().padLeft(2, '0')}';
}

// ---------- 76. Comprovante do Pix ----------

/// Lê o comprovante (PDF ou foto), acha a conta em aberto com o mesmo valor,
/// confirma e dá baixa, guardando o comprovante na conta.
Future<void> lerComprovantePix(BuildContext context) async {
  ({String nome, String tipo, Uint8List bytes})? arq;
  final texto = await lerNotaDeArquivo(arquivo: (n, t, b) => arq = (nome: n, tipo: t, bytes: b));
  if (texto == null || !context.mounted) return;
  final comp = lerComprovante(texto);
  if (comp.valor == null) {
    avisar(context, 'Não achei o valor no comprovante. Tente o PDF do banco ou uma foto mais nítida.');
    return;
  }
  final conta = contaDoComprovante(comp);
  if (conta == null) {
    avisar(context, 'Nenhuma conta em aberto de ${moeda(comp.valor)}. Lance a conta e leia de novo.');
    return;
  }
  final desc = txt(conta['descricao']).isEmpty ? txt(conta['categoria']) : txt(conta['descricao']);
  final ok = await confirmar(
    context,
    'Dar baixa nesta conta?',
    [
      'Comprovante: ${moeda(comp.valor)}${comp.data == null ? '' : ' em ${br(comp.data)}'}${comp.nome == null ? '' : ' para ${comp.nome}'}',
      '',
      'Conta: $desc · ${moeda(conta['valor'] as num?)} · vence ${br(conta['vencimento'])}',
    ].join('\n'),
    ok: 'Dar baixa',
  );
  if (!ok) return;
  await pagarVarias([conta], comp.data ?? hojeIso());
  if (arq != null) {
    try {
      await guardarDocumentoConta(conta['id'] as int, 'comprovante', nome: arq!.nome, tipo: arq!.tipo, bytes: arq!.bytes);
    } catch (_) {}
  }
  if (context.mounted) avisar(context, 'Conta baixada e comprovante guardado.');
}

// ---------- 88. Lançar várias de uma vez ----------

class _Linha {
  final quem = TextEditingController(), descricao = TextEditingController(), valor = TextEditingController();
  String? categoria;
  String data = hojeIso();
  bool pago = true;
  Cadastrado? cadastrado;
  NovoCadastro? novoCadastro;

  /// Preenchida na ficha completa: a linha passa a mostrar o resumo dela.
  ContaColada? daFicha;

  void buscarCadastro(bool receita) {
    cadastrado = acharNoCadastro(quem.text, exato: true);
    novoCadastro = cadastrado != null ? null : sugerirCadastro(quem.text, receita: receita, texto: descricao.text);
  }

  double get total => daFicha?.valor ?? lerNumero(valor.text) ?? 0;

  ContaColada conta(bool receita) =>
      daFicha ??
      (ContaColada(
        receita: receita,
        participante: nulo(quem.text),
        descricao: descricao.text.trim(),
        valor: total,
        data: data,
        emAberto: !pago,
      )
        ..categoria = categoria
        ..cadastrado = cadastrado
        ..novoCadastro = novoCadastro);

  void dispose() {
    quem.dispose();
    descricao.dispose();
    valor.dispose();
  }
}

class LancarVariasPage extends StatefulWidget {
  const LancarVariasPage({super.key});

  @override
  State<LancarVariasPage> createState() => _LancarVariasPageState();
}

class _LancarVariasPageState extends State<LancarVariasPage> {
  bool receita = false;
  final linhas = [_Linha(), _Linha(), _Linha()];

  @override
  void dispose() {
    for (final l in linhas) {
      l.dispose();
    }
    super.dispose();
  }

  Future<void> _salvar() async {
    final boas = [for (final l in linhas) if (l.total > 0) l];
    if (boas.isEmpty) {
      avisar(context, 'Preencha o valor de pelo menos uma linha.');
      return;
    }
    final contas = [for (final l in boas) l.conta(receita)];
    if (contas.any((c) {
      final v = c.paraConta(hojeIso());
      return noMesFechado('${v['pago_em'] ?? v['vencimento']}');
    })) {
      avisar(context, 'Há data num mês já fechado.');
      return;
    }
    try {
      for (final c in contas) {
        await lancarContaColada(c, hojeIso());
      }
    } on StateError catch (e) {
      if (mounted) avisar(context, e.message);
      return;
    }
    if (!mounted) return;
    avisar(context, '${boas.length} conta(s) lançada(s).');
    Navigator.pop(context);
  }

  Future<void> _ficha(_Linha l) async {
    final c = await corrigirContaColada(context, l.conta(receita), hojeIso());
    if (c != null && mounted) setState(() => l.daFicha = c);
  }

  @override
  Widget build(BuildContext context) {
    final cats = categoriasDe(receita);
    final total = linhas.fold<double>(0, (s, l) => s + l.total);
    return Scaffold(
      appBar: AppBar(title: const Text('Lançar várias')),
      bottomNavigationBar: BotaoSalvar(onPressed: _salvar, texto: 'Salvar ${moeda(total)}'),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Despesas')),
            ButtonSegment(value: true, label: Text('Receitas')),
          ],
          selected: {receita},
          onSelectionChanged: (s) => setState(() {
            receita = s.first;
            for (final l in linhas) {
              l
                ..categoria = null
                ..buscarCadastro(receita);
            }
          }),
        ),
        const SizedBox(height: 8),
        const Text('Uma linha por conta. Sem categoria, o Eito sugere pela descrição.', style: TextStyle(fontSize: 13)),
        for (final (i, l) in linhas.indexed)
          if (l.daFicha case final c?)
            Card(
              child: LinhaContaColada(
                conta: c,
                dataTela: hojeIso(),
                marcada: true,
                repetida: false,
                resultado: null,
                ocupado: false,
                aoMarcar: (_) => setState(() => l.daFicha = null), // desmarcar volta aos campos da linha
                aoMudar: () => setState(() {}),
                aoCorrigir: () => _ficha(l),
              ),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  TextField(
                    controller: l.quem,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: receita ? 'De quem' : 'Para quem', isDense: true),
                    onChanged: (_) => setState(() => l.buscarCadastro(receita)),
                  ),
                  EscolhaCadastro(
                      cadastrado: l.cadastrado, novo: l.novoCadastro, onChanged: () => setState(() {}), compacta: true),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: l.descricao,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(labelText: 'Descrição ${i + 1}', isDense: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: l.valor,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Valor', prefixText: r'R$ ', isDense: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: l.categoria,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: 'Categoria',
                      hintText: categoriaSugerida(l.descricao.text, receita: receita, participante: l.quem.text) ?? 'Sugerida',
                    ),
                    items: [for (final c in cats) DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))],
                    onChanged: (v) => setState(() => l.categoria = v),
                  ),
                  const SizedBox(height: 10),
                  DateField(label: 'Data', value: l.data, obrigatorio: true, onChanged: (x) => setState(() => l.data = x!)),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(receita ? 'Já recebido' : 'Já pago'),
                    value: l.pago,
                    onChanged: (v) => setState(() => l.pago = v ?? true),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Abrir a ficha completa'),
                    onPressed: () => _ficha(l),
                  ),
                ]),
              ),
            ),
        TextButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Mais uma linha'),
          onPressed: () => setState(() => linhas.add(_Linha())),
        ),
      ]),
    );
  }
}

// ---------- 90. Calendário das contas ----------

class CalendarioContasPage extends StatefulWidget {
  const CalendarioContasPage({super.key});

  @override
  State<CalendarioContasPage> createState() => _CalendarioContasPageState();
}

class _CalendarioContasPageState extends State<CalendarioContasPage> {
  String mes = hojeIso().substring(0, 7);
  int? dia;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Calendário das contas')),
      body: AoMudar<Map<int, DiaContas>>(
        carregar: () async => calendarioDoMes(mes),
        builder: (context, dias) {
          final primeiro = DateTime(int.parse(mes.substring(0, 4)), int.parse(mes.substring(5)), 1);
          final nDias = DateTime(primeiro.year, primeiro.month + 1, 0).day;
          final vazio = primeiro.weekday % 7; // domingo primeiro
          final hoje = hojeIso();
          final doDia = dia == null ? null : dias[dia];
          return ListView(padding: const EdgeInsets.all(12), children: [
            Row(children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() {
                    mes = _mesMais(mes, -1);
                    dia = null;
                  })),
              Expanded(
                  child: Text(_nomeMes(mes),
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() {
                    mes = _mesMais(mes, 1);
                    dia = null;
                  })),
            ]),
            Row(children: [
              for (final d in const ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'])
                Expanded(child: Center(child: Text(d, style: const TextStyle(fontWeight: FontWeight.w700)))),
            ]),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 0.58 / MediaQuery.textScalerOf(context).scale(1),
              children: [
                for (var i = 0; i < vazio; i++) const SizedBox.shrink(),
                for (var d = 1; d <= nDias; d++)
                  () {
                    final x = dias[d];
                    final iso = '$mes-${d.toString().padLeft(2, '0')}';
                    return InkWell(
                      onTap: () => setState(() => dia = d),
                      child: Container(
                        margin: const EdgeInsets.all(2),
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: dia == d ? Theme.of(context).colorScheme.primary : Colors.black12, width: dia == d ? 2 : 1),
                          color: iso == hoje ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.08) : null,
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('$d', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          if (x != null && x.entra > 0)
                            FittedBox(child: Text(_curto(x.entra), style: const TextStyle(color: GraficoLucro.verde, fontSize: 12))),
                          if (x != null && x.sai > 0)
                            FittedBox(child: Text(_curto(x.sai), style: const TextStyle(color: GraficoLucro.vermelho, fontSize: 12))),
                        ]),
                      ),
                    );
                  }(),
              ],
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text('Entra ${moeda(dias.values.fold<double>(0, (s, x) => s + x.entra))}', style: const TextStyle(color: GraficoLucro.verde))),
              Expanded(child: Text('Sai ${moeda(dias.values.fold<double>(0, (s, x) => s + x.sai))}', textAlign: TextAlign.right, style: const TextStyle(color: GraficoLucro.vermelho))),
            ]),
            if (doDia != null) ...[
              const Divider(),
              Text('Dia $dia', style: const TextStyle(fontWeight: FontWeight.w700)),
              for (final c in doDia.contas)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(c['tipo'] == 'Receita' ? Icons.call_received : Icons.call_made,
                      color: c['tipo'] == 'Receita' ? Colors.green : Colors.red),
                  title: Text(txt(c['descricao']).isEmpty ? txt(c['categoria']) : txt(c['descricao'])),
                  subtitle: Text(c['pago'] == true ? 'Paga' : 'Em aberto'),
                  trailing: Text(moeda(c['valor'] as num?)),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ContaFormPage(conta: c))),
                ),
            ],
          ]);
        },
      ),
    );
  }

  String _curto(double v) => v >= 1000 ? '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1)} mil' : v.toStringAsFixed(0);
}

// ---------- 82. Cartão de crédito ----------

class FaturasPage extends StatelessWidget {
  const FaturasPage({super.key});

  Future<void> _novoCartao(BuildContext context) async {
    final nome = TextEditingController(), fecha = TextEditingController(text: '1'), vence = TextEditingController(text: '10');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Novo cartão'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(textCapitalization: TextCapitalization.sentences, controller: nome, decoration: const InputDecoration(labelText: 'Nome (ex.: Sicoob final 1234)')),
          TextField(controller: fecha, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Dia em que a fatura fecha')),
          TextField(controller: vence, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Dia do vencimento')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true && nome.text.trim().isNotEmpty) {
      await salvarCartoes([
        ...cartoes().where((c) => c['nome'] != nome.text.trim()),
        {'nome': nome.text.trim(), 'fecha': (int.tryParse(fecha.text) ?? 1).clamp(1, 31), 'vence': (int.tryParse(vence.text) ?? 10).clamp(1, 31)},
      ]);
    }
    nome.dispose();
    fecha.dispose();
    vence.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cartão de crédito')),
      floatingActionButton: FloatingActionButton.extended(
          heroTag: null, onPressed: () => _novoCartao(context), icon: const Icon(Icons.add_card), label: const Text('Cartão')),
      body: AoMudar<(List<Reg>, List<Fatura>)>(
        carregar: () async => (cartoes(), faturas()),
        builder: (context, d) {
          final (cards, fats) = d;
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 88), children: [
            if (cards.isEmpty)
              const Text('Cadastre o cartão com o dia em que a fatura fecha e o dia do vencimento. '
                  'Depois, no lançamento, escolha o cartão: a compra cai sozinha na fatura certa.'),
            for (final k in cards)
              ListTile(
                leading: const Icon(Icons.credit_card),
                title: Text(txt(k['nome'])),
                subtitle: Text('Fecha dia ${k['fecha']} · vence dia ${k['vence']}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => salvarCartoes(cartoes().where((c) => c['nome'] != k['nome']).toList()),
                ),
              ),
            if (fats.isNotEmpty) const Divider(),
            for (final f in fats)
              Card(
                child: ExpansionTile(
                  title: Text('${f.cartao} · vence ${br(f.vencimento)}'),
                  subtitle: Text('${f.compras.length} compra(s) · ${moeda(f.total)}'),
                  children: [
                    for (final c in f.compras)
                      ListTile(
                        dense: true,
                        title: Text(txt(c['descricao']).isEmpty ? txt(c['categoria']) : txt(c['descricao'])),
                        subtitle: Text('Compra em ${br(c['data_compra'])}'),
                        trailing: Text(moeda(c['valor'] as num?)),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: FilledButton.icon(
                        icon: const Icon(Icons.done_all),
                        label: Text('Pagar a fatura (${moeda(f.total)})'),
                        onPressed: () async {
                          if (!await confirmar(context, 'Pagar a fatura?', 'Dá baixa nas ${f.compras.length} compras com a data de hoje.')) return;
                          await pagarVarias(f.compras, hojeIso());
                        },
                      ),
                    ),
                  ],
                ),
              ),
          ]);
        },
      ),
    );
  }
}

// ---------- 83 e 84. Saldos e transferências ----------

class SaldosPage extends StatefulWidget {
  const SaldosPage({super.key});

  @override
  State<SaldosPage> createState() => _SaldosPageState();
}

class _SaldosPageState extends State<SaldosPage> {
  int _mesesNaTela = 6;

  @override
  void initState() {
    super.initState();
    // Primeira vez nesta fazenda: pede o saldo inicial de cada conta.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && Db.podeGravar('config_fin') && precisaAssistenteSaldo()) assistenteSaldoInicial(context);
    });
  }

  Future<void> _transferir(BuildContext context) async {
    final nomes = contasDeDinheiro();
    var de = nomes.keys.first, para = nomes.keys.length > 1 ? nomes.keys.elementAt(1) : nomes.keys.first;
    var data = hojeIso();
    final valor = TextEditingController(), obs = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: const Text('Transferir entre contas'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<int>(
                initialValue: de,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'De'),
                items: [for (final e in nomes.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
                onChanged: (v) => set(() => de = v ?? 0),
              ),
              DropdownButtonFormField<int>(
                initialValue: para,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Para'),
                items: [for (final e in nomes.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
                onChanged: (v) => set(() => para = v ?? 0),
              ),
              TextField(controller: valor, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Valor', prefixText: r'R$ ')),
              DateField(label: 'Data', value: data, obrigatorio: true, onChanged: (x) => set(() => data = x!)),
              TextField(textCapitalization: TextCapitalization.sentences, controller: obs, decoration: const InputDecoration(labelText: 'Observação (ex.: saque para pagar diaristas)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Transferir')),
          ],
        ),
      ),
    );
    final v = lerNumero(valor.text);
    if (ok == true && v != null && v > 0 && de != para) {
      await transferir(de: de, para: para, valor: v, data: data, obs: nulo(obs.text));
    } else if (ok == true && context.mounted) {
      avisar(context, de == para ? 'Escolha contas diferentes.' : 'Informe o valor.');
    }
    valor.dispose();
    obs.dispose();
  }

  Future<void> _saldoInicial(BuildContext context, int conta, String nome) async {
    final ctl = TextEditingController(text: numeroBr(saldosIniciais()['$conta'] ?? 0, casas: 2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Saldo inicial · $nome'),
        content: TextField(
          controller: ctl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          decoration: const InputDecoration(labelText: 'Saldo antes do primeiro lançamento', prefixText: r'R$ '),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) {
      await salvarSaldoInicial(conta, lerNumero(ctl.text) ?? 0);
    }
    ctl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Saldo em Caixa',
      atalhosTopo: false, // sobra lugar para o nome da tela no celular
      fab: FloatingActionButton.extended(
          heroTag: null, onPressed: () => _transferir(context), icon: const Icon(Icons.swap_horiz), label: const Text('Transferir')),
      corpo: AoMudar<(Map<int, double>, List<Reg>)>(
        carregar: () async {
          await sincronizarGadoNasContas(); // gado comprado e vendido no caixa
          return (saldos(), transferencias());
        },
        builder: (context, d) {
          final (s, ts) = d;
          final nomes = contasDeDinheiro();
          final total = s.values.fold<double>(0, (a, b) => a + b);
          final mes = hojeIso().substring(0, 7);
          final m = movimentoDoMes(mes);
          final meses = caixaPorMes();
          final cor = total < 0 ? GraficoLucro.vermelho : const Color(0xFF1565C0);
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 88), children: [
            Card(
              color: cor,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(Icons.account_balance_wallet, color: Colors.white),
                    SizedBox(width: 8),
                    Text('Saldo em Caixa hoje', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 6),
                  Text(moeda(total), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('Dinheiro em mãos + bancos · ${txt(Db.registro('propriedades', Db.pid)?['nome'])}',
                      style: TextStyle(color: Colors.white.withValues(alpha: .9), fontSize: 13)),
                ]),
              ),
            ),
            const AvisosDoCaixa(),
            Row(children: [
              Expanded(child: _Movimento('Entrou no mês', m.entrou, Icons.arrow_downward, Colors.green.shade700)),
              Expanded(child: _Movimento('Saiu no mês', m.saiu, Icons.arrow_upward, Colors.red.shade700)),
            ]),
            const SizedBox(height: 4),
            const Text('Saldo inicial + recebido − pago ± transferências. Gado, funcionários e máquinas entram sozinhos. '
                'Toque numa conta para acertar o saldo inicial e bater com o extrato.',
                style: TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            for (final e in nomes.entries)
              Card(
                child: ListTile(
                  leading: Icon(e.key == 0 ? Icons.payments_outlined : Icons.account_balance),
                  title: Text(e.value),
                  trailing: Text(moeda(s[e.key] ?? 0),
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: (s[e.key] ?? 0) < 0 ? GraficoLucro.vermelho : null)),
                  onTap: () => _saldoInicial(context, e.key, e.value),
                ),
              ),
            if (nomes.length == 1)
              const Text('Cadastre as contas do banco em Exportações › Dados do LCDPR para ver o saldo de cada uma.',
                  style: TextStyle(fontSize: 13)),
            if (meses.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('Lançamentos por mês', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              // O mês mais novo já vem aberto; os outros abrem com um toque.
              for (final (i, x) in meses.take(_mesesNaTela).indexed) _MesDoCaixa(x, aberto: i == 0),
              if (meses.length > _mesesNaTela)
                TextButton.icon(
                  icon: const Icon(Icons.expand_more),
                  label: const Text('Ver meses mais antigos'),
                  onPressed: () => setState(() => _mesesNaTela += 12),
                ),
            ],
            const SizedBox(height: 12),
            const Text('Mais do caixa', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const AtalhosDoCaixa(),
            if (ts.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('Transferências', style: TextStyle(fontWeight: FontWeight.w700)),
              for (final t in ts)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.swap_horiz),
                  title: Text('${nomes[t['de']] ?? 'Conta ${t['de']}'} → ${nomes[t['para']] ?? 'Conta ${t['para']}'}'),
                  subtitle: Text([br(t['data']), if (txt(t['obs']).isNotEmpty) txt(t['obs'])].join(' · ')),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(moeda(t['valor'] as num?)),
                    IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => apagarTransferencia(t['id']!)),
                  ]),
                ),
            ],
          ]);
        },
      ),
    );
  }
}

/// Cartão de um mês: nome e resumo; aberto, mostra os lançamentos. A [chave] guarda o aberto e fechado.
class CartaoDoMes extends StatelessWidget {
  CartaoDoMes(String chave, {required this.nome, required this.resumo, required this.aberto, required this.itens})
      : super(key: PageStorageKey('$chave-${Db.pid}'));
  final String nome;
  final Widget resumo;
  final bool aberto;
  final List<Widget> itens;

  static const forte = TextStyle(fontSize: 13, fontWeight: FontWeight.w700);
  static const azul = Color(0xFF0D47A1);

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          initiallyExpanded: aberto,
          backgroundColor: const Color(0xFFE3F2FD),
          collapsedBackgroundColor: const Color(0xFFE3F2FD),
          shape: const Border(),
          title: Text(nome, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: azul)),
          subtitle: resumo,
          children: [for (final x in itens) Material(color: Theme.of(context).cardColor, child: x)],
        ),
      );
}

/// Um mês do Saldo em Caixa: o que entrou, saiu e o saldo no fim.
class _MesDoCaixa extends StatelessWidget {
  const _MesDoCaixa(this.m, {required this.aberto});
  final MesDoCaixa m;
  final bool aberto;

  @override
  Widget build(BuildContext context) => CartaoDoMes(
        'caixa-${m.mes}',
        nome: m.nome,
        aberto: aberto,
        resumo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 12, children: [
            Text('Entrou ${moeda(m.entrou)}', style: CartaoDoMes.forte.copyWith(color: Colors.green[800])),
            Text('Saiu ${moeda(m.saiu)}', style: CartaoDoMes.forte.copyWith(color: Colors.red[800])),
          ]),
          Text('Saldo no fim do mês ${moeda(m.saldoFim)}',
              style: CartaoDoMes.forte.copyWith(color: m.saldoFim < 0 ? GraficoLucro.vermelho : CartaoDoMes.azul)),
        ]),
        itens: [for (final (c, depois) in m.lancamentos) _LancamentoDoCaixa(c, depois)],
      );
}

/// Um lançamento: em destaque, o fornecedor, funcionário, prestador ou comprador; embaixo, o que foi.
/// Sem nome, a descrição fica em destaque.
class _LancamentoDoCaixa extends StatelessWidget {
  const _LancamentoDoCaixa(this.c, this.depois);
  final Reg c;
  final double depois;

  @override
  Widget build(BuildContext context) {
    final receita = c['tipo'] == 'Receita';
    final nome = txt(c['participante']).trim();
    final oQue = txt(c['descricao']).trim().isEmpty ? txt(c['categoria']) : txt(c['descricao']).trim();
    return ListTile(
      dense: true,
      leading: Icon(receita ? Icons.arrow_downward : Icons.arrow_upward, color: receita ? Colors.green : Colors.red),
      title: Text(nome.isEmpty ? oQue : nome,
          maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (nome.isNotEmpty && oQue.isNotEmpty && oQue.toLowerCase() != nome.toLowerCase())
          Text(oQue, maxLines: 1, overflow: TextOverflow.ellipsis),
        Text('${br(c['pago_em'])} · saldo ${moeda(depois)}'),
      ]),
      trailing: Text('${receita ? '+' : '−'} ${moeda(c['valor'] as num?)}',
          style: TextStyle(fontWeight: FontWeight.w700, color: receita ? Colors.green[800] : Colors.red[800])),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ContaFormPage(conta: c))),
    );
  }
}

class _Movimento extends StatelessWidget {
  const _Movimento(this.titulo, this.valor, this.icone, this.cor);
  final String titulo;
  final double valor;
  final IconData icone;
  final Color cor;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Icon(icone, color: cor),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(moeda(valor), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: cor)),
                ),
                Text(titulo, style: const TextStyle(fontSize: 13)),
              ]),
            ),
          ]),
        ),
      );
}

// ---------- 80. Orçamento do mês ----------

class OrcamentoPage extends StatefulWidget {
  const OrcamentoPage({super.key});

  @override
  State<OrcamentoPage> createState() => _OrcamentoPageState();
}

class _OrcamentoPageState extends State<OrcamentoPage> {
  String mes = hojeIso().substring(0, 7);

  Future<void> _limite(String cat) async {
    final ctl = TextEditingController(text: orcamento()[cat] == null ? '' : numeroBr(orcamento()[cat]!, casas: 2));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(cat),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Limite por mês (vazio = sem limite)', prefixText: r'R$ '),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) {
      final o = {...orcamento()};
      final v = lerNumero(ctl.text);
      if (v == null || v <= 0) {
        o.remove(cat);
      } else {
        o[cat] = v;
      }
      await salvarOrcamento(o);
    }
    ctl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Orçamento do mês')),
      body: AoMudar<List<LinhaOrcamento>>(
        carregar: () async => orcamentoDoMes(mes),
        builder: (context, linhas) {
          final com = {for (final l in linhas) l.categoria: l};
          return ListView(padding: const EdgeInsets.all(12), children: [
            Row(children: [
              IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => mes = _mesMais(mes, -1))),
              Expanded(child: Text(_nomeMes(mes), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
              IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => mes = _mesMais(mes, 1))),
            ]),
            const Text('Toque numa categoria para pôr o limite do mês. O Eito avisa na tela de contas quando passar.',
                style: TextStyle(fontSize: 13)),
            for (final cat in categoriasDe(false))
              () {
                final l = com[cat];
                return ListTile(
                  title: Text(cat),
                  subtitle: l == null
                      ? const Text('Sem limite')
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const SizedBox(height: 4),
                          LinearProgressIndicator(
                            value: (l.pct / 100).clamp(0, 1),
                            color: l.passou ? GraficoLucro.vermelho : (l.pct > 80 ? Colors.orange : GraficoLucro.verde),
                          ),
                          const SizedBox(height: 2),
                          Text('${moeda(l.gasto)} de ${moeda(l.limite)} (${l.pct.toStringAsFixed(0)}%)'),
                        ]),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _limite(cat),
                );
              }(),
          ]);
        },
      ),
    );
  }
}

// ---------- 78. Resultado por atividade ----------

class AtividadesPage extends StatefulWidget {
  const AtividadesPage({super.key});

  @override
  State<AtividadesPage> createState() => _AtividadesPageState();
}

class _AtividadesPageState extends State<AtividadesPage> {
  int ano = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Resultado por atividade')),
      body: AoMudar<Map<String, ({double receitas, double despesas})>>(
        carregar: () async => resultadoPorAtividade(ano),
        builder: (context, r) => ListView(padding: const EdgeInsets.all(12), children: [
          Row(children: [
            IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => ano--)),
            Expanded(child: Text('$ano', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
            IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => setState(() => ano++)),
          ]),
          const Text('Contas pagas do ano, pela atividade escolhida no lançamento (cria, recria, engorda, leite ou geral).',
              style: TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          if (r.isEmpty)
            const Text('Nenhuma conta paga neste ano.')
          else ...[
            GraficoLucro([for (final a in atividades) if (r[a] != null) (rotulo: a, valor: r[a]!.receitas - r[a]!.despesas)]),
            const SizedBox(height: 8),
            for (final a in atividades)
              if (r[a] != null)
                Info(a, 'recebeu ${moeda(r[a]!.receitas)} · gastou ${moeda(r[a]!.despesas)}'),
          ],
        ]),
      ),
    );
  }
}

// ---------- 74 e 87. Categorias e fechar o mês ----------

class AjustesContasPage extends StatelessWidget {
  const AjustesContasPage({super.key});

  Future<void> _nova(BuildContext context, bool receita) async {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(receita ? 'Nova categoria de receita' : 'Nova categoria de despesa'),
        content: TextField(controller: ctl, autofocus: true, textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nome')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Criar')),
        ],
      ),
    );
    if (ok == true) await criarCategoria(receita, ctl.text);
    ctl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Categorias e fechar o mês')),
      body: AoMudar<Reg>(
        carregar: () async => ajustesContas(),
        builder: (context, aj) {
          final fechado = mesFechadoAte();
          final mesPassado = _mesMais(hojeIso().substring(0, 7), -1);
          List<Widget> grupo(bool receita) {
            final base = receita ? categoriasReceita : categoriasDespesa;
            return [
              for (final c in categoriasDe(receita))
                ListTile(
                  dense: true,
                  title: Text(c),
                  trailing: base.contains(c)
                      ? null
                      : IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => apagarCategoria(receita, c)),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                    icon: const Icon(Icons.add), label: const Text('Criar categoria'), onPressed: () => _nova(context, receita)),
              ),
            ];
          }

          return ListView(padding: const EdgeInsets.all(12), children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Fechar o mês', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(fechado == null
                      ? 'Nenhum mês fechado. Depois que o contador conferir, feche o mês: as contas dele não podem mais ser mudadas.'
                      : 'Fechado até ${_nomeMes(fechado)}. As contas até esse mês não podem ser lançadas, mudadas nem apagadas.'),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    if (Db.ehDono)
                      FilledButton(
                        onPressed: () async {
                          if (await confirmar(context, 'Fechar até ${_nomeMes(mesPassado)}?',
                              'As contas até o fim desse mês ficam travadas.', ok: 'Fechar')) {
                            await fecharMes(mesPassado);
                          }
                        },
                        child: Text('Fechar até ${_nomeMes(mesPassado)}'),
                      ),
                    if (Db.ehDono && fechado != null)
                      OutlinedButton(
                        onPressed: () => fecharMes(null),
                        child: const Text('Reabrir os meses'),
                      ),
                    if (!Db.ehDono) const Text('Só o dono fecha ou reabre o mês.', style: TextStyle(fontSize: 13)),
                  ]),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            const Text('Categorias de despesa', style: TextStyle(fontWeight: FontWeight.w700)),
            ...grupo(false),
            const Divider(),
            const Text('Categorias de receita', style: TextStyle(fontWeight: FontWeight.w700)),
            ...grupo(true),
          ]);
        },
      ),
    );
  }
}

// ---------- 85. Aprovar contas ----------

class AprovarContasPage extends StatelessWidget {
  const AprovarContasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Aprovar contas')),
      body: AoMudar<List<Reg>>(
        carregar: () async => contasParaAprovar(),
        builder: (context, l) => ListView(padding: const EdgeInsets.all(12), children: [
          const Text('Contas lançadas pelo gerente ou pelo contador. Só entram no resultado e no LCDPR depois de aprovadas.',
              style: TextStyle(fontSize: 13)),
          if (l.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('Nada esperando aprovação.')),
          for (final c in l)
            Card(
              child: ListTile(
                title: Text(txt(c['descricao']).isEmpty ? txt(c['categoria']) : txt(c['descricao'])),
                subtitle: Text([
                  '${c['tipo']} · ${moeda(c['valor'] as num?)}',
                  'vence ${br(c['vencimento'])}',
                  if (txt(c['criado_nome']).isNotEmpty) 'por ${c['criado_nome']}',
                ].join(' · ')),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ContaFormPage(conta: c))),
                trailing: FilledButton(onPressed: () => aprovarConta(c), child: const Text('Aprovar')),
              ),
            ),
          if (l.length > 1)
            Padding(
              padding: const EdgeInsets.all(8),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.done_all),
                label: Text('Aprovar todas (${l.length})'),
                onPressed: () async {
                  for (final c in l) {
                    await aprovarConta(c);
                  }
                },
              ),
            ),
        ]),
      ),
    );
  }
}
