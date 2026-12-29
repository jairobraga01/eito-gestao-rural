import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../dados/comercial.dart' show garantiaDePeso;
import '../dados/db.dart';
import '../dados/financeiro.dart' show sincronizarGadoNasContas;
import '../dados/negocio.dart';
import '../dados/numeracao.dart';
import '../dados/cadastro_animal.dart' show diasQuarentena;
import '../dados/compras_extras.dart';
import '../dados/tarefas.dart' show salvarTarefa;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../util/util.dart';
import '../widgets/prazo.dart';
import '../dados/planos.dart';
import '../dados/documentos_fazenda.dart' show apagarDocumentosDaCompra, guardarDocumentoCompra;
import '../dados/romaneio_leitura.dart' show RomaneioLido;
import 'anexos.dart';
import 'exportar_movimentos.dart';
import 'atalhos_app.dart' show lancarComDesfazer;
import 'romaneio.dart' show lerRomaneioDoArquivo;
import 'vendedores_gado.dart' show VendedoresGadoPage;
import 'base.dart';
import 'contatos.dart' show CampoContato;

const tiposEntrada = ['Compra', 'Rebanho existente', 'Transferência', 'Doação', 'Outro'];

/// Seta de entrada (verde, para baixo) e de saída (vermelha, para cima).
const iconeEntrada = Icons.arrow_circle_down_outlined;
const iconeSaida = Icons.arrow_circle_up_outlined;

