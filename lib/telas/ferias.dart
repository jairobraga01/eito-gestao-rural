import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/cotacao_compra.dart' show telefoneWhats;
import '../dados/db.dart';
import '../dados/ferias.dart';
import '../tema.dart';
import '../util/util.dart';
import 'funcionarios.dart' show FuncionarioFormPage;

const _teal = Color(0xFF00796B), _laranja = Color(0xFFBF5B00);

void _abrir(BuildContext context, Widget tela) => Navigator.push(context, MaterialPageRoute(builder: (_) => tela));

String _dias(int n) => '$n dia${n == 1 ? '' : 's'}';

(String, Color, IconData) _resumo(FeriasDoFuncionario x) {
  final p = x.primeiro;
  return switch (x.situacao) {
    SituacaoFerias.vencida => ('Passou do prazo: era para começar até ${br(p!.comecarAte)}. Fale com o contador, pode ter pagamento em dobro.', Cores.alerta, Icons.error_outline),
    SituacaoFerias.urgente => ('Precisa começar até ${br(p!.comecarAte)}. Faltam ${_dias(p.faltam)} de férias.', _laranja, Icons.alarm),
    SituacaoFerias.aTirar => ('Tem ${_dias(p!.faltam)} para tirar. Comece até ${br(p.comecarAte)}.', _teal, Icons.beach_access_outlined),
    SituacaoFerias.informar => ('Diga quais férias ele já tirou, para o Eito contar o prazo.', Cores.azul, Icons.help_outline),
    SituacaoFerias.semAdmissao => ('Falta a data de admissão no cadastro.', Cores.azul, Icons.edit_calendar_outlined),
    SituacaoFerias.aindaNao => ('Completa o primeiro ano em ${br(x.proximoDireito)}.', Colors.grey.shade700, Icons.hourglass_empty),
    SituacaoFerias.emDia => ('Em dia. Próximo direito em ${br(x.proximoDireito)}.', Cores.sucesso, Icons.check_circle_outline),
  };
}

/// Férias de quem tem carteira assinada: quem tem direito e até quando dar.
class FeriasPage extends StatelessWidget {
  const FeriasPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Férias dos funcionários')),
        body: AoMudar<List<FeriasDoFuncionario>>(
          carregar: () async => feriasDaEquipe(hojeIso()),
          builder: (context, l) => l.isEmpty
              ? const Vazio('Nenhum funcionário de carteira assinada.\nAs férias valem para quem está marcado como "Carteira assinada" no cadastro.',
                  icone: Icons.beach_access_outlined)
              : ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
                  for (final x in l)
                    Builder(builder: (context) {
                      final (texto, cor, icone) = _resumo(x);
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(backgroundColor: cor, child: Icon(icone, color: Colors.white)),
                          title: Text(txt(x.funcionario['nome']), style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(texto, style: TextStyle(color: cor, fontWeight: FontWeight.w600)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _abrir(context, FeriasFuncionarioPage(id: (x.funcionario['id'] as num).toInt())),
                        ),
                      );
                    }),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
                    child: Text(
                        'Cada 12 meses de trabalho dão 30 dias, para tirar nos 12 meses seguintes. Depois disso a lei manda pagar em dobro (CLT, artigos 134 e 137). '
                        'Mais de 5 faltas sem justificativa diminuem os dias: confirme com o contador.',
                        style: TextStyle(fontSize: 13, color: Colors.black54)),
                  ),
                ]),
        ),
      );
}

class FeriasFuncionarioPage extends StatelessWidget {
  const FeriasFuncionarioPage({super.key, required this.id});
  final int id;

