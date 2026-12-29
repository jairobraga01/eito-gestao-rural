import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/financeiro.dart' show sincronizarGadoNasContas;
import '../dados/ferias.dart' show temFerias;
import '../dados/folha.dart';
import '../dados/funcionarios.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart';
import 'conta_colada.dart' show abrirContaLancada;
import 'custos.dart' show oferecerApagarContasDoCusto;
import 'ferias.dart';
import 'folha.dart';
import 'recibo_funcionario.dart';

String _mesAtual() => hojeIso().substring(0, 7);

const _azul = Color(0xFF1565C0), _ciano = Color(0xFF00838F);

void _abrir(BuildContext context, Widget tela) => Navigator.push(context, MaterialPageRoute(builder: (_) => tela));

/// Funcionários: diárias, salários, adiantamentos e pagamentos (custo de mão de obra).
class FuncionariosPage extends StatelessWidget {
  const FuncionariosPage({super.key});

  @override
  Widget build(BuildContext context) => const _ListaPessoas(prestador: false);
}

/// Prestadores de serviço (fretista, veterinário...): os pagamentos e o recibo, fora da folha.
class PrestadoresPage extends StatelessWidget {
  const PrestadoresPage({super.key});

  @override
  Widget build(BuildContext context) => const _ListaPessoas(prestador: true);
}

class _ListaPessoas extends StatelessWidget {
  const _ListaPessoas({required this.prestador});
  final bool prestador;

  @override
  Widget build(BuildContext context) {
    final icone = prestador ? Icons.handyman_outlined : Icons.badge_outlined, cor = prestador ? _ciano : _azul;
    void cadastrar() => _abrir(context, FuncionarioFormPage(prestador: prestador));
    return Pagina(
      titulo: prestador ? 'Prestadores de Serviço' : 'Funcionários',
      fab: FloatingActionButton.extended(
        heroTag: null,
        backgroundColor: cor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt),
        label: Text(prestador ? 'Prestador' : 'Funcionário'),
        onPressed: cadastrar,
      ),
      corpo: AoMudar<List<Reg>>(
        carregar: () async => prestador ? prestadores() : funcionarios(),
        builder: (context, l) {
          final ano = int.parse(hojeIso().substring(0, 4)), mes = _mesAtual();
          final outros = prestador ? 0 : prestadores().length;
          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            if (l.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(child: prestador
                      ? Kpi('Pago no ano', moeda(pagoPrestadoresNoAno(ano)), icone: Icons.payments_outlined)
                      : Kpi('Folha paga no ano', moeda(folhaDoAno(ano)), icone: Icons.payments_outlined)),
                  Expanded(child: Kpi('Ativos', '${l.where((f) => f['ativo'] != false).length}', icone: icone)),
                ]),
              ),
            if (!prestador && l.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B8A4B), foregroundColor: Colors.white),
                  icon: const Icon(Icons.send),
                  label: const Text('Folha para o contador'),
                  onPressed: () => _abrir(context, const FolhaMesPage()),
                ),
              ),
            if (!prestador && l.any(temFerias))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF00796B), foregroundColor: Colors.white),
                  icon: const Icon(Icons.beach_access_outlined),
                  label: const Text('Férias'),
                  onPressed: () => _abrir(context, const FeriasPage()),
                ),
              ),
            if (outros > 0)
              Padding(
                padding: EdgeInsets.fromLTRB(16, l.isEmpty ? 12 : 0, 16, 8),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _ciano, foregroundColor: Colors.white),
                  icon: const Icon(Icons.handyman_outlined),
                  label: Text('Prestadores de Serviço ($outros)'),
                  onPressed: () => _abrir(context, const PrestadoresPage()),
                ),
              ),
            if (l.isEmpty)
              Vazio(
                prestador
                    ? 'Cadastre o fretista, o veterinário e outros que prestam serviço por conta própria.'
                    : 'Cadastre quem trabalha na fazenda para lançar diárias e pagamentos.',
                icone: icone,
                botao: prestador ? 'Cadastrar prestador' : 'Cadastrar funcionário',
                onBotao: cadastrar,
              ),
            for (final f in l)
              Builder(builder: (context) {
                final c = contaDoMes(f, mes);
                // Prestador não tem conta todo mês: mostra o que já recebeu no ano.
                final (valor, quando) = c.saldo > 0
                    ? ('a pagar ${moeda(c.saldo)}', 'neste mês')
                    : c.saldo < 0
                        ? ('adiantado ${moeda(-c.saldo)}', 'neste mês')
                        : prestador
                            ? (moeda(pagoNoAno(f, ano)), 'pago no ano')
                            : ('em dia', 'neste mês');
                return ListTile(
                  leading: Icon(Icons.person, color: f['ativo'] == false ? Colors.grey : cor),
                  title: Text(txt(f['nome']), style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text([
                    vinculoEFuncao(f),
                    if (f['forma'] == 'Diária' && f['diaria'] is num) '${_nomeDoValor(vinculoDe(f)).toLowerCase()} ${moeda(f['diaria'] as num)}',
                    if (f['forma'] != 'Diária' && f['salario'] is num) 'salário ${moeda(f['salario'] as num)}',
                    if (diasDoContratoCurto(f, hojeIso()) != null && f['ativo'] != false) 'contrato curto até ${br(limiteContratoCurto(f))}',
                    if (f['ativo'] == false) f['desligado_em'] == null ? 'desligado' : 'desligado em ${br(f['desligado_em'])}',
                  ].join(' · ')),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(valor, style: TextStyle(fontWeight: FontWeight.w700, color: c.saldo > 0 ? Cores.alerta : null)),
                    Text(quando, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ]),
                  onTap: () => _abrir(context, FuncionarioPage(id: f['id'] as int)),
                );
              }),
          ]);
        },
      ),
    );
  }
}