class EntradasPage extends StatelessWidget {
  const EntradasPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Gado comprado',
      acoes: [
        IconButton(
          tooltip: 'De quem comprar gado',
          icon: const Icon(Icons.handshake_outlined),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VendedoresGadoPage())),
        ),
        IconButton(
          key: const Key('exportar-entradas-saidas'),
          tooltip: 'Planilha de entradas e saídas',
          icon: const Icon(Icons.table_view_outlined),
          onPressed: () => exportarEntradasSaidas(context),
        ),
      ],
      fab: Db.ehContador ? null : FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Nova compra'),
        onPressed: () => lancarComDesfazer(context, 'Compras', const EntradaFormPage()),
      ),
      corpo: AoMudar<List<Reg>>(
        carregar: Db.entradas,
        builder: (context, lista) {
          if (lista.isEmpty) {
            return Vazio('Nenhuma compra ou entrada registrada.',
                icone: iconeEntrada,
                botao: Db.ehContador ? null : 'Lançar a primeira compra',
                onBotao: () => lancarComDesfazer(context, 'Gado comprado', const EntradaFormPage()));
          }
          final ano = DateTime.now().year;
          final resumo = resumoCompras(lista, ano);
          final topo = resumo == null ? 0 : 1;
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 88),
            itemCount: lista.length + topo,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (c, i) {
              if (topo == 1 && i == 0) return _ResumoCompras(resumo!, ano);
              final e = lista[i - topo];
              final compra = e['tipo'] == 'Compra';
              return ListTile(
                leading: const Icon(iconeEntrada, color: Colors.green, size: 30),
                title: Text('${e['tipo']} · ${e['quantidade'] ?? 0} cab.'
                    '${compra && e['valor_total'] != null ? ' · ${moeda(e['valor_total'] as num)}' : ''}'),
                subtitle: Text([
                  br(e['data']),
                  if (txt(e['origem']).isNotEmpty) txt(e['origem']),
                  if (txt(e['brincos']).isNotEmpty) 'Brincos: ${e['brincos']}',
                ].join(' · ')),
                onTap: () => _detalhe(context, e),
              );
            },
          );
        },
      ),
    );
  }

  /// Completa a origem da compra (para o dossiê de origem).
  Future<void> _origem(BuildContext context, Reg e) async {
    final gta = TextEditingController(text: txt(e['gta']));
    final mun = TextEditingController(text: txt(e['municipio_origem']));
    final car = TextEditingController(text: txt(e['car_origem']));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Origem da compra'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          campoTexto(gta, 'Nº da GTA'),
          gap,
          campoTexto(mun, 'Município/UF da fazenda de origem'),
          gap,
          campoTexto(car, 'CAR da fazenda de origem'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) {
      await Db.atualizar('entradas', e['id'] as int, {
        'gta': nulo(gta.text),
        'municipio_origem': nulo(mun.text),
        'car_origem': nulo(car.text),
      });
    }
    for (final x in [gta, mun, car]) {
      x.dispose();
    }
  }

  /// Peso combinado por cabeça e o preço do kg para acertar a diferença.
  Future<void> _garantia(BuildContext context, Reg e) async {
    String n(Object? v) => v is num ? num1(v) : '';
    final peso = TextEditingController(text: n(e['peso_garantido']));
    final preco = TextEditingController(text: n(e['preco_garantia']));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Compra com garantia de peso'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Se o gado chegar mais leve ou mais pesado que o combinado, o Eito mostra quanto cobrar ou pagar.'),
          gap,
          campoTexto(peso, 'Peso combinado por cabeça', numero: true, sufixo: 'kg'),
          gap,
          campoTexto(preco, 'Preço do kg para o acerto (vazio: pelo valor pago)', numero: true, sufixo: 'R\$/kg'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok == true) {
      await Db.atualizar('entradas', e['id'] as int,
          {'peso_garantido': lerNumero(peso.text), 'preco_garantia': lerNumero(preco.text)});
      if (context.mounted && (e['peso_total'] as num?) == null) {
        avisar(context, 'Lance o peso total na chegada (Corrigir) para ver a diferença.');
      }
    }
    peso.dispose();
    preco.dispose();
  }

  Future<void> _detalhe(BuildContext context, Reg e) async {
    final qtd = (e['quantidade'] as int?) ?? 0;
    final peso = e['peso_total'] as num?;
    final valor = e['valor_total'] as num?;
    final excluir = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${e['tipo']} de ${br(e['data'])}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Info('Cabeças', '$qtd'),
              Info('Peso total', kg(peso)),
              if (peso != null && qtd > 0) Info('Peso médio', kg(peso / qtd)),
              if (e['subtotal'] is num) ...[
                Info('Subtotal', moeda(e['subtotal'] as num)),
                Info('Comissão (${num1(e['comissao_pct'] as num? ?? 0)}%)', moeda(e['comissao'] as num?)),
                if ((e['nota'] as num? ?? 0) > 0) Info('Nota', moeda(e['nota'] as num)),
                if ((e['frete'] as num? ?? 0) > 0) Info('Frete', moeda(e['frete'] as num)),
              ],
              Info(e['subtotal'] is num ? 'Total pago' : 'Valor total', moeda(valor)),
              if (valor != null && qtd > 0) Info('Média por cabeça', moeda(valor / qtd)),
              if (valor != null && peso != null && peso > 0) Info('Por kg vivo', moeda(valor / peso)),
              Info('Vendedor / origem', txt(e['origem'])),
              Info('GTA', txt(e['gta'])),
              Info('Município da origem', txt(e['municipio_origem'])),
              Info('CAR da origem', txt(e['car_origem'])),
              Info('Brincos', txt(e['brincos'])),
              Info('Observações', txt(e['obs'])),
              if (garantiaDePeso(e) case final g?) ...[
                const Divider(),
                Info('Peso garantido', '${kg(g.garantido)}/cab. · chegou ${kg(g.chegou)}'),
                Info('Diferença', '${g.diferencaKg >= 0 ? '+' : ''}${kg(g.diferencaKg)} no lote'),
                if (g.acerto != null)
                  Info(g.acerto! < 0 ? 'Cobrar do vendedor' : 'Pagar a mais ao vendedor', moeda(g.acerto!.abs())),
              ],
              if (e['tipo'] == 'Compra')
                if (resultadoDaCompra(e) case final r when r.animais > 0) ...[
                  const Divider(),
                  const Align(alignment: Alignment.centerLeft, child: Text('Resultado do lote', style: TextStyle(fontWeight: FontWeight.w700))),
                  Info('Animais', '${r.ativos} no rebanho · ${r.vendidos} vendidos${r.mortos > 0 ? ' · ${r.mortos} mortos' : ''}'),
                  if (r.diasMedios != null) Info('Dias na fazenda (média)', num1(r.diasMedios!)),
                  if (r.ganhoMedio != null) Info('Ganho de peso (média)', '${kg(r.ganhoMedio)}${r.gmd == null ? '' : ' · ${num1(r.gmd! * 1000)} g/dia'}'),
                  if (r.vendidos > 0) ...[
                    Info('Vendidos por', moeda(r.receita)),
                    Info('Custo de compra deles', moeda(r.custo)),
                    Info(r.resultado >= 0 ? 'Ganho na venda' : 'Perda na venda', moeda(r.resultado)),
                  ],
                ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(c, false);
              await _origem(context, e);
            },
            child: const Text('Origem/GTA'),
          ),
          if (Db.podeGravar('entradas') && e['interna_de'] == null)
            TextButton(
              key: const Key('compra-corrigir'),
              onPressed: () {
                Navigator.pop(c, false);
                Navigator.push(context, MaterialPageRoute(builder: (_) => EntradaFormPage(editar: Db.registro('entradas', e['id'] as int) ?? e)));
              },
              child: const Text('Corrigir'),
            ),
          if (e['tipo'] == 'Compra' && Db.podeGravar('entradas'))
            TextButton(
              key: const Key('compra-garantia'),
              onPressed: () async {
                Navigator.pop(c, false);
                await _garantia(context, e);
              },
              child: const Text('Garantia de peso'),
            ),
          TextButton(
            key: const Key('compra-documentos'),
            onPressed: () {
              Navigator.pop(c, false);
              Navigator.push(context, MaterialPageRoute(builder: (_) => DocumentosCompraPage(entradaId: e['id'] as int)));
            },
            child: const Text('Documentos'),
          ),
          // O contador vê as compras mas não as apaga (sumiriam só as contas).
          if (Db.podeGravar('entradas') && Db.podeGravar('animais') && e['interna_de'] == null)
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Excluir')),
          FilledButton(onPressed: () => Navigator.pop(c, false), child: const Text('Fechar')),
        ],
      ),
    );
    if (excluir != true || !context.mounted) return;
    if (!Db.podeGravar('entradas') || !Db.podeGravar('animais')) return;
    await excluirCompra(context, e);
  }
}

