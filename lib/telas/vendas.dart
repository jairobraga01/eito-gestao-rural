import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../dados/mortes_pasto.dart';
import '../dados/comercial.dart' show comparaQuebra, oportunidadeDaVenda, quebraEsperada, taxaDinheiroParado;
import '../dados/db.dart';
import '../dados/indicadores.dart';
import '../dados/resultado.dart' show AnimalVendido, Periodo, avisoPrejuizoVenda, custoDosAnimais, mediaPorCabeca, vendaDoAnimal;
import '../dados/financeiro.dart' show sincronizarGadoNasContas;
import '../dados/negocio.dart';
import '../dados/pnib.dart' show avisoSaidaPnib;
import '../util/util.dart';
import '../widgets/prazo.dart';
import '../dados/documentos_fazenda.dart' show apagarDocumentosDaVenda, guardarDocumentoVenda;
import '../dados/compras_extras.dart' show lerGta, lerNotaGado, pareceGta;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart' show lerNotaDeArquivo;
import '../dados/vendas_extras.dart';
import '../dados/romaneio.dart' show romaneioDaVenda;
import '../tema.dart';
import 'anexos.dart';
import 'exportar_movimentos.dart';
import 'grafico_lucro.dart';
import 'lucro_cabeca.dart';
import 'atalhos_app.dart' show lancarComDesfazer;
import 'recibo_venda.dart';
import 'base.dart';
import 'contatos.dart' show CampoContato;

/// Causas de morte para escolher na saída (o texto livre fica nas observações).
const causasMorte = [
  'Raio',
  'Picada de cobra',
  'Tristeza parasitária',
  'Clostridiose',
  'Parto / distocia',
  'Pneumonia',
  'Diarreia',
  'Intoxicação por planta',
  'Acidente / atolamento',
  'Fraqueza / desnutrição',
  'Desconhecida',
  'Outra',
];

/// Causa da morte registrada (a lista nova ou, nos lançamentos antigos, o texto em destino).
String causaDaMorte(Reg s) {
  final c = txt(s['causa']).trim().isNotEmpty ? txt(s['causa']).trim() : txt(s['destino']).trim();
  return c.isEmpty ? 'Sem causa informada' : c;
}

/// Saídas separadas em Vendas, Mortes e Outras Causas (consumo, transferência, doação).
enum TipoSaidas { vendas, mortes, outras }

class SaidasPage extends StatelessWidget {
  const SaidasPage({super.key, this.tipo = TipoSaidas.vendas});
  final TipoSaidas tipo;

  bool _entra(Reg s) => switch (tipo) {
        TipoSaidas.vendas => s['tipo'] == 'Venda',
        TipoSaidas.mortes => s['tipo'] == 'Morte',
        TipoSaidas.outras => s['tipo'] != 'Venda' && s['tipo'] != 'Morte',
      };

