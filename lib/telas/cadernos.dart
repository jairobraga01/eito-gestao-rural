// Telas dos cadernos simples: lista da cidade, ferramentas emprestadas,
// geladeira das vacinas, embalagens de veneno, aceiro e fogo, conta de luz e a
// jornada do ponto. A lógica fica em lib/dados/cadernos.dart.
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/cadernos.dart';
import '../dados/db.dart';
import '../dados/dia_a_dia.dart';
import '../dados/horas_extras.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/formulario.dart';
import '../widgets/microfone.dart';
import 'epi.dart' show pessoasDaFazenda;
import 'tropa.dart' show quandoVence;

int _id(Reg r) => (r['id'] as num).toInt();
String _eu() => Db.autor?.nome ?? 'Dono';

void _abrir(BuildContext context, Widget p) => Navigator.push(context, MaterialPageRoute(builder: (_) => p));

Widget _apagar(BuildContext context, Reg r) => IconButton(
    tooltip: 'Apagar',
    icon: const Icon(Icons.delete_outline),
    onPressed: () async {
      if (await confirmar(context, 'Apagar este lançamento?', '', ok: 'Apagar', lixeira: true)) await apagarDoDiario(r);
    });

const _negrito = TextStyle(fontWeight: FontWeight.w700);

// ---------- Lista da cidade ----------

class ListaCidadePage extends StatefulWidget {
  const ListaCidadePage({super.key});

  @override
  State<ListaCidadePage> createState() => _ListaCidadePageState();
}

class _ListaCidadePageState extends State<ListaCidadePage> {
  final item = TextEditingController(), qtd = TextEditingController();

  @override
  void dispose() {
    item.dispose();
    qtd.dispose();
    super.dispose();
  }

  Future<void> _por(String nome, [String? quanto]) => salvarNoDiario('cidade', {'data': hojeIso(), 'item': nome, 'qtd': quanto, 'pedido_por': _eu()});

  Future<void> _novo() async {
    if (item.text.trim().isEmpty) return avisar(context, 'Escreva o que falta.');
    await _por(item.text.trim(), nulo(qtd.text));
    item.clear();
    qtd.clear();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Lista da cidade'), actions: [
          IconButton(
              tooltip: 'Mandar pelo WhatsApp',
              icon: const Icon(Icons.send),
              onPressed: () => listaCidade().isEmpty
                  ? avisar(context, 'A lista está vazia.')
                  : launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(textoCidade())}'), mode: LaunchMode.externalApplication)),
        ]),
        body: AoMudar<int>(
          carregar: () async => 0,
          builder: (context, _) {
            final falta = listaCidade(), feitos = listaCidade(comprados: true).take(15).toList(), pode = Db.podeGravar('diario');
            final sugestoes = sugestoesCidade(hojeIso());
            return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
              if (pode) ...[
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                      flex: 3,
                      child: TextField(
                          controller: item,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(labelText: 'O que falta', suffixIcon: BotaoMicrofone(item)))),
                  const SizedBox(width: 8),
                  Expanded(flex: 2, child: campoTexto(qtd, 'Quanto')),
                ]),
                const SizedBox(height: 8),
                botaoCor(Icons.add, 'Pôr na lista', const Color(0xFFAD1457), _novo),
              ],
              if (pode && sugestoes.isNotEmpty) ...[
                const Secao('Acabando no estoque'),
                Wrap(spacing: 8, children: [for (final s in sugestoes) ActionChip(avatar: const Icon(Icons.add), label: Text(s), onPressed: () => _por(s))]),
              ],
              Secao('Para comprar (${falta.length})'),
              if (falta.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('Nada na lista.')),
              for (final r in falta)
                CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  value: false,
                  title: Text('${r['item']}${txt(r['qtd']).isEmpty ? '' : ' · ${r['qtd']}'}', style: _negrito),
                  subtitle: Text('${txt(r['pedido_por'])}, ${br(r['data'])}'),
                  secondary: pode ? _apagar(context, r) : null,
                  onChanged: pode ? (_) => Db.atualizar('diario', _id(r), {'comprado_em': hojeIso(), 'comprado_por': _eu()}) : null,
                ),
              if (feitos.isNotEmpty) const Secao('Já comprado'),
              for (final r in feitos)
                CheckboxListTile(
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: true,
                  title: Text(txt(r['item']), style: const TextStyle(decoration: TextDecoration.lineThrough)),
                  subtitle: Text('${txt(r['comprado_por'])}, ${br(r['comprado_em'])}'),
                  onChanged: pode ? (_) => Db.atualizar('diario', _id(r), {'comprado_em': null, 'comprado_por': null}) : null,
                ),
              nota('Marcar aqui não lança a despesa nem a entrada no estoque.'),
            ]);
          },
        ),
      );
}

