import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/financeiro.dart' show sincronizarGadoNasContas;
import '../dados/funcionarios.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart';
import 'conta_colada.dart' show abrirContaLancada;
import 'custos.dart' show oferecerApagarContasDoCusto;
import 'recibo_funcionario.dart';

String _mesAtual() => hojeIso().substring(0, 7);

/// Funcionários: diárias, salários, adiantamentos e pagamentos (custo de mão de obra).
class FuncionariosPage extends StatelessWidget {
  const FuncionariosPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Funcionários',
      fab: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Funcionário'),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FuncionarioFormPage())),
      ),
      corpo: AoMudar<List<Reg>>(
        carregar: () async => funcionarios(),
        builder: (context, l) {
          if (l.isEmpty) return Vazio('Cadastre quem trabalha na fazenda para lançar diárias e pagamentos.', icone: Icons.badge_outlined, botao: 'Cadastrar funcionário', onBotao: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FuncionarioFormPage())));
          final mes = _mesAtual();
          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(child: Kpi('Folha paga no ano', moeda(folhaDoAno(int.parse(hojeIso().substring(0, 4)))), icone: Icons.payments_outlined)),
                Expanded(child: Kpi('Ativos', '${l.where((f) => f['ativo'] != false).length}', icone: Icons.badge_outlined)),
              ]),
            ),
            for (final f in l)
              Builder(builder: (context) {
                final c = contaDoMes(f, mes);
                return ListTile(
                  leading: Icon(Icons.person, color: f['ativo'] == false ? Colors.grey : Cores.olivaEscuro),
                  title: Text(txt(f['nome']), style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([
                    vinculoDe(f),
                    txt(f['funcao']),
                    if (f['forma'] == 'Diária' && f['diaria'] is num) 'diária ${moeda(f['diaria'] as num)}',
                    if (f['forma'] != 'Diária' && f['salario'] is num) 'salário ${moeda(f['salario'] as num)}',
                    if (f['ativo'] == false) 'desligado',
                  ].where((t) => t.isNotEmpty).join(' · ')),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(c.saldo > 0 ? 'a pagar ${moeda(c.saldo)}' : (c.saldo < 0 ? 'adiantado ${moeda(-c.saldo)}' : 'em dia'),
                        style: TextStyle(fontWeight: FontWeight.w700, color: c.saldo > 0 ? Cores.alerta : null)),
                    const Text('neste mês', style: TextStyle(fontSize: 12, color: Colors.black54)),
                  ]),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FuncionarioPage(id: f['id'] as int))),
                );
              }),
          ]);
        },
      ),
    );
  }
}

class FuncionarioFormPage extends StatefulWidget {
  const FuncionarioFormPage({super.key, this.funcionario});
  final Reg? funcionario;

  @override
  State<FuncionarioFormPage> createState() => _FuncionarioFormPageState();
}

class _FuncionarioFormPageState extends State<FuncionarioFormPage> {
  late final f = widget.funcionario;
  late final nome = TextEditingController(text: txt(f?['nome']));
  late final funcao = TextEditingController(text: txt(f?['funcao']));
  late final documento = TextEditingController(text: txt(f?['documento']));
  late final telefone = TextEditingController(text: txt(f?['telefone']));
  late String vinculo = f == null ? vinculoFixo : vinculoDe(f!);
  late String forma = formasPagamento.contains(f?['forma']) ? f!['forma'] as String : 'Mensal';
  late final salario = TextEditingController(text: f?['salario'] is num ? numeroBr((f!['salario'] as num).toDouble(), casas: 2) : '');
  late final diaria = TextEditingController(text: f?['diaria'] is num ? numeroBr((f!['diaria'] as num).toDouble(), casas: 2) : '');
  late String? admissao = f?['admissao'] as String?;
  late bool ativo = f?['ativo'] != false;

