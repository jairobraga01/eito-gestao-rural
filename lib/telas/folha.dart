// Folha do mês para o contador, os itens da folha na lista do mês e o quadro
// do funcionário (contrato curto e custo real). As contas ficam em lib/dados/folha.dart.
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/calendario_fiscal.dart';
import '../dados/db.dart';
import '../dados/folha.dart';
import '../dados/funcionarios.dart' show vinculoEFuncao;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart' show Pagina, podeVer, secContas, secFuncionarios;
import 'lancar_documento.dart';

const _whats = Color(0xFF1B8A4B), _laranja = Color(0xFFBF5B00), _roxo = Color(0xFF6A1B9A), _vermelho = Color(0xFFC62828);

Widget _botao(String nome, IconData icone, Color cor, VoidCallback? onPressed) => FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: cor,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
      icon: Icon(icone, size: 20),
      label: Text(nome),
      onPressed: onPressed,
    );

/// eSocial, FGTS e DARF juntos na lista do mês, cada um com a sua data.
class GrupoFolhaTile extends StatelessWidget {
  const GrupoFolhaTile({
    super.key,
    required this.itens,
    required this.ano,
    required this.mes,
    required this.hoje,
    required this.feitos,
    required this.por,
    required this.aoMarcar,
    required this.aoIgnorar,
  });

  final List<ItemChecklist> itens;
  final int ano, mes;
  final String hoje;
  final Set<String> feitos;

  /// Quem marcou cada item, já escrito para mostrar.
  final String? Function(String id) por;

  /// Null: só mostra.
  final void Function(String id, bool feito)? aoMarcar;
  final VoidCallback? aoIgnorar;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(tituloFolha, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: Text('Só para quem tem empregados. Marque quando enviar ou pagar.'),
        ),
        for (final i in itens) _item(i),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            if (podeVer(secFuncionarios))
              _botao('FOLHA PARA O CONTADOR', Icons.send, _whats,
                  () => Navigator.push(context, MaterialPageRoute(builder: (_) => FolhaMesPage(ano: ano, mes: mes)))),
            if (podeVer(secContas) && Db.podeGravar('contas'))
              _botao('LANÇAR GUIA POR FOTO', Icons.photo_camera_outlined, _laranja,
                  () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LancarDocumentoPage()))),
            _botao('NÃO SE APLICA', Icons.person_off_outlined, Cores.azul, aoIgnorar),
          ]),
        ),
      ]);

  Widget _item(ItemChecklist i) {
    final feito = feitos.contains(chaveChecklist(mes, i.id));
    final prazo = i.prazo!(ano, mes), dias = diasEntre(hoje, prazo);
    final (texto, cor) = feito
        ? ('Prazo: ${br(prazo)}', Colors.black54)
        : dias < 0
            ? ('Venceu em ${br(prazo)}', _vermelho)
            : dias == 0
                ? ('Vence hoje', _vermelho)
                : ('Até ${br(prazo)}${dias <= 10 ? ' (${dias == 1 ? 'amanhã' : 'faltam $dias dias'})' : ''}', dias <= 5 ? _laranja : Cores.azul);
    return CheckboxListTile(
      value: feito,
      onChanged: aoMarcar == null ? null : (v) => aoMarcar!(i.id, v == true),
      title: Text(i.titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(texto, style: TextStyle(color: cor, fontWeight: FontWeight.w700)),
        Text(i.detalhe),
        if (por(i.id) case final quem?) Text(quem),
      ]),
    );
  }
}

/// Cada funcionário com salário, dias, ponto, vales e 13º do mês, para mandar ao contador.
class FolhaMesPage extends StatefulWidget {
  const FolhaMesPage({super.key, this.ano, this.mes});
  final int? ano, mes;

  @override
  State<FolhaMesPage> createState() => _FolhaMesPageState();
}

class _FolhaMesPageState extends State<FolhaMesPage> {
  late DateTime mes = DateTime(widget.ano ?? DateTime.now().year, widget.mes ?? DateTime.now().month);

  void _mudar(int n) => setState(() => mes = DateTime(mes.year, mes.month + n));

