import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/db.dart';
import '../dados/iatf.dart';
import '../dados/estoque.dart' show unidadeInsumo;
import '../dados/manejo.dart';
import '../dados/proteinado.dart' show insumos, precoKgInsumo;
import '../dados/custos_iatf.dart' show custosDoProtocolo;
import '../dados/importar_iatf.dart' show baixarDosesDoLote, dosesPendentesDoLote;
import '../dados/relatorio_iatf.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart' show imprimirHtml;
import '../dispositivos/leitor_teclado.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/teclado_grande.dart';
import 'concepcao.dart';
import 'custos_iatf.dart';
import 'escolher_vacas.dart';
import 'planilhas_iatf.dart' show PlanilhasIatfPage;
import 'sem_brinco.dart' show SemBrincoNoLote;
import 'importar_iatf.dart';
import 'animais.dart' show FichaAnimalPage;

String _pct(double? v) => v == null ? '-' : '${(v * 100).round()}%';

/// Resumo do resultado: "8 P+ · 2 V− · 80% · 3 aguardando DG".
String resumoResultado(ResultadoIatf r) => [
      if (r.diagnosticadas > 0) '${r.prenhes} P+ · ${r.vazias + r.perdas} V− · ${_pct(r.taxaPrenhez)}',
      if (r.perdas > 0) '${r.perdas} perda${r.perdas == 1 ? '' : 's'}',
      if (r.aguardando > 0) '${r.aguardando} aguardando DG',
      if (r.semIa > 0) '${r.semIa} sem IA',
    ].join(' · ');

/// Lotes de vacas em protocolo de IATF, com a data de cada etapa e o resultado.
class ProtocolosPage extends StatelessWidget {
  const ProtocolosPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Protocolos de IATF'),
        actions: [
          IconButton(
            tooltip: 'Importar planilha da IATF',
            icon: const Icon(Icons.upload_file),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ImportarIatfPage())),
          ),
          IconButton(
            tooltip: 'Concepção por fator',
            icon: const Icon(Icons.insights),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ConcepcaoPage())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        icon: const Icon(Icons.add),
        label: const Text('Novo protocolo'),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProtocoloFormPage())),
      ),
      body: AoMudar<List<Reg>>(
        carregar: Db.protocolos,
        builder: (context, lista) {
          if (lista.isEmpty) {
            return Vazio('Nenhum protocolo.\nToque em "Novo protocolo", escolha o D0 e leia os brincos das vacas.',
                icone: Icons.event_note, botao: 'Novo protocolo', onBotao: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProtocoloFormPage())));
          }
          final hoje = hojeIso();
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 88),
            itemCount: lista.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (c, i) {
              final p = lista[i];
              final r = resultadoProtocolo(p);
              final res = resumoResultado(r);
              return ListTile(
                leading: const Icon(Icons.event_note),
                title: Text('${p['nome']} · D0 ${br(p['inicio'])} · ${r.vacas.length} '
                    '${r.vacas.length == 1 ? 'vaca' : 'vacas'}'),
                subtitle: Text([
                  for (final e in etapasDe(p))
                    '${Db.dataEtapa(p['inicio'], e['dia']).compareTo(hoje) < 0 ? '✔' : '•'} '
                        'D${e['dia']} ${br(Db.dataEtapa(p['inicio'], e['dia']))}'
                        '${txt(e['hora']).isEmpty ? '' : ' ${e['hora']}'}: ${e['nome']}',
                  if (res.isNotEmpty) res,
                ].join('\n')),
                isThreeLine: true,
                onTap: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => ProtocoloResultadoPage(p['id'] as int))),
              );
            },
          );
        },
      ),
    );
  }
}

// ---------------- Resultado do protocolo ----------------

class ProtocoloResultadoPage extends StatelessWidget {
  const ProtocoloResultadoPage(this.id, {super.key});
  final int id;

