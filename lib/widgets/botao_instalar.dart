import 'package:material_ui/material_ui.dart';

import '../dispositivos/instalar_stub.dart' if (dart.library.js_interop) '../dispositivos/instalar_web.dart';
import '../dados/db.dart';
import '../tema.dart';
import '../telas/dia_a_dia.dart' show PontoPage;

/// "Instalar app": põe o ícone do Eito na tela do celular. Só aparece quando dá para instalar.
class BotaoInstalar extends StatefulWidget {
  const BotaoInstalar({super.key, this.claro = false});

  /// Texto claro, para fundos escuros (tela de login).
  final bool claro;

  @override
  State<BotaoInstalar> createState() => _BotaoInstalarState();
}

class _BotaoInstalarState extends State<BotaoInstalar> {
  @override
  void initState() {
    super.initState();
    aoMudarInstalacao(() {
      if (mounted) setState(() {});
    });
  }

  Future<void> _tocar() async {
    if (instalacaoIos) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Instalar no iPhone'),
          content: const Text(
            '1. Toque no botão Compartilhar (o quadrado com a seta para cima), na barra do Safari.\n\n'
            '2. Escolha "Adicionar à Tela de Início".\n\n'
            '3. Toque em "Adicionar". O ícone do Eito aparece na tela do celular.',
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Entendi'))],
        ),
      );
      return;
    }
    await instalarApp();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Ponto Eletrônico fica no topo para todos (menos na tela de login e
    // para o contador), mesmo com o app já instalado.
    final ponto = !widget.claro && !Db.ehContador;
    if (!instalacaoDisponivel && !ponto) return const SizedBox.shrink();
    final estilo = FilledButton.styleFrom(
      backgroundColor: widget.claro ? Cores.laranja : Cores.olivaEscuro,
      foregroundColor: widget.claro ? Cores.azul : Colors.white,
    );
    if (widget.claro) {
      // Tela de login: "Atualizar app" ao lado, sem precisar abrir o menu.
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 6,
          children: [
            FilledButton.icon(
              style: estilo,
              onPressed: _tocar,
              icon: const Icon(Icons.install_mobile),
              label: const Text('Instalar app'),
            ),
            FilledButton.icon(
              style: estilo,
              onPressed: atualizarApp,
              icon: const Icon(Icons.system_update_alt),
              label: const Text('Atualizar app'),
            ),
          ],
        ),
      );
    }
    // Dentro do app: Instalar e Atualizar e, à direita, o Ponto Eletrônico
    // (amarelo, em destaque), lado a lado numa linha só.
    Widget botao(IconData icone, String texto, VoidCallback acao, {bool destaque = false}) => Expanded(
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: destaque ? const Color(0xFFFFD600) : Cores.olivaEscuro,
          foregroundColor: destaque ? const Color(0xFF3E2723) : Colors.white,
          elevation: destaque ? 3 : 0,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: destaque ? const BorderSide(color: Color(0xFFF9A825), width: 1.5) : BorderSide.none,
          ),
        ),
        onPressed: acao,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icone, size: destaque ? 22 : 18),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                texto,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, height: 1.1, fontWeight: destaque ? FontWeight.w900 : FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      child: Row(
        children: [
          if (instalacaoDisponivel) ...[
            botao(Icons.install_mobile, 'Instalar app', _tocar),
            const SizedBox(width: 8),
            botao(Icons.system_update_alt, 'Atualizar app', atualizarApp),
            if (ponto) const SizedBox(width: 8),
          ],
          if (ponto)
            botao(
              Icons.access_time_filled,
              'Ponto Eletrônico',
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PontoPage())),
              destaque: true,
            ),
        ],
      ),
    );
  }
}