  @override
  Widget build(BuildContext context) => Pagina(
        titulo: 'Folha para o contador',
        corpo: AoMudar<FolhaMes>(
          key: ValueKey(mes),
          carregar: () async => folhaDoMes(mes.year, mes.month),
          builder: (context, f) => ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
            Row(children: [
              IconButton(tooltip: 'Mês anterior', onPressed: () => _mudar(-1), icon: const Icon(Icons.chevron_left)),
              Expanded(
                child: Text(f.titulo, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ),
              IconButton(tooltip: 'Mês seguinte', onPressed: () => _mudar(1), icon: const Icon(Icons.chevron_right)),
            ]),
            if (f.linhas.isEmpty)
              const Vazio('Nenhum funcionário com salário, diária ou ponto neste mês.', icone: Icons.badge_outlined)
            else ...[
              Row(children: [
                Expanded(child: Kpi('Devido no mês', moeda(f.devido))),
                Expanded(child: Kpi('Pago no mês', moeda(f.pago))),
              ]),
              const SizedBox(height: 8),
              _botao('MANDAR PELO WHATSAPP', Icons.send, _whats, () => launchUrl(
                  Uri.parse('https://wa.me/?text=${Uri.encodeComponent(textoFolha(f))}'), mode: LaunchMode.externalApplication)),
              const SizedBox(height: 8),
              _botao('PDF OU IMPRIMIR', Icons.picture_as_pdf_outlined, _vermelho, () {
                if (!imprimirHtml(htmlFolha(f))) avisar(context, 'O PDF só sai pelo navegador.');
              }),
              const SizedBox(height: 8),
            ],
            for (final l in f.linhas)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.nome, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF1565C0))),
                    Text(vinculoEFuncao(l.funcionario), style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 6),
                    for (final (a, b) in l.detalhes) _linha(a, b),
                  ]),
                ),
              ),
            if (f.pontoSemCadastro.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  'Ponto de quem não está em Funcionários: ${f.pontoSemCadastro.map((p) => p.pessoa).join(', ')}. '
                  'Use o mesmo nome no cadastro para juntar.',
                  style: const TextStyle(color: _laranja, fontWeight: FontWeight.w600),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text('Prazos: ${prazosDaFolha(f.ano, f.mes)}.\n'
                  'Os valores são os lançados no Eito, sem os descontos de INSS e imposto de renda, que o contador calcula.'),
            ),
          ]),
        ),
      );
}

Widget _linha(String a, String b, {bool forte = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(a, style: TextStyle(fontWeight: forte ? FontWeight.w800 : null))),
        const SizedBox(width: 8),
        Expanded(child: Text(b, textAlign: TextAlign.end, style: TextStyle(fontWeight: forte ? FontWeight.w900 : FontWeight.w700))),
      ]),
    );

/// Aviso do limite de 2 meses na ficha do funcionário.
class AvisoContratoCurto extends StatelessWidget {
  const AvisoContratoCurto(this.funcionario, {super.key});
  final Reg funcionario;

  @override
  Widget build(BuildContext context) {
    final hoje = hojeIso(), dias = diasDoContratoCurto(funcionario, hoje);
    final cor = dias == null || dias > 10 ? Cores.azul : (dias < 0 ? _vermelho : _laranja);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      color: Color.alphaBlend(cor.withValues(alpha: .10), Colors.white),
      child: ListTile(
        leading: Icon(Icons.timer_outlined, color: cor),
        title: Text(textoContratoCurto(funcionario, hoje), style: TextStyle(color: cor, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// Quanto o empregado custa por mês e quanto guardar.
class CustoRealCard extends StatefulWidget {
  const CustoRealCard(this.salario, {super.key});
  final double salario;

  @override
  State<CustoRealCard> createState() => _CustoRealCardState();
}

class _CustoRealCardState extends State<CustoRealCard> {
  late bool naFolha = funruralNaFolha;

  @override
  Widget build(BuildContext context) {
    final c = CustoFuncionario(widget.salario, naFolha: naFolha);
    final fundo = Color.alphaBlend(_roxo.withValues(alpha: .10), Colors.white);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        backgroundColor: fundo,
        collapsedBackgroundColor: fundo,
        shape: const Border(),
        leading: const Icon(Icons.savings_outlined, color: _roxo),
        title: Text('Custo real: ${moeda(c.total)} por mês', style: const TextStyle(fontWeight: FontWeight.w800, color: _roxo)),
        subtitle: Text('Guarde ${moeda(c.guardar)} por mês para o 13º e as férias'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _linha('Salário', moeda(c.salario)),
          _linha('13º (1/12)', moeda(c.decimo)),
          _linha('Terço de férias (1/12)', moeda(c.tercoFerias)),
          _linha('FGTS (8%)', moeda(c.fgts)),
          _linha('Salário-educação e Incra (2,7%)', moeda(c.terceiros)),
          if (naFolha) _linha('INSS da fazenda e RAT (20% + 3%)', moeda(c.inss)),
          const Divider(),
          _linha('Custo por mês', moeda(c.total), forte: true),
          const SizedBox(height: 8),
          const Text('Como você paga o Funrural?', style: TextStyle(fontWeight: FontWeight.w700)),
          Wrap(spacing: 8, children: [
            for (final (folha, nome, cor) in const [(false, 'Na venda do gado', Color(0xFF2E7D32)), (true, 'Na folha', _laranja)])
              ChoiceChip(
                label: Text(nome),
                selected: naFolha == folha,
                selectedColor: cor,
                checkmarkColor: Colors.white,
                labelStyle: TextStyle(color: naFolha == folha ? Colors.white : cor),
                side: BorderSide(color: cor),
                onSelected: (_) => setState(() => naFolha = folha),
              ),
          ]),
          const SizedBox(height: 4),
          const Text('Conta aproximada para o produtor pessoa física. O segurado especial paga por outra guia (DAE). Confira com o contador.',
              style: TextStyle(fontSize: 13, color: Colors.black54)),
        ],
      ),
    );
  }
}
