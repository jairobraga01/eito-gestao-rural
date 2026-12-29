import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/financeiro.dart' show sincronizarGadoNasContas;
import '../dados/maquinas.dart';
import '../dados/preco_alto.dart';
import '../dados/tanque_diesel.dart' show tanqueEmUso;
import '../tema.dart';
import '../util/util.dart';
import 'aviso_preco.dart';
import 'base.dart';
import 'custos.dart' show oferecerApagarContasDoCusto;
import 'tanque_diesel.dart' show TanqueDieselPage;

/// Máquinas e veículos: horímetro, abastecimento, óleo, revisão e gastos.
class MaquinasPage extends StatelessWidget {
  const MaquinasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Máquinas e veículos',
      acoes: [
        IconButton(
          tooltip: 'Tanque de diesel',
          icon: const Icon(Icons.local_gas_station),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TanqueDieselPage())),
        ),
      ],
      fab: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Máquina'),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MaquinaFormPage())),
      ),
      corpo: AoMudar<List<SituacaoMaquina>>(
        carregar: () async => [for (final m in maquinas()) situacaoMaquina(m, hojeIso())],
        builder: (context, l) {
          if (l.isEmpty) {
            return Vazio('Cadastre o trator, a caminhonete e os outros equipamentos para controlar óleo, revisão e diesel.',
                icone: Icons.agriculture, botao: 'Cadastrar máquina', onBotao: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MaquinaFormPage())));
          }
          return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            for (final s in l)
              ListTile(
                leading: Icon(Icons.agriculture, color: s.alerta ? Cores.alerta : Cores.olivaEscuro, size: 32),
                title: Text(txt(s.maquina['nome']), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text([
                  if (s.horimetro != null) '${numeroBr(s.horimetro!, casas: 0)} ${s.unidade}',
                  if (s.faltaOleo != null) s.faltaOleo! <= 0 ? 'ÓLEO VENCIDO' : 'óleo em ${numeroBr(s.faltaOleo!, casas: 0)} ${s.unidade}',
                  if (s.faltaRevisao != null)
                    s.faltaRevisao! <= 0 ? 'REVISÃO VENCIDA' : 'revisão em ${numeroBr(s.faltaRevisao!, casas: 0)} ${s.unidade}',
                  if (s.gastoAno > 0) 'gasto no ano ${moeda(s.gastoAno)}',
                ].join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MaquinaPage(id: s.maquina['id'] as int))),
              ),
          ]);
        },
      ),
    );
  }
}

class MaquinaFormPage extends StatefulWidget {
  const MaquinaFormPage({super.key, this.maquina});
  final Reg? maquina;

  @override
  State<MaquinaFormPage> createState() => _MaquinaFormPageState();
}

class _MaquinaFormPageState extends State<MaquinaFormPage> {
  late final m = widget.maquina;
  late final nome = TextEditingController(text: txt(m?['nome']));
  late String tipo = tiposMaquina.contains(m?['tipo']) ? m!['tipo'] as String : tiposMaquina.first;
  late String unidade = txt(m?['unidade']).isEmpty ? 'h' : txt(m!['unidade']);
  late final inicial = TextEditingController(text: m?['horimetro_inicial'] is num ? numeroBr((m!['horimetro_inicial'] as num).toDouble(), casas: 0) : '');
  late final oleo = TextEditingController(text: m?['intervalo_oleo'] is num ? numeroBr((m!['intervalo_oleo'] as num).toDouble(), casas: 0) : '');
  late final revisao = TextEditingController(text: m?['intervalo_revisao'] is num ? numeroBr((m!['intervalo_revisao'] as num).toDouble(), casas: 0) : '');

