import 'package:material_ui/material_ui.dart';

import '../dados/analises_ia.dart';
import '../dados/andrologico.dart' show situacaoTouros;
import '../dados/db.dart';
import '../tema.dart';
import '../util/util.dart';
import 'andrologico.dart';

String _pct(double? v) => v == null ? '-' : '${(v * 100).round()}%';

/// Título de seção com ícone, no estilo do Modo Inseminação.
class TituloSecaoIa extends StatelessWidget {
  const TituloSecaoIa(this.texto, this.icone, {super.key, this.cor = Cores.olivaEscuro});
  final String texto;
  final IconData icone;
  final Color cor;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Row(children: [
          Icon(icone, color: cor, size: 22),
          const SizedBox(width: 8),
          Expanded(child: Text(texto, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cor))),
        ]),
      );
}

/// Cor de tudo que abre ao tocar no Modo Inseminação.
const corAbrirIa = Color(0xFF1F6FB2);

/// Seção que abre e fecha ao tocar, bem destacada: fundo azul-claro, borda,
/// ícone, "toque para abrir" e seta num círculo.
class AbrirIa extends StatelessWidget {
  const AbrirIa({super.key, required this.titulo, required this.icone, required this.children, this.subtitulo});
  final String titulo;
  final String? subtitulo;
  final IconData icone;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final borda = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14), side: const BorderSide(color: corAbrirIa, width: 1.5));
    return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: ExpansionTile(
            backgroundColor: const Color(0xFFEAF3FB),
            collapsedBackgroundColor: const Color(0xFFEAF3FB),
            shape: borda,
            collapsedShape: borda,
            clipBehavior: Clip.antiAlias,
            leading: Icon(icone, color: corAbrirIa, size: 28),
            title: Text(titulo, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: corAbrirIa)),
            subtitle: Text(subtitulo ?? 'Toque para abrir', style: const TextStyle(color: Colors.black54)),
            trailing: const CircleAvatar(
              radius: 16,
              backgroundColor: corAbrirIa,
              child: Icon(Icons.expand_more, color: Colors.white),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
        ),
      );
  }
}

/// Linha que leva para outra tela: azul, sublinhada e com seta.
class LinkIa extends StatelessWidget {
  const LinkIa(this.texto, this.icone, this.aoTocar, {super.key});
  final String texto;
  final IconData icone;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Material(
          color: const Color(0xFFEAF3FB),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: aoTocar,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: corAbrirIa, width: 1.5),
              ),
              child: Row(children: [
                Icon(icone, color: corAbrirIa),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(texto,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800, color: corAbrirIa, decoration: TextDecoration.underline,
                          decorationColor: corAbrirIa)),
                ),
                const Icon(Icons.chevron_right, color: corAbrirIa, size: 28),
              ]),
            ),
          ),
        ),
      );
}

/// Cartão branco arredondado com borda leve.
class CartaoIa extends StatelessWidget {
  const CartaoIa({super.key, required this.child, this.cor});
  final Widget child;
  final Color? cor;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cor ?? Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.black12),
        ),
        child: child,
      );
}

/// [tendencia]: (subiu, melhorou) em relação à estação anterior; null sem comparação.
Widget _numero(String valor, String rotulo, {Color cor = Cores.olivaEscuro, (bool, bool)? tendencia}) => Expanded(
      child: Column(children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(valor, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: cor)),
            if (tendencia != null)
              Icon(tendencia.$1 ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 20, color: tendencia.$2 ? Cores.sucesso : Cores.alerta),
          ]),
        ),
        Text(rotulo, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.black54)),
      ]),
    );

// ---------------- Comparar estações ----------------