/// Apaga a compra depois de perguntar o que fazer com os animais. Com
/// [comContas], as contas já pagas dela saem junto, sem outra pergunta.
/// Devolve se apagou.
Future<bool> excluirCompra(BuildContext context, Reg e, {bool comContas = false}) async {
  final op = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Excluir entrada?'),
      content: Text('${comContas ? 'As contas desta compra também saem do caixa. ' : ''}'
          'E os ${(e['quantidade'] as int?) ?? 0} animais que chegaram nela?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
        TextButton(onPressed: () => Navigator.pop(c, 'manter'), child: const Text('Manter no rebanho')),
        FilledButton(onPressed: () => Navigator.pop(c, 'apagar'), child: const Text('Apagar os animais')),
      ],
    ),
  );
  if (op == null) return false;
  await Db.excluirEntrada(e['id'] as int, apagarAnimais: op == 'apagar');
  apagarDocumentosDaCompra(e['id'] as int).ignore();
  await apagarParcelasAbertas('entrada:${e['id']}');
  final pagas = contasPagasDe('entrada:${e['id']}');
  if (pagas.isNotEmpty &&
      (comContas ||
          context.mounted &&
              await confirmar(context, 'Apagar também ${pagas.length} conta(s) já paga(s)?',
                  'Elas vieram desta compra e continuam no livro caixa, no LCDPR e no Imposto de Renda.',
                  ok: 'Apagar'))) {
    await apagarContasPagas('entrada:${e['id']}');
  }
  return true;
}

/// Separa os brincos digitados (um por linha, ou por vírgula, ponto e vírgula ou espaço).
List<String> separarBrincos(String texto) =>
    texto.split(RegExp(r'[\s,;]+')).map((b) => b.trim()).where((b) => b.isNotEmpty).toList();

class EntradaFormPage extends StatefulWidget {
  const EntradaFormPage({super.key, this.editar});

  /// Compra já lançada para corrigir (os animais não mudam).
  final Reg? editar;

  @override
  State<EntradaFormPage> createState() => _EntradaFormPageState();
}

class _EntradaFormPageState extends State<EntradaFormPage> {
  String? tipo = 'Compra';
  String data = hojeIso();
  String sexo = 'M';
  String? categoria;
  int? loteId;
  String? nascimento;
  final brincos = TextEditingController();
  final raca = TextEditingController();
  final peso = TextEditingController();
  final valor = TextEditingController();

  /// Como o preço foi dado: por cabeça, do lote, por kg vivo ou por arroba (peso vivo ÷ 30).
  String modoPreco = 'cabeca';
  bool get porCabeca => modoPreco == 'cabeca';

  /// Quarentena de 30 dias e tarefas de entrada (vacina e vermífugo).
  bool quarentena = true;

