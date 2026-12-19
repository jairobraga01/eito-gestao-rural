import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/avisos_celular.dart';
import '../dados/db.dart';
import '../dados/servicos_nuvem.dart';
import '../tema.dart';
import '../dados/plataforma.dart';
import '../util/util.dart';

/// Liga e desliga os avisos no celular (véspera das fases da IATF e das
/// vacinas) e o e-mail diário com partos, vacinas, parcelas e tarefas.
class AvisosEmailPage extends StatefulWidget {
  const AvisosEmailPage({super.key});

  @override
  State<AvisosEmailPage> createState() => _AvisosEmailPageState();
}

class _AvisosEmailPageState extends State<AvisosEmailPage> {
  bool? ativo;
  bool salvando = false;
  String? erro;

  // Avisos no celular.
  SituacaoAvisosCelular? celular;
  bool mudandoCelular = false;
  String? erroCelular;

  User? get _usuario => FirebaseAuth.instance.currentUser;
  DocumentReference<Map<String, dynamic>> get _doc => Db.banco.collection('avisos').doc(_usuario!.uid);

  @override
  void initState() {
    super.initState();
    if (_usuario == null) return;
    if (avisosCelularDisponiveis) {
      situacaoAvisosCelular().then((c) {
        if (mounted) setState(() => celular = c);
      }).catchError((Object _) {
        if (mounted) setState(() => celular = const SituacaoAvisosCelular(false, 0));
      });
    }
    _doc.get().then((s) {
      if (mounted) setState(() => ativo = s.data()?['ativo'] == true);
    }).catchError((Object _) {
      if (mounted) setState(() => ativo = false);
    });
  }

  Future<void> _mudar(bool v) async {
    final email = _usuario?.email;
    if (email == null || email.isEmpty) {
      setState(() => erro = 'Esta conta não tem e-mail.');
      return;
    }
    setState(() {
      salvando = true;
      erro = null;
    });
    if (v) {
      // As regras só deixam ligar com o e-mail confirmado: lê de novo a conta
      // (a pessoa pode ter confirmado depois de entrar) e renova o login.
      try {
        await _usuario?.reload();
        if (_usuario?.emailVerified == true) await _usuario?.getIdToken(true);
      } catch (_) {}
      if (_usuario?.emailVerified != true) {
        try {
          await _usuario?.sendEmailVerification();
        } catch (_) {}
        if (mounted) {
          setState(() {
            salvando = false;
            erro = 'Confirme primeiro o seu e-mail: mandamos um link para $email. '
                'Depois de tocar no link, volte aqui e ligue de novo.';
          });
        }
        return;
      }
    }
    try {
      await Plataforma.comSinal(_doc.set({'ativo': v, 'email': email, 'atualizado_em': FieldValue.serverTimestamp()}));
      ativo = v;
    } catch (e) {
      erro = 'Não deu para salvar agora (precisa de internet).';
    }
    if (mounted) setState(() => salvando = false);
  }

  Future<void> _mudarCelular(bool v) async {
    setState(() {
      mudandoCelular = true;
      erroCelular = null;
    });
    final falha = v ? await ligarAvisosCelular() : await desligarAvisosCelular();
    SituacaoAvisosCelular? nova;
    try {
      nova = await situacaoAvisosCelular();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      mudandoCelular = false;
      erroCelular = falha;
      celular = nova ?? celular;
    });
  }

  Widget _secaoCelular() {
    final c = celular;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.notifications_active_outlined, color: Cores.oliva),
            SizedBox(width: 8),
            Text('Avisos no celular', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 6),
          const Text(
            'Na véspera, por volta das 19h, o celular avisa o que tem para amanhã: fases da IATF (D0, D8, '
            'inseminação...), diagnóstico de gestação e vacinas ou remédios marcados. Se não houver nada, não avisa.',
            style: TextStyle(fontSize: 15, height: 1.35),
          ),
          const SizedBox(height: 4),
          const Text('No iPhone, só funciona com o Eito instalado na tela de início.',
              style: TextStyle(fontSize: 13, color: Colors.black54)),
          if (c == null)
            const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
          else
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: c.ligadoAqui,
              onChanged: mudandoCelular ? null : _mudarCelular,
              title: const Text('Receber neste aparelho', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(c.aparelhos == 0
                  ? 'Nenhum aparelho recebe ainda'
                  : '${c.aparelhos} ${c.aparelhos == 1 ? 'aparelho recebe' : 'aparelhos recebem'} os avisos'),
            ),
          if (erroCelular != null) Text(erroCelular!, style: const TextStyle(color: Cores.alerta)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = _usuario?.email ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Avisos')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (avisosCelularDisponiveis && Db.ehDono) ...[_secaoCelular(), gap],
        const Text('Avisos por e-mail', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text(
          'Todo dia de manhã cedo, o Eito manda para o seu e-mail o que precisa de atenção: partos previstos para a semana '
          '(e os atrasados), vacas para observar o retorno ao cio, bezerras para a vacina da brucelose, vacinas e remédios com a próxima aplicação chegando, parcelas vencendo ou vencidas e tarefas '
          'atrasadas. Se não houver nada, não manda.',
          style: TextStyle(fontSize: 16, height: 1.35),
        ),
        gap,
        if (!Db.ehDono)
          const Text('Só o dono da fazenda liga os avisos.', style: TextStyle(color: Cores.alerta))
        else if (ativo == null)
          const Center(child: CircularProgressIndicator())
        else
          SwitchListTile(
            value: ativo!,
            onChanged: salvando ? null : _mudar,
            title: const Text('Receber os avisos do dia', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('Para $email'),
          ),
        if (erro != null) Text(erro!, style: const TextStyle(color: Cores.alerta)),
      ]),
    );
  }
}