class CompararEstacoesPage extends StatelessWidget {
  const CompararEstacoesPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Comparar estações')),
        body: AoMudar<List<ResumoEstacaoIa>>(
          carregar: () async => compararEstacoes(),
          builder: (context, lista) {
            if (lista.isEmpty) return const Vazio('Nenhum protocolo de IATF lançado ainda.', icone: Icons.compare_arrows);
            final atual = lista.first, anterior = lista.length > 1 ? lista[1] : null;
            (bool, bool)? seta(ResumoEstacaoIa e, double? a, double? b, {bool menorMelhor = false}) {
              if (e != atual || a == null || b == null || a == b) return null;
              return (a > b, (a > b) != menorMelhor);
            }

            return ListView(padding: const EdgeInsets.all(16), children: [
              const Text('Estação de julho a junho, pela data do D0 dos protocolos. A seta verde mostra o que melhorou e a vermelha o que piorou '
                  'em relação à estação anterior. Prenhez total: vacas prenhes (IATF, ressinc. e repasse) entre as que já tiveram DG.',
                  style: TextStyle(color: Colors.black54)),
              for (final e in lista)
                CartaoIa(
                  cor: e == atual ? const Color(0xFFEAF5EC) : null,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Estação ${e.estacao}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                    Text('${e.protocolos} protocolo${e.protocolos == 1 ? '' : 's'} · ${e.vacas.length} vacas · ${e.inseminacoes} inseminações',
                        style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 10),
                    Row(children: [
                      _numero(_pct(e.taxaPrimeira), 'prenhez na 1ª IATF',
                          tendencia: seta(e, e.taxaPrimeira, anterior?.taxaPrimeira)),
                      _numero(_pct(e.prenhezFinal), 'prenhez total', tendencia: seta(e, e.prenhezFinal, anterior?.prenhezFinal)),
                      _numero(e.custoPorPrenhe == null ? '-' : moeda(e.custoPorPrenhe), 'custo por prenhe',
                          tendencia: seta(e, e.custoPorPrenhe, anterior?.custoPorPrenhe, menorMelhor: true)),
                    ]),
                    const Divider(height: 22),
                    Text('IATF: ${e.prenhesIatf} prenhes de ${e.diagnosticadas} com DG (${_pct(e.taxaIatf)})'
                        '${e.perdas > 0 ? ' · ${e.perdas} perdas' : ''}'),
                    if (e.prenhesRepasse > 0) Text('Repasse com touro: ${e.prenhesRepasse} prenhes'),
                    if (e.custo > 0) Text('Custo total: ${moeda(e.custo)}'),
                    if (e.melhorTouro != null) Text('Melhor touro: ${e.melhorTouro}'),
                  ]),
                ),
            ]);
          },
        ),
      );
}

// ---------------- Partos e bezerros ----------------

class PartosBezerrosPage extends StatelessWidget {
  const PartosBezerrosPage({super.key});

  Future<void> _valor(BuildContext context) async {
    final c = TextEditingController(text: valorBezerro()?.toStringAsFixed(0) ?? '');
    final v = await showDialog<double>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Valor do bezerro na desmama'),
        content: campoTexto(c, 'Valor médio por cabeça', numero: true, sufixo: 'R\$', foco: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, lerNumero(c.text)), child: const Text('OK')),
        ],
      ),
    );
    if (v != null && v > 0) await salvarValorBezerro(v);
  }

  Future<void> _criarLote(BuildContext context, MesParicao m) async {
    if (!await confirmar(context, 'Lote Parição ${nomeMes(m.mes)}',
        'As ${m.partos.length} vacas com parto previsto em ${nomeMes(m.mes)} passam para este lote (saem do lote em que estão).',
        ok: 'Criar lote')) {
      return;
    }
    await criarLoteParicao(m);
    if (context.mounted) avisar(context, 'Lote Parição ${nomeMes(m.mes)} pronto, com ${m.partos.length} vacas.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Partos e bezerros')),
        body: AoMudar<List<MesParicao>>(
          carregar: () async => partosPorMes(),
          builder: (context, meses) {
            if (meses.isEmpty) return const Vazio('Nenhuma vaca prenhe aguardando parto.', icone: Icons.child_friendly);
            final total = meses.fold<int>(0, (s, m) => s + m.partos.length);
            final femeas = meses.fold<int>(0, (s, m) => s + m.femeas), machos = meses.fold<int>(0, (s, m) => s + m.machos);
            final valor = valorBezerro();
            return ListView(padding: const EdgeInsets.all(16), children: [
              CartaoIa(
                cor: const Color(0xFFEAF5EC),
                child: Column(children: [
                  Row(children: [
                    _numero('$total', 'bezerros previstos'),
                    _numero('$femeas', 'fêmeas (sexagem)', cor: const Color(0xFFB0367C)),
                    _numero('$machos', 'machos (sexagem)', cor: Cores.azul),
                  ]),
                  const Divider(height: 22),
                  Row(children: [
                    Expanded(
                      child: Text(
                        valor == null
                            ? 'Informe o valor do bezerro na desmama para ver a receita prevista.'
                            : 'Receita prevista na desmama: ${moeda(total * valor)} (${moeda(valor)} por cabeça)',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(onPressed: () => _valor(context), child: Text(valor == null ? 'INFORMAR' : 'MUDAR')),
                  ]),
                ]),
              ),
              const TituloSecaoIa('Partos por mês', Icons.calendar_month),
              for (final m in meses)
                CartaoIa(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(
                        child: Text('${nomeMes(m.mes)} · ${m.partos.length} parto${m.partos.length == 1 ? '' : 's'}',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                      ),
                      if (m.femeas + m.machos > 0) ...[
                        const Icon(Icons.female, size: 18, color: Color(0xFFB0367C)),
                        Text('${m.femeas}  ', style: const TextStyle(fontWeight: FontWeight.w700)),
                        const Icon(Icons.male, size: 18, color: Cores.azul),
                        Text('${m.machos}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ]),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      _etiqueta(Icons.vaccines_outlined, 'Vacina pré-parto ${br(m.vacinaPreParto)}'),
                      _etiqueta(Icons.water_drop_outlined, 'Secagem (leiteiras) ${br(m.secagem)}'),
                      _etiqueta(Icons.home_outlined, 'Pasto maternidade ${br(m.maternidade)}'),
                      _etiqueta(Icons.grass, 'Desmama ${nomeMes(m.desmama)}'),
                    ]),
                    const SizedBox(height: 6),
                    Text('Brincos: ${[for (final p in m.partos) '${txt(p.vaca['brinco'])} (${br(p.parto).substring(0, 5)})'].join(', ')}',
                        style: const TextStyle(color: Colors.black87)),
                    if (Db.podeGravar('lotes'))
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _criarLote(context, m),
                        icon: const Icon(Icons.group_add_outlined),
                        label: const Text('CRIAR LOTE DE PARIÇÃO'),
                      ),
                    ),
                  ]),
                ),
            ]);
          },
        ),
      );

  Widget _etiqueta(IconData i, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xFFF1F4EE), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 16, color: Cores.olivaEscuro),
          const SizedBox(width: 4),
          Text(t, style: const TextStyle(fontSize: 13)),
        ]),
      );
}

