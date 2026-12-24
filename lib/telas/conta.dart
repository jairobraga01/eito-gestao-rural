// Minha conta: trocar senha, trocar e-mail e excluir a conta com todos os dados.
//
// O Firebase só deixa mudar senha, e-mail ou excluir a conta logo depois de
// um login recente; por isso cada ação pede a senha atual antes (reautenticação).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../dados/db.dart';
import '../dados/equipe.dart';
import '../tema.dart';
import '../util/util.dart';
import '../dados/planos.dart' show planoAtual;
import 'base.dart' show encerrarSessao, sairDaConta;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class TelaConta extends StatefulWidget {
  const TelaConta({super.key});

  @override
  State<TelaConta> createState() => _TelaContaState();
}

class _TelaContaState extends State<TelaConta> {
  bool _ocupado = false;

  User? get _usuario => FirebaseAuth.instance.currentUser;

  /// Pede a senha atual e reautentica. Devolve false se cancelou ou errou.
  Future<bool> _reautenticar() async {
    final u = _usuario;
    if (u?.email == null) return false;
    final senha = await _pedirTexto('Confirme sua senha atual', 'Senha atual', senha: true);
    if (senha == null || senha.isEmpty) return false;
    try {
      await u!.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: senha));
      return true;
    } on FirebaseAuthMultiFactorException catch (e) {
      // Conta com verificação em duas etapas: pede o código do app autenticador.
      final hint = e.resolver.hints.whereType<TotpMultiFactorInfo>().firstOrNull;
      if (hint == null) {
        if (mounted) avisar(context, 'Esta conta usa um segundo passo que o Eito ainda não aceita.');
        return false;
      }
      final cod = await _pedirTexto('Verificação em duas etapas', 'Código de 6 dígitos do app autenticador',
          numero: true);
      if (cod == null || cod.trim().isEmpty) return false;
      try {
        await e.resolver.resolveSignIn(await TotpMultiFactorGenerator.getAssertionForSignIn(hint.uid, cod.trim()));
        return true;
      } on FirebaseAuthException catch (x) {
        if (mounted) {
          avisar(context, x.code == 'invalid-verification-code' ? 'Código errado ou vencido.' : mensagemConta(x));
        }
        return false;
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) avisar(context, mensagemConta(e));
      return false;
    }
  }

  Future<void> _executar(Future<void> Function() acao) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await acao();
    } on FirebaseAuthException catch (e) {
      if (mounted) avisar(context, mensagemConta(e));
    } catch (e) {
      if (mounted) avisar(context, 'Não foi possível concluir: $e');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _trocarSenha() => _executar(() async {
        final nova = await _pedirTexto('Nova senha', 'Nova senha (mínimo 6 caracteres)', senha: true);
        if (nova == null || nova.isEmpty) return;
        if (nova.length < 6) {
          if (mounted) avisar(context, 'A senha precisa ter pelo menos 6 caracteres.');
          return;
        }
        if (!await _reautenticar()) return;
        await _usuario!.updatePassword(nova);
        if (mounted) avisar(context, 'Senha alterada.');
      });

  Future<void> _trocarEmail() => _executar(() async {
        final novo = (await _pedirTexto('Novo e-mail', 'Novo e-mail', email: true))?.trim();
        if (novo == null || novo.isEmpty) return;
        if (!await _reautenticar()) return;
        await _usuario!.verifyBeforeUpdateEmail(novo);
        if (mounted) {
          avisar(context, 'Enviamos um link para $novo. O e-mail muda quando você abrir o link.');
        }
      });

  /// Fatores de segundo passo já ativados nesta conta.
  List<MultiFactorInfo> _fatores = const [];

  @override
  void initState() {
    super.initState();
    _carregarFatores();
  }

  Future<void> _carregarFatores() async {
    try {
      final f = await _usuario?.multiFactor.getEnrolledFactors() ?? const [];
      if (mounted) setState(() => _fatores = f);
    } catch (_) {
      // Sem internet ou recurso desligado: a tela segue sem o estado.
    }
  }

  Future<void> _duasEtapas() => _executar(() async {
        // Lê a conta de novo: quem confirmou o e-mail com o app aberto ficaria
        // preso no "confirme seu e-mail".
        try {
          await _usuario?.reload().timeout(const Duration(seconds: 5));
        } catch (_) {}
        final u = FirebaseAuth.instance.currentUser ?? _usuario!;
        if (!mounted) return;
        if (_fatores.isNotEmpty) {
          if (!await confirmar(context, 'Desligar a verificação em duas etapas?',
              'A conta volta a entrar só com e-mail e senha.',
              ok: 'Desligar')) {
            return;
          }
          if (!await _reautenticar()) return;
          await u.multiFactor.unenroll(factorUid: _fatores.first.uid);
          await _carregarFatores();
          if (mounted) avisar(context, 'Verificação em duas etapas desligada.');
          return;
        }
        if (!u.emailVerified) {
          await u.sendEmailVerification();
          if (mounted) {
            avisar(context, 'Primeiro confirme seu e-mail: enviamos um link para ${u.email}. Depois volte aqui.');
          }
          return;
        }
        if (!await _reautenticar()) return;
        final segredo = await TotpMultiFactorGenerator.generateSecret(await u.multiFactor.getSession());
        final url = await segredo.generateQrCodeUrl(accountName: u.email, issuer: 'Eito');
        if (!mounted) return;
        final codigo = await showDialog<String>(
          context: context,
          builder: (c) {
            final ctrl = TextEditingController();
            return AlertDialog(
              title: const Text('Ligar a verificação em duas etapas'),
              content: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('1. Instale um app autenticador (Google Authenticator, Microsoft Authenticator ou Authy).'),
                  gap,
                  const Text('2. Neste celular, toque em "Abrir no autenticador". Em outro aparelho, copie a chave e digite no app.'),
                  gap,
                  FilledButton.icon(
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Abrir no autenticador'),
                    onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.copy),
                    label: const Text('Copiar a chave'),
                    onPressed: () => Clipboard.setData(ClipboardData(text: segredo.secretKey)),
                  ),
                  gap,
                  const Text('3. Digite o código de 6 dígitos que o app mostrar:'),
                  TextField(controller: ctrl, keyboardType: TextInputType.number, maxLength: 6),
                ]),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
                FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Ligar')),
              ],
            );
          },
        );
        if (codigo == null || codigo.trim().isEmpty) return;
        final prova = await TotpMultiFactorGenerator.getAssertionForEnrollment(segredo, codigo.trim());
        await u.multiFactor.enroll(prova, displayName: 'App autenticador');
        await _carregarFatores();
        if (mounted) avisar(context, 'Verificação em duas etapas ligada. No próximo login o Eito pede o código.');
      });

  Future<void> _excluirConta() => _executar(() async {
        final ok = await confirmar(
          context,
          'Excluir a conta?',
          'Todos os dados (propriedades, animais, lotes, pesagens, sanidade, reprodução, vendas) '
              'serão apagados para sempre, em todos os aparelhos. Faça um Backup antes, se quiser guardar.',
          ok: 'Continuar',
        );
        if (!ok || !mounted) return;
        final digitado = await _pedirTexto('Para confirmar, digite EXCLUIR', 'EXCLUIR');
        if (digitado?.trim().toUpperCase() != 'EXCLUIR') return;
        if (!await _reautenticar()) return;
        final u = _usuario!;
        if (Equipe.atual != null) await Equipe.sair(u.uid, u.email ?? '');
        await apagarDadosDoUsuario(u.uid);
        await encerrarSessao(sair: false);
        await u.delete();
        // O login volta sozinho: main.dart escuta authStateChanges().
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      });

  Future<void> _sairDaEquipe() => _executar(() async {
        final a = Equipe.atual!;
        final ok = await confirmar(
          context,
          'Sair da equipe?',
          'Você deixa de ver os dados da fazenda de ${a.donoNome}. Para voltar, o dono precisa convidar de novo.',
          ok: 'Sair da equipe',
        );
        if (!ok) return;
        final u = _usuario!;
        await Equipe.sair(u.uid, u.email ?? '');
        await encerrarSessao();
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      });

  Future<String?> _pedirTexto(String titulo, String rotulo, {bool senha = false, bool email = false, bool numero = false}) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(titulo),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          obscureText: senha,
          keyboardType: email
              ? TextInputType.emailAddress
              : numero
                  ? TextInputType.number
                  : TextInputType.text,
          decoration: InputDecoration(labelText: rotulo),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('OK')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = _usuario?.email ?? '';
    final peao = ehLoginDePeao(email);
    final acesso = Equipe.atual;
    final funcao = Db.ehDono ? 'Dono' : (papeis[acesso?.papel] ?? 'Equipe');
    final duasEtapas = _fatores.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Dados e senha da conta')),
      body: AbsorbPointer(
        absorbing: _ocupado,
        child: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
          if (_ocupado) const LinearProgressIndicator(),
          // Quem está entrando: e-mail, função e plano.
          _CartaoTopo(email: email, funcao: funcao, plano: planoAtual().titulo),
          if (acesso != null)
            _Grupo('Equipe', const Color(0xFF00838F), [
              _ItemConta(
                Icons.group_outlined,
                const Color(0xFF00838F),
                '$funcao na fazenda de ${acesso.donoNome.isEmpty ? 'outra conta' : acesso.donoNome}',
                descricaoPapel[acesso.papel],
              ),
              _ItemConta(Icons.group_remove_outlined, Cores.alerta, 'Sair da equipe', 'Você deixa de ver esta fazenda.',
                  onTap: _sairDaEquipe),
            ]),
          _Grupo('Senha e segurança', const Color(0xFF2E7D32), [
            _ItemConta(Icons.lock_reset, const Color(0xFF2E7D32), 'Trocar a senha', 'Pede a senha atual e a nova.',
                onTap: _trocarSenha),
            // Quem é da equipe entra pelo convite do e-mail: trocar o e-mail tira a pessoa da fazenda.
            if (!peao && acesso == null)
              _ItemConta(Icons.alternate_email, const Color(0xFF1565C0), 'Trocar o e-mail',
                  'Você confirma pelo link enviado ao novo e-mail.',
                  onTap: _trocarEmail),
            if (!peao)
              _ItemConta(
                Icons.verified_user_outlined,
                const Color(0xFF6A1B9A),
                'Verificação em duas etapas',
                duasEtapas ? 'Pede o código do app autenticador ao entrar. Toque para desligar.'
                    : 'Mais segurança: pede um código do celular ao entrar.',
                selo: duasEtapas ? ('Ligada', const Color(0xFF2E7D32)) : ('Desligada', const Color(0xFFE65100)),
                onTap: _duasEtapas,
              ),
          ]),
          _Grupo('Privacidade', const Color(0xFF455A64), [
            _ItemConta(Icons.privacy_tip_outlined, const Color(0xFF455A64), 'Política de Privacidade',
                'Que dados o Eito guarda e como apagar.',
                onTap: () => launchUrl(Uri.parse('https://eitogestao.com.br/privacidade.html'),
                    mode: LaunchMode.externalApplication)),
          ]),
          const SizedBox(height: 4),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Cores.alerta,
              side: BorderSide(color: Cores.alerta.withValues(alpha: 0.5)),
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            icon: const Icon(Icons.logout),
            label: const Text('Sair da conta'),
            onPressed: () => sairDaConta(context),
          ),
          const SizedBox(height: 28),
          // Excluir fica separado, no fim, em vermelho: não dá para desfazer.
          Card(
            margin: EdgeInsets.zero,
            color: const Color(0xFFFDECEA),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Cores.alerta.withValues(alpha: 0.35)),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              leading: const Icon(Icons.delete_forever, color: Cores.alerta, size: 30),
              title: Text(acesso == null ? 'Excluir a conta e todos os dados' : 'Excluir a minha conta',
                  style: const TextStyle(color: Cores.alerta, fontWeight: FontWeight.w800, fontSize: 16)),
              subtitle: const Text('Não dá para desfazer. Precisa de internet.'),
              onTap: _excluirConta,
            ),
          ),
        ]),
      ),
    );
  }
}