  Future<void> _informar(BuildContext context, Reg f, int completos) async {
    final adm = txt(f['admissao']);
    String ano(int k) {
      final y = int.parse(adm.substring(0, 4)) + k;
      return '$y/${y + 1}';
    }

    final r = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('Até qual período ele já tirou férias?'), children: [
        for (var n = completos; n >= 0; n--)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, n),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(n == 0 ? 'Ainda não tirou nenhuma' : 'Tirou até as de ${ano(n - 1)}${n == completos ? ' (está em dia)' : ''}',
                  style: const TextStyle(fontSize: 17)),
            ),
          ),
      ]),
    );
    if (r != null) await informarFeriasAntigas(f, r);
  }

  Future<void> _marcar(BuildContext context, Reg f, FeriasDoFuncionario s) async {
    var inicio = somaDias(hojeIso(), 30);
    final dias = TextEditingController(text: '${(s.primeiro?.faltam ?? diasDeFerias).clamp(5, diasDeFerias)}');
    var vende = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final n = int.tryParse(dias.text.trim()), vendidos = vende ? 10 : 0;
        final erro = erroDasFerias(f, inicio, n, vendidos);
        final limite = s.primeiro?.limite;
        final passa = erro == null && limite != null && fimDasFerias({'inicio': inicio, 'dias': n}).compareTo(limite) > 0;
        final avisos = [
          if (erro != null) erro,
          if (passa) 'Termina depois de ${br(limite)}: os dias que passarem podem ter de ser pagos em dobro.',
          if (erro == null && comecaPertoDoDomingo(inicio)) 'Férias não podem começar na sexta nem no sábado, se a folga é no domingo.',
          if (erro == null && diasEntre(hojeIso(), inicio) >= 0 && diasEntre(hojeIso(), inicio) < 30) 'O aviso por escrito tem de ser dado 30 dias antes.',
        ];
        return AlertDialog(
          title: Text('Férias · ${txt(f['nome'])}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 6),
                DateField(label: 'Começa em', value: inicio, obrigatorio: true, agenda: true, onChanged: (v) => set(() => inicio = v ?? inicio)),
                gap,
                campoTexto(dias, 'Dias de descanso', numero: true, sufixo: 'dias', onChanged: (_) => set(() {})),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: vende,
                  onChanged: (v) => set(() {
                    vende = v ?? false;
                    if (vende && n == 30) dias.text = '20';
                    if (!vende && n == 20) dias.text = '30';
                  }),
                  title: const Text('Vendeu 10 dias'),
                ),
                for (final a in avisos)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(a, style: TextStyle(color: erro != null ? Cores.alerta : _laranja, fontWeight: FontWeight.w600)),
                  ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: erro != null ? null : () => Navigator.pop(c, true), child: const Text('Salvar')),
          ],
        );
      }),
    );
    final n = int.tryParse(dias.text.trim());
    dias.dispose();
    if (ok == true && n != null) await lancarFerias(f, inicio: inicio, dias: n, vendidos: vende ? 10 : 0);
  }

  @override
  Widget build(BuildContext context) => AoMudar<Reg?>(
        carregar: () async => Db.registro('funcionarios', id),
        builder: (context, f) {
          if (f == null) return Scaffold(appBar: AppBar(), body: const Vazio('Cadastro não encontrado.'));
          final hoje = hojeIso(), s = situacaoFerias(f, hoje);
          final (texto, cor, icone) = _resumo(s);
          final lancadas = feriasLancadas(f), pode = Db.podeGravar('funcionarios');
          return Scaffold(
            appBar: AppBar(title: Text('Férias · ${txt(f['nome'])}')),
            body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
              Card(
                color: Color.alphaBlend(cor.withValues(alpha: .10), Colors.white),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    Icon(icone, color: cor, size: 36),
                    const SizedBox(width: 12),
                    Expanded(child: Text(texto, style: TextStyle(color: cor, fontSize: 17, fontWeight: FontWeight.w800))),
                  ]),
                ),
              ),
              gap,
              if (pode && s.situacao == SituacaoFerias.semAdmissao)
                FilledButton.icon(
                  icon: const Icon(Icons.edit_calendar_outlined),
                  label: const Text('Preencher a admissão'),
                  onPressed: () => _abrir(context, FuncionarioFormPage(funcionario: f)),
                ),
              if (pode && s.completos > 0) ...[
                if (s.situacao != SituacaoFerias.informar)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _teal, foregroundColor: Colors.white),
                    icon: const Icon(Icons.beach_access_outlined),
                    label: const Text('Marcar férias'),
                    onPressed: () => _marcar(context, f, s),
                  ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Cores.azul, foregroundColor: Colors.white),
                  icon: const Icon(Icons.history),
                  label: const Text('Férias tiradas antes do Eito'),
                  onPressed: () => _informar(context, f, s.completos),
                ),
              ],
              if (s.abertos.isNotEmpty) ...[
                const Secao('A tirar'),
                for (final p in s.abertos)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Trabalhou de ${br(p.de)} a ${br(p.ate)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        Info('Faltam', _dias(p.faltam)),
                        Info('Avisar até', br(p.avisarAte)),
                        Info('Começar até', br(p.comecarAte)),
                        Info('Terminar até', br(p.limite)),
                      ]),
                    ),
                  ),
              ],
              const Secao('Férias lançadas'),
              if (lancadas.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Nenhuma ainda.')),
              for (final x in lancadas)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.beach_access_outlined, color: _teal),
                    title: Text('${br(x['inicio'])} a ${br(fimDasFerias(x))}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${_dias((x['dias'] as num).toInt())}${((x['vendidos'] as num?) ?? 0) > 0 ? ' · ${x['vendidos']} vendidos' : ''}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'Mandar o aviso pelo WhatsApp',
                        icon: const Icon(Icons.send, color: Color(0xFF1B8A4B)),
                        onPressed: () => launchUrl(
                            Uri.parse('https://wa.me/${telefoneWhats(txt(f['telefone'])) ?? ''}?text='
                                '${Uri.encodeComponent(textoAvisoFerias(f, x, fazenda: txt(Db.prop.value?['nome'])))}'),
                            mode: LaunchMode.externalApplication),
                      ),
                      if (pode)
                        IconButton(
                          tooltip: 'Apagar',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            if (await confirmar(context, 'Apagar estas férias?', 'Os dias voltam a contar como não tirados.', ok: 'Apagar')) {
                              await apagarFerias(f, x);
                            }
                          },
                        ),
                    ]),
                  ),
                ),
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 12, 4, 0),
                child: Text('O pagamento das férias se lança na ficha do funcionário, em Pagamento.', style: TextStyle(fontSize: 13, color: Colors.black54)),
              ),
            ]),
          );
        },
      );
}