  @override
  void dispose() {
    for (final c in [nome, funcao, documento, telefone, salario, diaria]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _salvar() async {
    if (nome.text.trim().isEmpty) {
      avisar(context, 'Informe o nome.');
      return;
    }
    await salvarFuncionario({
      'nome': nome.text.trim(),
      'funcao': nulo(funcao.text),
      'documento': nulo(documento.text),
      'vinculo': vinculo,
      'telefone': nulo(telefone.text),
      'forma': forma,
      'salario': lerNumero(salario.text),
      'diaria': lerNumero(diaria.text),
      'admissao': admissao,
      'ativo': ativo,
    }, id: f?['id'] as int?);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text(f == null ? 'Novo funcionário' : 'Editar funcionário')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        campoTexto(nome, 'Nome', foco: f == null),
        gap,
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: vinculoFixo, label: Text('Fixo (contrato)')),
            ButtonSegment(value: vinculoTemporario, label: Text(vinculoTemporario)),
          ],
          selected: {vinculo},
          onSelectionChanged: (s) => setState(() {
            vinculo = s.first;
            // Quem já tem valor combinado fica como está.
            if (salario.text.isEmpty && diaria.text.isEmpty) forma = vinculo == vinculoFixo ? 'Mensal' : 'Diária';
          }),
        ),
        gap,
        campoTexto(funcao, 'Função (vaqueiro, tratorista, gerente…)'),
        if (vinculo == vinculoTemporario)
          Wrap(spacing: 8, children: [
            for (final x in funcoesTemporarias)
              if (x != 'Outro') ActionChip(label: Text(x), onPressed: () => setState(() => funcao.text = x)),
          ]),
        gap,
        campoTexto(documento, 'CPF'),
        gap,
        campoTexto(telefone, 'Telefone'),
        gap,
        DateField(label: 'Admissão', value: admissao, onChanged: (v) => setState(() => admissao = v), permitirFuturo: false),
        gap,
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'Mensal', label: Text('Salário mensal')), ButtonSegment(value: 'Diária', label: Text('Diarista'))],
          selected: {forma},
          onSelectionChanged: (s) => setState(() => forma = s.first),
        ),
        gap,
        if (forma == 'Mensal') campoTexto(salario, 'Salário', numero: true, sufixo: 'R\$') else campoTexto(diaria, 'Valor da diária', numero: true, sufixo: 'R\$'),
        if (f != null) SwitchListTile(value: ativo, onChanged: (v) => setState(() => ativo = v), title: const Text('Trabalha na fazenda')),
        const SizedBox(height: 24),
        BotaoSalvar(onPressed: _salvar),
      ]),
    ));
  }
}

class FuncionarioPage extends StatelessWidget {
  const FuncionarioPage({super.key, required this.id});
  final int id;

