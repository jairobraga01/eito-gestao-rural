// Peças iguais nas telas de ração: a que o app calcula e a da fórmula salva.
import 'package:material_ui/material_ui.dart';

import '../dados/formular_racao.dart';
import '../dados/proteinado.dart' show tamanhosBatida;
import '../tema.dart';
import '../util/util.dart';
import 'desenho_gado.dart';

/// Cor do cartão e do texto de cada atalho.
(Color, Color) coresDaRacao(TipoRacao t) => switch (t) {
      TipoRacao.corte => (const Color(0xFFF2C230), const Color(0xFF3A2A00)),
      TipoRacao.recria => (const Color(0xFF8CC8F0), const Color(0xFF06283F)),
      TipoRacao.leite => (const Color(0xFF8FD16A), const Color(0xFF12350A)),
      TipoRacao.creep => (const Color(0xFFFFA45C), const Color(0xFF431C00)),
    };

/// Faixa colorida com o desenho do gado, no alto da tela.
class TopoRacao extends StatelessWidget {
  const TopoRacao(this.tipo, this.texto, {super.key});
  final TipoRacao tipo;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final (fundo, cor) = coresDaRacao(tipo);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        DesenhoGado(tipo, largura: 88),
        const SizedBox(width: 14),
        Expanded(child: Text(texto, style: TextStyle(color: cor, fontSize: 17, fontWeight: FontWeight.w700))),
      ]),
    );
  }
}

/// Cartão de lista com a tarja da cor do atalho. [embaixo] fica fora do toque.
class CartaoRacao extends StatelessWidget {
  const CartaoRacao({super.key, required this.tipo, required this.aoTocar, required this.filhos, this.embaixo = const [], this.margem = const EdgeInsets.symmetric(vertical: 5)});
  final TipoRacao tipo;
  final VoidCallback aoTocar;
  final List<Widget> filhos, embaixo;
  final EdgeInsets margem;

  static const titulo = TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800);

  @override
  Widget build(BuildContext context) => Card(
        margin: margem,
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            onTap: aoTocar,
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(width: 10, color: coresDaRacao(tipo).$1),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: filhos),
                  ),
                ),
                const Icon(Icons.chevron_right),
                const SizedBox(width: 6),
              ]),
            ),
          ),
          ...embaixo,
        ]),
      );
}

/// Dado curto com ícone, nos cartões de lista.
class EtiquetaRacao extends StatelessWidget {
  const EtiquetaRacao(this.icone, this.texto, {super.key});
  final IconData icone;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icone, size: 17, color: Cores.olivaEscuro),
        const SizedBox(width: 4),
        Flexible(child: Text(texto, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Cores.olivaEscuro))),
      ]);
}

/// Dois campos na mesma linha.
Widget doisCampos(Widget a, Widget b) =>
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]);

/// Peso por cabeça: em gramas até 1 kg.
String pesoRacao(double kg) => kg < 1 ? '${numeroBr(kg * 1000, casas: 0)} g' : '${numeroBr(kg, casas: 2)} kg';

/// "São 450 g por cabeça, 0,15% do peso."
String quantoPorCabeca(double kgDia, double peso) => 'São ${pesoRacao(kgDia)} por cabeça por dia'
    '${peso > 0 ? ', ${numeroBr(kgDia / peso * 100, casas: 2)}% do peso' : ''}.';

/// Nome da ração; vazio, vale a [sugestao].
Widget campoNomeRacao(TextEditingController c, {String? sugestao}) => TextField(
      controller: c,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: 'Nome da ração',
        hintText: sugestao,
        floatingLabelBehavior: sugestao == null ? null : FloatingLabelBehavior.always,
      ),
    );

/// Campo que o app calcula: mesmo formato dos outros, em cinza.
Widget campoCalculado(String rotulo, String valor, {String? sufixo}) => InputDecorator(
      decoration: InputDecoration(labelText: rotulo, suffixText: sufixo, enabled: false),
      child: Text(valor, style: const TextStyle(fontSize: 16, color: Colors.black54)),
    );

/// Uma linha da lista de ingredientes: marcar, nome, quilos na batida e preço.
class LinhaIngrediente extends StatelessWidget {
  const LinhaIngrediente({
    super.key,
    required this.nome,
    required this.usar,
    required this.aoMarcar,
    this.precoKg,
    this.aoPreco,
    this.quilos,
    this.campo,
    this.foco = false,
  });
  final String nome;
  final bool usar, foco;
  final ValueChanged<bool> aoMarcar;
  final double? precoKg;
  final VoidCallback? aoPreco;

