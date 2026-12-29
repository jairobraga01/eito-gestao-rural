import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/financeiro.dart' show sincronizarGadoNasContas;
import '../dados/preco_alto.dart' show AvisoPreco;
import '../dados/tanque_diesel.dart';
import '../tema.dart';
import '../util/util.dart';
import 'aviso_preco.dart';
import 'custos.dart' show oferecerApagarContasDoCusto;
import 'maquinas.dart' show MaquinasPage;

const _verde = Color(0xFF2E7D32), _azul = Color(0xFF1565C0), _laranja = Color(0xFFBF5B00);

/// Com o ponto do milhar: 3.000 L.
String _l(double v) => '${num1(v.roundToDouble()).replaceAll(',0', '')} L';

/// Tanque de diesel: quanto tem, o que entrou, o que saiu e a diferença na régua.
class TanqueDieselPage extends StatelessWidget {
  const TanqueDieselPage({super.key});

  Future<void> _lancar(BuildContext context, {required bool medida}) async {
    var data = hojeIso();
    final litros = TextEditingController(), valor = TextEditingController(), fornecedor = TextEditingController();
    final custo = Db.podeGravar('custos');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final n = lerNumero(litros.text), v = lerNumero(valor.text), antes = precoDoLitro(ate: data);
        return AlertDialog(
          title: Text(medida ? 'Medir o tanque' : 'Chegou diesel'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (medida) const Text('Meça com a régua ou veja no visor quanto tem agora. O Eito acerta o saldo e mostra a diferença.'),
                const SizedBox(height: 8),
                DateField(label: 'Data', value: data, obrigatorio: true, permitirFuturo: false, onChanged: (x) => set(() => data = x ?? data)),
                gap,
                campoTexto(litros, medida ? 'Quanto tem no tanque' : 'Quantos litros entraram', numero: true, sufixo: 'L', onChanged: (_) => set(() {})),
                if (!medida) ...[
                  gap,
                  if (custo) ...[
                    campoTexto(valor, 'Valor total', numero: true, sufixo: 'R\$', onChanged: (_) => set(() {})),
                    if (n != null && n > 0 && v != null && v > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${moeda(v / n)} por litro')),
                    AvisoPrecoTexto(n == null || n <= 0 || v == null || v <= 0 || antes == null ? null : AvisoPreco('litro', antes.$1, v / n, antes.$2)),
                    gap,
                  ] else
                    const Padding(padding: EdgeInsets.only(bottom: 12), child: Text('O dono ou o gerente põe o valor depois.')),
                  campoTexto(fornecedor, 'De quem comprou'),
                ],
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: n == null || n < 0 || (!medida && n == 0) ? null : () => Navigator.pop(c, true), child: const Text('Salvar')),
          ],
        );
      }),
    );
    final n = lerNumero(litros.text), v = lerNumero(valor.text), f = nulo(fornecedor.text);
    for (final x in [litros, valor, fornecedor]) {
      x.dispose();
    }
    if (ok != true || n == null) return;
    if (medida) return medirTanque(data: data, litros: n);
    await comprarDiesel(data: data, litros: n, valor: v, fornecedor: f);
    await sincronizarGadoNasContas(); // entra em Despesas e Pagamentos
  }

  Future<void> _ajustes(BuildContext context) async {
    final a = ajustesTanque();
    String t(Object? v) => v is num ? numeroBr(v.toDouble(), casas: 0) : '';
    final cap = TextEditingController(text: t(a['capacidade'])), min = TextEditingController(text: t(a['minimo']));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('O tanque'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          campoTexto(cap, 'Cabe quanto', numero: true, sufixo: 'L'),
          gap,
          campoTexto(min, 'Avisar quando chegar em', numero: true, sufixo: 'L'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) await salvarAjustesTanque(capacidade: lerNumero(cap.text), minimo: lerNumero(min.text));
    cap.dispose();
    min.dispose();
  }

  Future<void> _valor(BuildContext context, Reg r) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Valor do diesel de ${br(r['data'])}'),
        content: campoTexto(c, 'Valor total', numero: true, sufixo: 'R\$', foco: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salvar')),
        ],
      ),
    );
    final v = lerNumero(c.text);
    c.dispose();
    if (ok != true || v == null || v <= 0) return;
    await porValorNaCompra(r, v);
    await sincronizarGadoNasContas();
  }

  @override
  Widget build(BuildContext context) {
    final pode = Db.podeGravar('diario'), custo = Db.podeGravar('custos');
    return Scaffold(
      appBar: AppBar(title: const Text('Tanque de diesel'), actions: [
        if (pode) IconButton(tooltip: 'Tamanho do tanque e aviso', icon: const Icon(Icons.tune), onPressed: () => _ajustes(context)),
      ]),
      body: AoMudar<List<MovimentoTanque>>(
        carregar: () async => movimentosTanque(),
        builder: (context, l) {
          final saldo = l.lastOrNull?.saldo ?? 0, cap = (ajustesTanque()['capacidade'] as num?)?.toDouble() ?? 0;
          final baixo = tanqueBaixo(saldo), ano = int.parse(hojeIso().substring(0, 4));
          final cor = baixo ? Cores.alerta : _verde, porMaquina = litrosPorMaquina(ano), preco = precoDoLitro();
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.local_gas_station, color: cor, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.isEmpty ? 'Sem lançamento' : _l(saldo), style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: cor)),
                        Text(cap > 0 ? 'de ${_l(cap)}' : 'no tanque'),
                      ]),
                    ),
                  ]),
                  if (cap > 0) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(value: (saldo / cap).clamp(0, 1).toDouble(), minHeight: 18, color: cor, backgroundColor: cor.withValues(alpha: .14)),
                    ),
                  ],
                  if (saldo < 0)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('Saiu mais do que entrou: falta lançar uma compra ou medir o tanque.', style: TextStyle(color: Cores.alerta, fontWeight: FontWeight.w700)),
                    )
                  else if (baixo)
                    const Padding(padding: EdgeInsets.only(top: 8), child: Text('Está acabando: hora de pedir diesel.', style: TextStyle(color: Cores.alerta, fontWeight: FontWeight.w700))),
                ]),
              ),
            ),
            if (pode) ...[
              const SizedBox(height: 8),
              for (final (nome, icone, c, acao) in [
                ('Chegou diesel', Icons.add_circle_outline, _verde, () => _lancar(context, medida: false)),
                ('Abastecer uma máquina', Icons.agriculture, _laranja, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MaquinasPage()))),
                ('Medir o tanque', Icons.straighten, _azul, () => _lancar(context, medida: true)),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white), icon: Icon(icone), label: Text(nome), onPressed: acao),
                ),
              const Text('Na máquina, toque em Lançar, Abastecimento, e deixe marcado "Saiu do tanque da fazenda".', style: TextStyle(fontSize: 13, color: Colors.black54)),
            ],
            if (porMaquina.isNotEmpty) ...[
              Secao('Quem gastou em $ano'),
              for (final (nome, litros) in porMaquina)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.agriculture, color: _laranja),
                  title: Text(nome, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  subtitle: custo && preco != null ? Text('perto de ${moeda(litros * preco.$1)}, pelo último preço') : null,
                  trailing: Text(_l(litros), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
            ],
            const Secao('Movimentos'),
            if (l.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Comece medindo o tanque ou lançando a compra.')),
            for (final m in l.reversed.take(100)) _movimento(context, m, pode: pode, custo: custo),
          ]);
        },
      ),
    );
  }

  Widget _movimento(BuildContext context, MovimentoTanque m, {required bool pode, required bool custo}) {
    final (icone, cor, titulo) = switch (m.tipo) {
      'compra' => (Icons.add_circle_outline, _verde, 'Entrou ${_l(m.litros)}'),
      'uso' => (Icons.agriculture, _laranja, '${m.maquina == null ? 'Máquina apagada' : txt(m.maquina!['nome'])}: ${_l(m.litros)}'),
      _ => (Icons.straighten, _azul, 'Medido: ${_l(m.litros)}'),
    };
    final d = m.diferenca;
    final semValor = custo && m.tipo == 'compra' && m.reg['custo_id'] == null && m.reg['valor'] == null;
    return ListTile(
      leading: Icon(icone, color: cor),
      title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(
        [
          br(m.data),
          if (m.tipo == 'compra' && custo && m.reg['valor'] is num) moeda(m.reg['valor'] as num),
          if (txt(m.reg['fornecedor']).isNotEmpty) txt(m.reg['fornecedor']),
          if (d != null) d.abs() < 1 ? 'bateu com a conta' : d < 0 ? 'faltaram ${_l(-d)}' : 'sobraram ${_l(d)}',
          if (m.tipo != 'medida') 'ficou ${_l(m.saldo)}',
          if (semValor) 'toque para pôr o valor',
        ].join(' · '),
        style: TextStyle(color: d != null && d <= -1 ? Cores.alerta : null),
      ),
      onTap: semValor ? () => _valor(context, m.reg) : null,
      // O abastecimento se apaga na ficha da máquina.
      trailing: !pode || m.tipo == 'uso'
          ? null
          : IconButton(
              tooltip: 'Apagar',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmar(context, 'Apagar o lançamento?', m.tipo == 'compra' ? 'O custo ligado a ele também sai.' : '', ok: 'Apagar')) return;
                final c = (m.reg['custo_id'] as num?)?.toInt();
                await apagarDiesel(m.reg);
                if (context.mounted) await oferecerApagarContasDoCusto(context, c);
              },
            ),
    );
  }
}