// ---------------- Touros ----------------

class TourosIaPage extends StatelessWidget {
  const TourosIaPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Touros e sêmen')),
        body: AoMudar<int>(
          carregar: () async => 0,
          builder: (context, _) {
            final ranking = rankingTouros();
            final hoje = hojeIso();
            final situacao = situacaoTouros();
            return ListView(padding: const EdgeInsets.all(16), children: [
              const TituloSecaoIa('Ranking de concepção (todas as estações)', Icons.emoji_events_outlined),
              if (ranking.isEmpty) const Text('Ainda não há inseminação com diagnóstico.'),
              for (var i = 0; i < ranking.length; i++)
                CartaoIa(
                  child: Row(children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: i == 0 ? Cores.laranja : const Color(0xFFF1F4EE),
                      child: Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w900, color: Cores.tinta)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(ranking[i].touro, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Text(
                          '${ranking[i].prenhes} prenhes de ${ranking[i].total} · ${ranking[i].estacoes.join(', ')}'
                          '${ranking[i].custoPorPrenhe == null ? '' : ' · sêmen ${moeda(ranking[i].custoPorPrenhe)} por prenhe'}',
                          style: const TextStyle(color: Colors.black54),
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(value: ranking[i].taxa, minHeight: 6),
                        ),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Text(_pct(ranking[i].taxa), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  ]),
                ),
              if (ranking.any((r) => r.total < 10))
                const Text('Touro com menos de 10 inseminações ainda é pouco para comparar.', style: TextStyle(color: Colors.black54)),
              const TituloSecaoIa('Touros de repasse · exame andrológico', Icons.male),
              if (situacao.isEmpty) const Text('Nenhum touro cadastrado (categoria Touro).'),
              for (final s in situacao)
                CartaoIa(
                  cor: s.aptoEm(hoje) ? null : const Color(0xFFFDECEA),
                  child: Row(children: [
                    Icon(s.aptoEm(hoje) ? Icons.verified : Icons.warning_amber,
                        color: s.aptoEm(hoje) ? Cores.sucesso : Cores.alerta, size: 30),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Touro ${txt(s.touro['brinco'])}${txt(s.touro['nome']).isEmpty ? '' : ' · ${s.touro['nome']}'}',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Text(s.ultimo == null
                            ? 'Sem exame andrológico'
                            : '${s.ultimo!['resultado']} em ${br(s.ultimo!['data'])}'
                                '${s.validoAte == null ? '' : ' · vale até ${br(s.validoAte)}'}'),
                      ]),
                    ),
                  ]),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AndrologicoPage())),
                icon: const Icon(Icons.add),
                label: const Text('LANÇAR EXAME ANDROLÓGICO'),
              ),
            ]);
          },
        ),
      );
}

