// Avisos no celular: guarda o endereço de notificação deste aparelho em
// avisos_celular/{uid}. Quem monta e manda os avisos da véspera é o robô do
// GitHub (scripts/avisos_celular.py), pelo Firebase Cloud Messaging.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'db.dart';
import 'plataforma.dart';
import 'servicos_nuvem.dart';

DocumentReference<Map<String, dynamic>>? _doc() {
  final u = FirebaseAuth.instance.currentUser;
  return u == null ? null : Db.banco.collection('avisos_celular').doc(u.uid);
}

/// Situação dos avisos neste aparelho.
class SituacaoAvisosCelular {
  const SituacaoAvisosCelular(this.ligadoAqui, this.aparelhos);
  final bool ligadoAqui;

  /// Quantos aparelhos da conta recebem os avisos.
  final int aparelhos;
}

String? _tokenDaqui;

// O envio pelo token (HTTP v1) é o caminho testado no navegador; o novo
// register()/FID ainda é recente demais.
Future<String?> _token() async =>
    _tokenDaqui ??= await FirebaseMessaging.instance
        // ignore: deprecated_member_use
        .getToken(vapidKey: chaveVapid, serviceWorkerScriptPath: 'firebase-messaging-sw.js');

Future<SituacaoAvisosCelular> situacaoAvisosCelular() async {
  final d = _doc();
  if (d == null || !avisosCelularDisponiveis) return const SituacaoAvisosCelular(false, 0);
  final s = await d.get();
  final tokens = [for (final t in (s.data()?['tokens'] as List?) ?? const []) '$t'];
  String? aqui;
  // Só pergunta o token se a pessoa já deu a permissão (senão o navegador pede).
  try {
    final p = await FirebaseMessaging.instance.getNotificationSettings();
    if (p.authorizationStatus == AuthorizationStatus.authorized) aqui = await _token();
  } catch (_) {}
  return SituacaoAvisosCelular(s.data()?['ativo'] == true && aqui != null && tokens.contains(aqui), tokens.length);
}

/// Liga os avisos neste aparelho. Devolve uma mensagem de erro ou null.
Future<String?> ligarAvisosCelular() async {
  final d = _doc();
  if (d == null) return 'Entre na sua conta primeiro.';
  try {
    final p = await FirebaseMessaging.instance.requestPermission();
    if (p.authorizationStatus != AuthorizationStatus.authorized) {
      return 'O celular não deixou o Eito mandar avisos. Libere as notificações do Eito '
          'nas configurações do navegador ou do aparelho e tente de novo.';
    }
    final t = await _token();
    if (t == null || t.isEmpty) return 'Este aparelho não aceitou os avisos.';
    final s = await d.get();
    final tokens = {for (final x in (s.data()?['tokens'] as List?) ?? const []) '$x', t}.toList();
    // Até 10 aparelhos: os mais antigos saem primeiro.
    final ficam = tokens.length > 10 ? tokens.sublist(tokens.length - 10) : tokens;
    await Plataforma.comSinal(
        d.set({'ativo': true, 'tokens': ficam, 'atualizado_em': FieldValue.serverTimestamp()}));
    return null;
  } catch (e) {
    final m = '$e';
    if (m.contains('unsupported') || m.contains('not supported') || m.contains('messaging/')) {
      return 'Este navegador não recebe avisos. No iPhone, instale o Eito na tela de início '
          '(Compartilhar › Adicionar à Tela de Início) e abra por lá.';
    }
    return 'Não deu para ligar agora (precisa de internet).';
  }
}

/// Desliga os avisos neste aparelho (os outros aparelhos continuam).
Future<String?> desligarAvisosCelular() async {
  final d = _doc();
  if (d == null) return null;
  try {
    final t = await _token();
    final s = await d.get();
    final tokens = [for (final x in (s.data()?['tokens'] as List?) ?? const []) '$x']..remove(t);
    await Plataforma.comSinal(d.set(
        {'ativo': tokens.isNotEmpty, 'tokens': tokens, 'atualizado_em': FieldValue.serverTimestamp()}));
    return null;
  } catch (_) {
    return 'Não deu para desligar agora (precisa de internet).';
  }
}