  /// Quilos: calculados pelo app ([quilos]) ou digitados ([campo]).
  final double? quilos;
  final TextEditingController? campo;

  @override
  Widget build(BuildContext context) {
    final semPreco = (precoKg ?? 0) <= 0;
    InputDecoration caixa(bool ativa) => InputDecoration(
          suffixText: 'kg',
          isDense: true,
          enabled: ativa,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        );
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      color: usar ? const Color(0xFFE3F3E6) : null,
      child: Row(children: [
        Checkbox(value: usar, onChanged: (v) => aoMarcar(v ?? false)),
        Expanded(
          child: InkWell(
            onTap: () => aoMarcar(!usar),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(nome, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ),
        if (usar && (campo != null || quilos != null))
          SizedBox(
            width: 92,
            child: campo != null
                ? TextField(
                    controller: campo,
                    autofocus: foco,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: caixa(true),
                  )
                : InputDecorator(
                    decoration: caixa(false),
                    child: Text(numeroBr(quilos!, casas: 1), style: const TextStyle(fontSize: 16, color: Colors.black54)),
                  ),
          ),
        TextButton(
          onPressed: aoPreco,
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
          child: Text(semPreco ? 'Pôr preço' : '${moeda(precoKg)}/kg',
              style: usar && semPreco ? const TextStyle(color: Cores.alerta) : null),
        ),
      ]),
    );
  }
}

String _mil(num kg) => kg.round() == 1000 ? '1.000' : numeroBr(kg.toDouble(), casas: 0);

/// "Batida de 1.000 kg".
String nomeBatida(num kg) => 'Batida de ${_mil(kg)} kg';

/// Escolha do tamanho da batida: 500 ou 1.000 kg.
class TamanhoBatida extends StatelessWidget {
  const TamanhoBatida(this.kg, this.aoMudar, {super.key});
  final int kg;
  final ValueChanged<int> aoMudar;

  @override
  Widget build(BuildContext context) => SegmentedButton<int>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: Cores.azul,
          selectedForegroundColor: Colors.white,
          minimumSize: const Size(0, 48),
        ),
        segments: [for (final t in tamanhosBatida) ButtonSegment(value: t, label: Text(nomeBatida(t), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)))],
        selected: {kg},
        onSelectionChanged: (s) => aoMudar(s.first),
      );
}

/// Como a batida é feita: tamanho, sacos vazios e mão de obra.
class CamposBatida extends StatelessWidget {
  const CamposBatida({super.key, required this.tamanho, required this.aoMudar, required this.sacos, required this.precoSaco, required this.maoObra});
  final int tamanho;
  final ValueChanged<int> aoMudar;
  final TextEditingController sacos, precoSaco, maoObra;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TamanhoBatida(tamanho, aoMudar),
        gap,
        doisCampos(campoTexto(sacos, 'Sacos vazios', numero: true), campoTexto(precoSaco, r'Preço (R$)', numero: true)),
        gap,
        campoTexto(maoObra, r'Mão de obra da batida (R$)', numero: true),
      ]);
}

/// Pergunta o preço do saco; devolve (preço, quilos do saco) ou nulo.
Future<(double, double)?> perguntarPreco(BuildContext context, String nome, {double? precoKg, required double kgSaco}) async {
  String n(double v) => numeroBr(v, casas: v % 1 == 0 ? 0 : 2).replaceAll('.', '');
  final preco = TextEditingController(text: precoKg == null ? '' : n(precoKg * kgSaco));
  final quilos = TextEditingController(text: n(kgSaco));
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Preço · $nome'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        campoTexto(preco, r'Preço do saco (R$)', numero: true, foco: true),
        gap,
        campoTexto(quilos, 'Peso do saco', numero: true, sufixo: 'kg'),
        gap,
        const Text('Comprou a granel? Ponha o preço da tonelada e 1000 kg.'),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
      ],
    ),
  );
  final p = lerNumero(preco.text)?.toDouble() ?? 0, q = lerNumero(quilos.text)?.toDouble() ?? 0;
  // O diálogo ainda usa os campos enquanto fecha.
  WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(milliseconds: 400), () {
        preco.dispose();
        quilos.dispose();
      }));
  if (ok != true) return null;
  if (p <= 0 || q <= 0) {
    if (context.mounted) avisar(context, 'Informe o preço e o peso do saco.');
    return null;
  }
  return (p, q);
}

