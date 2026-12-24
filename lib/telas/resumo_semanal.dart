import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../dados/db.dart' show Reg;
import '../dados/financeiro.dart' show contas;
import '../dados/gestao.dart';
import '../util/util.dart';
import 'base.dart' show podeVer, secContas;
import 'relatorios.dart' show aplicacoesProximas;

/// Chave da última vez que o resumo foi mandado (lembrete semanal no Painel).
const chaveResumoEnviado = 'resumo_semanal_enviado';

/// O que vence nos próximos 7 dias: vacinas e remédios a repetir e contas.
Future<String> lembretesDaSemana(String hoje) async {
  final ate = somaDias(hoje, 7);
  final vacinas = await aplicacoesProximas(7);
  final aPagar = podeVer(secContas)
      ? [
          for (final c in contas(pagas: false))
            if (txt(c['vencimento']).length >= 10 && txt(c['vencimento']).substring(0, 10).compareTo(ate) <= 0) c
        ]
      : <Reg>[];
  if (vacinas.isEmpty && aPagar.isEmpty) return '';
  return [
    '',
    '⏰ *Vence nos próximos 7 dias*',
    for (final v in vacinas.take(8))
      '💉 ${br(txt(v['proxima']))}: ${txt(v['produto'])} · ${v['qtd']} animal(is)',
    for (final c in aPagar.take(8))
      '${c['tipo'] == 'Receita' ? '💵 Receber' : '💸 Pagar'} ${br(txt(c['vencimento']).substring(0, 10))}: '
          '${txt(c['descricao'])}${c['valor'] is num ? ' · ${moeda(c['valor'] as num)}' : ''}',
  ].join('\n');
}

/// Se já faz 7 dias (ou nunca) que o resumo foi mandado: lembrete no Painel.
Future<bool> lembrarResumo(String hoje) async {
  try {
    final p = await SharedPreferences.getInstance();
    final ultimo = p.getString(chaveResumoEnviado);
    if (ultimo == null) {
      // Primeira vez: começa a contar hoje, sem lembrar logo de cara.
      await p.setString(chaveResumoEnviado, hoje);
      return false;
    }
    return somaDias(ultimo, 7).compareTo(hoje) <= 0;
  } catch (_) {
    return false;
  }
}

void _marcarEnviado() => SharedPreferences.getInstance()
    .then((p) => p.setString(chaveResumoEnviado, hojeIso()))
    .catchError((Object _) => false);

/// Resumo dos últimos 7 dias, pronto para mandar pelo WhatsApp.
class ResumoSemanalPage extends StatelessWidget {
  const ResumoSemanalPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Resumo da semana')),
      body: AoMudar<String>(
        carregar: () async => resumoSemanal(hojeIso()) + await lembretesDaSemana(hojeIso()),
        builder: (context, texto) => ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(texto, style: const TextStyle(fontSize: 16, height: 1.4)),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), minimumSize: const Size.fromHeight(56)),
            onPressed: () {
              _marcarEnviado();
              launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}'),
                  mode: LaunchMode.externalApplication);
            },
            icon: const Icon(Icons.send),
            label: const Text('ENVIAR PELO WHATSAPP'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: texto));
              if (context.mounted) avisar(context, 'Resumo copiado.');
            },
            icon: const Icon(Icons.copy),
            label: const Text('Copiar texto'),
          ),
        ]),
      ),
    );
  }
}
