// Equipe: várias pessoas trabalhando na mesma fazenda, cada uma com a sua conta.
//
// Os dados ficam sempre em usuarios/{dono}. O dono convida pelo e-mail ou cria
// um login de peão (usuário e senha, sem e-mail de verdade):
// - convites/{email}/de/{dono}: quem convidou, nome e papel. O convidado lista
//   os seus ao entrar. Cada dono tem o seu documento: ninguém "prende" o e-mail
//   de outra pessoa criando um convite antes do dono verdadeiro.
// - usuarios/{dono}/convites_enviados/{email}: cópia para o dono listar os pendentes.
// - convites/{email}: formato antigo (até dez/2026). Ainda é lido e apagado,
//   mas não é mais criado.
// - usuarios/{dono}/equipe/{uid}: quem faz parte e o papel. É isso que as regras
//   do Firestore conferem para liberar a leitura e a gravação dos dados do dono.
// Papéis: gerente (tudo, menos a equipe) e peão (serviço de campo, sem financeiro).
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db.dart';

const papeis = {
  'gerente': 'Gerente',
  'peao': 'Peão',
  'veterinario': 'Veterinário',
  'zootecnista': 'Zootecnista',
  'contador': 'Contador',
};

/// O que cada papel pode fazer (mostrado na tela da equipe).
const descricaoPapel = {
  'gerente': 'Vê e lança tudo, menos a equipe.',
  'peao': 'Lança o serviço de campo (curral, pesagem, sanidade, reprodução, pasto, chuva e tarefas). '
      'Não vê o financeiro e só apaga o que ele mesmo lançou.',
  'veterinario': 'Lança a reprodução e a sanidade (inseminação, protocolos, sêmen, diagnóstico, ECC e aplicações) '
      'e vê o rebanho. Não vê o financeiro e só apaga o que ele mesmo lançou.',
  'zootecnista': 'Lança a dieta do cocho, o estoque de insumos, as fórmulas de ração e as pesagens, e vê o rebanho. '
      'Não vê o financeiro e só apaga o que ele mesmo lançou.',
  'contador': 'Lança no financeiro (contas, custos, dívidas, contatos, patrimônio e dados fiscais) e gera os '
      'relatórios e as exportações (Imposto de Renda da atividade rural, LCDPR, GTA e planilhas). '
      'Vê as compras e as vendas sem alterar, não mexe no rebanho e só apaga o que ele mesmo lançou.',
};

/// Domínio dos logins de peão (não recebe e-mail; serve só para entrar).
const dominioPeao = 'peao.eitogestao.com.br';

/// No login, quem digita só o usuário (sem @) é peão.
String emailDoLogin(String digitado) {
  final t = digitado.trim();
  return t.contains('@') ? t : '${t.toLowerCase()}@$dominioPeao';
}

bool ehLoginDePeao(String? email) => (email ?? '').toLowerCase().endsWith('@$dominioPeao');

/// Usuário do peão a partir do nome: primeiro nome sem acento + 4 números.
String usuarioPeao(String nome, [Random? rnd]) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ', para = 'aaaaaeeeeiiiiooooouuuucn';
  var base = '';
  for (final c in (nome.trim().split(RegExp(r'\s+')).first).toLowerCase().split('')) {
    final i = de.indexOf(c);
    final x = i >= 0 ? para[i] : c;
    if (RegExp('[a-z0-9]').hasMatch(x)) base += x;
  }
  if (base.isEmpty) base = 'peao';
  return '$base${1000 + (rnd ?? Random()).nextInt(9000)}';
}

/// Onde a pessoa trabalha, quando entrou por convite.
class Acesso {
  const Acesso({required this.dono, required this.papel, required this.nome, this.donoNome = '', this.fazendas});
  final String dono;
  final String papel;
  final String nome;
  final String donoNome;

  /// Fazendas que a pessoa pode abrir (null = todas).
  final List<int>? fazendas;
}