/// O que é o campo 'diaria' de cada um.
String _nomeDoValor(String vinculo) => switch (vinculo) {
      vinculoHorista => 'Hora',
      vinculoTarefeiro => 'Tarefa',
      vinculoPrestador => 'Serviço',
      _ => 'Diária',
    };

class FuncionarioFormPage extends StatefulWidget {
  const FuncionarioFormPage({super.key, this.funcionario, this.prestador = false, this.funcao = ''});
  final Reg? funcionario;

  /// Cadastro novo já como prestador de serviço.
  final bool prestador;

  /// Função já preenchida no cadastro novo.
  final String funcao;

  @override
  State<FuncionarioFormPage> createState() => _FuncionarioFormPageState();
}

class _FuncionarioFormPageState extends State<FuncionarioFormPage> {
  late final f = widget.funcionario;
  late final nome = TextEditingController(text: txt(f?['nome']));
  late final funcao = TextEditingController(text: f == null ? widget.funcao : txt(f!['funcao']));
  late final documento = TextEditingController(text: txt(f?['documento']));
  late final telefone = TextEditingController(text: txt(f?['telefone']));
  late String vinculo = f == null ? (widget.prestador ? vinculoPrestador : vinculoCarteira) : vinculoDe(f!);
  late String forma = formasPagamento.contains(f?['forma']) ? f!['forma'] as String : (widget.prestador ? 'Diária' : 'Mensal');
  bool get prestador => vinculo == vinculoPrestador;
  late final salario = TextEditingController(text: f?['salario'] is num ? numeroBr((f!['salario'] as num).toDouble(), casas: 2) : '');
  late final diaria = TextEditingController(text: f?['diaria'] is num ? numeroBr((f!['diaria'] as num).toDouble(), casas: 2) : '');
  late String? admissao = f?['admissao'] as String?;
  late bool ativo = f?['ativo'] != false;
  late String? desligadoEm = f?['desligado_em'] as String?;
  late bool contratoCurto = f?['contrato_curto'] == true;
  late final diasAntes = TextEditingController(text: txt(f?['curto_dias_antes']));