// ---------------- Simulador IATF × monta ----------------

class SimuladorIatfPage extends StatefulWidget {
  const SimuladorIatfPage({super.key});

  @override
  State<SimuladorIatfPage> createState() => _SimuladorIatfPageState();
}

class _SimuladorIatfPageState extends State<SimuladorIatfPage> {
  late final EntradaSimulador _e = entradaDaFazenda();
  late final _campos = <(String, String, TextEditingController, void Function(double))>[
    ('Vacas na estação', '', _c(_e.vacas), (v) => _e.vacas = v),
    ('Custo da IATF por vaca', 'R\$', _c(_e.custoIatfVaca), (v) => _e.custoIatfVaca = v),
    ('Prenhez na IATF', '%', _c(_e.taxaIatf * 100), (v) => _e.taxaIatf = v / 100),
    ('Prenhez no repasse (das que repetem)', '%', _c(_e.taxaRepasse * 100), (v) => _e.taxaRepasse = v / 100),
    ('Prenhez só com monta natural', '%', _c(_e.taxaMonta * 100), (v) => _e.taxaMonta = v / 100),
    ('Vacas por touro', '', _c(_e.vacasPorTouro), (v) => _e.vacasPorTouro = v),
    ('Custo do touro por ano', 'R\$', _c(_e.custoTouroAno), (v) => _e.custoTouroAno = v),
    ('Peso do bezerro na desmama', 'kg', _c(_e.pesoDesmama), (v) => _e.pesoDesmama = v),
    ('A mais no bezerro da IATF', 'kg', _c(_e.kgExtraIatf), (v) => _e.kgExtraIatf = v),
    ('Preço do kg do bezerro', 'R\$', _c(_e.precoKgBezerro), (v) => _e.precoKgBezerro = v),
  ];

  static TextEditingController _c(double v) =>
      TextEditingController(text: v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceAll('.', ','));

  @override
  void dispose() {
    for (final c in _campos) {
      c.$3.dispose();
    }
    super.dispose();
  }

  Widget _lado(String titulo, LadoSimulador l, Color cor, bool melhor) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: melhor ? cor : Colors.black12, width: melhor ? 2.5 : 1),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: cor)),
            if (melhor)
              const Row(children: [
                Icon(Icons.star, size: 16, color: Color(0xFFE0A800)),
                SizedBox(width: 4),
                Flexible(child: Text('melhor resultado', style: TextStyle(fontWeight: FontWeight.w700))),
              ]),
            const SizedBox(height: 8),
            Text('${l.bezerros.round()} bezerros'),
            Text('${l.touros.round()} touro${l.touros.round() == 1 ? '' : 's'}'),
            Text('Custo ${moeda(l.custo)}'),
            Text('Por bezerro ${moeda(l.custoPorBezerro)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('Bezerros ${moeda(l.receita)}'),
            const SizedBox(height: 6),
            Text('Sobra ${moeda(l.resultado)}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: cor)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final (iatf, monta) = simularIatfMonta(_e);
    final dif = iatf.resultado - monta.resultado;
    return Scaffold(
      appBar: AppBar(title: const Text('IATF × monta natural')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _lado('IATF + repasse', iatf, Cores.olivaEscuro, dif >= 0),
          const SizedBox(width: 10),
          _lado('Só monta natural', monta, const Color(0xFF8E5A1F), dif < 0),
        ]),
        const SizedBox(height: 10),
        CartaoIa(
          cor: const Color(0xFFFFF8D6),
          child: Text(
            dif >= 0
                ? 'Com IATF sobram ${moeda(dif)} a mais na estação (${moeda(_e.vacas == 0 ? 0 : dif / _e.vacas)} por vaca).'
                : 'Só com monta natural sobram ${moeda(-dif)} a mais na estação.',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ),
        const TituloSecaoIa('Números (mude para testar)', Icons.tune),
        const Text('Começa com o custo por vaca e a prenhez da última estação da fazenda. É uma conta simples para comparar, '
            'não considera o valor genético das novilhas nem a venda dos touros.',
            style: TextStyle(color: Colors.black54)),
        gap,
        for (final c in _campos)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              controller: c.$3,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: c.$1, suffixText: c.$2.isEmpty ? null : c.$2),
              onChanged: (t) {
                final v = lerNumero(t);
                if (v != null && v.isFinite && v >= 0) setState(() => c.$4(v));
              },
            ),
          ),
      ]),
    );
  }
}