  /// Remédio dado na origem: animal em carência até esta data.
  String? carenciaAte;
  late final comissao = TextEditingController(text: num1(comissaoPadrao()));
  final nota = TextEditingController();
  final frete = TextEditingController();
  bool aPrazo = false;
  final parcelas = TextEditingController(text: '1');
  late String primeiro = vencimentoSugerido(data);
  final origem = TextEditingController();
  final gta = TextEditingController();
  final carOrigem = TextEditingController();
  final municipioOrigem = TextEditingController();
  final obs = TextEditingController();
  bool salvando = false;

  // Gado sem brinco: o Eito gera a numeração (prefixo_001, prefixo_002...).
  bool gerar = false;
  final quantidade = TextEditingController();
  final prefixo = TextEditingController();
  final inicio = TextEditingController();
  bool prefixoEditado = false;

  /// Romaneio de balança lido pela foto ou PDF (o arquivo fica na compra).
  RomaneioLido? romaneio;
  String status = '';

  /// Nota fiscal de compra do gado: valor total, vendedor, data e nº da nota.
  ({String nome, String tipo, Uint8List bytes})? arquivoNota, arquivoGta;

  Future<void> _lerNota() async {
    setState(() => status = 'Escolha a nota…');
    try {
      ({String nome, String tipo, Uint8List bytes})? arq;
      final t = await lerNotaDeArquivo(
          aviso: (x) => mounted ? setState(() => status = x) : null, arquivo: (n, ti, b) => arq = (nome: n, tipo: ti, bytes: b));
      if (t == null || !mounted) return;
      if (pareceGta(t)) {
        final g = lerGta(t);
        arquivoGta = arq;
        setState(() {
          if (g.numero != null) gta.text = g.numeroCompleto;
          if (g.origem != null && origem.text.trim().isEmpty) origem.text = g.origem!;
          if (g.total != null && separarBrincos(brincos.text).isEmpty && !gerar && widget.editar == null) {
            gerar = true;
            quantidade.text = '${g.total}';
          }
          _sugerir();
        });
        avisar(context, ['GTA lida', if (g.numero != null) g.numeroCompleto, if (g.total != null) '${g.total} cab.', if (g.finalidade != null) g.finalidade!].join(' · '));
        return;
      }
      arquivoNota = arq;
      final l = lerNotaGado(t);
      if (l.vazia) {
        avisar(context, 'Não achei os dados da nota. Tente o XML ou uma foto mais nítida.');
        return;
      }
      setState(() {
        tipo = 'Compra';
        if (l.data != null) {
          data = l.data!;
          primeiro = vencimentoSugerido(data);
        }
        if (l.emitente != null && origem.text.trim().isEmpty) origem.text = l.emitente!;
        if (l.total != null) {
          modoPreco = 'lote';
          valor.text = num1(l.total!);
        }
        if (l.cabecas != null && separarBrincos(brincos.text).isEmpty && !gerar) {
          gerar = true;
          quantidade.text = '${l.cabecas}';
        }
        if (l.pesoTotal != null && peso.text.trim().isEmpty) peso.text = num1(l.pesoTotal!);
        if (l.gta != null && gta.text.trim().isEmpty) gta.text = l.gta!;
        if (l.numero != null) {
          final x = 'NF ${l.numero}';
          if (!obs.text.contains(x)) obs.text = [if (obs.text.trim().isNotEmpty) obs.text.trim(), x].join(' · ');
        }
        _sugerir();
      });
      avisar(context, ['Nota lida', if (l.total != null) moeda(l.total), if (l.cabecas != null) '${l.cabecas} cab.'].join(' · '));
    } catch (e) {
      if (mounted) avisar(context, '$e');
    } finally {
      if (mounted) setState(() => status = '');
    }
  }

  Future<void> _lerRomaneio() async {
    setState(() => status = 'Escolha a foto ou o PDF…');
    final l = await lerRomaneioDoArquivo(context, const [], status: (x) => mounted ? setState(() => status = x) : null);
    if (!mounted) return;
    setState(() => status = '');
    if (l == null) return;
    setState(() {
      romaneio = l;
      tipo = 'Compra';
      if (l.data != null) {
        data = l.data!;
        primeiro = vencimentoSugerido(data);
      }
      final pv = l.pesoVivoTotal ?? l.carcacaTotal;
      if (pv != null) peso.text = num1(pv);
      if (l.frigorifico != null && origem.text.trim().isEmpty) origem.text = l.frigorifico!;
      if (l.cabecas != null && separarBrincos(brincos.text).isEmpty) {
        gerar = true;
        quantidade.text = '${l.cabecas}';
      }
      final nota = ['Romaneio de balança', if (l.numero != null) 'nº ${l.numero}'].join(' ');
      if (!obs.text.contains(nota)) obs.text = [if (obs.text.trim().isNotEmpty) obs.text.trim(), nota].join(' · ');
      _sugerir();
    });
    avisar(context, [
      'Romaneio lido',
      if (l.cabecas != null) '${l.cabecas} cab.',
      if (l.pesoVivoTotal != null) 'peso ${kg(l.pesoVivoTotal)}',
      if (l.pesoMedio != null) 'média ${kg(l.pesoMedio)}',
    ].join(' · '));
  }