  @override
  void dispose() {
    for (final c in [nome, funcao, documento, telefone, salario, diaria, diasAntes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _salvar() async {
    if (nome.text.trim().isEmpty) {
      avisar(context, 'Informe o nome.');
      return;
    }
    if (contratoCurto && !prestador && admissao == null) {
      avisar(context, 'Informe a admissão para o Eito contar os 2 meses do contrato curto.');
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
      'contrato_curto': contratoCurto && !prestador ? true : null,
      'curto_dias_antes': contratoCurto && !prestador ? int.tryParse(diasAntes.text.trim()) : null,
      'ativo': ativo,
      'desligado_em': ativo ? null : desligadoEm,
    }, id: f?['id'] as int?);
    if (mounted) Navigator.pop(context);
  }

  void _trocar(String novo) => setState(() {
        vinculo = novo;
        forma = novo == vinculoCarteira ? 'Mensal' : 'Diária';
      });

  Widget _opcao(String nome, Color cor, {required bool marcada, required VoidCallback onTap}) => ChoiceChip(
        label: Text(nome),
        selected: marcada,
        selectedColor: cor,
        checkmarkColor: Colors.white,
        labelStyle: TextStyle(color: marcada ? Colors.white : cor),
        side: BorderSide(color: cor),
        onSelected: (_) {
          if (!marcada) onTap();
        },
      );

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text('${f == null ? 'Novo' : 'Editar'} ${prestador ? 'prestador' : 'funcionário'}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        campoTexto(nome, 'Nome', foco: f == null),
        gap,
        Wrap(spacing: 8, children: [
          _opcao('Funcionário', _azul, marcada: !prestador, onTap: () => _trocar(vinculoDiarista)),
          _opcao(vinculoPrestador, _ciano, marcada: prestador, onTap: () => _trocar(vinculoPrestador)),
        ]),
        if (!prestador)
          Wrap(spacing: 8, children: [
            for (final v in vinculosFuncionario)
              _opcao(v, const Color(0xFFBF5B00), marcada: vinculo == v, onTap: () => _trocar(v)),
          ]),
        gap,
        campoTexto(funcao, prestador ? 'Serviço (fretista, veterinário…)' : 'Função (vaqueiro, tratorista, gerente…)'),
        if (prestador)
          Wrap(spacing: 8, children: [
            for (final x in servicosPrestador) ActionChip(label: Text(x), onPressed: () => setState(() => funcao.text = x)),
          ]),
        gap,
        campoTexto(documento, prestador ? 'CPF ou CNPJ' : 'CPF'),
        gap,
        campoTexto(telefone, 'Telefone'),
        gap,
        if (!prestador) ...[
          DateField(label: 'Admissão', value: admissao, onChanged: (v) => setState(() => admissao = v), permitirFuturo: false),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: contratoCurto,
            onChanged: (v) => setState(() => contratoCurto = v),
            title: const Text('Contrato curto'),
            subtitle: const Text('Trabalho temporário de até 2 meses em 1 ano. O Eito conta os dias e avisa antes do limite.'),
          ),
          if (contratoCurto) campoTexto(diasAntes, 'Dias já trabalhados antes, em 1 ano', numero: true),
          gap,
        ],
        // Os outros recebem pelo que fizeram; o cadastro antigo com salário continua.
        if (vinculo == vinculoCarteira || forma == 'Mensal') SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'Mensal', label: Text('Salário mensal')), ButtonSegment(value: 'Diária', label: Text('Por dia'))],
          selected: {forma},
          onSelectionChanged: (s) => setState(() => forma = s.first),
        ),
        gap,
        if (forma == 'Mensal')
          campoTexto(salario, 'Salário', numero: true, sufixo: 'R\$')
        else if (!prestador)
          campoTexto(diaria, 'Valor da ${_nomeDoValor(vinculo).toLowerCase()}', numero: true, sufixo: 'R\$'),
        if (f != null) SwitchListTile(value: ativo, onChanged: (v) => setState(() {
          ativo = v;
          if (!v) desligadoEm ??= hojeIso();
        }), title: Text(prestador ? 'Presta serviço à fazenda' : 'Trabalha na fazenda')),
        if (f != null && !ativo && !prestador)
          DateField(label: 'Último dia de trabalho', value: desligadoEm, onChanged: (v) => setState(() => desligadoEm = v), permitirFuturo: false),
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
    final prestador = ehPrestador(f);
    var tipo = diarias
        ? diariasTrabalhadas
        : prestador
            ? 'Serviço'
            : (f['forma'] == 'Diária' && vinculoDe(f) != vinculoHorista && vinculoDe(f) != vinculoTarefeiro ? 'Diárias pagas' : 'Salário');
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
          title: Text(diarias ? trabalhoDe(f) : 'Pagamento · ${f['nome']}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (!diarias) escolha('Tipo', tipo, prestador ? tiposPagamentoPrestador : tiposPagamento, (v) => set(() => tipo = v ?? tipo)),
                gap,
                DateField(label: 'Data', value: data, onChanged: (v) => set(() => data = v ?? data)),
                if (diarias && !prestador) ...[
                  gap,
                  TextField(
                    controller: dias,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: switch (vinculoDe(f)) {
                      vinculoHorista => 'Horas',
                      vinculoTarefeiro => 'Quantas tarefas',
                      _ => 'Dias trabalhados',
                    }),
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
        'dias': diarias && !prestador ? lerNumero(dias.text) : null,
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
        if (f == null) return Scaffold(appBar: AppBar(), body: const Vazio('Cadastro não encontrado.'));
        final c = contaDoMes(f, _mesAtual());
        final l = lancamentosDe(id);
        final prestador = ehPrestador(f);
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
            if (f['contrato_curto'] == true && f['ativo'] != false) AvisoContratoCurto(f),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                if (f['forma'] == 'Diária')
                  FilledButton.tonalIcon(
                      onPressed: () => _lancar(context, f, diarias: true),
                      icon: const Icon(Icons.event_available),
                      label: Text(trabalhoDe(f))),
                FilledButton.icon(onPressed: () => _lancar(context, f), icon: const Icon(Icons.payments_outlined), label: const Text('Pagamento')),
                if (temFerias(f))
                  FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF00796B), foregroundColor: Colors.white),
                      onPressed: () => _abrir(context, FeriasFuncionarioPage(id: id)),
                      icon: const Icon(Icons.beach_access_outlined),
                      label: const Text('Férias')),
              ]),
            ),
            if (vinculoDe(f) == vinculoCarteira && f['forma'] != 'Diária' && f['ativo'] != false && ((f['salario'] as num?) ?? 0) > 0)
              CustoRealCard((f['salario'] as num).toDouble()),
            const Secao('Lançamentos por mês'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                  prestador
                      ? 'Junta todas as despesas pagas com este nome.'
                      : 'Junta as despesas pagas em Mão de obra e Vale com este nome.',
                  style: const TextStyle(fontSize: 13)),
            ),
            if (l.isEmpty) const Vazio('Nenhum lançamento.', icone: Icons.receipt_long_outlined),
            // O mês mais novo já vem aberto; os outros abrem com um toque.
            for (final (i, m) in porMes(l).indexed) _mes(context, f, m, aberto: i == 0),
          ]),
        );
      },
    );
  }

  Widget _mes(BuildContext context, Reg f, MesLancamentos m, {required bool aberto}) {
    const forte = TextStyle(fontSize: 14, fontWeight: FontWeight.w700);
    final cor = ehPrestador(f) ? _ciano : _azul;
    final fundo = Color.alphaBlend(cor.withValues(alpha: .12), Colors.white);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey('pagamentos-$id-${m.mes}'),
        initiallyExpanded: aberto,
        backgroundColor: fundo,
        collapsedBackgroundColor: fundo,
        shape: const Border(),
        title: Text(m.nome, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: cor)),
        subtitle: Wrap(spacing: 12, children: [
          Text('Pago ${moeda(m.pago)}', style: forte.copyWith(color: Cores.sucesso)),
          if (m.trabalhado > 0) Text('${trabalhoDe(f)} ${moeda(m.trabalhado)}', style: forte.copyWith(color: Cores.alerta)),
        ]),
        children: [
          for (final p in m.itens) Material(color: Theme.of(context).cardColor, child: _lancamento(context, f, p)),
        ],
      ),
    );
  }

  Widget _lancamento(BuildContext context, Reg f, Reg p) => ListTile(
      leading: Icon(p['tipo'] == diariasTrabalhadas ? Icons.event_available : Icons.payments_outlined),
      title: Text('${p['tipo'] == diariasTrabalhadas ? trabalhoDe(f) : txt(p['tipo'])} · ${br(p['data'])}'),
      subtitle: Text([
        if (p['dias'] is num) '${numeroBr((p['dias'] as num).toDouble(), casas: 1)} ${switch (vinculoDe(f)) { vinculoHorista => 'horas', vinculoTarefeiro => 'tarefas', _ => 'dias' }}',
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
    );
}
