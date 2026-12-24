// Pagar o plano com Pix: escolhe mensal ou anual, gera o QR Code e espera a
// confirmação automática do Mercado Pago (ver lib/dados/cobranca.dart).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/cobranca.dart';
import '../dados/planos.dart';
import '../dados/plataforma.dart' show Plataforma, dataDe;
import '../tema.dart';
import '../util/util.dart';
import '../widgets/tela_escura.dart';

class PagarPixPage extends StatefulWidget {
  const PagarPixPage({super.key, required this.plano, this.gerar, this.situacao, this.conferir});

  final PlanoEito plano;

  /// Para testes e prévias: troca a chamada ao servidor.
  final Future<PixGerado> Function(String plano, String periodo)? gerar;
  final Stream<String> Function(String id)? situacao;
  final Future<String> Function(String id)? conferir;

  @override
  State<PagarPixPage> createState() => _PagarPixPageState();
}

class _PagarPixPageState extends State<PagarPixPage> {
  String _periodo = 'mensal';
  PixGerado? _pix;
  String _status = 'pending';
  bool _gerando = false, _conferindo = false;
  String? _erro;
  StreamSubscription<String>? _sub;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _gerar() async {
    setState(() {
      _gerando = true;
      _erro = null;
    });
    try {
      final pix = await (widget.gerar ?? Cobranca.gerarPix)(widget.plano.nome, _periodo);
      if (!mounted) return;
      _sub?.cancel();
      _sub = (widget.situacao ?? Cobranca.situacao)(pix.id).listen((s) {
        if (mounted) setState(() => _status = s);
      }, onError: (_) {});
      setState(() {
        _pix = pix;
        _status = 'pending';
      });
    } catch (e) {
      if (mounted) setState(() => _erro = '$e');
    } finally {
      if (mounted) setState(() => _gerando = false);
    }
  }

  Future<void> _conferir() async {
    final pix = _pix;
    if (pix == null) return;
    setState(() => _conferindo = true);
    try {
      final s = await (widget.conferir ?? Cobranca.conferir)(pix.id);
      if (!mounted) return;
      setState(() => _status = s);
      if (s != 'approved') avisar(context, 'O pagamento ainda não apareceu. Se já pagou, espere um minutinho.');
    } catch (e) {
      if (mounted) avisar(context, '$e');
    } finally {
      if (mounted) setState(() => _conferindo = false);
    }
  }

  String get _valorTexto => _periodo == 'anual' ? widget.plano.ano : widget.plano.mes;

  @override
  Widget build(BuildContext context) {
    final p = widget.plano;
    final pago = _status == 'approved';
    return Scaffold(
      appBar: AppBar(title: const Text('Pagar com Pix')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.titulo, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              Text('${p.resumoLimite[0].toUpperCase()}${p.resumoLimite.substring(1)} · ${p.versao} · equipe: ${p.resumoEquipe}'),
              const SizedBox(height: 14),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'mensal', label: Text('Mensal\nR\$ ${p.mes}', textAlign: TextAlign.center)),
                  ButtonSegment(value: 'anual', label: Text('Anual\nR\$ ${p.ano}', textAlign: TextAlign.center)),
                ],
                selected: {_periodo},
                onSelectionChanged: _pix != null || _gerando ? null : (v) => setState(() => _periodo = v.first),
              ),
              if (_periodo == 'anual')
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('No anual você paga 10 meses e usa 12.', style: TextStyle(color: Cores.sucesso)),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        if (pago)
          _Confirmado(plano: p)
        else if (_pix == null) ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: _gerando ? null : _gerar,
            icon: _gerando
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Icon(Icons.qr_code_2),
            label: Text(_gerando ? 'Gerando o Pix...' : 'Gerar Pix de R\$ $_valorTexto', style: const TextStyle(fontSize: 18)),
          ),
          if (_erro != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_erro!, style: const TextStyle(color: Cores.alerta, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 16),
          const Text('O plano muda sozinho assim que o Pix cair, normalmente em segundos. '
              'Seus animais e lançamentos continuam iguais.'),
        ] else
          _QrCode(pix: _pix!, status: _status, conferindo: _conferindo, onConferir: _conferir, onNovo: () {
            _sub?.cancel();
            setState(() => _pix = null);
          }),
      ]),
    );
  }
}

class _QrCode extends StatelessWidget {
  const _QrCode({required this.pix, required this.status, required this.conferindo, required this.onConferir, required this.onNovo});
  final PixGerado pix;
  final String status;
  final bool conferindo;
  final VoidCallback onConferir, onNovo;

  @override
  Widget build(BuildContext context) {
    final expirou = status == 'expired' || status == 'cancelled' || status == 'rejected';
    Widget? qr;
    try {
      if (pix.qrBase64.isNotEmpty) qr = SemEscurecer(child: Image.memory(base64Decode(pix.qrBase64), width: 240, height: 240, gaplessPlayback: true));
    } catch (_) {}
    final expira = pix.expiraEm;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          if (expirou) ...[
            const Icon(Icons.timer_off_outlined, size: 48, color: Cores.alerta),
            const SizedBox(height: 8),
            const Text('Este Pix venceu sem pagamento.', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            FilledButton(onPressed: onNovo, child: const Text('Gerar outro Pix')),
          ] else ...[
            const Text('Abra o app do seu banco, escolha Pix e leia o QR Code ou cole o código.', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            ?qr,
            const SizedBox(height: 8),
            Text('R\$ ${pix.valor.toStringAsFixed(2).replaceAll('.', ',')}',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            if (expira != null) Text('Vale até ${br(expira.toIso8601String())} às ${expira.hour}h${expira.minute.toString().padLeft(2, '0')}'),
            const SizedBox(height: 12),
            SelectableText(pix.copiaECola, maxLines: 2, style: const TextStyle(fontSize: 13, color: Colors.black54)),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: pix.copiaECola));
                if (context.mounted) avisar(context, 'Código Pix copiado. Cole no app do banco.');
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copiar código Pix (copia e cola)', style: TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 16),
            const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 10),
              Text('Esperando o pagamento...', style: TextStyle(fontWeight: FontWeight.w600)),
            ]),
            TextButton(onPressed: conferindo ? null : onConferir, child: const Text('Já paguei, conferir agora')),
          ],
        ]),
      ),
    );
  }
}

class _Confirmado extends StatelessWidget {
  const _Confirmado({required this.plano});
  final PlanoEito plano;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Map<String, dynamic>?>(
        valueListenable: Plataforma.conta,
        builder: (context, conta, _) {
          final ate = dataDe(conta?['plano_ate']);
          return Card(
            color: const Color(0xFFEAF2E6),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                const Icon(Icons.check_circle, size: 64, color: Cores.sucesso),
                const SizedBox(height: 8),
                const Text('Pagamento confirmado!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('Sua fazenda agora está no plano ${plano.titulo}${ate == null ? '' : ', válido até ${br(ate.toIso8601String())}'}. Obrigado!',
                    textAlign: TextAlign.center),
                const SizedBox(height: 14),
                FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Voltar')),
              ]),
            ),
          );
        },
      );
}