  @override
  void initState() {
    super.initState();
    _sugerir();
    final e = widget.editar;
    if (e != null) {
      String n(Object? v) => v is num ? num1(v) : '';
      tipo = txt(e['tipo']);
      data = txt(e['data']).isEmpty ? data : txt(e['data']);
      peso.text = n(e['peso_total']);
      modoPreco = txt(e['modo_preco']).isEmpty ? (e['subtotal'] is num ? 'lote' : 'cabeca') : txt(e['modo_preco']);
      valor.text = modoPreco == 'lote' ? n(e['subtotal']) : n(e['preco_unit']);
      if (e['comissao_pct'] is num) comissao.text = n(e['comissao_pct']);
      nota.text = n(e['nota']);
      frete.text = n(e['frete']);
      origem.text = txt(e['origem']);
      gta.text = txt(e['gta']);
      carOrigem.text = txt(e['car_origem']);
      municipioOrigem.text = txt(e['municipio_origem']);
      obs.text = txt(e['obs']);
    }
  }

  /// Corrige a compra já lançada: os animais e as parcelas ficam como estão.
  Future<void> _salvarEdicao() async {
    final e = widget.editar!;
    final n = (e['quantidade'] as num?)?.toInt() ?? 0;
    final conta = _conta(n);
    setState(() => salvando = true);
    await Db.atualizar('entradas', e['id'] as int, {
      'data': data,
      'peso_total': lerNumero(peso.text),
      'valor_total': conta?.total,
      'subtotal': conta?.subtotal,
      'comissao_pct': conta?.comissaoPct,
      'comissao': conta?.comissao,
      'nota': conta?.nota,
      'frete': conta?.frete,
      'modo_preco': conta == null ? null : modoPreco,
      'preco_unit': conta == null ? null : lerNumero(valor.text),
      'origem': nulo(origem.text),
      'gta': nulo(gta.text),
      'car_origem': nulo(carOrigem.text),
      'municipio_origem': nulo(municipioOrigem.text),
      'obs': nulo(obs.text),
    });
    if (!mounted) return;
    final mudou = conta == null || conta.total == e['valor_total'] ? 0 : await reajustarParcelas('entrada:${e['id']}', conta.total);
    await sincronizarGadoNasContas();
    if (!mounted) return;
    avisar(context, mudou > 0 ? 'Compra corrigida. $mudou parcela(s) a pagar ajustada(s) ao novo valor.' : 'Compra corrigida.');
    Navigator.pop(context, true);
  }

  /// Atualiza o prefixo sugerido (enquanto a pessoa não o mudou) e o próximo número.
  void _sugerir() {
    if (!prefixoEditado) {
      prefixo.text = prefixoSugerido(categoria: categoria, sexo: sexo, tipo: tipo ?? '', data: data);
    }
    inicio.text = '${proximoNumero(prefixo.text)}';
  }

  List<String> _lista() {
    if (!gerar) return separarBrincos(brincos.text);
    final qtd = int.tryParse(quantidade.text.trim()) ?? 0;
    final ini = int.tryParse(inicio.text.trim()) ?? 1;
    if (qtd <= 0 || qtd > 5000 || prefixo.text.trim().isEmpty) return const [];
    return gerarBrincos(prefixo.text, ini < 1 ? 1 : ini, qtd);
  }

  @override
  void dispose() {
    for (final c in [brincos, raca, peso, valor, parcelas, comissao, nota, frete, origem, gta, carOrigem, municipioOrigem, obs, quantidade, prefixo, inicio]) {
      c.dispose();
    }
    super.dispose();
  }

  ContaCompra? _conta(int n) {
    final v = lerNumero(valor.text);
    if (tipo != 'Compra' || v == null) return null;
    final sub = subtotalCompra(modoPreco, v, cabecas: n, pesoTotal: lerNumero(peso.text));
    if (sub == null) return null;
    return ContaCompra(
      cabecas: n,
      subtotal: sub,
      comissaoPct: (lerNumero(comissao.text) ?? 0).toDouble(),
      nota: (lerNumero(nota.text) ?? 0).toDouble(),
      frete: (lerNumero(frete.text) ?? 0).toDouble(),
    );
  }