  Future<void> _relatorio(BuildContext context, Reg p) async {
    final completo = await showModalBottomSheet<bool?>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('Relatório completo em PDF'),
            subtitle: const Text('Gráficos de resultado, concepção por fator, partos, custos e ficha das vacas'),
            onTap: () {
              Navigator.pop(c);
              if (!imprimirHtml(htmlRelatorioIatf(p, hoje: hojeIso())) && context.mounted) {
                avisar(context, 'Não deu para abrir a impressão neste aparelho.');
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.medical_services_outlined),
            title: const Text('Relatório do veterinário'),
            subtitle: const Text('Completo: etapas, ficha de cada vaca e concepção por touro e inseminador'),
            onTap: () => Navigator.pop(c, true),
          ),
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text('Relatório do produtor'),
            subtitle: const Text('Enxuto: vaca, touro e resultado'),
            onTap: () => Navigator.pop(c, false),
          ),
        ]),
      ),
    );
    if (completo == null || !context.mounted) return;
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => _TextoPage('Relatório da IATF', relatorioProtocolo(p, completo: completo))));
  }

  Future<void> _ressinc(BuildContext context, Reg p) async {
    final vazias = vaziasParaRessinc(p);
    if (vazias.isEmpty) {
      avisar(context, 'Nenhuma vaca vazia neste protocolo.');
      return;
    }
    final inicio = await showDatePicker(
      context: context,
      helpText: 'D0 da ressincronização (${vazias.length} vazias)',
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (inicio == null || !context.mounted) return;
    final novo = await ressincronizar(p, isoDe(inicio));
    if (novo == null || !context.mounted) return;
    avisar(context, 'Ressincronização criada com ${vazias.length} vacas.');
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ProtocoloResultadoPage(novo)));
  }

  Future<void> _repasse(BuildContext context, Reg p) async {
    final vacas = vaziasParaRepasse(p);
    if (vacas.isEmpty) {
      avisar(context, 'Nenhuma vaca vazia livre para o repasse.');
      return;
    }
    final touro = TextEditingController();
    var entrada = hojeIso();
    String? saida;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('Repasse com touro (${vacas.length} vazias)'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              campoTexto(touro, 'Touro', foco: true),
              gap,
              DateField(label: 'Entrada do touro', value: entrada, obrigatorio: true, onChanged: (v) => set(() => entrada = v!)),
              gap,
              DateField(label: 'Saída do touro', value: saida, onChanged: (v) => set(() => saida = v)),
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('O parto previsto conta da entrada do touro. O diagnóstico entra na fila do dia.'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Pôr no repasse')),
          ],
        ),
      ),
    );
    final nome = touro.text.trim();
    touro.dispose();
    if (ok != true || !context.mounted) return;
    if (nome.isEmpty) {
      avisar(context, 'Informe o touro.');
      return;
    }
    final n = await repasseComTouro(p, touro: nome, entrada: entrada, saida: saida);
    if (context.mounted) avisar(context, '$n vacas no repasse com $nome.');
  }

  Future<void> _baixa(BuildContext context, Reg p, Map<String, Object?> e) async {
    final dia = (e['dia'] as num).toInt();
    final vacas = vacasNoManejo(p).length;
    if (!await confirmar(context, 'Dar baixa no estoque?',
        'Produtos do D$dia para $vacas vacas: ${_produtosTexto(e, vacas)}.', ok: 'Dar baixa')) {
      return;
    }
    final n = await darBaixaEtapa(id, dia, Db.dataEtapa(p['inicio'], dia));
    if (context.mounted) avisar(context, n == 0 ? 'Nada para baixar.' : 'Baixa de $n produto(s) feita.');
  }

  /// Inseminações importadas da planilha: a dose de cada uma sai do estoque de sêmen.
  Future<void> _baixarDoses(BuildContext context, int id, int n) async {
    if (!await confirmar(context, 'Baixar $n dose(s) do estoque de sêmen?',
        'Uma dose por inseminação importada da planilha, do sêmen de cada touro em Sêmen e touros.', ok: 'Baixar')) {
      return;
    }
    final (feitas, semCadastro) = await baixarDosesDoLote(id);
    if (!context.mounted) return;
    avisar(context, [
      '$feitas dose(s) baixada(s).',
      if (semCadastro.isNotEmpty) 'Sem cadastro em Sêmen e touros: ${semCadastro.join(', ')}. Cadastre e toque de novo.',
    ].join(' '));
  }

  Future<void> _vaca(BuildContext context, Reg p, VacaIatf v) async {
    final op = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text('Brinco ${v.animal['brinco']} · Implantada', style: const TextStyle(fontWeight: FontWeight.w700))),
          if (Db.podeGravar('protocolos'))
            ListTile(
              leading: const Icon(Icons.swap_horiz, color: Color(0xFF1F6FB2)),
              title: const Text('Passar para Não implantada'),
              subtitle: const Text('Sai das etapas e da taxa de prenhez; continua nos relatórios do lote'),
              onTap: () => Navigator.pop(c, 'nao'),
            ),
          if (v.situacao != SituacaoIatf.descartada)
            ListTile(
              leading: const Icon(Icons.block, color: Cores.alerta),
              title: const Text('Descarte / refugo'),
              subtitle: const Text('Tira a vaca do protocolo e marca o animal para descarte'),
              onTap: () => Navigator.pop(c, 'descarte'),
            ),
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: const Text('Abrir a ficha da vaca'),
            onTap: () => Navigator.pop(c, 'ficha'),
          ),
        ]),
      ),
    );
    if (!context.mounted) return;
    if (op == 'ficha') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => FichaAnimalPage(v.animal['id'] as int)));
    } else if (op == 'nao') {
      final ia = v.servico;
      var apagar = false;
      if (ia != null && iaApagavel(ia)) {
        apagar = await confirmar(context, 'Apagar a inseminação do brinco ${v.animal['brinco']}?',
            'Ela tem a inseminação de ${br(ia['data'])} neste lote, ainda sem diagnóstico. '
            'Para passar para Não implantada, a inseminação é apagada.',
            ok: 'Apagar e passar');
        if (!apagar || !context.mounted) return;
      }
      final erro = await passarParaNaoImplantada(id, v.animal['id'] as int, apagarIa: apagar);
      if (context.mounted) avisar(context, erro ?? 'Brinco ${v.animal['brinco']} passou para Não implantada.');
    }
    if (op == 'descarte' && context.mounted) {
      if (await confirmar(context, 'Descartar brinco ${v.animal['brinco']}?',
          'A vaca sai das etapas do protocolo e fica marcada para descarte na ficha.', ok: 'Descartar')) {
        await descartarDoProtocolo(id, v.animal['id'] as int);
      }
    }
  }

  /// Toque numa não implantada (ou descartada): passar para Implantada ou abrir a ficha.
  Future<void> _naoImplantada(BuildContext context, Reg animal, bool descartada) async {
    final op = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              title: Text('Brinco ${animal['brinco']} · ${descartada ? 'Descarte' : 'Não implantada'}',
                  style: const TextStyle(fontWeight: FontWeight.w700))),
          if (Db.podeGravar('protocolos'))
            ListTile(
              leading: const Icon(Icons.swap_horiz, color: Color(0xFF1F6FB2)),
              title: const Text('Passar para Implantada'),
              subtitle: Text(descartada
                  ? 'Volta para as etapas do protocolo e sai do descarte'
                  : 'Entra nas etapas do protocolo e na taxa de prenhez'),
              onTap: () => Navigator.pop(c, 'sim'),
            ),
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: const Text('Abrir a ficha da vaca'),
            onTap: () => Navigator.pop(c, 'ficha'),
          ),
        ]),
      ),
    );
    if (!context.mounted) return;
    if (op == 'ficha') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => FichaAnimalPage(animal['id'] as int)));
    } else if (op == 'sim') {
      await passarParaImplantada(id, animal['id'] as int);
      if (context.mounted) avisar(context, 'Brinco ${animal['brinco']} passou para Implantada.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AoMudar<Reg?>(
      carregar: () async => Db.registro('protocolos', id),
      builder: (context, p) {
        if (p == null) return Scaffold(appBar: AppBar(), body: const Vazio('Protocolo excluído.'));
        final r = resultadoProtocolo(p);
        return Scaffold(
          appBar: AppBar(
            title: Text(txt(p['nome'])),
            actions: [
              IconButton(
                tooltip: 'Relatório (PDF, WhatsApp e Excel)',
                icon: const Icon(Icons.share),
                onPressed: () => _relatorio(context, p),
              ),
              IconButton(
                tooltip: 'Editar protocolo',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () =>
                    Navigator.push(context, MaterialPageRoute(builder: (_) => ProtocoloFormPage(protocolo: p))),
              ),
            ],
          ),
          body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                _Numero('Vacas no D0', '${r.vacasNoD0}'),
                _Numero('Implantadas', '${r.implantadas.length}'),
                _Numero('Não implantadas', '${r.naoImplantadasTotal}', cor: Colors.blueGrey),
                _Numero('Descarte', '${r.descarteTotal}', cor: Colors.brown),
                _Numero('Prenhes', '${r.prenhes}', cor: Colors.green),
                _Numero('Vazias', '${r.vazias}', cor: Cores.alerta),
                if (r.perdas > 0) _Numero('Perdas', '${r.perdas}', cor: Colors.deepOrange),
                _Numero('Aguardando DG', '${r.aguardando}', cor: Colors.orange),
                _Numero('Taxa de prenhez', _pct(r.taxaPrenhez), cor: Cores.oliva),
                if (r.perdas > 0) _Numero('Perda embrionária', _pct(r.taxaPerda), cor: Colors.deepOrange),
              ]),
            ),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  [
                    for (final e in etapasDe(p))
                      'D${e['dia']} ${br(Db.dataEtapa(p['inicio'], e['dia']))}'
                          '${txt(e['hora']).isEmpty ? '' : ' às ${e['hora']}'}: ${e['nome']}',
                    'DG (${nomeTipoDg(r.dgDias)}): ${br(r.dgPrevisto)}',
                    'Confirmação da prenhez: ${br(r.confirmacaoPrevista)}',
                    'Partos previstos a partir de ${br(r.partoPrevisto)}',
                    if (txt(p['veterinario']).isNotEmpty) 'Veterinário: ${p['veterinario']}',
                  ].join('\n'),
                  style: const TextStyle(height: 1.5),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrcamentoIatfPage(id))),
                  icon: const Icon(Icons.request_quote_outlined),
                  label: const Text('Orçamento'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DespesasIatfPage(id))),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text('Despesas · ${moeda(custosDoProtocolo(p).total)}'),
                ),
                if (Db.podeGravar('semens') && dosesPendentesDoLote(p).isNotEmpty)
                  FilledButton.tonalIcon(
                    onPressed: () => _baixarDoses(context, id, dosesPendentesDoLote(p).length),
                    icon: const Icon(Icons.science_outlined),
                    label: Text('Baixar doses do sêmen (${dosesPendentesDoLote(p).length})'),
                  ),
              ]),
            ),
            if (etapasDe(p).any((e) => produtosDaEtapa(e).isNotEmpty)) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text('Hormônios', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              for (final e in etapasDe(p))
                if (produtosDaEtapa(e).isNotEmpty)
                  ListTile(
                    dense: true,
                    title: Text('D${e['dia']}: ${_produtosTexto(e, 1)} por vaca'),
                    subtitle: Text('${moeda(custoEtapaPorVaca(e))}/vaca'),
                    trailing: baixasFeitas(p).contains((e['dia'] as num).toInt())
                        ? const Chip(label: Text('Baixado'))
                        : TextButton(onPressed: () => _baixa(context, p, e), child: const Text('Dar baixa')),
                  ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Custo dos hormônios: ${moeda(custoHormonal(p).$1)}/vaca · '
                    '${moeda(custoHormonal(p).$2)} no lote'),
              ),
            ],
            if (resultadoRepasse(p) case (final pr, final vz, final ag) when pr + vz + ag > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  'Repasse: $pr prenhes, $vz vazias${ag > 0 ? ', $ag aguardando DG' : ''}. '
                  'Final (IATF + repasse): ${r.prenhes + pr} de ${r.inseminadas} '
                  '(${_pct(r.inseminadas == 0 ? null : (r.prenhes + pr) / r.inseminadas)}).',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: () => _ressinc(context, p),
                  icon: const Icon(Icons.replay),
                  label: Text('Ressincronizar vazias (${vaziasParaRessinc(p).length})'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _repasse(context, p),
                  icon: const Icon(Icons.pets),
                  label: Text('Repasse com touro (${vaziasParaRepasse(p).length})'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => ConcepcaoPage(protocoloId: id))),
                  icon: const Icon(Icons.insights),
                  label: const Text('Concepção por fator'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => PlanilhasIatfPage(protocoloId: id))),
                  icon: const Icon(Icons.table_view_outlined),
                  label: const Text('Planilhas (Excel/Calc)'),
                ),
              ]),
            ),
            if (Db.podeGravar('animais'))
              Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: SemBrincoNoLote(lote: p)),
            const Divider(height: 24),
            _ListasDoLote(
              r: r,
              aoTocarImplantada: (v) => _vaca(context, p, v),
              aoTocarNaoImplantada: (animal, descartada) => _naoImplantada(context, animal, descartada),
            ),
          ]),
        );
      },
    );
  }
}