/// Cartão verde do topo: letra do e-mail, e-mail, função e plano.
class _CartaoTopo extends StatelessWidget {
  const _CartaoTopo({required this.email, required this.funcao, required this.plano});
  final String email, funcao, plano;

  @override
  Widget build(BuildContext context) {
    final letra = email.isEmpty ? '?' : email.characters.first.toUpperCase();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Cores.olivaEscuro, Cores.oliva]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(children: [
        CircleAvatar(
          radius: 30,
          backgroundColor: Colors.white,
          child: Text(letra, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Cores.olivaEscuro)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Você entra com', style: TextStyle(color: Colors.white70, fontSize: 13)),
            Text(email, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              _Selo(Icons.person_outline, funcao),
              _Selo(Icons.workspace_premium_outlined, plano),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _Selo extends StatelessWidget {
  const _Selo(this.icone, this.texto);
  final IconData icone;
  final String texto;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: 16, color: Colors.white),
          const SizedBox(width: 4),
          Text(texto, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
        ]),
      );
}

/// Grupo da tela: título colorido e cartão branco com os itens.
class _Grupo extends StatelessWidget {
  const _Grupo(this.titulo, this.cor, this.itens);
  final String titulo;
  final Color cor;
  final List<Widget> itens;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Text(titulo.toUpperCase(),
                style: TextStyle(color: cor, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1)),
          ),
          Card(
            margin: EdgeInsets.zero,
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (final (i, item) in itens.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 72),
                item,
              ],
            ]),
          ),
        ]),
      );
}