List<int>? _fazendas(Object? v) => v is List && v.isNotEmpty ? [for (final x in v) if (x is num) x.toInt()] : null;

/// Pessoa da equipe (já entrou) ou convite ainda não usado.
class Membro {
  const Membro(
      {required this.email, required this.nome, required this.papel, this.uid, this.usuario, this.pausado = false, this.fazendas});
  final String email;
  final String nome;
  final String papel;
  final String? uid; // null: ainda não entrou
  final String? usuario; // login de peão
  final bool pausado; // o dono pausou o acesso (férias, afastamento)
  final List<int>? fazendas; // só estas fazendas (null = todas)
  bool get pendente => uid == null;
}

class Equipe {
  Equipe._();

  static FirebaseFirestore get _banco => Db.banco;
  /// Convite no formato antigo (convites/{email}).
  static DocumentReference<Map<String, dynamic>> _convite(String email) =>
      _banco.collection('convites').doc(email.trim().toLowerCase());

  /// Convites deste e-mail, um por dono.
  static CollectionReference<Map<String, dynamic>> _convitesDe(String email) =>
      _banco.collection('convites').doc(email.trim().toLowerCase()).collection('de');

  static DocumentReference<Map<String, dynamic>> _conviteDoDono(String email, String dono) =>
      _convitesDe(email).doc(dono);

  static DocumentReference<Map<String, dynamic>> _enviado(String dono, String email) =>
      _banco.collection('usuarios').doc(dono).collection('convites_enviados').doc(email.trim().toLowerCase());

  /// Apaga o convite em todos os formatos (o que não existir ou não puder, fica).
  static Future<void> _apagarConvite(String email, String dono, {bool copia = true}) async {
    for (final ref in [_conviteDoDono(email, dono), if (copia) _enviado(dono, email)]) {
      try {
        await ref.delete();
      } catch (_) {}
    }
    try {
      final antigo = await _convite(email).get();
      if (antigo.exists && antigo.data()?['dono'] == dono) await _convite(email).delete();
    } catch (_) {}
  }

  /// Lê o convite deste e-mail: os novos (um por dono) e o antigo. Prefere o
  /// dono em cuja equipe a pessoa já está; senão, o mais recente.
  static Future<Map<String, dynamic>?> _lerConvite(String uid, String email) async {
    final achados = <Map<String, dynamic>>[];
    Object? erro;
    try {
      achados.addAll([for (final d in (await _convitesDe(email).get()).docs) d.data()]);
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') erro = e;
    }
    try {
      final antigo = (await _convite(email).get()).data();
      if (antigo != null && !achados.any((c) => c['dono'] == antigo['dono'])) achados.add(antigo);
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') erro ??= e;
    }
    if (achados.isEmpty) {
      if (erro != null) throw erro;
      return null;
    }
    achados.sort((a, b) => '${b['criado_em'] ?? ''}'.compareTo('${a['criado_em'] ?? ''}'));
    for (final c in achados) {
      final dono = c['dono'] as String?;
      if (dono == null || dono == uid) continue;
      try {
        if ((await _equipe(dono).doc(uid).get()).exists) return c;
      } catch (_) {}
    }
    return achados.firstWhere((c) => c['dono'] != uid, orElse: () => achados.first);
  }
  static CollectionReference<Map<String, dynamic>> _equipe(String dono) =>
      _banco.collection('usuarios').doc(dono).collection('equipe');

  /// Acesso atual (null quando a pessoa usa os próprios dados).
  static Acesso? atual;