/// O fim da tela, igual para toda ração: a conta, fazer ou comprar, a receita e os cuidados.
class ContaRacao extends StatelessWidget {
  const ContaRacao({
    super.key,
    required this.kgCab,
    required this.precoKg,
    this.custoVolumoso = 0,
    this.pb,
    this.ndt,
    this.extras = const [],
    required this.cabecas,
    required this.dias,
    required this.batida,
    required this.receita,
    required this.sacaria,
    required this.maoObra,
    required this.precoPronta,
    required this.kgPronta,
    this.aoBater,
    required this.cuidados,
  });

  /// Quilos por cabeça por dia e preço do quilo, já com sacos e mão de obra.
  final double kgCab, precoKg, custoVolumoso;
  final double? pb, ndt;
  final List<String> extras, cuidados;
  final int cabecas, dias;
  final double batida, sacaria, maoObra;
  final List<(String, double, double?)> receita;
  final TextEditingController precoPronta, kgPronta;
  final VoidCallback? aoBater;

  @override
  Widget build(BuildContext context) {
    final custoCab = kgCab * precoKg + custoVolumoso;
    final lote = kgCab * cabecas;
    final saco = lerNumero(precoPronta.text)?.toDouble() ?? 0, pesoSaco = lerNumero(kgPronta.text)?.toDouble() ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Secao('Quanto dar e quanto custa'),
      QuantoDar(kgCab, custoCab),
      const SizedBox(height: 6),
      if (pb != null) Text('${numeroBr(pb!, casas: 0)}% de proteína bruta${ndt == null ? '' : ' · ${numeroBr(ndt!, casas: 0)}% de NDT'}'),
      for (final e in extras) Text(e),
      const Secao('Fazer ou comprar pronta?'),
      doisCampos(campoTexto(precoPronta, r'Preço do saco (R$)', numero: true),
          campoTexto(kgPronta, 'Peso do saco', numero: true, sufixo: 'kg')),
      if (saco > 0 && pesoSaco > 0) ...[
        const SizedBox(height: 8),
        FazerOuComprar(pronta: saco / pesoSaco, feita: precoKg, kgPeriodo: lote * dias, comMaoDeObra: maoObra > 0),
      ],
      const Secao('A receita e a conta'),
      TabelaRacao(receita: receita, conta: [
        if (sacaria > 0) ('Sacos', '', moeda(sacaria), false),
        if (maoObra > 0) ('Mão de obra', '', moeda(maoObra), false),
        ('Batida', _mil(batida), moeda(receita.fold<double>(0, (s, l) => s + (l.$3 ?? 0)) + sacaria + maoObra), true),
        ('Preço por quilo', '', moeda(precoKg), true),
        ('Por cabeça por dia', numeroBr(kgCab, casas: 3), moeda(custoCab), false),
        ('Por dia ($cabecas cab.)', numeroBr(lote, casas: 2), moeda(custoCab * cabecas), false),
        ('Por mês (30 dias)', numeroBr(lote * 30, casas: 1), moeda(custoCab * cabecas * 30), false),
        ('No período ($dias dias)', numeroBr(lote * dias, casas: 1), moeda(custoCab * cabecas * dias), true),
      ]),
      if (dias > 0) Text('O período pede ${numeroBr(lote * dias / batida, casas: 1)} batida(s) de ${_mil(batida)} kg.'),
      if (aoBater != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Registrar batida'),
            onPressed: aoBater,
          ),
        ),
      const Secao('Cuidados'),
      Text(cuidados.join('\n\n')),
    ]);
  }
}

/// Os dois números grandes: quanto dar e quanto custa.
class QuantoDar extends StatelessWidget {
  const QuantoDar(this.kgDia, this.custoDia, {super.key});
  final double kgDia, custoDia;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: Kpi('Por cabeça por dia', pesoRacao(kgDia), icone: Icons.scale_outlined, linhas: 3)),
          Expanded(child: Kpi('Custo por cabeça por dia', moeda(custoDia), icone: Icons.attach_money, linhas: 3)),
        ]),
      );
}

/// Compara o quilo feito na fazenda com o da ração comprada pronta.
class FazerOuComprar extends StatelessWidget {
  const FazerOuComprar({super.key, required this.pronta, required this.feita, required this.kgPeriodo, this.comMaoDeObra = false});
  final double pronta, feita, kgPeriodo;
  final bool comMaoDeObra;

