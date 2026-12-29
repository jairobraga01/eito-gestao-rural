import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/dia_a_dia.dart';
import '../dados/epi.dart';
import '../dados/funcionarios.dart' show ehPrestador;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/assinatura.dart';
import '../widgets/formulario.dart';
import 'tropa.dart' show quandoVence;

const _cor = Color(0xFFBF5B00);

int _id(Reg r) => (r['id'] as num).toInt();

/// Quem trabalha na fazenda: funcionários da ficha e quem já bateu ponto ou recebeu algo.
List<String> pessoasDaFazenda() => {
      if (!Db.ehCampo)
        for (final f in Db.registros('funcionarios'))
          if ((f['propriedade_id'] as num?)?.toInt() == Db.pid && f['ativo'] != false && !ehPrestador(f)) txt(f['nome']).trim(),
      for (final t in const ['ponto', 'epi', 'treino'])
        for (final r in doDiario(t)) txt(r['pessoa']).trim(),
    }.where((x) => x.isNotEmpty).toList()
      ..sort();

class EpiPage extends StatelessWidget {
  const EpiPage({super.key});

  Future<void> _curso(BuildContext context, [Reg? r]) => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FormularioPage(
          titulo: 'Curso ou treinamento',
          inicial: r ?? {'data': hojeIso()},
          campos: [
            Campo('pessoa', 'Quem fez', tipo: TipoCampo.sugestao, opcoes: pessoasDaFazenda(), obrigatorio: true),
            const Campo('curso', 'Curso', tipo: TipoCampo.sugestao, opcoes: cursosEquipe, obrigatorio: true),
            const Campo('data', 'Quando fez', tipo: TipoCampo.data, obrigatorio: true),
            const Campo('vence_em', 'Vale até', tipo: TipoCampo.data, futuro: true, ajuda: 'Está no certificado. Se não tiver, pergunte a quem deu o curso.'),
            const Campo('obs', 'Observação'),
          ],
          foto: 'Foto do certificado',
          validar: (v) => v['vence_em'] != null && txt(v['vence_em']).compareTo(txt(v['data'])) <= 0 ? 'O vencimento tem de ser depois do curso.' : null,
          salvar: (v) => salvarNoDiario('treino', v, id: r == null ? null : _id(r)),
        ),
      ));

  Future<void> _assinar(BuildContext context, Reg r) async {
    final quem = txt(r['pessoa']);
    final a = await Navigator.push<Map<String, String>>(context, MaterialPageRoute(builder: (_) => AssinaturaPage(quem: [quem], titulo: 'Assinar a entrega')));
    if (a?[quem] == null) return;
    await Db.salvarFoto(_id(r), a![quem]);
    await Db.atualizar('diario', _id(r), {'tem_foto': true});
  }

  Future<void> _imprimir(BuildContext context, Reg r) async {
    final a = r['tem_foto'] == true ? await Db.foto(_id(r)) : null;
    if (!context.mounted) return;
    if (!imprimirHtml(htmlFichaEpi(r, fazenda: txt(Db.registro('propriedades', Db.pid)?['nome']), assinatura: a))) avisar(context, 'A impressão só funciona no navegador.');
  }

  Future<void> _apagar(BuildContext context, Reg r) async {
    if (await confirmar(context, 'Apagar?', '', ok: 'Apagar', lixeira: true)) await apagarDoDiario(r);
  }

  @override
  Widget build(BuildContext context) => FolhaCaderno(
        titulo: 'EPI e treinamento',
        cor: _cor,
        icone: Icons.health_and_safety_outlined,
        vazio: '',
        itens: (context) {
          final hoje = hojeIso(), pode = Db.podeGravar('diario');
          final vence = vencimentosEquipe(somaDias(hoje, 60)), epis = doDiario('epi'), cursos = doDiario('treino');
          return [
            if (pode) ...[
              botaoCor(Icons.construction, 'Entregar EPI', _cor, () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EpiFormPage()))),
              const SizedBox(height: 8),
              botaoCor(Icons.school_outlined, 'Lançar curso', const Color(0xFF283593), () => _curso(context)),
            ],
            if (vence.isNotEmpty) const Secao('Vencido ou vencendo'),
            for (final (pessoa, oque, data) in vence)
              ListTile(
                leading: iconeRedondo(Icons.event, data.compareTo(hoje) < 0 ? Cores.alerta : _cor),
                title: Text('$pessoa: $oque', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(quandoVence(data, hoje), style: TextStyle(color: data.compareTo(hoje) < 0 ? Cores.alerta : null)),
              ),
            if (epis.isNotEmpty) const Secao('Entregas'),
            for (final r in epis)
              Card(
                child: Column(children: [
                  ListTile(
                    title: Text('${r['pessoa']} · ${br(r['data'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${itensDo(r).join(', ')}\n${r['tem_foto'] == true ? 'Assinado' : 'Falta assinar'}'),
                    trailing: pode ? IconButton(tooltip: 'Apagar', icon: const Icon(Icons.delete_outline), onPressed: () => _apagar(context, r)) : null,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Row(children: [
                      if (pode && r['tem_foto'] != true) ...[
                        Expanded(child: botaoCor(Icons.draw_outlined, 'Assinar', const Color(0xFF00695C), () => _assinar(context, r))),
                        const SizedBox(width: 8),
                      ],
                      Expanded(child: botaoCor(Icons.print_outlined, 'Ficha', const Color(0xFF1565C0), () => _imprimir(context, r))),
                    ]),
                  ),
                ]),
              ),
            if (cursos.isNotEmpty) const Secao('Cursos'),
            for (final r in cursos)
              Card(
                child: ListTile(
                  leading: iconeRedondo(Icons.school_outlined, const Color(0xFF283593)),
                  title: Text('${r['pessoa']} · ${r['curso']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('Feito em ${br(r['data'])}${txt(r['vence_em']).isEmpty ? '' : ' · ${quandoVence(txt(r['vence_em']), hoje)}'}'),
                  onTap: pode ? () => _curso(context, r) : null,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (r['tem_foto'] == true) BotaoVerFoto(_id(r)),
                    if (pode) IconButton(tooltip: 'Apagar', icon: const Icon(Icons.delete_outline), onPressed: () => _apagar(context, r)),
                  ]),
                ),
              ),
            nota('A NR-31 manda o empregador rural dar o EPI de graça e treinar quem opera máquina ou aplica veneno. '
                'Guarde a ficha assinada. Confirme com o contador ou o técnico de segurança o que vale para a sua fazenda.'),
          ];
        },
      );
}