/// "Implante 1 un + Benzoato 2 ml" (quantidade × [vacas]).
String _produtosTexto(Map<String, Object?> etapa, int vacas) => [
      for (final x in produtosDaEtapa(etapa))
        '${txt(Db.registro('insumos', x['insumo_id'])?['nome'])} '
            '${num1(((x['qtd'] as num?) ?? 0) * vacas)} '
            '${_unidade(x['insumo_id'])}'
            .trim(),
    ].join(' + ');

String _unidade(Object? insumoId) {
  final i = Db.registro('insumos', insumoId);
  return i == null ? '' : unidadeInsumo(i);
}

String nomeTipoDg(int dias) =>
    tiposDg.entries.firstWhere((e) => e.value == dias, orElse: () => MapEntry('$dias dias', dias)).key;

Color corSituacaoIatf(SituacaoIatf s) => switch (s) {
      SituacaoIatf.prenhe => Colors.green,
      SituacaoIatf.vazia => Cores.alerta,
      SituacaoIatf.perda => Colors.deepOrange,
      SituacaoIatf.aguardando => Colors.orange,
      _ => Colors.grey,
    };

class _Numero extends StatelessWidget {
  const _Numero(this.titulo, this.valor, {this.cor});
  final String titulo, valor;
  final Color? cor;