  Future<void> salvar() async {
    if (widget.editar != null) return _salvarEdicao();
    final lista = _lista();
    if (lista.isEmpty) {
      avisar(context,
          gerar ? 'Diga quantos animais (até 5.000 por vez) e o prefixo.' : 'Digite os brincos dos animais que chegaram.');
      return;
    }
    final trava = bloqueioDeAnimais(hojeIso(), novos: lista.length);
    if (trava != null) {
      avisar(context, trava);
      return;
    }
    if (!await confirmar(
        context,
        'Confirmar ${tipo!.toLowerCase()}',
        '${lista.length} animal(is) entrarão no rebanho'
            '${gerar ? ', de ${lista.first} até ${lista.last}' : ''}.')) {
      return;
    }
    setState(() => salvando = true);
    final conta = _conta(lista.length);
    if (conta != null) await lembrarAjustesNegocio({'comissao_pct': conta.comissaoPct});
    try {
      final id = await Db.registrarEntrada({
        'tipo': tipo,
        'data': data,
        'peso_total': lerNumero(peso.text),
        'valor_total': conta?.total,
        if (conta != null) ...{
          'subtotal': conta.subtotal,
          'comissao_pct': conta.comissaoPct,
          'comissao': conta.comissao,
          'nota': conta.nota,
          'frete': conta.frete,
          'modo_preco': modoPreco,
          'preco_unit': lerNumero(valor.text),
        },
        'origem': nulo(origem.text),
        'gta': nulo(gta.text),
        'car_origem': nulo(carOrigem.text),
        'municipio_origem': nulo(municipioOrigem.text),
        'obs': nulo(obs.text),
      }, lista, {
        'sexo': sexo,
        'categoria': categoria,
        'raca': nulo(raca.text),
        'lote_id': loteId,
        'nascimento': nascimento,
        if (tipo == 'Compra' && quarentena) 'quarentena_ate': somaDias(data, diasQuarentena),
        if (carenciaAte != null) 'carencia_ate': carenciaAte,
      });
      if (tipo == 'Compra' && quarentena) {
        for (final t in tarefasDeChegada(lista.length, data, nulo(origem.text))) {
          await salvarTarefa(t);
        }
      }
      if (Db.podeGravar('documentos')) {
        for (final (campo, f) in [('romaneio', romaneio?.arquivo), ('nota', arquivoNota), ('gta', arquivoGta)]) {
          if (f == null) continue;
          guardarDocumentoCompra(id, campo, nome: f.nome, tipo: f.tipo, bytes: f.bytes).catchError((_) => '').ignore();
        }
      }
      if (conta != null && aPrazo) {
        await lancarParcelas(
          receita: false,
          origem: 'entrada:$id',
          total: conta.total,
          parcelas: (int.tryParse(parcelas.text.trim()) ?? 1).clamp(1, 120),
          primeiro: primeiro,
          descricao: 'Compra de ${lista.length} cab.${origem.text.trim().isEmpty ? '' : ' de ${origem.text.trim()}'}',
          participante: nulo(origem.text),
        );
      }
    } on RegistroDuplicado catch (e) {
      setState(() => salvando = false);
      if (mounted) avisar(context, e.mensagem);
      return;
    }
    await sincronizarGadoNasContas(); // compra à vista entra nas Despesas
    if (!mounted) return;
    avisar(context, 'Entrada registrada.');
    Navigator.pop(context, true);
  }

