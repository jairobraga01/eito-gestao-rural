import 'package:material_ui/material_ui.dart';

import '../dados/db.dart' show Db, RegistroDuplicado;
import '../dados/importar_iatf.dart';
import '../dados/planos.dart' show bloqueioDeAnimais;
import '../dados/manejo.dart' show protocolosIatf;
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/planilha.dart';
import '../util/planilha_escrita.dart' show FormatoPlanilha;
import '../util/util.dart';
import 'planilhas_iatf.dart';

/// Importa a planilha da estação de monta: D0, retirada, IATF, DG1, DG2 e descarte.
class ImportarIatfPage extends StatefulWidget {
  const ImportarIatfPage({super.key});

  @override
  State<ImportarIatfPage> createState() => _ImportarIatfPageState();
}

class _ImportarIatfPageState extends State<ImportarIatfPage> {
  String protocolo = protocolosIatf.keys.first;
  int dgDias = 30;
  bool semNumeroNoLote = true;
  String? texto;
  ConferenciaIatf? c;
  bool gravando = false;

  /// Filtro da lista de conferência: todas, com erro, com aviso, vão lançar, já no Eito.
  String filtro = 'Todas';

  @override
  void initState() {
    super.initState();
    // O "Desfazer" da última importação vale também depois de fechar o app.
    carregarUltimaImportacao().then((u) {
      if (u != null && mounted) setState(() {});
    });
  }

  void _conferir() {
    final t = texto;
    if (t != null) setState(() => c = conferirIatf(t, protocolo: protocolo, dgDias: dgDias, semNumeroNoLote: semNumeroNoLote));
  }

  Future<void> _escolher() async {
    final String? t;
    try {
      t = await escolherArquivoTexto(aceitar: aceitarPlanilha);
    } on FormatException catch (e) {
      if (mounted) avisar(context, e.message);
      return;
    }
    if (t == null || !mounted) return;
    texto = t;
    filtro = 'Todas';
    _conferir();
  }

  Future<void> _gravar() async {
    final x = c;
    if (x == null || x.boas.isEmpty) return;
    // Vacas novas contam no limite do plano, como no cadastro.
    final trava = x.novos == 0 ? null : bloqueioDeAnimais(hojeIso(), novos: x.novos);
    if (trava != null) return avisar(context, trava);
    if (!await confirmar(context, 'Lançar ${x.boas.length} animal(is)?',
        semNumeroNoLote
            ? 'As linhas com erro ou que já estão no Eito ficam de fora.'
            : 'As linhas com erro, sem número ou que já estão no Eito ficam de fora.', ok: 'Lançar')) {
      return;
    }
    setState(() => gravando = true);
    final int n;
    try {
      n = await gravarIatf(x);
    } on RegistroDuplicado catch (e) {
      // Brinco gravado em outro aparelho depois da conferência.
      if (mounted) {
        setState(() => gravando = false);
        avisar(context, '${e.mensagem} Confira a planilha de novo.');
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      gravando = false;
      c = null;
      texto = null;
    });
    avisar(context, '$n animal(is) lançado(s). Veja o lote em Protocolos de IATF.');
  }

  Future<void> _desfazer() async {
    final u = ultimaImportacaoIatf;
    if (u == null) return;
    if (!await confirmar(context, 'Desfazer a última importação?',
        'Apaga as vacas novas, as inseminações, os diagnósticos, o ECC e os lotes que a planilha lançou, devolve as '
        'doses de sêmen e volta o que ela completou. O que foi mudado à mão nesses registros depois da importação '
        'também volta.', ok: 'Desfazer')) {
      return;
    }
    setState(() => gravando = true);
    final n = await desfazerUltimaImportacao();
    if (!mounted) return;
    setState(() => gravando = false);
    avisar(context, n == 0 ? 'Não havia nada para desfazer.' : 'Importação desfeita ($n registro(s) voltaram).');
    _conferir();
  }