/// Entrega de EPI para uma pessoa: marca os itens e ela assina.
class EpiFormPage extends StatefulWidget {
  const EpiFormPage({super.key});

  @override
  State<EpiFormPage> createState() => _EpiFormPageState();
}

class _EpiFormPageState extends State<EpiFormPage> {
  final pessoa = TextEditingController(), ca = TextEditingController(), outro = TextEditingController();
  final itens = <String>{};
  String data = hojeIso();
  String? trocar, assinatura;

  @override
  void dispose() {
    pessoa.dispose();
    ca.dispose();
    outro.dispose();
    super.dispose();
  }

  bool _falta() {
    if (pessoa.text.trim().isEmpty) {
      avisar(context, 'Diga quem recebeu.');
    } else if (itens.isEmpty && outro.text.trim().isEmpty) {
      avisar(context, 'Marque o que foi entregue.');
    } else if (trocar != null && trocar!.compareTo(data) <= 0) {
      avisar(context, 'A troca tem de ser depois da entrega.');
    } else {
      return false;
    }
    return true;
  }

  Future<void> _assinar() async {
    if (_falta()) return;
    final quem = pessoa.text.trim();
    final a = await Navigator.push<Map<String, String>>(context, MaterialPageRoute(builder: (_) => AssinaturaPage(quem: [quem], titulo: 'Assinar a entrega')));
    if (a?[quem] != null && mounted) setState(() => assinatura = a![quem]);
  }

  Future<void> _salvar() async {
    if (_falta()) return;
    final id = await salvarNoDiario('epi', {
      'pessoa': pessoa.text.trim(),
      'data': data,
      'itens': [for (final i in itensEpi) if (itens.contains(i)) i, if (outro.text.trim().isNotEmpty) outro.text.trim()],
      'ca': nulo(ca.text),
      'trocar_em': trocar,
      'tem_foto': assinatura != null,
    });
    if (assinatura != null) await Db.salvarFoto(id, assinatura);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AvisoSairSemSalvar(
        child: Scaffold(
          appBar: AppBar(title: const Text('Entregar EPI')),
          bottomNavigationBar: BotaoSalvar(onPressed: _salvar),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            // A assinatura é da pessoa: trocar o nome pede outra.
            AbsorbPointer(absorbing: assinatura != null, child: campoComLista(pessoa, 'Quem recebeu *', pessoasDaFazenda(), ajuda: 'Escreva ou toque na seta')),
            const Secao('O que recebeu'),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final i in itensEpi)
                FilterChip(
                    label: Text(i),
                    selected: itens.contains(i),
                    onSelected: assinatura != null ? null : (v) => setState(() => v ? itens.add(i) : itens.remove(i))),
            ]),
            gap,
            AbsorbPointer(absorbing: assinatura != null, child: campoTexto(outro, 'Outro item')),
            gap,
            DateField(label: 'Dia da entrega', value: data, obrigatorio: true, permitirFuturo: false, onChanged: (v) => setState(() => data = v ?? data)),
            gap,
            DateField(label: 'Trocar em (para o Eito lembrar)', value: trocar, agenda: true, onChanged: (v) => setState(() => trocar = v)),
            gap,
            campoTexto(ca, 'Número do CA (está gravado no EPI)'),
            gap,
            assinatura == null
                ? botaoCor(Icons.draw_outlined, 'Assinar com o dedo', const Color(0xFF00695C), _assinar)
                : Row(children: [
                    const Icon(Icons.check_circle, color: Cores.sucesso),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('Assinado', style: TextStyle(fontWeight: FontWeight.w700))),
                    TextButton(onPressed: () => setState(() => assinatura = null), child: const Text('Apagar assinatura')),
                  ]),
          ]),
        ),
      );
}