  @override
  Widget build(BuildContext context) {
    final (titulo, novo, vazio, tipoInicial) = switch (tipo) {
      TipoSaidas.vendas => ('Gado vendido', 'Nova venda', 'Nenhuma venda registrada.', 'Venda'),
      TipoSaidas.mortes => ('Mortes', 'Registrar morte', 'Nenhuma morte registrada.', 'Morte'),
      TipoSaidas.outras => ('Outras Causas', 'Nova saída', 'Nenhuma saída por outras causas.', 'Consumo'),
    };
    return Pagina(
      titulo: titulo,
      acoes: [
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
        label: Text(novo),
        onPressed: () => lancarComDesfazer(context, titulo, SaidaFormPage(tipoInicial: tipoInicial)),
      ),
      corpo: AoMudar<(List<Reg>, List<Reg>)>(
        carregar: () async => (
          (await Db.saidas()).where(_entra).toList(),
          tipo == TipoSaidas.mortes ? (await Db.animais()).where((a) => a['status'] == 'Morto').toList() : <Reg>[],
        ),
        builder: (context, d) {
          final lista = d.$1;
          if (lista.isEmpty) {
            return Vazio(vazio,
                icone: Icons.arrow_circle_up_outlined,
                botao: Db.ehContador ? null : novo,
                onBotao: () => lancarComDesfazer(context, titulo, SaidaFormPage(tipoInicial: tipoInicial)));
          }
          final ano = DateTime.now().year;
          final porFinalidade = tipo == TipoSaidas.vendas ? resumoPorFinalidade(lista, ano) : const <ResumoFinalidade>[];
          final resumo = tipo == TipoSaidas.mortes || porFinalidade.isNotEmpty;
          final lucros = tipo == TipoSaidas.vendas && podeVer(secLucro) ? _lucroPorVenda() : const <int, double>{};
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 88),
            itemCount: lista.length + (resumo ? 1 : 0),
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (c, i) {
              if (resumo && i == 0) {
                return tipo == TipoSaidas.mortes
                    ? _ResumoMortes(lista, d.$2)
                    : _ResumoVendas(porFinalidade, ano, lucroPorMes(ano));
              }
              final s = lista[resumo ? i - 1 : i];
              final venda = s['tipo'] == 'Venda';
              return ListTile(
                leading: const Icon(Icons.arrow_circle_up_outlined, color: Colors.red, size: 30),
                title: Text('${s['tipo']} · ${s['quantidade'] ?? 0} cab.'
                    '${venda && s['valor_total'] != null ? ' · ${moeda(s['valor_total'] as num)}${s['bruto'] is num ? ' líquido' : ''}' : ''}'),
                subtitle: Text.rich(TextSpan(children: [
                  if (lucros[s['id']] case final l?)
                    TextSpan(
                      text: '${l < 0 ? 'Prejuízo' : 'Lucro'} de ${moeda(l.abs())} por cabeça\n',
                      style: TextStyle(
                          color: l < 0 ? GraficoLucro.vermelho : GraficoLucro.verde, fontWeight: FontWeight.w700),
                    ),
                  TextSpan(
                      text: [
                    br(s['data']),
                    if (s['tipo'] == 'Morte') causaDaMorte(s)
                    else if (txt(s['destino']).isNotEmpty) txt(s['destino']),
                    if (txt(s['voltou_em']).isNotEmpty) 'voltou em ${br(s['voltou_em'])}',
                    if (txt(s['brincos']).isNotEmpty) 'Brincos: ${s['brincos']}',
                  ].join(' · ')),
                ])),
                onTap: () => _detalhe(context, s),
              );
            },
          );
        },
      ),
    );
  }

  /// Lucro por cabeça de cada venda. Só entra a venda em que todas as cabeças
  /// têm custo: com parte delas, o número sairia maior do que é.
  Map<int, double> _lucroPorVenda() {
    final custos = custoPorAnimal();
    final porVenda = <int, List<AnimalVendido>>{};
    for (final a in Db.registros('animais')) {
      if (a['saida_id'] == null) continue;
      final v = vendaDoAnimal(a, custos: custos);
      if (v != null) porVenda.putIfAbsent(v.venda['id'] as int, () => []).add(v);
    }
    return {
      for (final MapEntry(key: id, value: l) in porVenda.entries)
        if (l.length >= ((l.first.venda['quantidade'] as num?) ?? 0)) id: mediaPorCabeca(l)!.porCabeca,
    };
  }

  Future<void> _detalhe(BuildContext context, Reg s) async {
    final qtd = (s['quantidade'] as int?) ?? 0;
    final peso = s['peso_total'] as num?;
    final valor = s['valor_total'] as num?;
    final lucro = lucroDaVenda(s);
    num z(String k) => s[k] as num? ?? 0;
    final excluir = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${s['tipo']} de ${br(s['data'])}'),
        content: SizedBox(
          width: double.maxFinite, // o gráfico não sabe dizer a própria largura ao diálogo
          child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Info('Cabeças', '$qtd'),
              Info('Peso total', kg(peso)),
              if (peso != null && qtd > 0) Info('Peso médio', kg(peso / qtd)),
              if (s['bruto'] is num) ...[
                if (s['por_arroba'] == true) ...[
                  Info('Arrobas', '${num1(z('arrobas'))} @ (rend. ${num1(z('rendimento_pct'))}%)'),
                  Info('Preço da arroba', moeda(z('preco'))),
                ] else
                  Info('Preço por cabeça', moeda(z('preco'))),
                Info('Valor bruto', moeda(z('bruto'))),
                if (z('funrural') > 0) Info('Funrural (${num1(z('funrural_pct'))}%)', '− ${moeda(z('funrural'))}'),
                if (z('comissao_leilao') > 0)
                  Info('Comissão do leiloeiro (${num1(z('comissao_leilao_pct'))}%)', '− ${moeda(z('comissao_leilao'))}'),
                for (final (k, r) in [('fundepec', 'Fundepec'), ('nota', 'Nota'), ('frete', 'Frete'), ('outros', 'Outros')])
                  if (z(k) > 0) Info(r, '− ${moeda(z(k))}'),
              ],
              Info(s['bruto'] is num ? 'Valor líquido' : 'Valor total', moeda(valor)),
              if (valor != null && qtd > 0) Info('Líquido por cabeça', moeda(valor / qtd)),
              if (lucro != null) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: GraficoLucro(titulo: lucro.lucro >= 0 ? 'Deu lucro' : 'Deu prejuízo', [
                    (rotulo: 'Recebido', valor: lucro.recebido),
                    (rotulo: 'Custo', valor: -lucro.custo),
                    (rotulo: lucro.lucro >= 0 ? 'Lucro' : 'Prejuízo', valor: lucro.lucro),
                  ]),
                ),
                if (lucro.cabecas < qtd)
                  Text('Conta de ${lucro.cabecas} das $qtd cabeças: as outras não têm custo lançado.',
                      style: const TextStyle(fontSize: 13)),
                Info('Custo dos animais', moeda(lucro.custo)),
                Info(lucro.lucro >= 0 ? 'Lucro' : 'Prejuízo', moeda(lucro.lucro)),
                Info('Lucro por cabeça', moeda(lucro.lucro / lucro.cabecas)),
                if (z('arrobas') > 0) Info('Lucro por arroba', moeda(lucro.lucro / (z('arrobas') * (lucro.cabecas < qtd ? lucro.cabecas / qtd : 1)))),
                Info('Custo por cabeça', moeda(lucro.custo / lucro.cabecas)),
                if (oportunidadeDaVenda(s) case final op when op > 0) ...[
                  Info('Rendimento se o dinheiro ficasse aplicado (${num1(taxaDinheiroParado())}%/mês)', moeda(op)),
                  Info('Lucro acima da aplicação', moeda(lucro.lucro - op)),
                ],
              ],
              if (valor != null && peso != null && peso > 0) Info('Por kg vivo', moeda(valor / peso)),
              if (s['tipo'] == 'Morte') Info('Causa da morte', causaDaMorte(s)),
              Info(s['tipo'] == 'Morte' ? 'Local / detalhe' : 'Comprador / destino', txt(s['destino'])),
              if (txt(s['finalidade']).isNotEmpty) Info('Finalidade', 'Para ${txt(s['finalidade']).toLowerCase()}'),
              if (s['leilao'] == true) Info('Leilão', txt(s['lote_leilao']).isEmpty ? 'Sim' : 'Lote ${txt(s['lote_leilao'])}'),
              if (s['quebra_pct'] is num)
                Info('Quebra de peso', '${num1(s['quebra_pct'] as num)}% (fazenda ${kg(s['peso_fazenda'] as num?)})'),
              if (s['quebra_pct'] is num && romaneioDaVenda(s['id'] as int)?['distancia_km'] is num)
                () {
                  final km = (romaneioDaVenda(s['id'] as int)!['distancia_km'] as num).toDouble();
                  final (mi, ma) = quebraEsperada(km);
                  return Info('Quebra esperada (${num1(km)} km)',
                      '${num1(mi)} a ${num1(ma)}% · ${comparaQuebra((s['quebra_pct'] as num).toDouble(), km)} do esperado');
                }(),
              if (s['por_arroba'] == true)
                if (difCotacaoPct(s['preco'] as num?, cotacaoDaData(txt(s['data']))) case final d?)
                  Info('Arroba × cotação', _textoCotacao(d, cotacaoDaData(txt(s['data']))!)),
              if (txt(s['gta']).isNotEmpty) Info('GTA', '${txt(s['gta'])}${s['gta_cabecas'] is num ? ' · ${num1(s['gta_cabecas'] as num)} cab.' : ''}'),
              if (txt(s['retorno']).isNotEmpty) Info('Volta prevista', br(s['retorno'])),
              if (txt(s['voltou_em']).isNotEmpty) Info('Voltou ao rebanho', br(s['voltou_em'])),
              if (txt(s['nota_fiscal']).isNotEmpty) Info('Nota fiscal', txt(s['nota_fiscal'])),
              Info('Brincos', txt(s['brincos'])),
              Info('Observações', txt(s['obs'])),
            ],
          ),
        )),
        actions: [
          TextButton(
            key: const Key('venda-documentos'),
            onPressed: () {
              Navigator.pop(c, false);
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => DocumentosVendaPage(
                          saidaId: s['id'] as int,
                          titulo: s['tipo'] == 'Venda' ? 'Documentos da venda' : 'Documentos · ${txt(s['tipo'])}',
                          morte: s['tipo'] == 'Morte')));
            },
            child: const Text('Documentos'),
          ),
          if (s['tipo'] == 'Venda') ...[
            TextButton(
              key: const Key('venda-recibo'),
              onPressed: () => compartilharReciboVenda(c, s),
              child: const Text('Recibo'),
            ),
            TextButton(
              key: const Key('venda-dossie'),
              onPressed: () => abrirDossieVenda(c, s),
              child: const Text('Dossiê'),
            ),
            TextButton(
              key: const Key('venda-dados-nota'),
              onPressed: () => copiarDadosNota(c, s),
              child: const Text('Dados da nota'),
            ),
          ],
          if (s['interna_para'] != null && Db.podeGravar('saidas') && Db.podeGravar('animais'))
            TextButton(
              key: const Key('transferencia-desfazer'),
              onPressed: () async {
                Navigator.pop(c, false);
                if (!await confirmar(context, 'Desfazer a transferência?',
                    'Os animais voltam para esta fazenda e somem a saída daqui e a entrada da ${txt(s['destino'])}.',
                    ok: 'Desfazer')) {
                  return;
                }
                await Db.desfazerTransferencia(s['id'] as int);
                if (context.mounted) avisar(context, 'Transferência desfeita.');
              },
              child: const Text('Desfazer'),
            ),
          if (Db.podeGravar('saidas'))
            TextButton(
              key: const Key('saida-corrigir'),
              onPressed: () {
                Navigator.pop(c, false);
                Navigator.push(context, MaterialPageRoute(builder: (_) => SaidaFormPage(editar: Db.registro('saidas', s['id'] as int) ?? s)));
              },
              child: const Text('Corrigir'),
            ),
          if (saidasQueVoltam.contains(s['tipo']) && txt(s['voltou_em']).isEmpty && Db.podeGravar('saidas') && Db.podeGravar('animais'))
            TextButton(
              key: const Key('saida-voltou'),
              onPressed: () async {
                Navigator.pop(c, false);
                if (!await confirmar(context, 'Voltou ao rebanho?',
                    '${s['quantidade'] ?? 0} animal(is) voltam a ficar ativos hoje. A saída fica na lista como histórico.',
                    ok: 'Voltou')) {
                  return;
                }
                try {
                  await Db.voltarAoRebanho(s['id'] as int, hojeIso());
                  if (context.mounted) avisar(context, 'De volta ao rebanho.');
                } on RegistroDuplicado catch (e) {
                  if (context.mounted) avisar(context, e.mensagem);
                }
              },
              child: const Text('Voltou ao rebanho'),
            ),
          // O contador vê as vendas mas não as apaga (sumiriam só as contas).
          if (Db.podeGravar('saidas') && Db.podeGravar('animais') && s['interna_para'] == null)
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Excluir')),
          FilledButton(onPressed: () => Navigator.pop(c, false), child: const Text('Fechar')),
        ],
      ),
    );
    if (excluir != true || !context.mounted) return;
    if (!Db.podeGravar('saidas') || !Db.podeGravar('animais')) return;
    await excluirVenda(context, s);
  }
}

