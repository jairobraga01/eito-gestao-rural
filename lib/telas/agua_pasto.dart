import 'package:material_ui/material_ui.dart';

import '../dados/agua_pasto.dart';
import '../dados/db.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/formulario.dart';

const _cor = Color(0xFF0277BD);

/// Quantos litros o gado de cada pasto bebe por dia e se o bebedouro dá conta.
class AguaPastoPage extends StatelessWidget {
  const AguaPastoPage({super.key});

  static String _l(double v) => v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');

  Future<void> _porUa(BuildContext context) => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FormularioPage(
          titulo: 'Quanto o gado bebe',
          inicial: {'por_ua': litrosPorUa()},
          campos: const [Campo('por_ua', 'Litros por dia para cada 450 kg', tipo: TipoCampo.numero, obrigatorio: true, sufixo: 'litros')],
          aviso: 'Em clima ameno, um boi de 450 kg bebe perto de 40 litros por dia. No calor forte e na seca bebe bem mais, e vaca de leite também. O Eito começa com 50.',
          validar: (v) => (v['por_ua'] as num) <= 0 ? 'Informe os litros.' : null,
          salvar: (v) async {
            await mudarLitrosPorUa((v['por_ua'] as num).toDouble());
            return null;
          },
        ),
      ));

  Future<void> _bebedouro(BuildContext context, AguaDoPasto a) => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FormularioPage(
          titulo: 'Água de ${a.piquete['nome']}',
          inicial: {'cap': a.capacidade, 'vaz': a.vazao},
          campos: const [
            Campo('cap', 'Cabem no bebedouro e na caixa', tipo: TipoCampo.numero, sufixo: 'litros'),
            Campo('vaz', 'Entram por hora', tipo: TipoCampo.numero, sufixo: 'litros',
                ajuda: 'Como medir: encha um balde de 20 litros na boia. Se demorar 2 minutos, entram 600 litros por hora (1.200 dividido pelos minutos).'),
          ],
          validar: (v) => ((v['cap'] as num?) ?? 0) < 0 || ((v['vaz'] as num?) ?? 0) < 0 ? 'Os litros não podem ser negativos.' : null,
          salvar: (v) async {
            await salvarBebedouro((a.piquete['id'] as num).toInt(), capacidade: (v['cap'] as num?)?.toDouble(), vazao: (v['vaz'] as num?)?.toDouble());
            return null;
          },
        ),
      ));

  @override
  Widget build(BuildContext context) => FolhaCaderno(
        titulo: 'Água por pasto',
        cor: _cor,
        icone: Icons.water_drop_outlined,
        vazio: 'Cadastre os pastos e ponha o gado neles para ver quantos litros bebem por dia.',
        itens: (context) {
          final l = aguaPorPasto(), pode = Db.podeGravar('config');
          return l.isEmpty
              ? const []
              : [
                  Text('Conta de ${_l(litrosPorUa())} litros por dia para cada 450 kg de gado.', style: const TextStyle(fontSize: 16)),
                  if (pode) TextButton.icon(icon: const Icon(Icons.tune), label: const Text('Mudar os litros'), onPressed: () => _porUa(context)),
                  for (final a in l)
                    Builder(builder: (context) {
                      final (cor, texto) = switch (a.situacao) {
                        SituacaoAgua.falta => (Cores.alerta, 'NÃO DÁ CONTA: entram ${_l(a.entraPorDia!)} litros por dia'),
                        SituacaoAgua.aperto => (const Color(0xFFBF5B00), a.vazao == null ? 'O que está guardado não dura um dia' : 'No limite: entram ${_l(a.entraPorDia!)} litros por dia'),
                        SituacaoAgua.sobra => (Cores.sucesso, a.vazao == null ? 'Tem água guardada para mais de um dia' : 'Dá conta: entram ${_l(a.entraPorDia!)} litros por dia'),
                        SituacaoAgua.semDados => (_cor, 'Toque para informar o bebedouro'),
                        SituacaoAgua.semGado => (Colors.grey, 'Sem gado agora'),
                      };
                      final h = a.horasGuardadas;
                      return Card(
                        child: ListTile(
                          leading: iconeRedondo(Icons.water_drop_outlined, cor),
                          title: Text(txt(a.piquete['nome']), style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (a.cabecas > 0) Text('${a.cabecas} cabeça${a.cabecas == 1 ? '' : 's'} · bebem ${_l(a.precisa)} litros por dia'),
                            Text(texto, style: TextStyle(color: cor, fontWeight: FontWeight.w700)),
                            if (h != null) Text('Se a água parar, dura ${h >= 48 ? '${(h / 24).floor()} dias' : '${h.floor()} horas'}'),
                          ]),
                          trailing: pode ? const Icon(Icons.edit_outlined) : null,
                          onTap: pode ? () => _bebedouro(context, a) : null,
                        ),
                      );
                    }),
                  nota('O gado bebe quase tudo nas mesmas horas do dia. Mesmo dando conta no dia, deixe água guardada.'),
                ];
        },
      );
}