  /// Procura um convite para quem entrou. Na primeira vez, entra na equipe,
  /// mas só depois que a pessoa aceita (quando [aceitar] é informado):
  /// assim ninguém é posto na fazenda de outro sem saber.
  static Future<Acesso?> procurarAcesso(String uid, String? email,
      {Future<bool> Function(String donoNome, String papel)? aceitar}) async {
    atual = null;
    if (email == null || email.isEmpty) return null;
    final Map<String, dynamic>? c;
    try {
      c = await _lerConvite(uid, email);
    } on FirebaseException catch (e) {
      if (ehLoginDePeao(email)) rethrow;
      // Sem sinal: usa o último acesso conhecido, para não abrir a conta errada.
      final guardado = await _ultimo(uid);
      if (guardado == false) rethrow; // nunca abriu neste aparelho: tentar de novo
      debugPrint('Eito: não deu para ver o convite: $e');
      return atual = guardado is Acesso ? guardado : null;
    }
    final dono = c?['dono'] as String?;
    if (c == null || dono == null || dono == uid) {
      await _lembrar(uid, null);
      return null;
    }
    final ref = _equipe(dono).doc(uid);
    var m = (await ref.get()).data();
    if (m == null) {
      if (aceitar != null && c['uid'] == null) {
        final ok = await aceitar('${c['dono_nome'] ?? ''}', '${c['papel'] ?? ''}');
        if (!ok) {
          // Recusou: apaga o convite para não perguntar de novo.
          await _apagarConvite(email, dono, copia: false);
          await _lembrar(uid, null);
          return null;
        }
      }
      m = {
        'uid': uid,
        'email': email.toLowerCase(),
        'nome': c['nome'] ?? email,
        'papel': c['papel'],
        if (c['usuario'] != null) 'usuario': c['usuario'],
        if (_fazendas(c['fazendas']) != null) 'fazendas': c['fazendas'],
        'desde': DateTime.now().toIso8601String(),
      };
      await ref.set(m);
    }
    if (m['pausado'] == true) {
      final quem = '${c['dono_nome'] ?? ''}'.trim();
      throw 'Seu acesso ${quem.isEmpty ? 'a esta fazenda' : 'à fazenda de $quem'} está pausado. Fale com o dono.';
    }
    final a = Acesso(
      dono: dono,
      papel: '${m['papel']}',
      nome: '${m['nome'] ?? email}',
      donoNome: '${c['dono_nome'] ?? ''}',
      fazendas: _fazendas(m['fazendas']),
    );
    await _lembrar(uid, a);
    return atual = a;
  }