/// Apaga a saída depois de confirmar; os animais voltam ao rebanho. Com
/// [comContas], as contas já recebidas dela saem junto, sem outra pergunta.
/// Devolve se apagou.
Future<bool> excluirVenda(BuildContext context, Reg s, {bool comContas = false}) async {
  if (!await confirmar(context, 'Excluir saída?',
      'O registro será apagado e os animais voltarão a ficar ativos no rebanho.'
      '${comContas ? ' As contas desta venda também saem do caixa.' : ''}',
      ok: 'Excluir', lixeira: true)) {
    return false;
  }
  try {
    await Db.excluirSaida(s['id'] as int);
  } on RegistroDuplicado catch (e) {
    if (context.mounted) avisar(context, '${e.mensagem} Troque o brinco antes de excluir esta saída.');
    return false;
  }
  apagarDocumentosDaVenda(s['id'] as int).ignore();
  await apagarParcelasAbertas('saida:${s['id']}');
  final pagas = contasPagasDe('saida:${s['id']}');
  if (pagas.isNotEmpty &&
      (comContas ||
          context.mounted &&
              await confirmar(context, 'Apagar também ${pagas.length} conta(s) já recebida(s)?',
                  'Elas vieram desta venda e continuam no livro caixa, no LCDPR e no Imposto de Renda.',
                  ok: 'Apagar'))) {
    await apagarContasPagas('saida:${s['id']}');
  }
  return true;
}

String _textoCotacao(double dif, Reg c) =>
    'Cotação de ${br(c['data'])}: ${moeda(c['valor'] as num)}/@ · '
    '${dif.abs() < 0.05 ? 'igual à cotação' : '${num1(dif.abs())}% ${dif > 0 ? 'acima' : 'abaixo'} da cotação'}';

class SaidaFormPage extends StatefulWidget {
  const SaidaFormPage(
      {super.key, this.animais = const [], this.tipoInicial = 'Venda', this.dataInicial, this.destinoInicial, this.pesoInicial, this.obsInicial, this.finalidadeInicial, this.editar});

  /// Saída já lançada para corrigir (os animais não mudam).
  final Reg? editar;

  /// Venda para abate ou para recria (ex.: escolhida ao ler o romaneio).
  final String? finalidadeInicial;

  /// Data, destino, peso total e observação já sabidos (ex.: lidos do romaneio).
  final String? dataInicial, destinoInicial, obsInicial;
  final double? pesoInicial;

  /// Animais já escolhidos (ex.: saída lançada da ficha ou do Modo Curral).
  final List<Reg> animais;

  /// Tipo já marcado ao abrir (Venda, Morte...).
  final String tipoInicial;

  @override
  State<SaidaFormPage> createState() => _SaidaFormPageState();
}

class _SaidaFormPageState extends State<SaidaFormPage> {
  late String? tipo = widget.tipoInicial;

  /// Venda: 'Abate' ou 'Recria'.
  late String? finalidade = widget.finalidadeInicial;
  late String data = widget.dataInicial ?? hojeIso();
  late List<Reg> animais = [...widget.animais];
  late final peso = TextEditingController(text: widget.pesoInicial == null ? '' : num1(widget.pesoInicial!));
  final valor = TextEditingController();
  bool porArroba = true;
  late final rendimento = TextEditingController(text: num1(rendimentoVendaPadrao()));
  late final funrural = TextEditingController(text: num1(funruralPadrao()));
  final fundepec = TextEditingController();
  final nota = TextEditingController();
  final frete = TextEditingController();
  final outros = TextEditingController();
  bool aPrazo = false;
  final parcelas = TextEditingController(text: '1');
  late String primeiro = vencimentoSugerido(data);
  late final destino = TextEditingController(text: widget.destinoInicial ?? '');
  String? causa;
  late final obs = TextEditingController(text: widget.obsInicial ?? '');
  final gta = TextEditingController(), notaFiscal = TextEditingController(), gtaCabecas = TextEditingController();
  bool leilao = false;