  Future<void> _lancar(BuildContext context, Reg f, {bool diarias = false}) async {
    var tipo = diarias ? diariasTrabalhadas : (f['forma'] == 'Diária' ? 'Diárias pagas' : 'Salário');
    var data = hojeIso();
    final dias = TextEditingController();
    final valor = TextEditingController(
        text: !diarias && f['forma'] != 'Diária' && f['salario'] is num ? numeroBr((f['salario'] as num).toDouble(), casas: 2) : '');
    final obs = TextEditingController();
    final diaria = (f['diaria'] as num?)?.toDouble();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(diarias ? 'Diárias trabalhadas' : 'Pagamento · ${f['nome']}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (!diarias) escolha('Tipo', tipo, tiposPagamento, (v) => set(() => tipo = v ?? tipo)),
                gap,
                DateField(label: 'Data', value: data, onChanged: (v) => set(() => data = v ?? data)),
                if (diarias) ...[
                  gap,
                  TextField(
                    controller: dias,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Dias trabalhados'),
                    onChanged: (t) {
                      final n = lerNumero(t);
                      if (n != null && diaria != null) valor.text = numeroBr(n * diaria, casas: 2);
                    },
                  ),
                ],
                gap,
                campoTexto(valor, diarias ? 'Valor devido' : 'Valor pago', numero: true, sufixo: 'R\$'),
                gap,
                campoTexto(obs, 'Observação'),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Lançar')),
          ],
        ),
      ),
    );
    if (ok == true && lerNumero(valor.text) != null) {
      await lancarPagamento(f, {
        'tipo': tipo,
        'data': data,
        'dias': diarias ? lerNumero(dias.text) : null,
        'valor': lerNumero(valor.text),
        'obs': nulo(obs.text),
      });
      await sincronizarGadoNasContas(); // entra em Despesas e Pagamentos
    }
    for (final x in [dias, valor, obs]) {
      x.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AoMudar<Reg?>(
      carregar: () async => Db.registro('funcionarios', id),
      builder: (context, f) {
        if (f == null) return Scaffold(appBar: AppBar(), body: const Vazio('Funcionário não encontrado.'));
        final c = contaDoMes(f, _mesAtual());
        final l = lancamentosDe(id);
        return Scaffold(
          appBar: AppBar(title: Text(txt(f['nome'])), actions: [
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FuncionarioFormPage(funcionario: f))),
            ),
          ]),
          body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(child: Kpi('Devido (mês)', moeda(c.devido))),
                Expanded(child: Kpi('Pago (mês)', moeda(c.pago))),
                Expanded(child: Kpi('Saldo', moeda(c.saldo), cor: c.saldo > 0 ? Cores.alerta : null)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                if (f['forma'] == 'Diária')
                  FilledButton.tonalIcon(
                      onPressed: () => _lancar(context, f, diarias: true),
                      icon: const Icon(Icons.event_available),
                      label: const Text('Diárias trabalhadas')),
                FilledButton.icon(onPressed: () => _lancar(context, f), icon: const Icon(Icons.payments_outlined), label: const Text('Pagamento')),
              ]),
            ),
            const Secao('Lançamentos'),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text('Junta as despesas pagas em Mão de obra e Vale com este nome.', style: TextStyle(fontSize: 13)),
            ),
            if (l.isEmpty) const Vazio('Nenhum lançamento.', icone: Icons.receipt_long_outlined),
            for (final p in l)
              ListTile(
                leading: Icon(p['tipo'] == diariasTrabalhadas ? Icons.event_available : Icons.payments_outlined),
                title: Text('${txt(p['tipo'])} · ${br(p['data'])}'),
                subtitle: Text([
                  if (p['dias'] is num) '${numeroBr((p['dias'] as num).toDouble(), casas: 1)} dias',
                  if (p['valor'] is num) moeda(p['valor'] as num),
                  txt(p['obs']),
                ].where((t) => t.isNotEmpty).join(' · ')),
                // Veio de Despesas: altera ou exclui na ficha da despesa.
                onTap: p['conta_id'] is int ? () => abrirContaLancada(context, p['conta_id'] as int) : null,
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (p['tipo'] != diariasTrabalhadas && p['valor'] is num)
                    IconButton(
                      tooltip: 'Recibo para assinar',
                      icon: const Icon(Icons.draw_outlined, color: Color(0xFF283593)),
                      onPressed: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => ReciboFuncionarioPage(funcionario: f, pagamento: p))),
                    ),
                  p['conta_id'] is int
                    ? IconButton(
                        tooltip: 'Alterar a despesa',
                        icon: const Icon(Icons.edit, color: Color(0xFF1565C0)),
                        onPressed: () => abrirContaLancada(context, p['conta_id'] as int),
                      )
                    : IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          if (await confirmar(context, 'Excluir o lançamento?', 'O custo de mão de obra ligado a ele também sai.', ok: 'Excluir')) {
                            await excluirPagamento(p);
                            if (context.mounted) await oferecerApagarContasDoCusto(context, (p['custo_id'] as num?)?.toInt());
                          }
                        },
                      ),
                ]),
              ),
          ]),
        );
      },
    );
  }
}