// ---------- Ferramentas emprestadas ----------

class FerramentasPage extends StatelessWidget {
  const FerramentasPage({super.key});

  void _form(BuildContext context, [Reg? r]) => _abrir(
      context,
      FormularioPage(
        titulo: r == null ? 'Emprestar ferramenta' : 'Mudar',
        inicial: r ?? {'data': hojeIso()},
        campos: [
          const Campo('item', 'Ferramenta', obrigatorio: true),
          Campo('com', 'Com quem ficou', tipo: TipoCampo.sugestao, opcoes: pessoasDaFazenda(), obrigatorio: true),
          const Campo('data', 'Desde quando', tipo: TipoCampo.data, obrigatorio: true),
          const Campo('obs', 'Observação'),
        ],
        foto: 'Pôr foto',
        salvar: (v) => salvarNoDiario('ferramenta', v, id: r == null ? null : _id(r)),
      ));

  @override
  Widget build(BuildContext context) => FolhaCaderno(
        titulo: 'Ferramentas emprestadas',
        cor: const Color(0xFF4E342E),
        icone: Icons.construction,
        vazio: 'Emprestou a motosserra ou o macaco?\nAnote com quem ficou. Quando voltar, um toque.',
        botao: 'Emprestar',
        onBotao: () => _form(context),
        itens: (context) {
          final hoje = hojeIso(), fora = ferramentas(), voltou = ferramentas(devolvidas: true).take(15).toList(), pode = Db.podeGravar('diario');
          return [
            for (final r in fora.reversed)
              Card(
                child: ListTile(
                  leading: iconeRedondo(Icons.construction, diasEntre(txt(r['data']), hoje) > 30 ? Cores.alerta : const Color(0xFF4E342E)),
                  title: Text('${r['item']}', style: _negrito),
                  subtitle: Text([
                    'Com ${r['com']} ${switch (diasEntre(txt(r['data']), hoje)) { 0 => 'desde hoje', 1 => 'há 1 dia', final d => 'há $d dias' }}',
                    txt(r['obs']),
                  ].where((x) => x.isNotEmpty).join('\n')),
                  onTap: pode ? () => _form(context, r) : null,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (r['tem_foto'] == true) BotaoVerFoto(_id(r)),
                    if (pode)
                      FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: Cores.sucesso, foregroundColor: Colors.white),
                          onPressed: () => Db.atualizar('diario', _id(r), {'devolvida_em': hoje}),
                          child: const Text('Voltou')),
                  ]),
                ),
              ),
            if (voltou.isNotEmpty) const Secao('Já voltaram'),
            for (final r in voltou)
              ListTile(
                dense: true,
                title: Text('${r['item']} · ${r['com']}'),
                subtitle: Text('${br(r['data'])} a ${br(r['devolvida_em'])}'),
                trailing: pode ? _apagar(context, r) : null,
              ),
          ];
        },
      );
}

// ---------- Geladeira das vacinas ----------

class GeladeiraPage extends StatelessWidget {
  const GeladeiraPage({super.key});