  /// Arquivos da GTA e da nota lidos no formulário: entram em Documentos da venda.
  final arquivosLidos = <String, ({String nome, String tipo, Uint8List bytes})>{};
  String lendo = '';

  Future<void> _lerDocumento() async {
    setState(() => lendo = 'Escolha a GTA ou a nota…');
    try {
      ({String nome, String tipo, Uint8List bytes})? arq;
      final t = await lerNotaDeArquivo(
          aviso: (x) => mounted ? setState(() => lendo = x) : null, arquivo: (n, ti, b) => arq = (nome: n, tipo: ti, bytes: b));
      if (t == null || !mounted) return;
      if (pareceGta(t)) {
        final g = lerGta(t);
        if (g.vazia) {
          avisar(context, 'Não achei os dados da GTA. Tente o PDF do SIDAGO ou uma foto mais nítida.');
          return;
        }
        setState(() {
          if (arq != null) arquivosLidos['gta'] = arq!;
          if (g.numero != null) gta.text = g.numeroCompleto;
          if (g.total != null) gtaCabecas.text = '${g.total}';
          final f = (g.finalidade ?? '').toLowerCase();
          if (f.startsWith('abate')) finalidade = 'Abate';
          if (f.startsWith('recria') || f.startsWith('engorda') || f.startsWith('cria')) finalidade = 'Recria';
          if (g.destino != null && destino.text.trim().isEmpty) destino.text = g.destino!;
          if (g.emissao != null && widget.editar == null && widget.dataInicial == null) data = g.emissao!;
        });
        final n = animais.length;
        avisar(context, [
          'GTA ${g.numeroCompleto} lida',
          if (g.total != null) '${g.total} cab.',
          if (g.total != null && n > 0 && n != g.total) 'atenção: $n animais escolhidos',
        ].join(' · '));
        return;
      }
      final l = lerNotaGado(t);
      if (l.vazia && l.numero == null) {
        avisar(context, 'Não achei os dados da nota. Tente o XML ou uma foto mais nítida.');
        return;
      }
      setState(() {
        if (arq != null) arquivosLidos['nota'] = arq!;
        if (l.numero != null) notaFiscal.text = l.numero!;
        if (l.gta != null && gta.text.trim().isEmpty) gta.text = l.gta!;
        if (l.destinatario != null && destino.text.trim().isEmpty) destino.text = l.destinatario!;
        if (l.data != null && widget.editar == null && widget.dataInicial == null) data = l.data!;
        // Preço por cabeça da nota, se a venda ainda não tem preço.
        if (l.precoUnitario != null && valor.text.trim().isEmpty) {
          porArroba = false;
          valor.text = num1(l.precoUnitario!);
        }
      });
      avisar(context, ['Nota ${l.numero ?? ''} lida', if (l.total != null) moeda(l.total), if (l.cabecas != null) '${l.cabecas} cab.'].join(' · '));
    } catch (e) {
      if (mounted) avisar(context, '$e');
    } finally {
      if (mounted) setState(() => lendo = '');
    }
  }

  Future<void> _guardarArquivosLidos(int saidaId) async {
    if (!Db.podeGravar('documentos')) return;
    for (final MapEntry(key: campo, value: f) in arquivosLidos.entries) {
      guardarDocumentoVenda(saidaId, campo, nome: f.nome, tipo: f.tipo, bytes: f.bytes).catchError((_) => '').ignore();
    }
  }
  final comissaoLeilao = TextEditingController(), loteLeilao = TextEditingController();

  /// Empréstimo (touro emprestado): data prevista para voltar.
  String? retorno;

  /// Transferência para outra fazenda da conta (os animais continuam ativos lá).
  int? fazendaDestino;

  List<Reg> get _outrasFazendas => [for (final p in Db.registros('propriedades')) if (p['id'] != Db.pid) p];

