import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dados/db.dart';
import '../dispositivos/arquivo_stub.dart' if (dart.library.js_interop) '../dispositivos/arquivo_web.dart';
import '../util/util.dart';
import 'base.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool ocupado = false;

  /// Fotos lidas da nuvem para entrar no backup (null = ainda lendo ou sem sinal).
  int? fotos;
  bool lendoFotos = true;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance()
        .then((p) => lembreteSemanal.value = p.getBool(_chaveSemanal) ?? false)
        .catchError((Object _) => false);
    Db.carregarFotos().then((n) {
      if (mounted) {
        setState(() {
          fotos = n;
          lendoFotos = false;
        });
      }
    });
  }

  /// Copia sem esperar nada antes: o navegador do iPhone só deixa copiar
  /// logo após o toque no botão.
  void exportar() {
    final json = Db.exportarJson();
    marcarBackupFeito();
    Clipboard.setData(ClipboardData(text: json)).then((_) {
      if (!mounted) return;
      avisar(context,
          'Backup copiado (${(json.length / 1024).toStringAsFixed(1)} KB). Cole no WhatsApp, e-mail ou bloco de notas para guardar.');
    }).catchError((Object _) {
      if (mounted) _mostrarTexto(json);
    });
  }

  /// Manda o arquivo do backup para o Google Drive (pelo "Compartilhar" do
  /// celular). Sem o Compartilhar, baixa o arquivo para a pessoa subir no Drive.
  Future<void> paraODrive() async {
    final json = Db.exportarJson();
    final nome = 'eito-backup-${hojeIso()}.json';
    if (await compartilharArquivo(nome, json)) {
      marcarBackupFeito();
      if (mounted) avisar(context, 'Escolha "Drive" (Google Drive) na lista para guardar o arquivo.');
      return;
    }
    if (baixarArquivo(nome, json, tipo: 'application/json')) {
      marcarBackupFeito();
      if (mounted) avisar(context, 'Arquivo $nome baixado. Abra o Google Drive e toque em + › Enviar para guardar.');
      return;
    }
    if (mounted) avisar(context, 'Este aparelho não deixou salvar o arquivo. Use "Copiar backup".');
  }

  void _mostrarTexto(String json) {
    marcarBackupFeito();
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Texto do backup'),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: SingleChildScrollView(child: SelectableText(json, style: const TextStyle(fontSize: 13))),
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: json)),
            child: const Text('Copiar'),
          ),
          FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Fechar')),
        ],
      ),
    );
  }

  Future<void> importar() async {
    final ctrl = TextEditingController();
    final texto = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Restaurar backup'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Cole abaixo o texto do backup. Todos os dados atuais serão substituídos.'),
              gap,
              TextField(textCapitalization: TextCapitalization.sentences, controller: ctrl, maxLines: 6, decoration: const InputDecoration(hintText: '{"app": ...')),
              TextButton.icon(
                icon: const Icon(Icons.content_paste),
                label: const Text('Colar da área de transferência'),
                onPressed: () async {
                  final d = await Clipboard.getData(Clipboard.kTextPlain);
                  ctrl.text = d?.text ?? '';
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Restaurar')),
        ],
      ),
    );
    if (texto == null || texto.trim().isEmpty || !mounted) return;
    if (!await confirmar(context, 'Substituir todos os dados?',
        'Os dados atuais (na nuvem e em todos os aparelhos desta conta) serão apagados e trocados pelos do backup.',
        ok: 'Substituir')) {
      return;
    }
    setState(() => ocupado = true);
    try {
      final n = await Db.importarJson(texto.trim());
      if (mounted) avisar(context, 'Backup restaurado: $n animal(is).');
    } catch (e) {
      if (mounted) avisar(context, 'Não foi possível restaurar: $e');
    } finally {
      if (mounted) setState(() => ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Backup',
      corpo: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Os dados ficam na nuvem (na sua conta) e também guardados neste aparelho para funcionar sem internet. '
            'O backup é uma cópia extra de tudo, de todas as propriedades, para guardar onde quiser.',
          ),
          gap,
          const Text(
            'Também serve para trazer os dados do Eito Gestão antigo (APK, só no celular): '
            'lá, toque em "Copiar backup"; aqui, toque em "Restaurar backup" e cole.',
          ),
          const SizedBox(height: 24),
          Text(
            lendoFotos
                ? 'Buscando as fotos dos animais para o backup…'
                : fotos == null
                    ? 'Sem sinal: as fotos não entram neste backup (só os dados).'
                    : fotos == 0
                        ? 'Nenhuma foto de animal para incluir.'
                        : 'As $fotos foto(s) dos animais entram no backup.',
          ),
          gap,
          FilledButton.icon(
            onPressed: ocupado || lendoFotos ? null : exportar,
            icon: const Icon(Icons.copy_all),
            label: const Text('Copiar backup'),
          ),
          gap,
          FilledButton.icon(
            key: const Key('backup-drive'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1A73E8)),
            onPressed: ocupado || lendoFotos ? null : paraODrive,
            icon: const Icon(Icons.add_to_drive),
            label: const Text('Salvar no Google Drive'),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: lembreteSemanal,
            builder: (c, v, _) => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Lembrar toda semana'),
              subtitle: const Text('O Painel avisa quando fizer 7 dias sem cópia (desligado: 30 dias).'),
              value: v,
              onChanged: mudarLembreteSemanal,
            ),
          ),
          TextButton(
            onPressed: ocupado || lendoFotos ? null : () => _mostrarTexto(Db.exportarJson()),
            child: const Text('Ver o texto do backup'),
          ),
          gap,
          OutlinedButton.icon(
            onPressed: ocupado ? null : importar,
            icon: const Icon(Icons.restore),
            label: const Text('Restaurar backup'),
          ),
          if (ocupado) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        ],
      ),
    );
  }
}

const _chaveBackup = 'backup_feito_em';
const _chaveSemanal = 'backup_lembrar_semana';

/// Lembrete da cópia toda semana (em vez de a cada 30 dias), neste aparelho.
final lembreteSemanal = ValueNotifier<bool>(false);

void mudarLembreteSemanal(bool v) {
  lembreteSemanal.value = v;
  SharedPreferences.getInstance().then((p) => p.setBool(_chaveSemanal, v)).catchError((Object _) => false);
}

/// Anota que a cópia de segurança foi feita hoje (some o lembrete do Painel).
void marcarBackupFeito() => SharedPreferences.getInstance()
    .then((p) => p.setString(_chaveBackup, hojeIso()))
    .catchError((Object _) => false);

/// Faz mais de 30 dias sem cópia de segurança neste aparelho? (Na primeira vez
/// só começa a contar.)
Future<bool> lembrarBackup(String hoje) async {
  try {
    final p = await SharedPreferences.getInstance();
    final ultimo = p.getString(_chaveBackup);
    lembreteSemanal.value = p.getBool(_chaveSemanal) ?? false;
    if (ultimo == null) {
      await p.setString(_chaveBackup, hoje);
      return false;
    }
    return somaDias(ultimo, lembreteSemanal.value ? 7 : 30).compareTo(hoje) <= 0;
  } catch (_) {
    return false;
  }
}
