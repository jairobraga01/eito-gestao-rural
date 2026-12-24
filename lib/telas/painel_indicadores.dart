import 'package:material_ui/material_ui.dart';

import '../dados/mercado.dart' show buscarCotacaoB3;
import '../dados/painel_indicadores.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/relogio.dart';
import 'base.dart';

Color corDaFaixa(CorFaixa c) => switch (c) {
      CorFaixa.verde => corVerde,
      CorFaixa.amarelo => corAmarelo,
      CorFaixa.vermelho => corVermelho,
      CorFaixa.semDado => Colors.blueGrey,
    };

/// Reais sem centavos com ponto de milhar (R\$ 252.000).
String _reais(double v) =>
    'R\$ ${v.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.')}';

String _rotulo(CorFaixa c) => switch (c) {
      CorFaixa.verde => 'Bom',
      CorFaixa.amarelo => 'Atenção',
      CorFaixa.vermelho => 'Melhorar',
      CorFaixa.semDado => 'Sem dados',
    };

/// Seção do app onde se lança o que move cada indicador.
const _secaoDo = {
  'desembolso': secCustos,
  'gmd': secPesagem,
  'lotacao': secPiquetes,
  'mortalidade': secMortes,
  'venda': secVendas,
};

const _iconeDo = {
  'desembolso': Icons.payments_outlined,
  'gmd': Icons.monitor_weight_outlined,
  'lotacao': Icons.grass,
  'mortalidade': Icons.heart_broken_outlined,
  'venda': Icons.sell_outlined,
};

/// Cores das barras de despesas por categoria.
const _coresBarras = [
  Color(0xFF5C6BC0),
  Color(0xFF26A69A),
  Color(0xFFFFA726),
  Color(0xFFEF5350),
  Color(0xFF66BB6A),
  Color(0xFFAB47BC),
  Color(0xFF8D6E63),
  Color(0xFF29B6F6),
];

/// Painel de indicadores: desembolso, GMD, lotação, mortalidade e venda em
/// relógios coloridos, comparados com referências da pecuária a pasto.
class PainelIndicadoresPage extends StatefulWidget {
  const PainelIndicadoresPage({super.key, this.arrobaB3});

  /// Para testes e prévias: preço da arroba sem buscar na internet.
  final double? arrobaB3;

  @override
  State<PainelIndicadoresPage> createState() => _PainelIndicadoresPageState();
}

class _PainelIndicadoresPageState extends State<PainelIndicadoresPage> {
  double? _b3;

  @override
  void initState() {
    super.initState();
    _b3 = widget.arrobaB3;
    if (_b3 == null) {
      buscarCotacaoB3().then((c) {
        if (c != null && mounted) setState(() => _b3 = c.linhas.first.fechamento);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Números da fazenda',
      corpo: AoMudar<PainelIndicadores>(
        carregar: () async => painelIndicadores(hojeIso(), arrobaReferencia: _b3),
        builder: (context, p) => ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 40), children: [
          _Resumo(p),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
            for (final i in p.indicadores) _CartaoIndicador(i),
          ]),
          const SizedBox(height: 14),
          _Despesas(p.despesasPorCategoria),
          const SizedBox(height: 14),
          const _Legenda(),
        ]),
      ),
    );
  }
}

class _Resumo extends StatelessWidget {
  const _Resumo(this.p);
  final PainelIndicadores p;

