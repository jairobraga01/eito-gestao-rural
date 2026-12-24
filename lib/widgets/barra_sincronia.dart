import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../tema.dart';

/// Faixa que mostra, sem precisar pensar, se está tudo na nuvem ou
/// guardado no aparelho esperando sinal.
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
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _online = true;
  // Quando os lançamentos guardados terminam de subir, mostra "Tudo enviado"
  // por alguns segundos, para quem lançou sem sinal ter certeza.
  int _ultimo = Db.pendentes.value;
  bool _enviou = false;
  Timer? _timer;

  void _aoMudarPendentes() {
    final n = Db.pendentes.value;
    if (_ultimo > 0 && n == 0 && _online && mounted) {
      setState(() => _enviou = true);
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _enviou = false);
      });
    }
    _ultimo = n;
  }

  @override
  void initState() {
    super.initState();
    Db.pendentes.addListener(_aoMudarPendentes);
    Connectivity().checkConnectivity().then(_atualizar);
    _sub = Connectivity().onConnectivityChanged.listen(_atualizar);
  }

  void _atualizar(List<ConnectivityResult> r) {
    if (!mounted) return;
    setState(() => _online = r.isNotEmpty && !r.contains(ConnectivityResult.none));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    Db.pendentes.removeListener(_aoMudarPendentes);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Db.pendentes,
      builder: (context, n, _) {
        if (!widget.sempre && _online && n == 0 && !_enviou) return const SizedBox.shrink();
        final (Color cor, IconData icone, String texto) = !_online
            ? (
                Cores.tinta,
                Icons.cloud_off,
                n == 0
                    ? 'Sem sinal. Pode trabalhar: tudo fica salvo no aparelho.'
                    : 'Sem sinal. $n ${n == 1 ? 'lançamento guardado' : 'lançamentos guardados'} no aparelho.'
              )
            : n > 0
                ? (Cores.azul, Icons.cloud_upload, 'Enviando $n ${n == 1 ? 'lançamento' : 'lançamentos'} para a nuvem…')
                : (Cores.olivaClaro, Icons.cloud_done, _enviou ? 'Tudo enviado ✓ Os lançamentos já estão na nuvem.' : 'Tudo salvo na nuvem.');
        return Semantics(
          liveRegion: true,
          child: Container(
            width: double.infinity,
            color: cor,
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: widget.sempre ? 10 : 6),
            child: Row(children: [
              Icon(icone, color: Colors.white, size: widget.sempre ? 26 : 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(texto,
                    style: TextStyle(
                        color: Colors.white, fontSize: widget.sempre ? 16 : 14, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        );
      },
    );
  }
}