  @override
  Widget build(BuildContext context) => Container(
        width: 120,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: (cor ?? Cores.tinta).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(valor, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: cor)),
          Text(titulo, style: const TextStyle(fontSize: 13, color: Colors.black54)),
        ]),
      );
}

/// Texto pronto para mandar pelo WhatsApp ou copiar.
class _TextoPage extends StatelessWidget {
  const _TextoPage(this.titulo, this.texto);
  final String titulo, texto;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(titulo)),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(texto, style: const TextStyle(fontSize: 15, height: 1.4)),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), minimumSize: const Size.fromHeight(56)),
            onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}'),
                mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.send),
            label: const Text('ENVIAR PELO WHATSAPP'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: texto));
              if (context.mounted) avisar(context, 'Texto copiado.');
            },
            icon: const Icon(Icons.copy),
            label: const Text('Copiar texto'),
          ),
        ]),
      );
}

// ---------------- Cadastro do protocolo ----------------

class ProtocoloFormPage extends StatefulWidget {
  const ProtocoloFormPage({super.key, this.protocolo});
  final Reg? protocolo;

  @override
  State<ProtocoloFormPage> createState() => _ProtocoloFormPageState();
}

/// Etapa em edição: dia (a partir do D0), o que fazer e o horário.
class _Etapa {
  _Etapa(int dia, String nome, this.hora, [List<Map<String, Object?>>? produtos])
      : dia = TextEditingController(text: '$dia'),
        nome = TextEditingController(text: nome),
        produtos = produtos ?? [];
  final TextEditingController dia, nome;
  String? hora;