  @override
  Widget build(BuildContext context) {
    final dif = pronta - feita;
    final fazer = dif > 0;
    return Card(
      color: fazer ? const Color(0xFFE3F3E6) : const Color(0xFFFFF3D6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              dif.abs() < 0.005
                  ? 'Dá no mesmo'
                  : '${fazer ? 'Fazer' : 'Comprar pronta'} sai ${moeda(dif.abs())} mais barato por quilo',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)),
          Text('Pronta: ${moeda(pronta)}/kg · Feita aqui: ${moeda(feita)}/kg'),
          Text('Diferença no período: ${moeda(dif.abs() * kgPeriodo)}'),
          Text('Não conta ${comMaoDeObra ? '' : 'mão de obra nem '}o moinho. Compare rações com a mesma proteína.'),
        ]),
      ),
    );
  }
}

/// Receita e conta numa tabela só, uma linha por item: %, quilos e reais.
class TabelaRacao extends StatelessWidget {
  const TabelaRacao({super.key, required this.receita, required this.conta});

  /// (nome, quilos, custo). Custo nulo é ingrediente sem preço.
  final List<(String, double, double?)> receita;

  /// Linhas de fecho: (nome, quilos, valor, em destaque).
  final List<(String, String, String, bool)> conta;

  @override
  Widget build(BuildContext context) {
    final total = receita.fold<double>(0, (s, l) => s + l.$2);
    TableRow linha(String a, String p, String k, String v, {bool forte = false, bool alerta = false}) {
      final estilo = TextStyle(fontWeight: forte ? FontWeight.w800 : null);
      Widget num(String t, [TextStyle? e]) => Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(t, textAlign: TextAlign.right, softWrap: false, style: e ?? estilo),
          );
      return TableRow(children: [
        Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Text(a, style: estilo)),
        num(p, const TextStyle(color: Colors.black54)),
        num(k),
        num(v, alerta ? const TextStyle(color: Cores.alerta) : null),
      ]);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Table(
          columnWidths: const {0: FlexColumnWidth(), 1: IntrinsicColumnWidth(), 2: IntrinsicColumnWidth(), 3: IntrinsicColumnWidth()},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            linha('Item', '%', 'Kg', r'R$', forte: true),
            for (final (nome, q, custo) in receita)
              linha(nome, numeroBr(q / total * 100, casas: 1), numeroBr(q, casas: 1), custo == null ? 'sem preço' : moeda(custo), alerta: custo == null),
            for (final (nome, q, v, forte) in conta) linha(nome, '', q, v, forte: forte),
          ],
        ),
      ),
    );
  }
}

/// Tipo da fórmula e atalho em que ela aparece: escolhidos ou, em cinza, os que o app dá.
List<Widget> ondeAparece({required Widget tipo, required Widget atalho}) => [const Secao('Onde ela aparece'), tipo, gap, atalho];

/// Começo do trato: ração em quantidade entra aos poucos.
String? cuidadoComecar(double kgCab, double peso) => peso > 0 && kgCab > peso * 0.006
    ? '• Aumente aos poucos: até 0,5% do peso na primeira semana, 1% na segunda e 1,5% na terceira. Divida em dois tratos.'
    : (kgCab > 2 ? cuidadoAosPoucos : null);

/// Faixa do rodapé com a resposta, em cima do botão de salvar.
class FaixaResposta extends StatelessWidget {
  const FaixaResposta(this.texto, {super.key, this.alerta = false});
  final String texto;
  final bool alerta;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: alerta ? Cores.alerta : Cores.azul,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(texto,
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
      );
}

const cuidadoUreia = '• Tem ureia: comece com um terço da dose e suba em 2 semanas, misture bem e não deixe molhar no cocho. Ureia em excesso mata. '
    'Nunca dê para bezerro mamando nem para cavalo.';
const cuidadoSal = '• O sal segura o consumo. Se comerem demais, aumente o sal; se comerem pouco, diminua. Deixe água à vontade.';
const cuidadoSemNucleo = '• Sem núcleo na mistura: deixe sal mineral no cocho.';
const cuidadoNucleo = '• Siga a dose do rótulo do núcleo. Se tiver monensina, não deixe cavalo comer.';
const cuidadoAosPoucos = '• Aumente a ração aos poucos, em 2 semanas, e divida em dois tratos.';
const cuidadoCreep = '• Cocho cercado, onde só o bezerro passa, perto de onde as vacas descansam.';
const cuidadoComposicao = '• Usa a composição média dos alimentos, sem a proteína do núcleo. A análise do seu pasto ou silagem muda a conta: confira com o zootecnista ou veterinário.';
