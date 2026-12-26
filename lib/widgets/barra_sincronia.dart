import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/historico.dart';
import '../tema.dart';

/// Põe a faixa de sincronia no alto de uma tela que não usa a Pagina.
Widget comBarraSincronia(Widget corpo) => Column(children: [const BarraSincronia(), Expanded(child: corpo)]);

/// Faixa que mostra, sem precisar pensar, se está tudo na nuvem ou
/// guardado no aparelho esperando sinal. Tocar nela mostra o que espera.
///
/// Com [sempre] = false (telas do app), só aparece quando há algo pendente
/// ou falta sinal. No Modo Curral fica sempre visível.
class BarraSincronia extends StatefulWidget {
  const BarraSincronia({super.key, this.sempre = false});
  final bool sempre;

  @override
  State<BarraSincronia> createState() => _BarraSincroniaState();
}

class _BarraSincroniaState extends State<BarraSincronia> {
  /// Tempo sem nada sair até concluir que a internet não está funcionando.
  static const _limite = Duration(seconds: 15);

  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _online = true;
  // Quando os lançamentos guardados terminam de subir, mostra "Tudo enviado"
  // por alguns segundos, para quem lançou sem sinal ter certeza.
  int _ultimo = Db.pendentes.value;
  bool _enviou = false;
  Timer? _timer;
  // O aparelho diz que tem rede, mas nada sai (sinal fraco ou Wi-Fi sem
  // internet): a faixa não pode ficar em "Enviando…" para sempre.
  bool _parado = false;
  Timer? _espera;

  void _vigiarEnvio() {
    _espera?.cancel();
    _parado = false;
    if (!_online || Db.pendentes.value == 0) return;
    _espera = Timer(_limite, () {
      if (mounted) setState(() => _parado = true);
    });
  }

  void _aoMudarPendentes() {
    final n = Db.pendentes.value;
    if (!mounted) return;
    setState(() {
      if (_ultimo > 0 && n == 0 && _online) {
        _enviou = true;
        _timer?.cancel();
        _timer = Timer(const Duration(seconds: 4), () {
          if (mounted) setState(() => _enviou = false);
        });
      }
      // Lançar mais um não quer dizer que a internet voltou: só recomeça a
      // contar quando algo saiu (ou no primeiro que entra na fila).
      if (n < _ultimo || _ultimo == 0) _vigiarEnvio();
      _ultimo = n;
    });
  }

  @override
  void initState() {
    super.initState();
    Db.pendentes.addListener(_aoMudarPendentes);
    _vigiarEnvio();
    Connectivity().checkConnectivity().then(_atualizar);
    _sub = Connectivity().onConnectivityChanged.listen(_atualizar);
  }