  @override
  Widget build(BuildContext context) => FolhaCaderno(
        titulo: 'Geladeira das vacinas',
        cor: const Color(0xFF1565C0),
        icone: Icons.kitchen_outlined,
        vazio: 'Anote a temperatura da geladeira.\nA vacina precisa ficar entre 2 e 8 °C, sem congelar.',
        botao: 'Anotar temperatura',
        onBotao: () {
          final a = TimeOfDay.now();
          _abrir(
              context,
              FormularioPage(
                titulo: 'Temperatura da geladeira',
                inicial: {'data': hojeIso(), 'hora': '${'${a.hour}'.padLeft(2, '0')}:${'${a.minute}'.padLeft(2, '0')}'},
                campos: const [
                  Campo('temp', 'Temperatura', tipo: TipoCampo.numero, obrigatorio: true, sufixo: '°C'),
                  Campo('data', 'Dia', tipo: TipoCampo.data, obrigatorio: true),
                  Campo('hora', 'Hora'),
                ],
                validar: (v) => (v['temp'] as num) < -40 || (v['temp'] as num) > 60 ? 'Confira a temperatura.' : null,
                salvar: (v) => salvarNoDiario('geladeira', v),
              ));
        },
        itens: (context) {
          final l = doDiario('geladeira'), pode = Db.podeGravar('diario');
          if (l.isEmpty) return const [];
          final ultima = l.first, fora = foraDaFaixa(ultima), t = (ultima['temp'] as num).toDouble();
          return [
            Card(
              color: fora ? Cores.alerta : Cores.sucesso,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${numeroBr(t)} °C', style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900)),
                  Text(
                      !fora
                          ? 'Está certo (entre 2 e 8 °C).'
                          : t < geladeiraMin
                              ? 'Frio demais. Aumente a temperatura e tire as vacinas de perto do congelador. Vacina que congelou não deve ser usada: pergunte ao veterinário.'
                              : 'Quente demais. Veja a porta e a tomada, e pergunte ao veterinário se as vacinas ainda servem.',
                      style: const TextStyle(color: Colors.white, fontSize: 16)),
                ]),
              ),
            ),
            const Secao('Anotações'),
            for (final r in l.take(60))
              ListTile(
                dense: true,
                leading: Icon(foraDaFaixa(r) ? Icons.warning_amber : Icons.check_circle_outline, color: foraDaFaixa(r) ? Cores.alerta : Cores.sucesso),
                title: Text('${numeroBr((r['temp'] as num).toDouble())} °C', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                subtitle: Text([br(r['data']), txt(r['hora'])].where((x) => x.isNotEmpty).join(' às ')),
                trailing: pode ? _apagar(context, r) : null,
              ),
          ];
        },
      );
}

// ---------- Embalagens de veneno ----------

class EmbalagensPage extends StatelessWidget {
  const EmbalagensPage({super.key});

  void _form(BuildContext context, [Reg? r]) => _abrir(
      context,
      FormularioPage(
        titulo: r == null ? 'Embalagens para devolver' : 'Mudar',
        inicial: r ?? {'data': hojeIso()},
        campos: const [
          Campo('produto', 'Produto', obrigatorio: true),
          Campo('qtd', 'Quantas embalagens', tipo: TipoCampo.numero),
          Campo('data', 'Dia da compra (está na nota)', tipo: TipoCampo.data, obrigatorio: true),
          Campo('devolver_ate', 'Devolver até', tipo: TipoCampo.data, futuro: true, ajuda: 'Em branco, o Eito põe 1 ano depois da compra.'),
          Campo('onde', 'Onde devolver (está na nota)'),
        ],
        salvar: (v) => salvarNoDiario('embalagem', {...v, 'devolver_ate': v['devolver_ate'] ?? prazoEmbalagem(txt(v['data']))}, id: r == null ? null : _id(r)),
      ));