  static Future<void> _lembrar(String uid, Acesso? a) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('acesso_$uid',
          a == null
              ? ''
              : jsonEncode({'dono': a.dono, 'papel': a.papel, 'nome': a.nome, 'dono_nome': a.donoNome, 'fazendas': a.fazendas}));
    } catch (_) {}
  }

  /// Último acesso guardado: um [Acesso], null (usa os próprios dados) ou false (nada guardado).
  static Future<Object?> _ultimo(String uid) async {
    try {
      final t = (await SharedPreferences.getInstance()).getString('acesso_$uid');
      if (t == null) return false;
      if (t.isEmpty) return null;
      final j = jsonDecode(t) as Map<String, dynamic>;
      return Acesso(
          dono: '${j['dono']}', papel: '${j['papel']}', nome: '${j['nome']}', donoNome: '${j['dono_nome'] ?? ''}',
          fazendas: _fazendas(j['fazendas']));
    } catch (_) {
      return null;
    }
  }

  /// Convida pelo e-mail. A pessoa cria a conta com esse e-mail, confirma e entra.
  static Future<void> convidar({
    required String dono,
    required String donoNome,
    required String email,
    required String nome,
    required String papel,
    String? uid,
    String? usuario,
    List<int>? fazendas,
    bool pausado = false,
  }) async {
    final so = fazendas == null || fazendas.isEmpty ? null : fazendas;
    final e = email.trim().toLowerCase();
    final convite = {
      'dono': dono,
      'dono_nome': donoNome,
      'email': e,
      'nome': nome.trim(),
      'papel': papel,
      if (uid != null) 'uid': uid,
      if (usuario != null) 'usuario': usuario,
      if (so != null) 'fazendas': so,
      'criado_em': DateTime.now().toIso8601String(),
    };
    // Um documento por dono: o convite de outra fazenda para o mesmo e-mail não atrapalha.
    await _conviteDoDono(e, dono).set(convite);
    await _enviado(dono, e).set(convite);
    // Convite antigo deste dono para o mesmo e-mail: sai, para não ficar em dobro.
    try {
      final antigo = await _convite(e).get();
      if (antigo.exists && antigo.data()?['dono'] == dono) await _convite(e).delete();
    } catch (_) {}
    // Login de peão: o dono já sabe o uid e põe a pessoa na equipe direto.
    if (uid != null) {
      await _equipe(dono).doc(uid).set({
        'uid': uid,
        'email': e,
        'nome': nome.trim(),
        'papel': papel,
        if (usuario != null) 'usuario': usuario,
        if (so != null) 'fazendas': so,
        if (pausado) 'pausado': true,
        'desde': DateTime.now().toIso8601String(),
      });
    }
  }

  /// Quantas pessoas há por papel (inclui convites pendentes).
  static Map<String, int> contagemPorPapel(List<Membro> lista) {
    final c = <String, int>{};
    for (final m in lista) {
      c[m.papel] = (c[m.papel] ?? 0) + 1;
    }
    return c;
  }

  /// Equipe do dono: quem já entrou e os convites pendentes.
  /// Última lista lida de cada dono: a tela abre na hora com ela enquanto busca a nova.
  static final ultima = <String, List<Membro>>{};

  /// Lê do servidor; se a internet demorar mais de 8 s, usa o que já está no aparelho.
  static Future<QuerySnapshot<Map<String, dynamic>>> _ler(Query<Map<String, dynamic>> q) =>
      q.get().timeout(const Duration(seconds: 8), onTimeout: () => q.get(const GetOptions(source: Source.cache)));

  static Future<List<Membro>> membros(String dono) async {
    // As três leituras saem juntas (antes era uma depois da outra).
    final leituras = await Future.wait<QuerySnapshot<Map<String, dynamic>>?>([
      _ler(_equipe(dono)),
      _ler(_banco.collection('usuarios').doc(dono).collection('convites_enviados')),
      _ler(_banco.collection('convites').where('dono', isEqualTo: dono))
          .then<QuerySnapshot<Map<String, dynamic>>?>((v) => v, onError: (_) => null),
    ]);
    final equipe = leituras[0]!;
    final enviados = leituras[1]!;
    final antigos = leituras[2];
    final lista = <Membro>[
      for (final d in equipe.docs)
        Membro(
          email: '${d.data()['email'] ?? ''}',
          nome: '${d.data()['nome'] ?? ''}',
          papel: '${d.data()['papel'] ?? 'peao'}',
          uid: d.id,
          usuario: d.data()['usuario'] as String?,
          pausado: d.data()['pausado'] == true,
          fazendas: _fazendas(d.data()['fazendas']),
        ),
    ];
    final emails = {for (final m in lista) m.email};
    final pendentes = <String, Map<String, dynamic>>{};
    // Confere todos os convites pendentes ao mesmo tempo. Sem resposta em 8 s, conta como valendo.
    final abertos = [for (final c in enviados.docs) if (!emails.contains(c.id)) c];
    final valem = await Future.wait([
      for (final c in abertos)
        _conviteDoDono(c.id, dono)
            .get()
            .then((d) => d.exists, onError: (_) => true)
            .timeout(const Duration(seconds: 8), onTimeout: () => true),
    ]);
    for (final (i, c) in abertos.indexed) {
      // A pessoa recusou ou saiu (apagou o convite): a cópia some também.
      if (!valem[i]) {
        c.reference.delete().catchError((_) {});
        continue;
      }
      pendentes[c.id] = c.data();
    }
    for (final c in antigos?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
      if (!emails.contains(c.id)) pendentes.putIfAbsent(c.id, c.data);
    }
    for (final MapEntry(key: email, value: c) in pendentes.entries) {
      lista.add(Membro(
        email: email,
        nome: '${c['nome'] ?? ''}',
        papel: '${c['papel'] ?? 'peao'}',
        usuario: c['usuario'] as String?,
        fazendas: _fazendas(c['fazendas']),
      ));
    }
    lista.sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
    ultima[dono] = lista;
    return lista;
  }

  static Future<void> mudarPapel(String dono, Membro m, String papel) async {
    for (final ref in [_conviteDoDono(m.email, dono), _enviado(dono, m.email)]) {
      if ((await ref.get().then((d) => d.exists, onError: (_) => false))) await ref.update({'papel': papel});
    }
    try {
      final antigo = await _convite(m.email).get();
      if (antigo.exists && antigo.data()?['dono'] == dono) await _convite(m.email).update({'papel': papel});
    } catch (_) {}
    if (m.uid != null) await _equipe(dono).doc(m.uid).update({'papel': papel});
  }

  /// Pausa (ou libera) o acesso sem apagar o login: a pessoa não abre a fazenda até o dono liberar.
  static Future<void> pausar(String dono, Membro m, bool pausado) async {
    if (m.uid == null) return;
    await _equipe(dono).doc(m.uid).update({'pausado': pausado});
  }

  /// Fazendas que a pessoa pode abrir (lista vazia ou null = todas).
  static Future<void> limitarFazendas(String dono, Membro m, List<int>? fazendas) async {
    final novo = {'fazendas': fazendas == null || fazendas.isEmpty ? FieldValue.delete() : fazendas};
    // O convite também: quem ainda não entrou já entra com o limite.
    for (final ref in [_conviteDoDono(m.email, dono), _enviado(dono, m.email)]) {
      if (await ref.get().then((d) => d.exists, onError: (_) => false)) await ref.update(novo);
    }
    if (m.uid != null) await _equipe(dono).doc(m.uid).update(novo);
  }

  /// Quantos lançamentos cada pessoa (uid) fez nos últimos [dias] dias, pelos dados do aparelho.
  static Map<String, int> lancamentosRecentes({int dias = 7, DateTime? agora}) {
    final desde = (agora ?? DateTime.now()).subtract(Duration(days: dias)).toIso8601String();
    final conta = <String, int>{};
    for (final t in Db.tabelas) {
      for (final r in Db.registros(t)) {
        final quem = r['criado_por'];
        final quando = r['criado_em'];
        if (quem is String && quando is String && quando.compareTo(desde) >= 0) conta[quem] = (conta[quem] ?? 0) + 1;
      }
    }
    return conta;
  }

  /// Tira da equipe: some o convite e a ligação. A pessoa perde o acesso na hora.
  static Future<void> remover(String dono, Membro m) async {
    await _apagarConvite(m.email, dono);
    if (m.uid != null) await _equipe(dono).doc(m.uid).delete();
  }

  /// Quem está na equipe sai por conta própria.
  static Future<void> sair(String uid, String email) async {
    final a = atual;
    if (a == null) return;
    await _equipe(a.dono).doc(uid).delete();
    await _apagarConvite(email, a.dono, copia: false);
    atual = null;
  }

  /// Nome de cada pessoa da equipe pelo uid (para filtros e tarefas).
  static Future<Map<String, String>> nomes(String dono) async {
    final r = <String, String>{};
    try {
      for (final d in (await _equipe(dono).get()).docs) {
        r[d.id] = '${d.data()['nome'] ?? ''}';
      }
    } catch (e) {
      debugPrint('Eito: não deu para ler a equipe: $e');
    }
    return r;
  }

  /// Apaga a equipe e os convites do dono (ao excluir a conta).
  static Future<void> apagarTudo(String dono) async {
    for (final d in (await _equipe(dono).get()).docs) {
      await d.reference.delete();
    }
    for (final c in (await _banco.collection('usuarios').doc(dono).collection('convites_enviados').get()).docs) {
      await _conviteDoDono(c.id, dono).delete().catchError((_) {});
      await c.reference.delete();
    }
    try {
      for (final c in (await _banco.collection('convites').where('dono', isEqualTo: dono).get()).docs) {
        await c.reference.delete();
      }
    } catch (_) {}
  }
}