/// Item com ícone num círculo colorido, texto de ajuda e selo opcional (Ligada/Desligada).
class _ItemConta extends StatelessWidget {
  const _ItemConta(this.icone, this.cor, this.titulo, this.subtitulo, {this.onTap, this.selo});
  final IconData icone;
  final Color cor;
  final String titulo;
  final String? subtitulo;
  final VoidCallback? onTap;
  final (String, Color)? selo;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: cor.withValues(alpha: 0.12),
          child: Icon(icone, color: cor),
        ),
        title: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
          Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          if (selo case (final texto, final corSelo))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: corSelo, borderRadius: BorderRadius.circular(10)),
              child: Text(texto, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
            ),
        ]),
        subtitle: subtitulo == null || subtitulo!.isEmpty ? null : Text(subtitulo!),
        trailing: onTap == null ? null : const Icon(Icons.chevron_right),
        onTap: onTap,
      );
}

/// Apaga todos os documentos de usuarios/{uid}/{tabela} (inclusive as fotos),
/// os pedidos de cotação da conta e o próprio usuarios/{uid}.
Future<void> apagarDadosDoUsuario(String uid) async {
  final banco = FirebaseFirestore.instance;
  final raiz = banco.collection('usuarios').doc(uid);
  await Equipe.apagarTudo(uid);
  Future<void> apagar(List<QueryDocumentSnapshot> docs) async {
    // Um lote do Firestore aceita no máximo 500 operações.
    for (var i = 0; i < docs.length; i += 400) {
      final lote = banco.batch();
      for (final d in docs.skip(i).take(400)) {
        lote.delete(d.reference);
      }
      await lote.commit();
    }
  }

  // Páginas públicas primeiro (vitrine com o telefone, fichas do QR) e os
  // pedidos de cotação: depois de apagada a conta, ninguém mais tiraria do ar.
  for (final publica in ['vitrines', 'rastreio', 'pedidos_cotacao']) {
    try {
      await apagar((await banco
              .collection(publica)
              .where('dono', isEqualTo: uid)
              .get(const GetOptions(source: Source.server)))
          .docs);
    } catch (_) {
      // Membro da equipe não tem páginas próprias; a regra pode negar a consulta.
    }
  }
  // Tabelas, fotos e documentos da fazenda (CAR, CCIR, matrícula...).
  for (final t in [...Db.tabelas, 'fotos', 'documentos']) {
    await apagar((await raiz.collection(t).get(const GetOptions(source: Source.server))).docs);
  }
  try {
    await banco.collection('avisos').doc(uid).delete();
  } catch (_) {}
  await raiz.delete();
}

String mensagemConta(FirebaseAuthException e) => switch (e.code) {
      'wrong-password' || 'invalid-credential' => 'Senha atual incorreta.',
      'invalid-email' => 'E-mail inválido.',
      'email-already-in-use' => 'Já existe uma conta com este e-mail.',
      'weak-password' => 'A senha precisa ter pelo menos 6 caracteres.',
      'requires-recent-login' => 'Por segurança, saia e entre de novo antes de fazer isso.',
      'network-request-failed' => 'Sem internet. Esta ação precisa de sinal.',
      'too-many-requests' => 'Muitas tentativas. Aguarde alguns minutos.',
      _ => 'Não foi possível concluir (${e.code}).',
    };