  void _devolver(BuildContext context, Reg r) => _abrir(
      context,
      FormularioPage(
        titulo: 'Devolvi as embalagens',
        inicial: {...r, 'devolvida_em': r['devolvida_em'] ?? hojeIso()},
        campos: const [
          Campo('devolvida_em', 'Quando', tipo: TipoCampo.data, obrigatorio: true),
          Campo('onde', 'Onde'),
        ],
        foto: 'Foto do comprovante',
        aviso: 'Guarde o comprovante: a fiscalização pode pedir.',
        salvar: (v) async {
          await Db.atualizar('diario', _id(r), v);
          return _id(r);
        },
      ));

  @override
  Widget build(BuildContext context) => FolhaCaderno(
        titulo: 'Embalagens de veneno',
        cor: const Color(0xFF00695C),
        icone: Icons.recycling,
        vazio: 'Comprou herbicida ou outro veneno? Lance aqui.\nO Eito lembra o prazo para devolver a embalagem vazia e guarda o comprovante.',
        botao: 'Lançar compra',
        onBotao: () => _form(context),
        itens: (context) {
          final hoje = hojeIso(), l = embalagens(), feitas = embalagens(devolvidas: true), pode = Db.podeGravar('diario');
          String nome(Reg r) => '${r['produto']}${r['qtd'] == null ? '' : ' · ${numeroCampo(r['qtd'] as num)}'}';
          return l.isEmpty && feitas.isEmpty
              ? const []
              : [
                  for (final r in l)
                    Card(
                      child: ListTile(
                        leading: iconeRedondo(Icons.recycling, diasEntre(hoje, txt(r['devolver_ate'])) <= 45 ? Cores.alerta : const Color(0xFF00695C)),
                        title: Text(nome(r), style: _negrito),
                        subtitle: Text('Devolver: ${quandoVence(txt(r['devolver_ate']), hoje)}${txt(r['onde']).isEmpty ? '' : '\n${r['onde']}'}'),
                        onTap: pode ? () => _form(context, r) : null,
                        trailing: pode
                            ? FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: Cores.sucesso, foregroundColor: Colors.white),
                                onPressed: () => _devolver(context, r),
                                child: const Text('Devolvi'))
                            : null,
                      ),
                    ),
                  if (feitas.isNotEmpty) const Secao('Já devolvidas'),
                  for (final r in feitas)
                    ListTile(
                      leading: const Icon(Icons.check_circle_outline, color: Cores.sucesso),
                      title: Text(nome(r)),
                      subtitle: Text('Devolvida em ${br(r['devolvida_em'])}${r['tem_foto'] == true ? '' : ' · sem comprovante'}'),
                      onTap: pode ? () => _devolver(context, r) : null,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (r['tem_foto'] == true) BotaoVerFoto(_id(r)),
                        if (pode) _apagar(context, r),
                      ]),
                    ),
                  nota('Pela Lei 14.785/2023, a embalagem vazia volta em até 1 ano da compra ou do vencimento do produto. O lugar da devolução está na nota.'),
                ];
        },
      );
}

// ---------- Aceiro e fogo ----------

class AceiroPage extends StatelessWidget {
  const AceiroPage({super.key});

  Future<void> _form(BuildContext context, [Reg? r]) async {
    final pastos = await Db.piquetes();
    if (!context.mounted) return;
    _abrir(
        context,
        FormularioPage(
          titulo: r == null ? 'Serviço contra o fogo' : 'Mudar',
          inicial: r ?? {'servico': 'Fazer o aceiro da cerca', 'prazo': prazoAceiro(hojeIso())},
          campos: [
            const Campo('servico', 'O que fazer', obrigatorio: true),
            Campo('piquete_id', 'Pasto', tipo: TipoCampo.registro, itens: pastos),
            const Campo('lugar', 'Qual cerca ou lugar'),
            const Campo('prazo', 'Pronto até', tipo: TipoCampo.data, futuro: true, obrigatorio: true),
          ],
          foto: 'Pôr foto',
          salvar: (v) => salvarNoDiario('aceiro', {...v, 'data': txt(r?['data']).isEmpty ? hojeIso() : r!['data']}, id: r == null ? null : _id(r)),
        ));
  }

