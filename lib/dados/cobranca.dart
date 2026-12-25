// Cobrança dos planos por Pix (Mercado Pago).
//
// O app não fala direto com o Mercado Pago (a chave de lá é secreta): pede o
// Pix à função "pix" do Firebase (functions/index.js), que devolve o QR Code e
// o copia e cola. Quando o Mercado Pago avisa que o Pix foi pago, a função
// muda o plano da conta e o vencimento (contas/{uid}.plano_ate); o app vê na
// hora porque já escuta a conta (Plataforma.iniciarAvisos).
//
// Coleções:
//   sistema/cobranca  {ligada: bool, ligada_em}  o criador liga no Painel
//   cobrancas/{id}    o Pix pedido (id = número do pagamento no Mercado Pago)
import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'db.dart';
import 'planos.dart';
import 'plataforma.dart' show Plataforma, dataDe, planosPagos;

/// Endereço da função que gera e confere o Pix.
const urlFuncaoPix = 'https://southamerica-east1-caderneta-rebanho.cloudfunctions.net/pix';

/// Dias antes do vencimento em que o aviso começa a aparecer.
const diasAvisoVencimento = 7;

/// Dias depois do vencimento em que o plano não pago passa a valer como Fazenda Simples.
const diasParaRebaixar = 7;

class PixGerado {
  const PixGerado({required this.id, required this.valor, required this.copiaECola, required this.qrBase64, this.expiraEm});
  final String id;
  final double valor;
  final String copiaECola;
  final String qrBase64;
  final DateTime? expiraEm;

  factory PixGerado.deJson(Map<String, dynamic> j) => PixGerado(
        id: '${j['id']}',
        valor: (j['valor'] as num?)?.toDouble() ?? 0,
        copiaECola: '${j['qr'] ?? ''}',
        qrBase64: '${j['qr_base64'] ?? ''}',
        expiraEm: DateTime.tryParse('${j['expira_em'] ?? ''}')?.toLocal(),
      );
}

class Cobranca {
  Cobranca._();

  static FirebaseFirestore get _db => Db.banco;
  static DocumentReference<Map<String, dynamic>> get _chave => _db.collection('sistema').doc('cobranca');
  static CollectionReference<Map<String, dynamic>> get cobrancas => _db.collection('cobrancas');

  /// A cobrança por Pix está ligada? (enquanto não, o dono troca de plano livremente.)
  static final ligada = ValueNotifier<bool>(false);

  /// Quando a cobrança foi ligada (null = desligada).
  static DateTime? desde;
  static StreamSubscription<Object?>? _sub;

  static void escutar() {
    _sub?.cancel();
    _sub = _chave.snapshots().listen((s) {
      final sim = s.data()?['ligada'] == true;
      desde = sim ? dataDe(s.data()?['ligada_em']) : null;
      ligada.value = sim;
      Plataforma.recalcularPlano();
    },
        onError: (Object e) => debugPrint('Eito: cobrança: $e'));
  }

  static void parar() {
    _sub?.cancel();
    _sub = null;
    desde = null;
    ligada.value = false;
  }

  /// Painel do criador: liga ou desliga a cobrança para todos.
  static Future<void> ligar(bool sim) =>
      _chave.set({'ligada': sim, if (sim) 'ligada_em': FieldValue.serverTimestamp()}, SetOptions(merge: true));

  static Future<Map<String, dynamic>> _chamar(Map<String, Object?> corpo, {http.Client? cliente}) async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) throw const CobrancaErro('Entre na sua conta de novo.');
    final c = cliente ?? http.Client();
    try {
      final r = await c
          .post(Uri.parse(urlFuncaoPix),
              headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'}, body: jsonEncode(corpo))
          .timeout(const Duration(seconds: 30));
      final j = (jsonDecode(utf8.decode(r.bodyBytes)) as Map).cast<String, dynamic>();
      if (r.statusCode != 200) throw CobrancaErro('${j['erro'] ?? 'Não foi possível gerar o Pix agora.'}');
      return j;
    } on CobrancaErro {
      rethrow;
    } catch (_) {
      throw const CobrancaErro('Sem internet ou o servidor não respondeu. Tente de novo.');
    } finally {
      if (cliente == null) c.close();
    }
  }

  /// Pede um Pix do [plano] no [periodo] ('mensal' ou 'anual').
  static Future<PixGerado> gerarPix(String plano, String periodo) async =>
      PixGerado.deJson(await _chamar({'acao': 'criar', 'plano': plano, 'periodo': periodo}));

  /// Pede ao servidor para conferir no Mercado Pago (se o aviso automático atrasar).
  static Future<String> conferir(String id) async => '${(await _chamar({'acao': 'conferir', 'id': id}))['status']}';

  /// Acompanha o Pix até ser pago ('pending', 'approved', 'cancelled', 'expired'...).
  static Stream<String> situacao(String id) =>
      cobrancas.doc(id).snapshots().map((s) => '${s.data()?['status'] ?? 'pending'}');
}