  void _atualizar(List<ConnectivityResult> r) {
    if (!mounted) return;
    final online = r.isNotEmpty && !r.contains(ConnectivityResult.none);
    if (online == _online) return;
    setState(() {
      _online = online;
      _vigiarEnvio();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    _espera?.cancel();
    Db.pendentes.removeListener(_aoMudarPendentes);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = Db.pendentes.value;
    if (!widget.sempre && _online && n == 0 && !_enviou) return const SizedBox.shrink();
    final (Color cor, IconData icone, String texto, String? detalhe) = n > 0 && (!_online || _parado)
        ? (
            _laranjaEscuro,
            Icons.cloud_off,
            '$n ${n == 1 ? 'lançamento esperando' : 'lançamentos esperando'} para sair',
            _online
                ? 'Internet fraca. Está salvo no aparelho e sai sozinho.'
                : 'Está salvo no aparelho. Sai sozinho quando a internet voltar.',
          )
        : !_online
            ? (Cores.tinta, Icons.cloud_off, 'Sem sinal. Pode trabalhar: tudo fica salvo no aparelho.', null)
            : n > 0
                ? (Cores.azul, Icons.cloud_upload, 'Enviando $n ${n == 1 ? 'lançamento' : 'lançamentos'} para a nuvem…', null)
                : (
                    Cores.olivaClaro,
                    Icons.cloud_done,
                    _enviou ? 'Tudo enviado. Os lançamentos já estão na nuvem.' : 'Tudo salvo na nuvem.',
                    null,
                  );
    return Semantics(
      liveRegion: true,
      button: n > 0,
      child: Material(
        color: cor,
        child: InkWell(
          onTap: n > 0 ? () => mostrarEsperando(context) : null,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: widget.sempre || detalhe != null ? 10 : 6),
            child: Row(children: [
              Icon(icone, color: Colors.white, size: widget.sempre || detalhe != null ? 26 : 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(texto,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: widget.sempre || detalhe != null ? 16 : 14,
                          fontWeight: detalhe != null ? FontWeight.w800 : FontWeight.w600)),
                  if (detalhe != null) Text(detalhe, style: const TextStyle(color: Colors.white, fontSize: 14)),
                ]),
              ),
              if (n > 0) const Icon(Icons.chevron_right, color: Colors.white),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Laranja que aceita letra branca no sol (contraste 5,6).
const _laranjaEscuro = Color(0xFFB34700);

/// Lista do que está guardado no aparelho e ainda não chegou à nuvem.
void mostrarEsperando(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.75),
        // Aberta, a lista esvazia sozinha conforme os lançamentos saem.
        child: ListenableBuilder(
          listenable: Listenable.merge([Db.pendentes, Db.changes]),
          builder: (c, _) => _ListaEsperando(itens: _lancamentosEsperando()),
        ),
      ),
    ),
  );
}

/// Do mais novo para o mais antigo.
List<Lancamento> _lancamentosEsperando() => [
      for (final (t, r) in Db.esperando()) Lancamento.de(t, r),
    ]..sort((a, b) => b.quando.compareTo(a.quando));

class _ListaEsperando extends StatelessWidget {
  const _ListaEsperando({required this.itens});
  final List<Lancamento> itens;

  @override
  Widget build(BuildContext context) {
    final vazia = itens.isEmpty;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(vazia ? 'Tudo enviado' : 'Esperando para sair (${itens.length})',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
              vazia
                  ? 'Os lançamentos já estão na nuvem.'
                  : 'Nada se perdeu: está tudo salvo neste aparelho e sai sozinho quando a internet voltar. '
                      'Até lá, não apague o aplicativo nem limpe os dados do navegador.',
              style: const TextStyle(fontSize: 16, height: 1.35)),
        ]),
      ),
      if (!vazia)
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: itens.length,
            itemBuilder: (c, i) {
              final l = itens[i];
              return ListTile(
                leading: Icon(l.alterou ? Icons.edit_note : Icons.schedule, color: _laranjaEscuro),
                title: Text(
                    {l.oQue, l.detalhe, _complemento(l) ?? ''}.where((p) => p.isNotEmpty).join(' · '),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: l.quando.isEmpty ? null : Text('${l.alterou ? 'Alterado' : 'Lançado'} ${_hora(l.quando)}'),
              );
            },
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () => Navigator.pop(context),
          child: const Text('Entendi'),
        ),
      ),
    ]);
  }
}

/// O peso, na pesagem; o produto, na vacina ou no remédio.
String? _complemento(Lancamento l) {
  if (l.tabela == 'sanidade') return (l.registro['produto'] ?? l.registro['tipo'])?.toString();
  final p = l.tabela == 'pesagens' ? l.registro['peso'] : null;
  return p is num ? '${p.toStringAsFixed(p % 1 == 0 ? 0 : 1).replaceAll('.', ',')} kg' : null;
}

/// "às 09:14" ou "em 25/12 às 09:14".
String _hora(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return '';
  String dois(int v) => v.toString().padLeft(2, '0');
  final h = DateTime.now();
  final hoje = d.year == h.year && d.month == h.month && d.day == h.day;
  return '${hoje ? '' : 'em ${dois(d.day)}/${dois(d.month)} '}às ${dois(d.hour)}:${dois(d.minute)}';
}