  @override
  Widget build(BuildContext context) => FolhaCaderno(
        titulo: 'Aceiro e fogo',
        cor: const Color(0xFFE65100),
        icone: Icons.local_fire_department_outlined,
        vazio: '',
        botao: 'Pôr serviço',
        onBotao: () => _form(context),
        itens: (context) {
          final hoje = hojeIso(), l = aceiros(), pode = Db.podeGravar('diario'), prazo = prazoAceiro(hoje);
          final feitos = l.where((r) => txt(r['feito_em']).isNotEmpty).length;
          final jaMontada = l.any((r) => txt(r['prazo']) == prazo && servicosFogo.contains(r['servico']));
          return [
            const Text('O que deixar pronto antes da seca, cerca por cerca.', style: TextStyle(fontSize: 16)),
            gap,
            if (l.isNotEmpty) ...[
              Text('$feitos de ${l.length} prontos', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: feitos / l.length, minHeight: 10, borderRadius: BorderRadius.circular(5), color: const Color(0xFFE65100)),
              gap,
            ],
            if (pode && !jaMontada) botaoCor(Icons.playlist_add, 'Montar a lista até ${br(prazo)}', const Color(0xFFE65100), () => montarListaFogo(prazo, hoje)),
            for (final r in l)
              Card(
                child: ListTile(
                  leading: Checkbox(
                      value: txt(r['feito_em']).isNotEmpty,
                      onChanged: pode ? (v) => Db.atualizar('diario', _id(r), {'feito_em': v == true ? hoje : null}) : null),
                  title: Text([txt(r['servico']), nomePiquete(r['piquete_id']), txt(r['lugar'])].where((x) => x.isNotEmpty).join(' · '), style: _negrito),
                  subtitle: Text(txt(r['feito_em']).isNotEmpty ? 'Feito em ${br(r['feito_em'])}' : 'Pronto até ${br(r['prazo'])}',
                      style: TextStyle(color: txt(r['feito_em']).isEmpty && txt(r['prazo']).compareTo(hoje) < 0 ? Cores.alerta : null)),
                  onTap: pode ? () => _form(context, r) : null,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (r['tem_foto'] == true) BotaoVerFoto(_id(r)),
                    if (pode) _apagar(context, r),
                  ]),
                ),
              ),
            nota('Fogo na fazenda: ligue 193. Queimar pasto ou restos precisa de autorização do órgão ambiental do seu estado; confira antes, porque na seca costuma ser proibido.'),
          ];
        },
      );
}

// ---------- Conta de luz ----------

class LuzPage extends StatelessWidget {
  const LuzPage({super.key});

  void _form(BuildContext context, [Reg? r]) {
    final ultimo = contasLuz().firstOrNull;
    _abrir(
        context,
        FormularioPage(
          titulo: 'Conta de luz',
          inicial: r ?? {'data': '${hojeIso().substring(0, 7)}-01', 'medidor': ultimo?['medidor'] ?? 'Sede'},
          campos: const [
            Campo('medidor', 'Medidor (sede, curral, poço…)', obrigatorio: true),
            Campo('data', 'Um dia do mês da conta', tipo: TipoCampo.data, obrigatorio: true),
            Campo('kwh', 'Consumo', tipo: TipoCampo.numero, obrigatorio: true, sufixo: 'kWh'),
            Campo('valor', 'Valor', tipo: TipoCampo.numero, sufixo: 'reais'),
          ],
          aviso: 'O valor é só para comparar. O pagamento continua em Despesas.',
          validar: (v) => (v['kwh'] as num) < 0 || ((v['valor'] as num?) ?? 0) < 0
              ? 'Os números não podem ser negativos.'
              : contasLuz().any((x) =>
                      x['id'] != r?['id'] && txt(x['medidor']).toLowerCase() == txt(v['medidor']).toLowerCase() && txt(x['data']).startsWith(txt(v['data']).substring(0, 7)))
                  ? 'Já tem conta deste mês neste medidor.'
                  : null,
          // Uma conta por mês: guarda no dia 1.
          salvar: (v) => salvarNoDiario('luz', {...v, 'data': '${txt(v['data']).substring(0, 7)}-01'}, id: r == null ? null : _id(r)),
        ));
  }