  /// Lança o peso médio como pesagem de saída de cada animal.
  bool pesagemDeSaida = true;
  bool salvando = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editar;
    if (e != null) {
      String n(Object? v) => v is num ? num1(v) : '';
      tipo = txt(e['tipo']);
      data = txt(e['data']).isEmpty ? data : txt(e['data']);
      finalidade = txt(e['finalidade']).isEmpty ? null : txt(e['finalidade']);
      animais = [for (final a in Db.registros('animais')) if (a['saida_id'] == e['id']) a];
      peso.text = n(e['peso_total']);
      if (e['bruto'] is num) {
        porArroba = e['por_arroba'] == true;
        valor.text = n(e['preco']);
        if (e['rendimento_pct'] is num) rendimento.text = n(e['rendimento_pct']);
        funrural.text = n(e['funrural_pct']);
        fundepec.text = n(e['fundepec']);
        nota.text = n(e['nota']);
        frete.text = n(e['frete']);
        outros.text = n(e['outros']);
      }
      destino.text = txt(e['destino']);
      causa = txt(e['causa']).isEmpty ? null : txt(e['causa']);
      obs.text = txt(e['obs']);
      gta.text = txt(e['gta']);
      notaFiscal.text = txt(e['nota_fiscal']);
      gtaCabecas.text = n(e['gta_cabecas']);
      leilao = e['leilao'] == true;
      comissaoLeilao.text = n(e['comissao_leilao_pct']);
      loteLeilao.text = txt(e['lote_leilao']);
      retorno = txt(e['retorno']).isEmpty ? null : txt(e['retorno']);
      pesagemDeSaida = false;
    }
    peso.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    for (final c in [peso, valor, parcelas, rendimento, funrural, fundepec, nota, frete, outros, destino, obs, gta, notaFiscal, gtaCabecas, comissaoLeilao, loteLeilao]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _escolher() async {
    final r = await pickAnimais(context, iniciais: [for (final a in animais) a['id'] as int]);
    if (r != null) setState(() => animais = r);
  }

  /// Brincos colados (de planilha, WhatsApp): "12, 15, 101-120".
  Future<void> _colarBrincos() async {
    final c = TextEditingController();
    final texto = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Colar brincos'),
        content: TextField(
          key: const Key('colar-brincos-texto'),
          controller: c,
          maxLines: 6,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Um por linha ou separados por vírgula. Ex.: 12, 15, 101-120'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(key: const Key('colar-brincos-ok'), onPressed: () => Navigator.pop(d, c.text), child: const Text('Usar')),
        ],
      ),
    );
    c.dispose();
    if (texto == null || !mounted) return;
    final r = animaisDosBrincos(texto);
    setState(() {
      final ja = {for (final a in animais) a['id']};
      animais = [...animais, for (final a in r.achados) if (!ja.contains(a['id'])) a];
    });
    avisar(
        context,
        '${r.achados.length} animal(is) achado(s)'
        '${r.faltando.isEmpty ? '' : ' · não achei: ${r.faltando.take(15).join(', ')}${r.faltando.length > 15 ? '…' : ''}'}');
  }

  void _somarUltimosPesos() {
    final pesos = animais.map((a) => a['ultimo_peso'] as num?).whereType<num>().toList();
    if (pesos.isEmpty) {
      avisar(context, 'Os animais escolhidos não têm pesagem.');
      return;
    }
    peso.text = num1(pesos.fold<num>(0, (a, b) => a + b));
    setState(() {});
    if (pesos.length < animais.length) {
      avisar(context, 'Somados ${pesos.length} de ${animais.length} (alguns sem pesagem).');
    }
  }

  double _v(TextEditingController c) => (lerNumero(c.text) ?? 0).toDouble();

  ContaVenda? _conta() {
    final v = lerNumero(valor.text);
    if (tipo != 'Venda' || v == null) return null;
    return ContaVenda(
      cabecas: animais.length,
      porArroba: porArroba,
      preco: v.toDouble(),
      pesoTotal: lerNumero(peso.text)?.toDouble(),
      rendimentoPct: _v(rendimento),
      funruralPct: _v(funrural),
      fundepec: _v(fundepec),
      nota: _v(nota),
      frete: _v(frete),
      outros: _v(outros),
      leilaoPct: leilao ? _v(comissaoLeilao) : 0,
    );
  }

  Widget _numero(TextEditingController c, String label, {String? sufixo, String? prefixo}) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, suffixText: sufixo, prefixText: prefixo),
        onChanged: (_) => setState(() {}),
      );

  /// Venda e consumo de animal em carência de medicamento (abate antes da hora).
  List<Carencia> get _carencia => tipo == 'Venda' || tipo == 'Consumo'
      ? emCarencia([for (final a in animais) a['id'] as int], data)
      : const [];

  Future<void> salvar() async {
    if (animais.isEmpty) {
      avisar(context, 'Selecione os animais.');
      return;
    }
    if (widget.editar != null) return _salvarEdicao();
    if (tipo == 'Transferência' && fazendaDestino != null) return _transferir();
    final gtaAviso = tipo == 'Venda' ? conferirGta(animais.length, gta.text, lerNumero(gtaCabecas.text)) : null;
    if (gtaAviso != null) {
      final seguir = await confirmar(context, 'Confira a GTA', gtaAviso, ok: 'Registrar mesmo assim');
      if (!seguir || !mounted) return;
    }
    final carencia = _carencia;
    if (carencia.isNotEmpty) {
      final seguir = await confirmar(
        context,
        'Animais em carência',
        '${carencia.length} animal(is) ainda em carência de medicamento:\n\n'
            '${carencia.map((c) => '${c.animal['brinco']}: ${c.produto}, liberado em ${br(c.libera)}').join('\n')}\n\n'
            'Vender para abate antes disso é proibido. Registrar mesmo assim?',
        ok: 'Registrar mesmo assim',
      );
      if (!seguir || !mounted) return;
    }
    // PNIB: animal obrigado a ter número oficial para sair da fazenda.
    final pnib = avisoSaidaPnib([for (final a in animais) a['id'] as int], data, tipo);
    if (pnib != null) {
      final seguir = await confirmar(context, 'Animais sem número oficial (PNIB)', pnib, ok: 'Registrar mesmo assim');
      if (!seguir || !mounted) return;
    }
    final conta = _conta();
    if (conta != null && conta.porArroba && conta.arrobas == null) {
      avisar(context, 'Informe o peso total para vender por arroba.');
      return;
    }
    if (tipo == 'Morte' && causa == null) {
      avisar(context, 'Escolha a causa da morte (ou "Desconhecida").');
      return;
    }
    // Aviso de prejuízo: o líquido não paga o custo dos animais até hoje.
    final prejuizo = tipo == 'Venda' && conta != null
        ? avisoPrejuizoVenda(conta.liquido, custoDosAnimais([for (final a in animais) a['id'] as int]), animais.length)
        : null;
    final ok = await confirmar(
      context,
      prejuizo != null ? 'Venda com prejuízo' : 'Confirmar ${tipo!.toLowerCase()}',
      '${prejuizo == null ? '' : '$prejuizo\n\n'}${animais.length} animal(is) sairão do rebanho ativo.',
      ok: prejuizo != null ? 'Vender mesmo assim' : 'Confirmar',
    );
    if (!ok) return;
    setState(() => salvando = true);
    if (conta != null) {
      await lembrarAjustesNegocio({
        'funrural_pct': conta.funruralPct,
        if (conta.porArroba) 'rendimento_pct': conta.rendimentoPct,
      });
    }
    final quebra = tipo == 'Venda' ? quebraDePeso(animais, lerNumero(peso.text)) : null;
    final int id;
    try {
      id = await Db.registrarSaida(_dados(conta, quebra), [for (final a in animais) a['id'] as int], pesagemDeSaida: tipo == 'Venda' && pesagemDeSaida);
    } on RegistroDuplicado catch (e) {
      if (!mounted) return;
      setState(() => salvando = false);
      avisar(context, e.mensagem);
      return;
    }
    if (conta != null && aPrazo) {
      await lancarParcelas(
        receita: true,
        origem: 'saida:$id',
        total: conta.liquido,
        parcelas: (int.tryParse(parcelas.text.trim()) ?? 1).clamp(1, 120),
        primeiro: primeiro,
        descricao: 'Venda de ${animais.length} cab.${destino.text.trim().isEmpty ? '' : ' para ${destino.text.trim()}'}',
        participante: nulo(destino.text),
      );
    }
    await _guardarArquivosLidos(id);
    await sincronizarGadoNasContas(); // venda à vista entra nas Receitas
    if (!mounted) return;
    avisar(context, 'Saída registrada.');
    // Devolve o id da saída (o romaneio lido liga-se a ela).
    Navigator.pop(context, id);
  }

  Reg _dados(ContaVenda? conta, ({double fazenda, double pct})? quebra) => {
      'tipo': tipo,
      'data': data,
      'peso_total': lerNumero(peso.text),
      'valor_total': conta?.liquido,
      if (conta != null) ...{
        'por_arroba': conta.porArroba,
        'preco': conta.preco,
        if (conta.porArroba) ...{'arrobas': conta.arrobas, 'rendimento_pct': conta.rendimentoPct},
        'bruto': conta.bruto,
        'funrural_pct': conta.funruralPct,
        'funrural': conta.funrural,
        'fundepec': conta.fundepec,
        'nota': conta.nota,
        'frete': conta.frete,
        'outros': conta.outros,
        if (leilao) ...{
          'leilao': true,
          'comissao_leilao_pct': conta.leilaoPct,
          'comissao_leilao': conta.comissaoLeilao,
          'lote_leilao': nulo(loteLeilao.text),
        },
      },
      'destino': nulo(destino.text),
      if (tipo == 'Venda') 'finalidade': finalidade,
      if (tipo == 'Morte') 'causa': causa,
      'obs': nulo(obs.text),
      if (tipo == 'Venda') ...{'gta': nulo(gta.text), 'nota_fiscal': nulo(notaFiscal.text)},
      if (quebra != null) ...{'peso_fazenda': quebra.fazenda, 'quebra_pct': quebra.pct},
        if (tipo == 'Venda' && lerNumero(gtaCabecas.text) != null) 'gta_cabecas': lerNumero(gtaCabecas.text),
        if (tipo == 'Empréstimo') 'retorno': retorno,
      };

  Future<void> _transferir() async {
    final nome = txt(Db.registro('propriedades', fazendaDestino!)?['nome']);
    if (!await confirmar(context, 'Transferir para $nome?',
        '${animais.length} animal(is) passam para $nome, sem lote e sem pasto. Lá fica registrada a entrada.')) {
      return;
    }
    setState(() => salvando = true);
    try {
      final id = await Db.transferirAnimais([for (final a in animais) a['id'] as int], fazendaDestino!, {
        'data': data,
        'peso_total': lerNumero(peso.text),
        'gta': nulo(gta.text),
        'obs': nulo(obs.text),
      });
      if (!mounted) return;
      avisar(context, 'Transferidos para $nome.');
      Navigator.pop(context, id);
    } on RegistroDuplicado catch (e) {
      if (!mounted) return;
      setState(() => salvando = false);
      avisar(context, e.mensagem);
    }
  }

  /// Corrige a saída já lançada: os animais e as parcelas ficam como estão.
  Future<void> _salvarEdicao() async {
    final e = widget.editar!;
    if (e['interna_para'] != null) {
      setState(() => salvando = true);
      await Db.corrigirTransferencia(e['id'] as int,
          {'data': data, 'peso_total': lerNumero(peso.text), 'gta': nulo(gta.text), 'obs': nulo(obs.text)});
      if (!mounted) return;
      avisar(context, 'Transferência corrigida aqui e na ${txt(e['destino'])}.');
      Navigator.pop(context, e['id']);
      return;
    }
    final conta = _conta();
    if (conta != null && conta.porArroba && conta.arrobas == null) {
      avisar(context, 'Informe o peso total para vender por arroba.');
      return;
    }
    setState(() => salvando = true);
    // A quebra usa o peso da fazenda guardado (as últimas pesagens já podem ser as de saída).
    final pf = e['peso_fazenda'], pn = lerNumero(peso.text);
    final quebra = pf is num && pf > 0 && pn != null && pn > 0 ? (fazenda: pf.toDouble(), pct: (pf - pn) / pf * 100) : null;
    final novo = _dados(conta, quebra);
    // Campos que saíram (ex.: venda virou por cabeça) ficam vazios.
    for (final k in ['por_arroba', 'preco', 'arrobas', 'rendimento_pct', 'bruto', 'funrural_pct', 'funrural', 'fundepec', 'nota', 'frete', 'outros', 'peso_fazenda', 'quebra_pct', 'finalidade', 'causa', 'gta', 'nota_fiscal', 'gta_cabecas', 'retorno', 'leilao', 'comissao_leilao_pct', 'comissao_leilao', 'lote_leilao']) {
      novo.putIfAbsent(k, () => null);
    }
    await Db.atualizar('saidas', e['id'] as int, {...novo, 'tipo': e['tipo']});
    await _guardarArquivosLidos(e['id'] as int);
    await Db.corrigirDataDosPastos(e['id'] as int, data);
    // Pesagens de saída acompanham o peso corrigido.
    if (pn != null && pn > 0 && animais.isNotEmpty) {
      for (final ps in [...Db.registros('pesagens')]) {
        if (ps['saida_id'] == e['id'] && ps['id'] is int) {
          await Db.atualizar('pesagens', ps['id'] as int, {'peso': pn / animais.length, 'data': data});
        }
      }
    }
    if (!mounted) return;
    final mudou = conta == null || conta.liquido == e['valor_total'] ? 0 : await reajustarParcelas('saida:${e['id']}', conta.liquido);
    await sincronizarGadoNasContas();
    if (!mounted) return;
    avisar(context, mudou > 0 ? 'Saída corrigida. $mudou parcela(s) a receber ajustada(s) ao novo valor.' : 'Saída corrigida.');
    Navigator.pop(context, e['id']);
  }

  @override
  Widget build(BuildContext context) {
    final venda = tipo == 'Venda';
    final editando = widget.editar != null;
    final p = lerNumero(peso.text);
    final conta = _conta();
    final v = conta?.liquido;
    final n = animais.length;
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(title: Text(editando ? 'Corrigir ${txt(widget.editar!['tipo']).toLowerCase()}' : 'Nova saída')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!editando) escolha('Tipo', tipo, statusPorSaida.keys.toList(), (x) => setState(() => tipo = x)),
          gap,
          DateField(
              label: 'Data',
              value: data,
              obrigatorio: true,
              onChanged: (x) => setState(() {
                    data = x!;
                    primeiro = vencimentoSugerido(data);
                  })),
          gap,
          OutlinedButton.icon(
            icon: const Icon(Icons.checklist),
            label: Text(editando
                ? '$n animal(is) nesta saída'
                : n == 0
                    ? 'Selecionar animais'
                    : '$n animal(is) selecionado(s) – alterar'),
            onPressed: editando ? null : _escolher,
          ),
          if (!editando)
            TextButton.icon(
              key: const Key('saida-colar-brincos'),
              icon: const Icon(Icons.content_paste),
              label: const Text('Colar lista de brincos'),
              onPressed: _colarBrincos,
            ),
          if (n > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final a in animais)
                    InputChip(
                      label: Text(txt(a['brinco'])),
                      onDeleted: () => setState(() => animais = [...animais]..remove(a)),
                    ),
                ],
              ),
            ),
          if (_carencia.isNotEmpty)
            Card(
              margin: const EdgeInsets.only(top: 12),
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.block),
                title: Text('${_carencia.length} animal(is) em carência nesta data'),
                subtitle: Text(_carencia.map((c) => '${c.animal['brinco']} até ${br(c.libera)}').join(' · ')),
              ),
            ),
          gap,
          Row(
            children: [
              Expanded(child: campoTexto(peso, 'Peso total vivo', numero: true, sufixo: 'kg')),
              IconButton(
                tooltip: 'Somar últimas pesagens',
                icon: const Icon(Icons.functions),
                onPressed: n == 0 ? null : _somarUltimosPesos,
              ),
            ],
          ),
          if (venda && p != null && p > 0 && n > 0) ...[
            if (quebraDePeso(animais, p) case final q?)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  key: const Key('venda-quebra'),
                  'Na fazenda: ${kg(q.fazenda)} (últimas pesagens) · quebra de ${num1(q.pct)}%',
                  style: TextStyle(color: q.pct > 6 ? Colors.red.shade700 : Colors.black54, fontSize: 13),
                ),
              ),
            SwitchListTile(
              key: const Key('venda-pesagem-saida'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Lançar ${kg(p / n)} como pesagem de saída de cada animal'),
              value: pesagemDeSaida,
              onChanged: (x) => setState(() => pesagemDeSaida = x),
            ),
          ],
          if (venda) ...[
            gap,
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Por arroba')),
                ButtonSegment(value: false, label: Text('Por cabeça')),
              ],
              selected: {porArroba},
              onSelectionChanged: (s) => setState(() => porArroba = s.first),
            ),
            gap,
            Row(children: [
              Expanded(
                  flex: 2,
                  child: _numero(valor, porArroba ? 'Preço da arroba' : 'Preço por cabeça', prefixo: r'R$ ')),
              if (porArroba) ...[
                const SizedBox(width: 8),
                Expanded(child: _numero(rendimento, 'Rendimento', sufixo: '%')),
              ],
            ]),
            if (porArroba)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Arrobas = peso × rendimento ÷ 15. Use 100% se o peso já é de carcaça.',
                    style: TextStyle(color: Colors.black54, fontSize: 13)),
              ),
            if (porArroba)
              if ((cotacaoDaData(data), lerNumero(valor.text)) case (final c?, final pr?) when difCotacaoPct(pr, c) != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    key: const Key('venda-cotacao'),
                    _textoCotacao(difCotacaoPct(pr, c)!, c),
                    style: TextStyle(color: difCotacaoPct(pr, c)! < 0 ? Colors.red.shade700 : Cores.sucesso, fontSize: 13),
                  ),
                ),
            gap,
            const Text('Descontos', style: TextStyle(fontWeight: FontWeight.w700)),
            Row(children: [
              Expanded(child: _numero(funrural, 'Funrural', sufixo: '%')),
              const SizedBox(width: 8),
              Expanded(child: _numero(fundepec, 'Fundepec', prefixo: r'R$ ')),
              const SizedBox(width: 8),
              Expanded(child: _numero(nota, 'Nota', prefixo: r'R$ ')),
            ]),
            gap,
            Row(children: [
              Expanded(child: _numero(frete, 'Frete', prefixo: r'R$ ')),
              const SizedBox(width: 8),
              Expanded(child: _numero(outros, 'Outros', prefixo: r'R$ ')),
            ]),
            CamposPrazo(
              receita: true,
              aPrazo: aPrazo,
              parcelas: parcelas,
              primeiro: primeiro,
              onAPrazo: (x) => setState(() => aPrazo = x),
              onPrimeiro: (x) => setState(() => primeiro = x),
              onMudou: () => setState(() {}),
            ),
          ],
          gap,
          if (tipo == 'Morte') ...[
            escolha('Causa da morte *', causa, causasMorte, (x) => setState(() => causa = x)),
            gap,
          ],
          if (venda) ...[
            SegmentedButton<String>(
              key: const Key('venda-finalidade'),
              segments: const [
                ButtonSegment(value: 'Abate', label: Text('Para abate'), icon: Icon(Icons.factory_outlined)),
                ButtonSegment(value: 'Recria', label: Text('Para recria'), icon: Icon(Icons.grass)),
              ],
              emptySelectionAllowed: true,
              selected: {?finalidade},
              onSelectionChanged: (x) => setState(() => finalidade = x.firstOrNull),
            ),
            SwitchListTile(
              key: const Key('venda-leilao'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Venda em leilão'),
              subtitle: const Text('A comissão do leiloeiro sai do valor líquido.'),
              value: leilao,
              onChanged: (x) => setState(() => leilao = x),
            ),
            if (leilao)
              Row(children: [
                Expanded(child: _numero(comissaoLeilao, 'Comissão do leiloeiro', sufixo: '%')),
                const SizedBox(width: 8),
                Expanded(child: campoTexto(loteLeilao, 'Nº do lote no leilão')),
              ]),
            gap,
          ],
          if (venda)
            CampoContato(controller: destino, label: 'Comprador', tipo: 'Comprador')
          else
            campoTexto(destino, tipo == 'Morte' ? 'Local / detalhe' : 'Destino / causa'),
          gap,
          if (venda) ...[
            if (lendo.isNotEmpty) ...[const LinearProgressIndicator(), const SizedBox(height: 4), Text(lendo), gap]
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OutlinedButton.icon(
                  key: const Key('venda-ler-documento'),
                  icon: const Icon(Icons.document_scanner_outlined),
                  label: Text(arquivosLidos.isEmpty
                      ? 'Ler GTA ou nota fiscal (PDF, XML ou foto)'
                      : 'Lido: ${arquivosLidos.keys.map((k) => k == 'gta' ? 'GTA' : 'nota').join(' e ')} · ler outro'),
                  onPressed: _lerDocumento,
                ),
              ),
            Row(children: [
              Expanded(child: campoTexto(gta, 'Nº da GTA')),
              const SizedBox(width: 12),
              Expanded(child: campoTexto(notaFiscal, 'Nº da nota fiscal')),
            ]),
            gap,
            TextField(
              key: const Key('venda-gta-cabecas'),
              controller: gtaCabecas,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Cabeças na GTA', helperText: 'Para conferir com os animais da venda'),
              onChanged: (_) => setState(() {}),
            ),
            if (conferirGta(n, gta.text, lerNumero(gtaCabecas.text)) case final aviso? when n > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(aviso, key: const Key('venda-gta-aviso'), style: TextStyle(color: Colors.orange.shade900, fontSize: 13)),
              ),
            gap,
          ],
          if (editando && widget.editar!['interna_para'] != null) ...[
            Text('Transferência para ${txt(widget.editar!['destino'])}', style: const TextStyle(fontWeight: FontWeight.w600)),
            gap,
            campoTexto(gta, 'Nº da GTA'),
            gap,
          ],
          if (tipo == 'Transferência' && !editando && _outrasFazendas.isNotEmpty) ...[
            escolhaId('Para a minha fazenda', fazendaDestino, _outrasFazendas, (x) => setState(() => fazendaDestino = x),
                vazio: 'Fazenda de outra pessoa'),
            if (fazendaDestino != null) ...[
              gap,
              campoTexto(gta, 'Nº da GTA'),
            ],
            gap,
          ],
          if (tipo == 'Empréstimo') ...[
            DateField(label: 'Volta prevista', value: retorno, onChanged: (x) => setState(() => retorno = x)),
            gap,
          ],
          campoTexto(obs, 'Observações', linhas: 3),
          if (venda && v != null && n > 0)
            Card(
              margin: const EdgeInsets.only(top: 16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (conta!.arrobas != null) Info('Arrobas', '${num1(conta.arrobas!)} @'),
                    Info('Valor bruto', moeda(conta.bruto)),
                    Info('Descontos', '− ${moeda(conta.descontos)}'),
                    Info('Valor líquido', moeda(conta.liquido)),
                    Info('Líquido por cabeça', moeda(v / n)),
                    if (p != null && p > 0) Info('Por kg vivo', moeda(v / p)),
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

/// Mortes do ano por causa e por categoria (no topo da tela Mortes).
class _ResumoMortes extends StatelessWidget {
  const _ResumoMortes(this.mortes, this.mortos);
  final List<Reg> mortes;

  /// Animais com status Morto (para contar por categoria).
  final List<Reg> mortos;

  @override
  Widget build(BuildContext context) {
    final ano = hojeIso().substring(0, 4);
    final doAno = mortes.where((s) => txt(s['data']).startsWith(ano)).toList();
    final porCausa = <String, int>{}, porMes = <String, int>{};
    var total = 0;
    for (final s in doAno) {
      final n = (s['quantidade'] as int?) ?? 1;
      total += n;
      porCausa[causaDaMorte(s)] = (porCausa[causaDaMorte(s)] ?? 0) + n;
      final mes = txt(s['data']).length >= 7 ? txt(s['data']).substring(5, 7) : '';
      porMes[mes] = (porMes[mes] ?? 0) + n;
    }
    final ids = {for (final s in doAno) s['id']};
    final porCategoria = <String, int>{};
    for (final a in mortos.where((a) => ids.contains(a['saida_id']))) {
      final c = txt(a['categoria']).isEmpty ? 'Sem categoria' : txt(a['categoria']);
      porCategoria[c] = (porCategoria[c] ?? 0) + 1;
    }
    final causas = porCausa.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final ativos = Db.registros('animais').where((a) => a['propriedade_id'] == Db.pid && a['status'] == 'Ativo').length;
    final custos = custoPorAnimal();
    final prejuizo = [for (final a in mortos.where((a) => ids.contains(a['saida_id']))) custos[a['id']] ?? 0.0].fold(0.0, (x, y) => x + y);
    final meses = porMes.keys.toList()..sort();
    final pastos = mortesPorPasto(int.parse(ano), causaDaMorte), pior = pastoComMaisMortes(pastos);
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Mortalidade em $ano: $total cabeça(s)', style: Theme.of(context).textTheme.titleMedium),
          if (total == 0) const Text('Nenhuma morte neste ano.'),
          if (total > 0) ...[
            if (taxaMortalidade(total, ativos) case final t?) Info('Taxa de mortalidade', '${num1(t)}% (mortos ÷ rebanho)'),
            if (prejuizo > 0) Info('Prejuízo estimado', '${moeda(prejuizo)} (custo dos animais)'),
          ],
          for (final e in causas) Info(e.key, '${e.value} (${num1(e.value * 100 / total)}%)'),
          if (meses.isNotEmpty) ...[
            gap,
            Text('Por categoria: ${porCategoria.entries.map((e) => '${e.key}: ${e.value}').join(' · ')}'),
            const SizedBox(height: 4),
            Text('Por mês: ${meses.map((m) => '${m.isEmpty ? '?' : m}: ${porMes[m]}').join(' · ')}'),
          ],
          if (pastos.any((p) => p.nome != semPasto)) ...[
            gap,
            const Text('Onde morreram', style: TextStyle(fontWeight: FontWeight.w800)),
            for (final p in pastos) Info(p.nome, '${p.mortes} · mais por ${p.causaPrincipal.toLowerCase()}'),
            if (pior != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    '${pior.nome} concentra as mortes (${pior.mortes}). Olhe a água, a cerca, os buracos e as plantas de lá, e fale com o veterinário.',
                    style: const TextStyle(color: Cores.alerta, fontWeight: FontWeight.w700)),
              ),
          ],
        ]),
      ),
    );
  }
}