  /// Hormônios do estoque: {insumo_id, qtd por vaca}.
  final List<Map<String, Object?>> produtos;
  int get d => int.tryParse(dia.text.trim()) ?? 0;
}

class _ProtocoloFormPageState extends State<ProtocoloFormPage> {
  late final p = widget.protocolo;
  late final nome = TextEditingController(text: txt(p?['nome']).isEmpty ? protocolosIatf.keys.first : txt(p!['nome']));
  late final veterinario = TextEditingController(text: txt(p?['veterinario']));
  late String inicio = (p?['inicio'] as String?) ?? hojeIso();
  late int dgDias = (p?['dg_dias'] as num?)?.toInt() ?? 30;
  late final List<_Etapa> etapas = p == null
      ? _doModelo(protocolosIatf.keys.first)
      : [
          for (final e in etapasDe(p!))
            _Etapa((e['dia'] as num?)?.toInt() ?? 0, txt(e['nome']), e['hora'] as String?, produtosDaEtapa(e)),
        ];
  late final List<Reg> vacas = [
    for (final id in (p?['femeas'] as List?) ?? const [])
      if (Db.registro('animais', id) case final a?) a,
  ]..sort((x, y) => Db.compararBrinco(x['brinco'], y['brinco']));
  VoidCallback? _cancelarLeitor;

  static List<_Etapa> _doModelo(String m) => [for (final (dia, n) in protocolosIatf[m]!) _Etapa(dia, n, null)];