  @override
  Widget build(BuildContext context) => FolhaCaderno(
        titulo: 'Conta de luz',
        cor: const Color(0xFF8A6D00),
        icone: Icons.bolt,
        vazio: 'Lance o consumo de cada mês.\nQuando disparar, pode ser bomba ligada direto, fuga de energia ou cerca elétrica com defeito.',
        botao: 'Lançar conta',
        onBotao: () => _form(context),
        itens: (context) {
          final l = contasLuz(), pode = Db.podeGravar('diario'), medidores = <String>{for (final r in l) txt(r['medidor'])};
          return [
            for (final m in medidores) ...[
              Secao(m),
              ...() {
                final daqui = l.where((r) => txt(r['medidor']) == m).take(13).toList();
                final maior = daqui.fold<double>(1, (s, r) => (r['kwh'] as num) > s ? (r['kwh'] as num).toDouble() : s);
                return [
                  for (final r in daqui)
                    Builder(builder: (context) {
                      final p = acimaDaMedia(r), ruim = p != null && p >= disparouLuz, cor = ruim ? Cores.alerta : const Color(0xFF8A6D00);
                      return InkWell(
                        onTap: pode ? () => _form(context, r) : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                          child: Row(children: [
                            SizedBox(width: 70, child: Text(br(r['data']).substring(3))),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                FractionallySizedBox(
                                    widthFactor: ((r['kwh'] as num) / maior).clamp(0.02, 1).toDouble(),
                                    child: Container(height: 16, decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(4)))),
                                Text('${numeroCampo(r['kwh'] as num)} kWh${r['valor'] == null ? '' : ' · ${moeda(r['valor'] as num)}'}', style: _negrito),
                                if (ruim) Text('${p.round()}% acima da média', style: const TextStyle(color: Cores.alerta, fontWeight: FontWeight.w700)),
                              ]),
                            ),
                            if (pode) _apagar(context, r),
                          ]),
                        ),
                      );
                    }),
                ];
              }(),
            ],
            if (l.isNotEmpty) nota('Avisa quando passa 30% da média dos últimos 6 meses. Precisa de pelo menos 3 meses lançados antes.'),
          ];
        },
      );
}

// ---------- Jornada do ponto ----------

Widget formJornada() {
  final j = jornada();
  return FormularioPage(
    titulo: 'Jornada de trabalho',
    inicial: {'semana': j.semana / 60, 'sabado': j.sabado / 60, 'almoco': j.almoco},
    campos: const [
      Campo('semana', 'De segunda a sexta', tipo: TipoCampo.numero, obrigatorio: true, sufixo: 'horas por dia'),
      Campo('sabado', 'No sábado', tipo: TipoCampo.numero, obrigatorio: true, sufixo: 'horas'),
      Campo('almoco', 'Descontar de almoço', tipo: TipoCampo.numero, sufixo: 'minutos',
          ajuda: 'Só desconta quando a pessoa marcou uma vez a chegada e uma vez a saída, com mais de 6 horas. Quem bate o ponto no almoço não precisa.'),
    ],
    validar: (v) => (v['semana'] as num) < 0 || (v['semana'] as num) > 24 || (v['sabado'] as num) < 0 || (v['sabado'] as num) > 24 || ((v['almoco'] as num?) ?? 0) < 0 || ((v['almoco'] as num?) ?? 0) > 240
        ? 'Confira as horas.'
        : null,
    aviso: 'O comum é 8 horas de segunda a sexta e 4 no sábado (44 por semana). Até 10 minutos por dia não contam. Confira com o contador.',
    salvar: (v) async {
      await salvarJornada(Jornada(semana: ((v['semana'] as num) * 60).round(), sabado: ((v['sabado'] as num) * 60).round(), almoco: ((v['almoco'] as num?) ?? 0).round()));
      return null;
    },
  );
}