/// Vendas do ano separadas em abate e recria.
class _ResumoVendas extends StatelessWidget {
  const _ResumoVendas(this.grupos, this.ano, this.lucroMes);
  final List<ResumoFinalidade> grupos;
  final int ano;
  final Map<int, double> lucroMes;
  static const _meses = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('resumo-finalidade'),
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Vendas de $ano', style: const TextStyle(fontWeight: FontWeight.w700)),
          for (final g in grupos)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${g.nome}: ', style: const TextStyle(fontWeight: FontWeight.w600)),
                TextSpan(
                    text: [
                  '${g.cabecas} cab. em ${g.vendas} ${g.vendas == 1 ? 'venda' : 'vendas'}',
                  moeda(g.valor),
                  if (g.pesoMedio != null) 'média ${kg(g.pesoMedio)}',
                  if (g.precoArroba != null) '${moeda(g.precoArroba)}/@',
                ].join(' · ')),
              ])),
            ),
          if (lucroMes.isNotEmpty) ...[
            const SizedBox(height: 12),
            GraficoLucro(
              titulo: 'Lucro ou prejuízo por mês',
              [
                for (final m in lucroMes.keys.toList()..sort()) (rotulo: _meses[m - 1], valor: lucroMes[m]!),
                if (lucroMes.length > 1)
                  (rotulo: 'Total', valor: lucroMes.values.fold<double>(0, (a, b) => a + b)),
              ],
            ),
          ],
          if (podeVer(secLucro) && lucroMes.isNotEmpty) ...[
            const SizedBox(height: 12),
            BotaoLucroCabeca(Periodo(ano)),
          ],
          if (podeVer(secLucro))
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.query_stats),
                label: const Text('Ver lucro e prejuízo completo'),
                onPressed: () => Nav.ir(secLucro),
              ),
            ),
        ]),
      ),
    );
  }
}