  @override
  void initState() {
    super.initState();
    _cancelarLeitor = LeitorTeclado.instancia.assinar((c) {
      if (!(ModalRoute.of(context)?.isCurrent ?? false) || parecePeso(c)) return;
      _adicionar(c);
    });
    // Protocolo novo abre direto na relação total das vacas.
    if (p == null) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _escolher() : null);
  }

  @override
  void dispose() {
    _cancelarLeitor?.call();
    nome.dispose();
    veterinario.dispose();
    for (final e in etapas) {
      e.dia.dispose();
      e.nome.dispose();
    }
    super.dispose();
  }

  void _usarModelo(String m) => setState(() {
        nome.text = m;
        etapas
          ..clear()
          ..addAll(_doModelo(m));
      });

  Future<void> _hora(_Etapa e) async {
    final partes = (e.hora ?? '08:00').split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(partes[0]) ?? 8, minute: int.tryParse(partes.last) ?? 0),
    );
    if (t != null) {
      setState(() => e.hora = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    }
  }

  /// Escolhe os hormônios da etapa (do estoque de insumos) e a quantidade por vaca.
  Future<void> _produtos(_Etapa e) async {
    final lista = insumos();
    if (lista.isEmpty) {
      avisar(context, 'Cadastre os hormônios no Estoque de insumos (categoria Medicamento) para usar aqui.');
      return;
    }
    final itens = [for (final x in e.produtos) Map<String, Object?>.from(x)];
    final qtds = [for (final x in itens) TextEditingController(text: num1((x['qtd'] as num?) ?? 1))];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('Hormônios do D${e.d}'),
          content: SizedBox(
            width: 420,
            child: ListView(shrinkWrap: true, children: [
              for (var i = 0; i < itens.length; i++)
                Row(children: [
                  Expanded(
                    flex: 3,
                    child: escolhaId('Produto', itens[i]['insumo_id'] as int?, lista, (v) => set(() => itens[i]['insumo_id'] = v)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: campoTexto(qtds[i], 'Por vaca', numero: true)),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => set(() {
                      itens.removeAt(i);
                      qtds.removeAt(i);
                    }),
                  ),
                ]),
              TextButton.icon(
                onPressed: () => set(() {
                  itens.add({'insumo_id': null, 'qtd': 1});
                  qtds.add(TextEditingController(text: '1'));
                }),
                icon: const Icon(Icons.add),
                label: const Text('Adicionar produto'),
              ),
              Text('Preço vem do cadastro do insumo (${lista.where((i) => precoKgInsumo(i) != null).length} com preço).',
                  style: const TextStyle(color: Colors.black54)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('OK')),
          ],
        ),
      ),
    );
    if (ok == true) {
      setState(() => e.produtos
        ..clear()
        ..addAll([
          for (var i = 0; i < itens.length; i++)
            if (itens[i]['insumo_id'] != null && (lerNumero(qtds[i].text) ?? 0) > 0)
              {'insumo_id': itens[i]['insumo_id'], 'qtd': lerNumero(qtds[i].text)},
        ]));
    }
    for (final q in qtds) {
      q.dispose();
    }
  }

  Future<void> _adicionar(String codigo) async {
    final a = await Db.buscarPorCodigo(codigo, soDestaFazenda: true);
    if (!mounted) return;
    if (a == null || a['status'] != 'Ativo' || a['sexo'] != 'F') {
      avisar(context, a == null ? 'Brinco $codigo não cadastrado.' : 'Brinco ${a['brinco']} não é fêmea ativa.');
      return;
    }
    final aberto = await Db.reproducaoAberta(a['id'] as int);
    if (!mounted) return;
    if (aberto?['diagnostico'] == 'Prenhe') {
      avisar(context, 'Brinco ${a['brinco']} está PRENHE. Não entra no protocolo.');
      return;
    }
    if (vacas.any((v) => v['id'] == a['id'])) {
      avisar(context, 'Brinco ${a['brinco']} já está no protocolo.');
      return;
    }
    if (_outroProtocolo(a['id'] as int) case final outro?) {
      avisar(context, 'Brinco ${a['brinco']} já está no protocolo ${outro['nome']}, em andamento. Não entra neste.');
      return;
    }
    setState(() => vacas
      ..add(a)
      ..sort((x, y) => Db.compararBrinco(x['brinco'], y['brinco'])));
  }

  /// Outro protocolo em andamento (IA ainda não passou) com esta vaca.
  Reg? _outroProtocolo(int vaca) {
    final hoje = hojeIso();
    for (final q in Db.registros('protocolos')) {
      if (q['id'] == p?['id']) continue;
      final descartes = {for (final d in (q['descartes'] as List?) ?? const []) '$d'};
      if (!((q['femeas'] as List?) ?? const []).any((f) => '$f' == '$vaca') || descartes.contains('$vaca')) continue;
      final ia = dataIaProtocolo(q);
      if (ia != null && ia.compareTo(hoje) >= 0) return q;
    }
    return null;
  }

  Future<void> _digitar() async {
    final c = await pedirNumero(context, titulo: 'Número do brinco');
    if (c != null && c.trim().isNotEmpty) _adicionar(c.trim());
  }

  Future<void> _escolher() async {
    final r = await Navigator.push<List<Reg>>(
        context,
        MaterialPageRoute(
            builder: (_) => EscolherVacasPage(
                  iniciais: [for (final v in vacas) v['id'] as int],
                  emOutroProtocolo: (id) {
                    final q = _outroProtocolo(id);
                    return q == null ? null : (txt(q['nome']).isEmpty ? 'IATF' : txt(q['nome']));
                  },
                )));
    if (r == null) return;
    final prenhes = <String>[];
    final emOutro = <String>[];
    final ok = <Reg>[];
    final ja = {for (final v in vacas) v['id']};
    // Vacas que já estavam e não aparecem no seletor (vendidas, mortas):
    // ficam, senão o histórico e a taxa de prenhez do protocolo se perdem.
    final escolhidos = {for (final a in r) a['id']};
    ok.addAll(vacas.where((v) => !escolhidos.contains(v['id']) && v['status'] != 'Ativo'));
    for (final a in r.where((a) => a['sexo'] == 'F')) {
      // A prenhe que já estava no protocolo é o resultado dele: continua.
      if (ja.contains(a['id'])) {
        ok.add(a);
      } else if (_outroProtocolo(a['id'] as int) != null) {
        emOutro.add('${a['brinco']}');
      } else if ((await Db.reproducaoAberta(a['id'] as int))?['diagnostico'] == 'Prenhe') {
        prenhes.add('${a['brinco']}');
      } else {
        ok.add(a);
      }
    }
    if (!mounted) return;
    setState(() => vacas
      ..clear()
      ..addAll(ok));
    if (prenhes.isNotEmpty || emOutro.isNotEmpty) {
      avisar(context, [
        if (prenhes.isNotEmpty) 'Ficaram de fora por estarem prenhes: ${prenhes.join(', ')}.',
        if (emOutro.isNotEmpty) 'Ficaram de fora por estarem em outro protocolo em andamento: ${emOutro.join(', ')}.',
      ].join(' '));
    }
  }

  Future<void> _salvar() async {
    if (vacas.isEmpty) {
      avisar(context, 'Leia ou escolha as vacas.');
      return;
    }
    final lista = [for (final e in etapas) if (e.nome.text.trim().isNotEmpty) e]..sort((a, b) => a.d.compareTo(b.d));
    if (lista.isEmpty) {
      avisar(context, 'Informe as etapas do protocolo.');
      return;
    }
    // Dia vazio viraria D0 e mudaria a data da IA, do DG e do parto.
    if (lista.any((e) => int.tryParse(e.dia.text.trim()) == null || e.d < 0)) {
      avisar(context, 'Informe o dia de cada etapa (0, 8, 10...).');
      return;
    }
    if (lista.map((e) => e.d).toSet().length != lista.length) {
      avisar(context, 'Duas etapas no mesmo dia. Junte os produtos numa etapa só.');
      return;
    }
    // Etapa que já teve baixa e mudou de dia continua marcada (não baixa de novo).
    final baixasAntigas = p == null ? <int>{} : baixasFeitas(p!);
    final baixas = <int>[
      for (final e in lista)
        if (etapasDe(p ?? const {}).any((v) => baixasAntigas.contains(_diaEtapa(v)) && txt(v['nome']) == e.nome.text.trim())) e.d,
    ];
    await Db.salvarProtocolo(
      id: p?['id'] as int?,
      nome: nome.text.trim().isEmpty ? 'IATF' : nome.text.trim(),
      inicio: inicio,
      etapas: [
        for (final e in lista)
          {
            'dia': e.d,
            'nome': e.nome.text.trim(),
            if (e.hora != null) 'hora': e.hora,
            if (e.produtos.isNotEmpty) 'produtos': e.produtos,
          },
      ],
      femeas: [for (final v in vacas) v['id'] as int],
      extras: {'dg_dias': dgDias, 'veterinario': nulo(veterinario.text), if (p != null) 'baixas': baixas},
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _excluir() async {
    if (await confirmar(context, 'Excluir protocolo?', 'As inseminações já lançadas continuam.', ok: 'Excluir')) {
      await Db.excluir('protocolos', p!['id'] as int);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(
        title: Text(p == null ? 'Novo protocolo' : 'Editar protocolo'),
        actions: [
          if (p != null) IconButton(tooltip: 'Excluir', icon: const Icon(Icons.delete_outline), onPressed: _excluir),
        ],
      ),
      bottomNavigationBar: BotaoSalvar(onPressed: _salvar),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, children: [
          const Padding(padding: EdgeInsets.only(top: 8), child: Text('Modelo:')),
          for (final m in protocolosIatf.keys) ActionChip(label: Text(m), onPressed: () => _usarModelo(m)),
        ]),
        gap,
        campoTexto(nome, 'Nome do protocolo'),
        gap,
        DateField(label: 'D0 (início)', value: inicio, obrigatorio: true, onChanged: (v) => setState(() => inicio = v!)),
        gap,
        Text('Etapas (a última é a inseminação)', style: Theme.of(context).textTheme.titleSmall),
        for (final e in etapas)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              SizedBox(
                width: 64,
                child: TextField(
                  controller: e.dia,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Dia', prefixText: 'D'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: campoTexto(e.nome, 'Manejo e produtos')),
              TextButton(
                onPressed: () => _hora(e),
                child: Text(e.hora ?? 'Hora'),
              ),
              IconButton(
                tooltip: 'Hormônios do estoque',
                icon: Badge(
                  isLabelVisible: e.produtos.isNotEmpty,
                  label: Text('${e.produtos.length}'),
                  child: const Icon(Icons.science_outlined),
                ),
                onPressed: () => _produtos(e),
              ),
              IconButton(
                tooltip: 'Tirar etapa',
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => setState(() => etapas.remove(e)),
              ),
            ]),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => etapas.add(_Etapa(etapas.isEmpty ? 0 : etapas.last.d + 1, '', null))),
            icon: const Icon(Icons.add),
            label: const Text('Adicionar etapa'),
          ),
        ),
        for (final e in [...etapas]..sort((a, b) => a.d.compareTo(b.d)))
          Text('D${e.d}: ${br(Db.dataEtapa(inicio, e.d))}${e.hora == null ? '' : ' às ${e.hora}'}',
              style: const TextStyle(color: Colors.black54)),
        gap,
        Text('Diagnóstico de gestação', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 6),
        SegmentedButton<int>(
          segments: [
            for (final t in tiposDg.entries) ButtonSegment(value: t.value, label: Text('${t.key} (${t.value} dias)')),
          ],
          selected: {dgDias},
          onSelectionChanged: (s) => setState(() => dgDias = s.first),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text('A confirmação da prenhez entra na fila do dia aos $diasConfirmacao dias da IA.'),
        ),
        gap,
        campoTexto(veterinario, 'Veterinário / técnico'),
        const Divider(height: 32),
        Text('${vacas.length} ${vacas.length == 1 ? 'vaca' : 'vacas'} · encoste o bastão no brinco para incluir',
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final v in vacas)
            InputChip(label: Text(txt(v['brinco'])), onDeleted: () => setState(() => vacas.remove(v))),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(onPressed: _digitar, icon: const Icon(Icons.dialpad), label: const Text('Digitar brinco')),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(onPressed: _escolher, icon: const Icon(Icons.checklist), label: const Text('Escolher')),
          ),
        ]),
      ]),
    ));
  }
}