  Widget _numero(TextEditingController c, String label, {String? sufixo, String? prefixo}) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, suffixText: sufixo, prefixText: prefixo),
        onChanged: (_) => setState(() {}),
      );

  @override
  Widget build(BuildContext context) {
    final compra = tipo == 'Compra';
    final gerados = _lista();
    final n = gerados.length;
    final p = lerNumero(peso.text);
    final conta = _conta(n);
    final v = conta?.total;
    final editando = widget.editar != null;
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text(editando ? 'Corrigir ${txt(widget.editar!['tipo']).toLowerCase()}' : 'Nova entrada'), actions: [
        IconButton(
          key: const Key('compra-ler-romaneio'),
          tooltip: 'Ler romaneio (foto ou PDF)',
          icon: const Icon(Icons.document_scanner_outlined),
          onPressed: status.isNotEmpty ? null : _lerRomaneio,
        ),
      ]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (status.isNotEmpty) ...[LinearProgressIndicator(), const SizedBox(height: 4), Text(status), gap]
          else if (romaneio == null && !editando) ...[
            OutlinedButton.icon(
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('Ler romaneio da balança (foto ou PDF)'),
              onPressed: _lerRomaneio,
            ),
            OutlinedButton.icon(
              key: const Key('compra-ler-nota'),
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('Ler nota fiscal ou GTA (XML, PDF ou foto)'),
              onPressed: _lerNota,
            ),
          ] else if (romaneio != null)
            Card(
              key: const Key('compra-romaneio-lido'),
              color: Colors.green.shade50,
              child: ListTile(
                leading: const Icon(Icons.check_circle_outline, color: Colors.green),
                title: Text('Romaneio lido${romaneio!.frigorifico == null ? '' : ' · ${romaneio!.frigorifico}'}'),
                subtitle: const Text('Confira os dados. Cada animal ganha o peso médio como pesagem de entrada.'),
              ),
            ),
          gap,
          if (!editando) escolha('Tipo', tipo, tiposEntrada, (x) => setState(() {
                tipo = x;
                if (x == 'Rebanho existente') gerar = true;
                _sugerir();
              })),
          if (tipo == 'Rebanho existente' && !editando)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Para cadastrar o gado que já está na fazenda, de uma vez.',
                  style: TextStyle(color: Colors.black54)),
            ),
          gap,
          DateField(
              label: 'Data',
              value: data,
              obrigatorio: true,
              onChanged: (x) => setState(() {
                    data = x!;
                    primeiro = vencimentoSugerido(data);
                    _sugerir();
                  })),
          if (editando) ...[
            gap,
            Text('${widget.editar!['quantidade'] ?? 0} animal(is) nesta compra. Os animais se corrigem na ficha de cada um.',
                style: const TextStyle(color: Colors.black54)),
            gap,
          ] else ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: gerar,
            title: const Text('Sem brinco: gerar a numeração'),
            subtitle: const Text('Ex.: vaca_fazenda_001, vaca_fazenda_002...'),
            onChanged: (v) => setState(() => gerar = v),
          ),
          if (gerar) ...[
            TextField(
              controller: quantidade,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Quantos animais *', suffixText: 'cab.'),
            ),
            gap,
            TextField(textCapitalization: TextCapitalization.sentences, 
              controller: prefixo,
              onChanged: (_) => setState(() {
                prefixoEditado = true;
                inicio.text = '${proximoNumero(prefixo.text)}';
              }),
              decoration: const InputDecoration(labelText: 'Prefixo', helperText: 'Muda sozinho com a categoria e a data.'),
            ),
            gap,
            TextField(
              controller: inicio,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                  labelText: 'Começar do número', helperText: 'Já vem o próximo livre, para continuar a contagem.'),
            ),
            if (n > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(n == 1 ? gerados.first : '${gerados.first} até ${gerados.last}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
          ] else
          TextField(
            controller: brincos,
            maxLines: 4,
            minLines: 2,
            keyboardType: TextInputType.multiline,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Brincos *',
              helperText: 'Um por linha, ou separados por vírgula. $n animal(is).',
            ),
          ),
          gap,
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'M', label: Text('Machos')),
              ButtonSegment(value: 'F', label: Text('Fêmeas')),
            ],
            selected: {sexo},
            onSelectionChanged: (s) => setState(() {
              sexo = s.first;
              categoria = null;
              _sugerir();
            }),
          ),
          gap,
          escolha('Categoria', categoria, sexo == 'F' ? categoriasF : categoriasM, (x) => setState(() {
                categoria = x;
                _sugerir();
              })),
          gap,
          campoRaca(raca),
          gap,
          AoMudar<List<Reg>>(
            carregar: () => Db.lotes(soAtivos: true),
            builder: (context, lotes) =>
                escolhaId('Lote', loteId, lotes, (x) => setState(() => loteId = x), vazio: 'Sem lote'),
          ),
          gap,
          DateField(label: 'Nascimento (aproximado)', value: nascimento, onChanged: (x) => setState(() => nascimento = x)),
          gap,
          ],
          TextField(
            controller: peso,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
                labelText: 'Peso total vivo', suffixText: 'kg', helperText: 'Cada animal recebe o peso médio como pesagem de entrada.'),
          ),
          if (compra) ...[
            gap,
            SegmentedButton<String>(
              key: const Key('compra-modo-preco'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'cabeca', label: Text('Cabeça')),
                ButtonSegment(value: 'lote', label: Text('Lote')),
                ButtonSegment(value: 'kg', label: Text('Kg')),
                ButtonSegment(value: 'arroba', label: Text('Arroba')),
              ],
              selected: {modoPreco},
              onSelectionChanged: (s) => setState(() => modoPreco = s.first),
            ),
            gap,
            TextField(
              controller: valor,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: rotuloPrecoCompra[modoPreco],
                prefixText: r'R$ ',
                helperText: modoPreco == 'arroba'
                    ? 'Arroba no peso vivo = peso ÷ 30.${p == null ? ' Informe o peso total.' : ' ${num1(p / 30)} @.'}'
                    : modoPreco == 'kg' && p == null
                        ? 'Informe o peso total.'
                        : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            gap,
            Row(children: [
              Expanded(child: _numero(comissao, 'Comissão do comprador', sufixo: '%')),
              const SizedBox(width: 8),
              Expanded(child: _numero(nota, 'Nota', prefixo: r'R$ ')),
              const SizedBox(width: 8),
              Expanded(child: _numero(frete, 'Frete', prefixo: r'R$ ')),
            ]),
            CamposPrazo(
              receita: false,
              aPrazo: aPrazo,
              parcelas: parcelas,
              primeiro: primeiro,
              onAPrazo: (x) => setState(() => aPrazo = x),
              onPrimeiro: (x) => setState(() => primeiro = x),
              onMudou: () => setState(() {}),
            ),
          ],
          gap,
          CampoContato(controller: origem, label: compra ? 'Vendedor' : 'Origem', tipo: 'Fornecedor'),
          gap,
          campoTexto(gta, 'Nº da GTA'),
          gap,
          campoTexto(municipioOrigem, 'Município/UF da fazenda de origem'),
          gap,
          campoTexto(carOrigem, 'CAR da fazenda de origem (para o dossiê de origem)'),
          gap,
          if (compra && !editando) ...[
            SwitchListTile(
              key: const Key('compra-quarentena'),
              contentPadding: EdgeInsets.zero,
              value: quarentena,
              title: const Text('Quarentena de 30 dias'),
              subtitle: const Text('Cria as tarefas de chegada: vacina, vermífugo e conferir a GTA.'),
              onChanged: (x) => setState(() => quarentena = x),
            ),
            DateField(
              label: 'Em carência de remédio até (dado na origem)',
              value: carenciaAte,
              onChanged: (x) => setState(() => carenciaAte = x),
            ),
            gap,
          ],
          campoTexto(obs, 'Observações', linhas: 3),
          if (n > 0 && ((compra && v != null) || (p != null && p > 0)))
            Card(
              margin: const EdgeInsets.only(top: 16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (conta != null) ...[
                      Info('Subtotal', moeda(conta.subtotal)),
                      Info('Comissão (${num1(conta.comissaoPct)}%)', moeda(conta.comissao)),
                      if (conta.nota > 0) Info('Nota', moeda(conta.nota)),
                      if (conta.frete > 0) Info('Frete', moeda(conta.frete)),
                      Info('Total pago', moeda(conta.total)),
                    ],
                    if (compra && v != null) Info('Média por cabeça', moeda(v / n)),
                    if (compra && v != null && p != null && p > 0) Info('Por kg vivo', moeda(v / p)),
                    if (p != null && p > 0) Info('Peso médio', kg(p / n)),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: salvando ? null : salvar,
            icon: const Icon(Icons.save),
            label: const Text('Salvar'),
          ),
        ],
      ),
    ));
  }
}

/// Compras do ano: cabeças, valor, preço médio e peso médio de entrada.
class _ResumoCompras extends StatelessWidget {
  const _ResumoCompras(this.r, this.ano);
  final ResumoCompras r;
  final int ano;

  @override
  Widget build(BuildContext context) => Card(
        key: const Key('resumo-compras'),
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Compras de $ano', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text([
              '${r.cabecas} cab. em ${r.compras} ${r.compras == 1 ? 'compra' : 'compras'}',
              moeda(r.valor),
              if (r.porCabeca != null) '${moeda(r.porCabeca)} por cabeça',
              if (r.pesoMedio != null) 'média ${kg(r.pesoMedio)}',
              if (r.porKg != null) '${moeda(r.porKg)}/kg',
            ].join(' · ')),
          ]),
        ),
      );
}