  @override
  void dispose() {
    for (final c in [nome, inicial, oleo, revisao]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _salvar() async {
    if (nome.text.trim().isEmpty) {
      avisar(context, 'Informe o nome.');
      return;
    }
    await salvarMaquina({
      'nome': nome.text.trim(),
      'tipo': tipo,
      'unidade': unidade,
      'horimetro_inicial': lerNumero(inicial.text),
      'intervalo_oleo': lerNumero(oleo.text),
      'intervalo_revisao': lerNumero(revisao.text),
    }, id: m?['id'] as int?);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final u = unidade == 'km' ? 'km' : 'horas';
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text(m == null ? 'Nova máquina' : 'Editar máquina')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        campoTexto(nome, 'Nome (ex.: Trator MF 275)', foco: m == null),
        gap,
        escolha('Tipo', tipo, tiposMaquina, (v) => setState(() => tipo = v ?? tipo)),
        gap,
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'h', label: Text('Horímetro (h)')), ButtonSegment(value: 'km', label: Text('Odômetro (km)'))],
          selected: {unidade},
          onSelectionChanged: (s) => setState(() => unidade = s.first),
        ),
        gap,
        campoTexto(inicial, 'Marcação atual ($u)', numero: true),
        gap,
        campoTexto(oleo, 'Trocar o óleo a cada', numero: true, sufixo: u),
        gap,
        campoTexto(revisao, 'Revisão a cada', numero: true, sufixo: u),
        const SizedBox(height: 24),
        BotaoSalvar(onPressed: _salvar),
      ]),
    ));
  }
}

class MaquinaPage extends StatelessWidget {
  const MaquinaPage({super.key, required this.id});
  final int id;