class CobrancaErro implements Exception {
  const CobrancaErro(this.mensagem);
  final String mensagem;
  @override
  String toString() => mensagem;
}

/// Dias até o plano pago vencer (negativo = já venceu); null se não tem vencimento.
int? diasParaVencer(Map<String, dynamic>? conta, DateTime agora) {
  if (conta == null || !planosPagos.contains(conta['plano'])) return null;
  final fim = dataDe(conta['plano_ate']);
  if (fim == null) return null;
  final hoje = DateTime(agora.year, agora.month, agora.day);
  return DateTime(fim.year, fim.month, fim.day).difference(hoje).inDays;
}

/// Dia em que o plano pago sem pagamento passa a valer como Fazenda Simples:
/// 7 dias depois do vencimento ou de a cobrança ser ligada ([cobrancaDesde]), o
/// que for mais tarde, para ninguém cair no dia em que o criador liga a chave.
/// null = não rebaixa: cobrança desligada, plano que já é o Simples, teste,
/// cortesia ou plano dado pelo criador sem data de fim.
DateTime? dataRebaixamento(Map<String, dynamic>? conta, DateTime? cobrancaDesde) {
  if (conta == null || cobrancaDesde == null || !planosPagos.contains(conta['plano'])) return null;
  if (PlanoEito.de(conta['plano']) == PlanoEito.simples) return null;
  final fim = dataDe(conta['plano_ate']);
  if (fim == null && conta['plano_concedido_em'] != null) return null;
  final base = fim == null || cobrancaDesde.isAfter(fim) ? cobrancaDesde : fim;
  return DateTime(base.year, base.month, base.day + diasParaRebaixar);
}

/// O plano não foi pago e já vale como Fazenda Simples? A conta guarda o plano
/// contratado: ao pagar, ele volta na hora.
bool planoRebaixado(Map<String, dynamic>? conta, DateTime agora, DateTime? cobrancaDesde) {
  final dia = dataRebaixamento(conta, cobrancaDesde);
  return dia != null && !agora.isBefore(dia);
}

/// Texto do aviso de vencimento no painel (null = sem aviso). Só com a cobrança
/// ligada: plano perto de vencer, vencido, ou plano pago escolhido sem pagamento.
String? avisoVencimento(Map<String, dynamic>? conta, DateTime agora,
    {required bool cobrancaLigada, DateTime? cobrancaDesde}) {
  if (!cobrancaLigada || conta == null) return null;
  final plano = conta['plano'];
  if (!planosPagos.contains(plano)) return null;
  final titulo = PlanoEito.de(plano).titulo;
  final dias = diasParaVencer(conta, agora);
  if (planoRebaixado(conta, agora, cobrancaDesde)) {
    return 'O $titulo ${dias == null ? 'não foi pago' : 'venceu'} e a fazenda passou para o ${PlanoEito.simples.titulo}. '
        'Seus dados continuam guardados. Pague com Pix em Menu › Meu plano (toque aqui) para voltar.';
  }
  final cai = dataRebaixamento(conta, cobrancaDesde);
  final prazo = cai == null
      ? ''
      : ' Sem pagamento, a fazenda passa para o ${PlanoEito.simples.titulo} em '
          '${'${cai.day}'.padLeft(2, '0')}/${'${cai.month}'.padLeft(2, '0')}.';
  if (dias == null) {
    return conta['plano_concedido_em'] != null
        ? null
        : 'O $titulo ainda não foi pago. Pague com Pix em Menu › Meu plano (toque aqui) para continuar usando.$prazo';
  }
  if (dias > diasAvisoVencimento) return null;
  if (dias > 1) return 'Seu $titulo vence em $dias dias. Renove com Pix em Menu › Meu plano (toque aqui).';
  if (dias == 1) return 'Seu $titulo vence amanhã. Renove com Pix em Menu › Meu plano (toque aqui).';
  if (dias == 0) return 'Seu $titulo vence hoje. Renove com Pix em Menu › Meu plano (toque aqui).';
  return 'Seu $titulo venceu há ${-dias} dia(s). Renove com Pix em Menu › Meu plano (toque aqui).$prazo';
}