  Future<void> _juntar() async {
    final n = duplicadasDaImportacao().length;
    if (!await confirmar(context, 'Juntar $n vaca(s) duplicada(s)?',
        'Os serviços, o lote de IATF e o descarte passam para a vaca original. A cópia é apagada.', ok: 'Juntar')) {
      return;
    }
    setState(() => gravando = true);
    final feitas = await juntarDuplicadas();
    if (!mounted) return;
    setState(() => gravando = false);
    avisar(context, '$feitas vaca(s) juntada(s).');
    _conferir();
  }

  bool _passa(LinhaIatf l) => switch (filtro) {
        'Com erro' => l.erros.isNotEmpty,
        'Com aviso' => l.erros.isEmpty && l.avisos.isNotEmpty,
        'Vão lançar' => l.ok,
        'Já no Eito' => l.erros.isEmpty && l.acoes.isEmpty,
        _ => true,
      };

  Widget _linha(String rotulo, int n, IconData icone, [Color? cor]) => n == 0
      ? const SizedBox.shrink()
      : ListTile(dense: true, leading: Icon(icone, color: cor ?? Cores.oliva), title: Text('$n $rotulo'));

  @override
  Widget build(BuildContext context) {
    final x = c;
    return Scaffold(
      appBar: AppBar(title: const Text('Importar planilha da IATF')),
      bottomNavigationBar: x != null && x.boas.isNotEmpty
          ? BotaoSalvar(texto: gravando ? 'Lançando…' : 'Lançar ${x.boas.length}', onPressed: gravando ? null : _gravar)
          : null,
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Traga a planilha do manejo da estação de monta. Cada linha é uma vaca, com as fases: '
            'D0 (implante), retirada, IATF, 1º e 2º diagnóstico e descarte. Pode importar a mesma planilha '
            'de novo depois de cada manejo: o que já está no Eito não se repete.'),
        if (ultimaImportacaoIatf case final u? when u.propriedade == Db.pid && x == null) ...[
          gap,
          Card(
            color: const Color(0xFFE8F1FB),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.undo, color: Color(0xFF1F4E79)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        'Última importação: ${u.animais} animal(is) às ${u.quando.hour.toString().padLeft(2, '0')}:'
                        '${u.quando.minute.toString().padLeft(2, '0')}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  ),
                ]),
                const SizedBox(height: 4),
                const Text('Importou a planilha errada ou com erro? Desfaça e importe de novo.'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                    key: const Key('desfazer-importacao'),
                    onPressed: gravando ? null : _desfazer,
                    icon: const Icon(Icons.undo),
                    label: const Text('DESFAZER A IMPORTAÇÃO')),
              ]),
            ),
          ),
        ],
        if (duplicadasDaImportacao() case final dup when dup.isNotEmpty) ...[
          gap,
          Card(
            color: const Color(0xFFFFF4E5),
            child: ListTile(
              leading: const Icon(Icons.merge_type, color: Cores.alerta),
              title: Text('${dup.length} vaca(s) cadastrada(s) em dobro'),
              subtitle: const Text('Uma importação anterior não reconheceu o brinco sem o zero (1 × 01). '
                  'Juntar passa os lançamentos para a vaca original e apaga a cópia.'),
              trailing: FilledButton(onPressed: gravando ? null : _juntar, child: const Text('Juntar')),
            ),
          ),
        ],
        gap,
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: protocolo,
          decoration: const InputDecoration(labelText: 'Protocolo (quando a planilha não disser)'),
          items: [for (final k in protocolosIatf.keys) DropdownMenuItem(value: k, child: Text(k))],
          onChanged: (v) {
            protocolo = v ?? protocolo;
            _conferir();
          },
        ),
        gap,
        DropdownButtonFormField<int>(
          isExpanded: true,
          initialValue: dgDias,
          decoration: const InputDecoration(labelText: 'Diagnóstico após a IA'),
          items: const [
            DropdownMenuItem(value: 30, child: Text('30 dias (ultrassom)')),
            DropdownMenuItem(value: 50, child: Text('50 dias (palpação)')),
          ],
          onChanged: (v) {
            dgDias = v ?? dgDias;
            _conferir();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Vacas sem número (SN) entram no lote'),
          subtitle: const Text('Com número provisório SN-01, SN-02… Dê o brinco depois, no lote: a IATF e a ficha '
              'passam para o número novo.'),
          value: semNumeroNoLote,
          onChanged: (v) {
            semNumeroNoLote = v;
            _conferir();
          },
        ),
        FilledButton.icon(
            onPressed: gravando ? null : _escolher, icon: const Icon(Icons.upload_file), label: const Text('Escolher planilha')),
        gap,
        const Text('Ainda não tem a planilha? Baixe o modelo em branco:', style: TextStyle(color: Colors.black54)),
        const SizedBox(height: 6),
        BotoesFormato(aoTocar: (FormatoPlanilha f) => baixarModelo(modeloInseminacaoBase, f)),
        if (x != null) ...[
          gap,
          if (x.erroGeral != null)
            Text(x.erroGeral!, style: const TextStyle(color: Cores.alerta, fontSize: 16))
          else ...[
            Text('${x.boas.length} prontas · ${x.jaNoEito.length} já no Eito · '
                '${x.linhas.where((l) => l.erros.isNotEmpty).length} com erro · ${x.semNumero.length} sem número',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            _linha('fêmea(s) nova(s) para cadastrar', x.novos, Icons.add_circle_outline),
            _linha('implantada(s): no lote de IATF', x.noProtocolo, Icons.event_note),
            _linha('não implantada(s): nos relatórios do lote', x.naoImplantadas, Icons.do_not_disturb_on_outlined),
            _linha('já prenhe(s) no D0', x.prenhesAntes, Icons.pregnant_woman),
            _linha('inseminação(ões)', x.inseminacoes, Icons.science_outlined),
            _linha('diagnóstico(s)', x.diagnosticos, Icons.fact_check_outlined),
            _linha('para descarte', x.descartes, Icons.block, Cores.alerta),
            if (x.ignoradas.isNotEmpty)
              Text('Colunas ignoradas: ${x.ignoradas.join(', ')}', style: const TextStyle(color: Colors.black54)),
            if (x.linhas.where((l) => l.erros.isEmpty && l.avisos.isNotEmpty).length case final n when n > 0)
              Card(
                color: const Color(0xFFFFF4E5),
                child: ListTile(
                  leading: const Icon(Icons.warning_amber_rounded, color: Color(0xFFB45F06)),
                  title: Text('$n linha(s) com aviso: confira antes de lançar'),
                  subtitle: const Text('A planilha diz uma coisa e o Eito outra (DG, touro, categoria, prenhez...). '
                      'Toque em "Com aviso" para ver só elas.'),
                ),
              ),
            gap,
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (nome, n) in [
                ('Todas', x.linhas.length),
                ('Com erro', x.linhas.where((l) => l.erros.isNotEmpty).length),
                ('Com aviso', x.linhas.where((l) => l.erros.isEmpty && l.avisos.isNotEmpty).length),
                ('Vão lançar', x.boas.length),
                ('Já no Eito', x.jaNoEito.length),
              ])
                ChoiceChip(
                  label: Text('$nome ($n)'),
                  selected: filtro == nome,
                  onSelected: (_) => setState(() => filtro = nome),
                ),
            ]),
            for (final l in x.linhas.where(_passa))
              ListTile(
                dense: true,
                leading: Icon(
                    l.erros.isNotEmpty ? Icons.error_outline : (l.ok ? Icons.check_circle_outline : Icons.copy),
                    color: l.erros.isNotEmpty ? Cores.alerta : (l.ok ? Cores.oliva : Colors.grey)),
                title: Text('Brinco ${l.brinco} · linha ${l.numero}'),
                subtitle: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: l.erros.isNotEmpty
                          ? l.erros.join('; ')
                          : (l.acoes.isEmpty ? 'Já está no Eito' : l.acoes.join(' · '))),
                  for (final a in l.avisos)
                    TextSpan(
                        text: '\n⚠ $a', style: const TextStyle(color: Color(0xFFB45F06), fontWeight: FontWeight.w600)),
                ])),
              ),
            if (x.semNumero.isNotEmpty) ...[
              gap,
              const Text('Sem número (lance à mão quando tiver o brinco):', style: TextStyle(fontWeight: FontWeight.w700)),
              for (final s in x.semNumero) Text('• $s'),
            ],
          ],
        ],
      ]),
    );
  }
}
