import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/db.dart';
import '../dados/socorro.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/formulario.dart';
import 'propriedades.dart' show PropriedadeFormPage;

/// Socorro: telefones, onde fica a sede e o que fazer na picada de cobra. Abre sem sinal.
class SocorroPage extends StatelessWidget {
  const SocorroPage({super.key});

  Future<void> _ligar(BuildContext context, String tel) async {
    final n = tel.replaceAll(RegExp(r'[^0-9+]'), '');
    final ok = await launchUrl(Uri.parse('tel:$n')).catchError((_) => false);
    if (!ok && context.mounted) avisar(context, 'Ligue para $tel.');
  }

  void _dados(BuildContext context) => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FormularioPage(
          titulo: 'Dados para o socorro',
          inicial: dadosSocorro(),
          campos: const [
            Campo('hospital', 'Hospital mais perto que atende urgência'),
            Campo('hospital_tel', 'Telefone do hospital', ajuda: 'Pergunte ao hospital se ele tem soro para picada de cobra. Se não tiver, anote o que tem.'),
            Campo('vizinho', 'Vizinho que pode ajudar'),
            Campo('vizinho_tel', 'Telefone do vizinho'),
            Campo('chegar', 'Como chegar na sede', tipo: TipoCampo.linhas, ajuda: 'Ex.: saindo da cidade pela BR, 12 km, entrar à direita na placa azul.'),
          ],
          salvar: (v) async {
            await salvarSocorro(v);
            return null;
          },
        ),
      ));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(backgroundColor: Cores.alerta, title: const Text('Socorro'), actions: [
          if (Db.podeGravar('config')) IconButton(tooltip: 'Mudar os dados', icon: const Icon(Icons.edit), onPressed: () => _dados(context)),
        ]),
        body: AoMudar<int>(
          carregar: () async => 0,
          builder: (context, _) {
            final d = dadosSocorro(), onde = coordenadasSede();
            Widget ligar(String nome, String tel, String sub) => Card(
                  child: ListTile(
                    leading: const CircleAvatar(backgroundColor: Cores.alerta, child: Icon(Icons.call, color: Colors.white)),
                    title: Text('$nome · ${tel == '08007226001' ? '0800 722 6001' : tel}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: sub.isEmpty ? null : Text(sub),
                    onTap: () => _ligar(context, tel),
                  ),
                );
            return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
              for (final (nome, tel, sub) in telefonesSocorro) ligar(nome, tel, sub),
              if (txt(d['hospital_tel']).isNotEmpty) ligar(txt(d['hospital']).isEmpty ? 'Hospital' : txt(d['hospital']), txt(d['hospital_tel']), 'Hospital mais perto'),
              if (txt(d['vizinho_tel']).isNotEmpty) ligar(txt(d['vizinho']).isEmpty ? 'Vizinho' : txt(d['vizinho']), txt(d['vizinho_tel']), 'Vizinho'),
              if (txt(d['hospital_tel']).isEmpty && Db.podeGravar('config')) ...[
                gap,
                botaoCor(Icons.local_hospital_outlined, 'Cadastrar o hospital e o vizinho', const Color(0xFF1565C0), () => _dados(context)),
              ],
              const Secao('Onde fica a fazenda'),
              if (onde == null) ...[
                const Padding(padding: EdgeInsets.fromLTRB(4, 0, 4, 8), child: Text('Falta marcar a sede. Sem ela, o socorro não acha a fazenda pelo mapa.')),
                if (Db.podeGravar('propriedades'))
                  botaoCor(Icons.location_on_outlined, 'Marcar a sede', const Color(0xFF6A1B9A),
                      () => Navigator.push(context, MaterialPageRoute(builder: (_) => PropriedadeFormPage(propriedade: Db.registro('propriedades', Db.pid))))),
              ] else
                Card(
                  child: ListTile(
                    leading: iconeRedondo(Icons.location_on_outlined, const Color(0xFF6A1B9A)),
                    title: Text(onde, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: const Text('Leia estes números no telefone, ou toque para copiar.'),
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: onde));
                      if (context.mounted) avisar(context, 'Localização copiada.');
                    },
                  ),
                ),
              if (txt(d['chegar']).isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text('Como chegar: ${d['chegar']}', style: const TextStyle(fontSize: 16))),
              gap,
              botaoCor(Icons.send, 'Mandar a localização pelo WhatsApp', const Color(0xFF25A244),
                  () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(textoSocorro())}'), mode: LaunchMode.externalApplication)),
              const Secao('Picada de cobra'),
              for (final x in picadaDeCobra)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(x.startsWith('NÃO') ? Icons.block : Icons.check_circle, color: x.startsWith('NÃO') ? Cores.alerta : Cores.sucesso, size: 22),
                    const SizedBox(width: 10),
                    Expanded(child: Text(x, style: const TextStyle(fontSize: 16))),
                  ]),
                ),
              nota('Orientações do Ministério da Saúde. Esta tela abre sem internet depois que o app já abriu neste aparelho; ligar para 190, 192 e 193 precisa de sinal de celular.'),
            ]);
          },
        ),
      );
}