int? _diaEtapa(Map<String, Object?> e) => e['dia'] is num ? (e['dia'] as num).toInt() : int.tryParse('${e['dia']}');


/// Relações "Implantadas" e "Não implantadas" do lote: lado a lado na tela
/// larga (computador) e uma embaixo da outra no celular. Descartadas antes da
/// IA entram nas não implantadas.
class _ListasDoLote extends StatelessWidget {
  const _ListasDoLote({required this.r, required this.aoTocarImplantada, required this.aoTocarNaoImplantada});
  final ResultadoIatf r;
  final void Function(VacaIatf) aoTocarImplantada;
  final void Function(Reg animal, bool descartada) aoTocarNaoImplantada;

  String _nome(Reg a) => 'Brinco ${a['brinco']}${txt(a['nome']).isEmpty ? '' : ' – ${a['nome']}'}';

  Widget _titulo(String texto, String sub, Color cor) => Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: cor.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(texto, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: cor)),
          Text(sub, style: const TextStyle(color: Colors.black54)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final implantadas = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo('Implantadas (${r.implantadas.length})', 'Na IATF: ${r.prenhes} ${r.prenhes == 1 ? 'prenhe' : 'prenhes'}, ${r.vazias} ${r.vazias == 1 ? 'vazia' : 'vazias'}, '
          '${r.aguardando} aguardando DG. Toque para trocar.', Cores.olivaEscuro),
      for (final v in r.implantadas)
        ListTile(
          leading: CircleAvatar(
            backgroundColor: corSituacaoIatf(v.situacao),
            foregroundColor: Colors.white,
            child: Text(rotuloSituacao[v.situacao]!.length <= 2 ? rotuloSituacao[v.situacao]! : '•',
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          title: Text(_nome(v.animal)),
          subtitle: Text([
            rotuloSituacao[v.situacao]! + (v.confirmada ? ' (confirmada)' : ''),
            if (txt(v.servico?['touro']).isNotEmpty) txt(v.servico!['touro']),
            if (txt(v.servico?['categoria_ia']).isNotEmpty) txt(v.servico!['categoria_ia']),
            if (v.servico?['ecc'] is num) 'ECC ${num1(v.servico!['ecc'] as num)}',
            if (txt(v.servico?['inseminador']).isNotEmpty) txt(v.servico!['inseminador']),
          ].join(' · ')),
          trailing: const Icon(Icons.chevron_right, color: Color(0xFF1F6FB2)),
          onTap: () => aoTocarImplantada(v),
        ),
    ]);
    final itens = <(Object?, Widget)>[
      for (final v in r.naoImplantadas)
        (
          v.animal['brinco'],
          ListTile(
            leading: CircleAvatar(
              backgroundColor: v.prenhe ? Colors.green.shade200 : Colors.grey.shade400,
              foregroundColor: Colors.black87,
              child: Text(v.prenhe ? 'P' : 'V', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            title: Text(_nome(v.animal)),
            subtitle: Text([
              v.rotulo,
              if (v.partoPrevisto != null) 'parto ${br(v.partoPrevisto)}',
              if (txt(v.animal['categoria']).isNotEmpty) txt(v.animal['categoria']),
              if (v.animal['descarte'] == true) 'descarte',
            ].join(' · ')),
            trailing: const Icon(Icons.chevron_right, color: Color(0xFF1F6FB2)),
            onTap: () => aoTocarNaoImplantada(v.animal, false),
          ),
        ),
      for (final v in r.descartadasDoLote)
        (
          v.animal['brinco'],
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.brown.shade300,
              foregroundColor: Colors.white,
              child: const Icon(Icons.block, size: 20),
            ),
            title: Text(_nome(v.animal)),
            subtitle: Text([
              'Descarte',
              if (txt(v.animal['descarte_motivo']).isNotEmpty) txt(v.animal['descarte_motivo']),
              if (txt(v.animal['categoria']).isNotEmpty) txt(v.animal['categoria']),
            ].join(' · ')),
            trailing: const Icon(Icons.chevron_right, color: Color(0xFF1F6FB2)),
            onTap: () => aoTocarNaoImplantada(v.animal, true),
          ),
        ),
    ]..sort((a, b) => Db.compararBrinco(a.$1, b.$1));
    final naoImplantadas = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _titulo(
          'Não implantadas (${r.naoImplantadasTotal})',
          '${r.prenhesNoD0} ${r.prenhesNoD0 == 1 ? 'prenhe' : 'prenhes'} e ${r.vaziasNoD0} '
              '${r.vaziasNoD0 == 1 ? 'vazia' : 'vazias'} no D0, ${r.descartadas} de descarte. '
              'Fora da taxa de prenhez. Toque para trocar.',
          Colors.blueGrey.shade700),
      if (itens.isEmpty)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Nenhuma. Toque numa implantada para passar para cá.', style: TextStyle(color: Colors.black54)),
        ),
      for (final i in itens) i.$2,
    ]);
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth >= 700
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: implantadas),
              const VerticalDivider(width: 1),
              Expanded(child: naoImplantadas),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [implantadas, naoImplantadas]),
    );
  }
}
