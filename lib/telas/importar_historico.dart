import 'package:material_ui/material_ui.dart';

import '../dados/importar_historico.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../tema.dart';
import '../util/planilha.dart';
import '../util/util.dart';
import 'financeiro.dart' show entregarArquivo;

/// Importa pesagens, vacinas e reprodução de planilha (de outro aplicativo ou própria).
class ImportarHistoricoPage extends StatefulWidget {
  const ImportarHistoricoPage({super.key});

  @override
  State<ImportarHistoricoPage> createState() => _ImportarHistoricoPageState();
}

class _ImportarHistoricoPageState extends State<ImportarHistoricoPage> {
  TipoHistorico tipo = TipoHistorico.pesagens;
  ConferenciaHistorico? c;
  bool gravando = false;

  Future<void> _escolher() async {
    final String? texto;
    try {
      texto = await escolherArquivoTexto(aceitar: aceitarPlanilha);
    } on FormatException catch (e) {
      if (mounted) avisar(context, e.message);
      return;
    }
    if (texto == null || !mounted) return;
    final t = texto;
    setState(() => c = conferirHistorico(tipo, t));
  }

  Future<void> _gravar() async {
    final x = c;
    if (x == null || x.boas.isEmpty) return;
    if (!await confirmar(context, 'Gravar ${x.boas.length} lançamento(s)?', 'As linhas com erro ou repetidas ficam de fora.', ok: 'Gravar')) {
      return;
    }
    setState(() => gravando = true);
    final n = await gravarHistorico(x);
    if (!mounted) return;
    setState(() {
      gravando = false;
      c = null;
    });
    avisar(context, '$n lançamento(s) importado(s).');
  }

  @override
  Widget build(BuildContext context) {
    final x = c;
    return Scaffold(
      appBar: AppBar(title: const Text('Importar histórico')),
      bottomNavigationBar: x != null && x.boas.isNotEmpty
          ? BotaoSalvar(texto: gravando ? 'Gravando…' : 'Gravar ${x.boas.length}', onPressed: gravando ? null : _gravar)
          : null,
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Traga o histórico do aplicativo antigo ou da planilha. Os animais precisam estar cadastrados '
            '(importe os animais antes). Cada linha é ligada pelo brinco, brinco eletrônico ou número oficial, '
            'e o que já existe no Eito não é repetido.'),
        gap,
        DropdownButtonFormField<TipoHistorico>(
          isExpanded: true,
          initialValue: tipo,
          decoration: const InputDecoration(labelText: 'O que importar'),
          items: [for (final e in nomesHistorico.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => setState(() {
            tipo = v ?? tipo;
            c = null;
          }),
        ),
        gap,
        Text('Colunas: ${colunasHistorico[tipo]!.keys.join(', ')} (data em dd/mm/aaaa).',
            style: const TextStyle(color: Colors.black54)),
        gap,
        Wrap(spacing: 12, runSpacing: 8, children: [
          FilledButton.icon(onPressed: gravando ? null : _escolher, icon: const Icon(Icons.upload_file), label: const Text('Escolher planilha')),
          OutlinedButton.icon(
            onPressed: () => entregarArquivo(context, 'modelo_${tipo.name}_eito.csv', modelosHistorico[tipo]!),
            icon: const Icon(Icons.download),
            label: const Text('Baixar modelo'),
          ),
        ]),
        if (x != null) ...[
          gap,
          if (x.erroGeral != null)
            Text(x.erroGeral!, style: const TextStyle(color: Cores.alerta, fontSize: 16))
          else ...[
            Text('${x.boas.length} prontas · ${x.linhas.where((l) => l.repetida).length} já existentes · '
                '${x.linhas.where((l) => l.erros.isNotEmpty).length} com erro',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            if (x.ignoradas.isNotEmpty) Text('Colunas ignoradas: ${x.ignoradas.join(', ')}', style: const TextStyle(color: Colors.black54)),
            for (final l in x.linhas.where((l) => !l.ok).take(100))
              ListTile(
                dense: true,
                leading: Icon(l.repetida ? Icons.copy : Icons.error_outline, color: l.repetida ? Colors.grey : Cores.alerta),
                title: Text('Linha ${l.numero} · ${l.brinco}'),
                subtitle: Text(l.repetida ? 'Já está no Eito' : l.erros.join('; ')),
              ),
          ],
        ],
      ]),
    );
  }
}