  @override
  Widget build(BuildContext context) {
    final nota = p.nota;
    final cor = nota == null
        ? Colors.blueGrey
        : (nota >= 80 ? corVerde : (nota >= 50 ? const Color(0xFFE09A00) : corVermelho));
    Widget bolinha(CorFaixa c) => Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            CircleAvatar(radius: 7, backgroundColor: corDaFaixa(c)),
            const SizedBox(width: 4),
            Text('${p.contar(c)} ${_rotulo(c).toLowerCase()}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Cores.olivaEscuro, Cores.oliva]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(children: [
        Container(
          width: 78,
          height: 78,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: cor, width: 6)),
          child: Text(nota == null ? '–' : '$nota',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: cor)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Nota da fazenda',
                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            Text('Últimos 12 meses · ${p.cabecas} cabeças${p.area == null ? '' : ' · ${numeroBr(p.area!)} ha'}',
                style: const TextStyle(color: Color(0xFFD9F2DF))),
            const SizedBox(height: 8),
            Wrap(runSpacing: 4, children: [
              bolinha(CorFaixa.verde),
              bolinha(CorFaixa.amarelo),
              bolinha(CorFaixa.vermelho),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _CartaoIndicador extends StatelessWidget {
  const _CartaoIndicador(this.i);
  final Indicador i;

  (double, double) get _limites {
    final r = i.ref;
    final a = r.posicao(r.verde), b = r.posicao(r.amarelo);
    return a < b ? (a, b) : (b, a);
  }

  void _explicar(BuildContext context) {
    final sec = _secaoDo[i.chave];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(_iconeDo[i.chave], color: corDaFaixa(i.cor), size: 30),
              const SizedBox(width: 8),
              Expanded(child: Text(i.nome, style: Theme.of(c).textTheme.titleLarge)),
              Chip(
                label: Text(_rotulo(i.cor), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                backgroundColor: corDaFaixa(i.cor),
              ),
            ]),
            const SizedBox(height: 8),
            Text(i.texto, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            if (i.detalhe.isNotEmpty) Text(i.detalhe),
            const SizedBox(height: 14),
            const Text('Como é calculado', style: TextStyle(fontWeight: FontWeight.w800)),
            Text(i.comoCalcula),
            const SizedBox(height: 12),
            const Text('Como melhorar', style: TextStyle(fontWeight: FontWeight.w800)),
            Text(i.dica),
            if (sec != null && podeVer(sec)) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(c);
                  Nav.ir(sec);
                },
                icon: const Icon(Icons.arrow_forward),
                label: Text('Abrir ${itensMenu[sec].$1}'),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cor = corDaFaixa(i.cor);
    final r = i.ref;
    return SizedBox(
      width: 176,
      child: Material(
        color: Colors.white,
        elevation: 1,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _explicar(context),
          child: Column(children: [
            Container(
              width: double.infinity,
              color: cor,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(children: [
                Icon(_iconeDo[i.chave], color: Colors.white, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(i.nome,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
              child: Column(children: [
                Relogio(
                  posicao: i.noRelogio == null ? null : r.posicao(i.noRelogio!),
                  limites: _limites,
                  menorMelhor: r.menorMelhor,
                ),
                const SizedBox(height: 6),
                Text(i.texto,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: i.valor == null ? Colors.blueGrey : Cores.tinta)),
                Text(i.unidade, style: const TextStyle(color: Colors.black54, fontSize: 13)),
                const SizedBox(height: 4),
                Text(i.detalhe,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: Colors.black87)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: cor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
                  child: Text(_rotulo(i.cor), style: TextStyle(color: cor, fontWeight: FontWeight.w800, fontSize: 13)),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Despesas extends StatelessWidget {
  const _Despesas(this.cats);
  final List<(String, double)> cats;

  @override
  Widget build(BuildContext context) {
    final total = cats.fold(0.0, (s, c) => s + c.$2);
    final maior = cats.isEmpty ? 1.0 : cats.first.$2;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.bar_chart, color: Color(0xFF5C6BC0)),
            const SizedBox(width: 6),
            const Expanded(
                child: Text('Despesas por categoria', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            Text(total == 0 ? '' : _reais(total), style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
          const Text('Últimos 12 meses', style: TextStyle(color: Colors.black54, fontSize: 13)),
          const SizedBox(height: 10),
          if (cats.isEmpty) const Text('Nenhuma despesa lançada em Quanto custa cada cabeça nos últimos 12 meses.'),
          for (final (k, (nome, v)) in cats.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(nome, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Text('${_reais(v)} · ${numeroBr(v / total * 100, casas: 0)}%',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 3),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: v / maior,
                    minHeight: 12,
                    color: _coresBarras[k % _coresBarras.length],
                    backgroundColor: const Color(0xFFEEF1F4),
                  ),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _Legenda extends StatelessWidget {
  const _Legenda();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          'Toque num relógio para ver como é calculado e como melhorar. As faixas verde, amarela e vermelha são '
          'referências aproximadas da pecuária de corte a pasto; cada fazenda tem a sua realidade. '
          'Para pôr as suas metas, use Relatórios › Metas × realizado.',
          style: TextStyle(color: Colors.black54, fontSize: 13.5),
        ),
      );
}