  Future<void> _lancar(BuildContext context, Reg m) async {
    var tipo = tiposManutencao.first;
    var data = hojeIso();
    // Quem usa o tanque quase sempre abastece nele.
    var doTanque = tanqueEmUso;
    bool noTanque() => tipo == 'Abastecimento' && doTanque;
    final hor = TextEditingController(), litros = TextEditingController(), valor = TextEditingController(), obs = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('Lançar · ${m['nome']}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                escolha('Tipo', tipo, tiposManutencao, (v) => set(() => tipo = v ?? tipo)),
                gap,
                DateField(label: 'Data', value: data, onChanged: (v) => set(() => data = v ?? data)),
                gap,
                campoTexto(hor, txt(m['unidade']) == 'km' ? 'Odômetro (km)' : 'Horímetro (h)', numero: true),
                if (tipo == 'Abastecimento') ...[gap, campoTexto(litros, 'Litros', numero: true, sufixo: 'L', onChanged: (_) => set(() {}))],
                if (tipo == 'Abastecimento')
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: doTanque,
                    onChanged: (v) => set(() => doTanque = v ?? false),
                    title: const Text('Saiu do tanque da fazenda'),
                    subtitle: doTanque ? const Text('O valor já entrou na compra do diesel.') : null,
                  ),
                if (!noTanque()) ...[gap, campoTexto(valor, 'Valor', numero: true, sufixo: 'R\$', onChanged: (_) => set(() {}))],
                if (tipo == 'Abastecimento' && !doTanque)
                  AvisoPrecoTexto(precoDoAbastecimento(lerNumero(litros.text), lerNumero(valor.text), data)),
                if (!Db.podeGravar('custos') && !noTanque())
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('O valor fica na máquina; o dono ou o gerente leva para os custos.',
                        style: TextStyle(fontSize: 13, color: Colors.black54)),
                  ),
                gap,
                campoTexto(obs, 'Observação'),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(
                // Do tanque, os litros são o que desconta do saldo.
                onPressed: () => noTanque() && (lerNumero(litros.text) ?? 0) <= 0 ? avisar(c, 'Informe os litros.') : Navigator.pop(c, true),
                child: const Text('Lançar')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await lancarManutencao(m, {
        'tipo': tipo,
        'data': data,
        'horimetro': lerNumero(hor.text),
        'litros': tipo == 'Abastecimento' ? lerNumero(litros.text) : null,
        'valor': noTanque() ? null : lerNumero(valor.text),
        if (noTanque()) 'do_tanque': true,
        'obs': nulo(obs.text),
      });
      await sincronizarGadoNasContas(); // entra em Despesas e Pagamentos
    }
    for (final x in [hor, litros, valor, obs]) {
      x.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AoMudar<Reg?>(
      carregar: () async => Db.registro('maquinas', id),
      builder: (context, m) {
        if (m == null) return Scaffold(appBar: AppBar(), body: const Vazio('Máquina não encontrada.'));
        final s = situacaoMaquina(m, hojeIso());
        final l = manutencoesDa(id);
        final semCusto = [for (final x in l) if (x['custo_id'] == null && x['valor'] is num && (x['valor'] as num) > 0) x];
        return Scaffold(
          appBar: AppBar(title: Text(txt(m['nome'])), actions: [
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MaquinaFormPage(maquina: m))),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirmar(context, 'Excluir ${m['nome']}?', 'Os lançamentos dela também saem (os custos continuam).', ok: 'Excluir')) {
                  for (final x in l) {
                    await Db.excluir('manutencoes', x['id'] as int);
                  }
                  await Db.excluir('maquinas', id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
          ]),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: null,
            onPressed: () => _lancar(context, m),
            icon: const Icon(Icons.add),
            label: const Text('Lançar'),
          ),
          body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(child: Kpi('Marcação', s.horimetro == null ? '-' : '${numeroBr(s.horimetro!, casas: 0)} ${s.unidade}')),
                Expanded(
                    child: Kpi('Próximo óleo', s.faltaOleo == null ? '-' : '${numeroBr(s.faltaOleo!, casas: 0)} ${s.unidade}',
                        cor: (s.faltaOleo ?? 1) <= 0 ? Cores.alerta : null)),
                Expanded(
                    child: Kpi('Próxima revisão', s.faltaRevisao == null ? '-' : '${numeroBr(s.faltaRevisao!, casas: 0)} ${s.unidade}',
                        cor: (s.faltaRevisao ?? 1) <= 0 ? Cores.alerta : null)),
              ]),
            ),
            ListTile(
              dense: true,
              title: const Text('Neste ano'),
              subtitle: Text([
                'gasto ${moeda(s.gastoAno)}',
                if (s.litrosAno > 0) '${numeroBr(s.litrosAno, casas: 0)} L de combustível',
                if (s.consumo != null) s.unidade == 'km' ? '${numeroBr(s.consumo!)} km/L' : '${numeroBr(s.consumo!)} L/h',
              ].join(' · ')),
            ),
            const Secao('Lançamentos'),
            if (l.isEmpty) const Vazio('Nenhum lançamento.', icone: Icons.local_gas_station_outlined),
            for (final x in l)
              ListTile(
                leading: Icon(x['tipo'] == 'Abastecimento' ? Icons.local_gas_station : Icons.build_outlined),
                title: Text('${txt(x['tipo'])} · ${br(x['data'])}'),
                subtitle: Text([
                  if (x['horimetro'] is num) '${numeroBr((x['horimetro'] as num).toDouble(), casas: 0)} ${s.unidade}',
                  if (x['litros'] is num) '${numeroBr((x['litros'] as num).toDouble())} L',
                  if (x['do_tanque'] == true) 'do tanque da fazenda',
                  if (x['valor'] is num) moeda(x['valor'] as num),
                  txt(x['obs']),
                ].where((t) => t.isNotEmpty).join(' · ')),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirmar(context, 'Excluir o lançamento?', 'O custo ligado a ele também sai.', ok: 'Excluir')) {
                      await excluirManutencao(x);
                      if (context.mounted) await oferecerApagarContasDoCusto(context, (x['custo_id'] as num?)?.toInt());
                    }
                  },
                ),
              ),
            // Lançado pelo peão (que não grava custos): o dono ou o gerente leva o valor.
            if (Db.podeGravar('custos') && semCusto.isNotEmpty) ...[
              const Secao('Valores lançados pelo campo, fora dos custos'),
              for (final x in semCusto)
                ListTile(
                  dense: true,
                  title: Text('${txt(x['tipo'])} · ${br(x['data'])} · ${moeda(x['valor'] as num)}'),
                  trailing: TextButton(
                    onPressed: () => levarParaCustos(m, x),
                    child: const Text('LEVAR PARA OS CUSTOS'),
                  ),
                ),
            ],
          ]),
        );
      },
    );
  }
}
