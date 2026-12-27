// Equipe e permissões, tarefas para a equipe e registro de quem lançou o quê.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/cobranca.dart';
import '../dados/db.dart';
import '../dados/equipe.dart';
import '../dados/historico.dart';
import '../dados/planos.dart';
import '../dados/plataforma.dart' show Plataforma, dataDe;
import '../dados/tarefas.dart';
import '../firebase_options.dart';
import '../tema.dart';
import '../util/util.dart';
import 'base.dart';
import 'conta.dart' show mensagemConta;
import 'pagar_pix.dart';
import 'tarefa_mensagem.dart';

String _uidAtual() => FirebaseAuth.instance.currentUser?.uid ?? '';

/// Data e hora curtas (dd/mm hh:mm) de um texto ISO.
String _quando(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return iso;
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(d.day)}/${dois(d.month)}/${d.year} ${dois(d.hour)}:${dois(d.minute)}';
}

// ---------------- Equipe (só o dono) ----------------

const _enderecoApp = 'https://eitogestao.com.br';

/// Abre o WhatsApp com o texto pronto; a pessoa escolhe para quem mandar.
Future<void> _whats(String texto) =>
    launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(texto)}'), mode: LaunchMode.externalApplication);

/// Mensagem com o acesso do login de peão (usuário e senha).
String textoAcessoLogin(String nome, String usuario, {String? senha}) =>
    'Olá, $nome! Este é o seu acesso ao Eito, o app da fazenda.\n\n'
    '1. Abra $_enderecoApp\n'
    '2. No lugar do e-mail, digite o usuário: $usuario\n'
    '3. Senha: ${senha ?? 'a que eu te passei'}';

/// Mensagem do convite pelo e-mail, para reenviar pelo WhatsApp.
String textoConvite(String nome, String email) =>
    'Olá, $nome! Te convidei para a equipe da fazenda no Eito.\n\n'
    '1. Abra $_enderecoApp\n'
    '2. Crie a conta com o e-mail $email\n'
    '3. Confirme o e-mail que chegar e entre. O convite aparece na hora.';

/// Vagas que ainda cabem no plano, em texto ("1 gerente, 2 peões"); null quando é sem limite.
String? vagasLivres(PlanoEito p, Map<String, int> usados) {
  if (p.maxPorPapel.values.any((v) => v >= 99)) return null;
  const plural = {'gerente': 'gerentes', 'veterinario': 'veterinários', 'zootecnista': 'zootecnistas',
      'contador': 'contadores', 'peao': 'peões'};
  return [
    for (final MapEntry(key: papel, value: max) in p.maxPorPapel.entries)
      if (max - (usados[papel] ?? 0) case final n when n > 0)
        '$n ${n > 1 ? plural[papel] ?? papel : (papeis[papel] ?? papel).toLowerCase()}',
  ].join(', ');
}

class EquipePage extends StatefulWidget {
  const EquipePage({super.key});

  @override
  State<EquipePage> createState() => _EquipePageState();
}

class _EquipePageState extends State<EquipePage> {
  late Future<List<Membro>> _lista;
  bool _ocupado = false;

  String get _dono => _uidAtual();
  String get _donoNome {
    final u = FirebaseAuth.instance.currentUser;
    return u?.displayName ?? u?.email ?? '';
  }

  @override
  void initState() {
    super.initState();
    _lista = Equipe.membros(_dono);
  }

  void _recarregar() => setState(() => _lista = Equipe.membros(_dono));

  Future<void> _executar(Future<void> Function() acao) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await acao();
    } on FirebaseAuthException catch (e) {
      if (mounted) avisar(context, mensagemConta(e));
    } on String catch (e) {
      if (mounted) avisar(context, e); // mensagem pronta (ex.: convite de outra fazenda)
    } catch (e) {
      if (mounted) avisar(context, 'Não foi possível concluir (precisa de internet): $e');
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
        _recarregar();
      }
    }
  }

  /// Nome, e-mail (ou senha, no login de peão) e papel.
  Future<(String, String, String, List<int>?)?> _formulario({required bool peao}) {
    final nome = TextEditingController(), outro = TextEditingController();
    var papel = peao ? 'peao' : 'gerente';
    final props = [...Db.registros('propriedades')]..sort((a, b) => txt(a['nome']).compareTo(txt(b['nome'])));
    final fazendas = <int>{};
    return showDialog<(String, String, String, List<int>?)>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(peao ? 'Criar login (peão ou outro papel)' : 'Convidar pelo e-mail'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              campoTexto(nome, 'Nome', foco: true),
              gap,
              TextField(
                controller: outro,
                keyboardType: peao ? TextInputType.text : TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: peao ? 'Senha (mínimo 6 caracteres)' : 'E-mail da pessoa',
                  helperText: peao ? 'O usuário é criado a partir do nome.' : 'Ela cria a conta com este e-mail.',
                ),
              ),
              gap,
              escolha('Papel', papeis[papel], papeis.values.toList(),
                  (v) => set(() => papel = papeis.entries.firstWhere((e) => e.value == v).key)),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(descricaoPapel[papel]!, style: const TextStyle(color: Colors.black54)),
              ),
              if (props.length > 1) ...[
                gap,
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Fazendas que a pessoa vê', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Nenhuma marcada = todas.', style: TextStyle(fontSize: 13)),
                ),
                _MarcarFazendas(props, fazendas),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () => Navigator.pop(c, (
                nome.text.trim(),
                outro.text.trim(),
                papel,
                fazendas.isEmpty || fazendas.length == props.length ? null : fazendas.toList(),
              )),
              child: Text(peao ? 'Criar' : 'Convidar'),
            ),
          ],
        ),
      ),
    );
  }

  /// Mensagem quando o plano da fazenda não deixa pôr mais uma pessoa com [papel]; null se cabe.
  Future<String?> _semVaga(String papel, {Membro? trocando}) async {
    final p = planoAtual();
    final nome = papeis[papel] ?? papel;
    if (!p.permite(papel)) return 'O plano ${p.nome} não inclui $nome. Mude para um plano maior.';
    final todos = [for (final m in await _lista) if (m.email != trocando?.email) m];
    if (p.cabe(papel, Equipe.contagemPorPapel(todos))) return null;
    return 'O plano ${p.nome} permite ${p.maxPorPapel[papel]} $nome. Tire alguém ou mude de plano.';
  }

  Future<void> _convidar() async {
    final r = await _formulario(peao: false);
    if (r == null) return;
    final (nome, email, papel, fazendas) = r;
    if (nome.isEmpty || !email.contains('@')) {
      if (mounted) avisar(context, 'Preencha o nome e um e-mail válido.');
      return;
    }
    final falta = await _semVaga(papel);
    if (falta != null) {
      if (mounted) avisar(context, falta);
      return;
    }
    await _executar(() async {
      await Equipe.convidar(dono: _dono, donoNome: _donoNome, email: email, nome: nome, papel: papel, fazendas: fazendas);
      if (mounted) {
        avisar(context, 'Convite feito. $nome cria a conta no Eito com $email, confirma o e-mail e entra.');
      }
    });
  }

  /// Cria o login (usuário e senha) sem deslogar o dono, numa segunda instância
  /// do Firebase. Devolve o usuário e o uid.
  Future<(String, String)> _novoLogin(String nome, String senha) async {
    final app = Firebase.apps.any((a) => a.name == 'cadastro')
        ? Firebase.app('cadastro')
        : await Firebase.initializeApp(name: 'cadastro', options: DefaultFirebaseOptions.currentPlatform);
    final auth = FirebaseAuth.instanceFor(app: app);
    String? usuario;
    UserCredential? cred;
    for (var i = 0; i < 5 && cred == null; i++) {
      usuario = usuarioPeao(nome);
      try {
        cred = await auth.createUserWithEmailAndPassword(email: emailDoLogin(usuario), password: senha);
      } on FirebaseAuthException catch (e) {
        if (e.code != 'email-already-in-use') rethrow;
      }
    }
    if (cred?.user == null) throw 'não deu para criar o usuário, tente de novo';
    await cred!.user!.updateDisplayName(nome);
    await auth.signOut();
    return (usuario!, cred.user!.uid);
  }

  /// Senha nova para login de peão: o Firebase não deixa o dono trocar a senha
  /// de outra pessoa pelo app, então cria um login novo (mesmo nome e papel),
  /// passa para ele o que o login antigo lançou e desliga o antigo da fazenda.
  Future<void> _novaSenhaPeao(Membro m) async {
    final ctrl = TextEditingController();
    final senha = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Nova senha para ${m.nome}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('O Eito cria um usuário novo com esta senha. O usuário antigo para de funcionar, '
              'e tudo o que ele lançou passa para o novo.'),
          gap,
          TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Senha nova (mínimo 6 caracteres)'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Criar')),
        ],
      ),
    );
    if (senha == null || senha.isEmpty) return;
    if (senha.length < 6) {
      if (mounted) avisar(context, 'A senha precisa ter pelo menos 6 caracteres.');
      return;
    }
    String? usuario;
    await _executar(() async {
      final (u, uid) = await _novoLogin(m.nome, senha);
      await Equipe.remover(_dono, m);
      await Equipe.convidar(
        dono: _dono,
        donoNome: _donoNome,
        email: emailDoLogin(u),
        nome: m.nome,
        papel: m.papel,
        uid: uid,
        usuario: u,
        fazendas: m.fazendas,
        pausado: m.pausado,
      );
      if (m.uid != null) Db.transferirAutoria(m.uid!, uid, m.nome);
      usuario = u;
    });
    if (usuario == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Senha nova criada'),
        content: SelectableText('Passe para ${m.nome}:\n\nUsuário novo: $usuario\nSenha: a que você digitou'),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.chat_outlined),
            onPressed: () => _whats(textoAcessoLogin(m.nome, usuario!, senha: senha)),
            label: const Text('WhatsApp'),
          ),
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: 'Eito: usuário $usuario')),
            child: const Text('Copiar usuário'),
          ),
          FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
        ],
      ),
    );
  }

  /// Cria a conta do peão sem deslogar o dono (usa uma segunda instância do Firebase).
  Future<void> _criarPeao() async {
    final r = await _formulario(peao: true);
    if (r == null) return;
    final (nome, senha, papel, fazendas) = r;
    if (nome.isEmpty || senha.length < 6) {
      if (mounted) avisar(context, 'Preencha o nome e uma senha com pelo menos 6 caracteres.');
      return;
    }
    final falta = await _semVaga(papel);
    if (falta != null) {
      if (mounted) avisar(context, falta);
      return;
    }
    await _executar(() async {
      final (usuario, uid) = await _novoLogin(nome, senha);
      await Equipe.convidar(
        dono: _dono,
        donoNome: _donoNome,
        email: emailDoLogin(usuario),
        nome: nome,
        papel: papel,
        uid: uid,
        usuario: usuario,
        fazendas: fazendas,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Login criado'),
          content: SelectableText('Passe para $nome:\n\nUsuário: $usuario\nSenha: a que você digitou\n\n'
              'Na tela de entrada do Eito, é só digitar o usuário no lugar do e-mail.'),
          actions: [
            TextButton.icon(
              icon: const Icon(Icons.chat_outlined),
              onPressed: () => _whats(textoAcessoLogin(nome, usuario, senha: senha)),
              label: const Text('WhatsApp'),
            ),
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: 'Eito: usuário $usuario')),
              child: const Text('Copiar usuário'),
            ),
            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
          ],
        ),
      );
    });
  }

  Future<void> _opcoes(Membro m) async {
    final op = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final p in papeis.entries)
            ListTile(
              leading: Icon(m.papel == p.key ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: Cores.oliva),
              title: Text(p.value),
              subtitle: Text(descricaoPapel[p.key]!),
              onTap: () => Navigator.pop(c, p.key),
            ),
          const Divider(),
          if (m.usuario != null && m.uid != null)
            ListTile(
              leading: const Icon(Icons.chat_outlined, color: Color(0xFF2E7D32)),
              title: const Text('Mandar o acesso pelo WhatsApp'),
              subtitle: const Text('Endereço do app e o usuário, prontos para enviar'),
              onTap: () => Navigator.pop(c, 'whats'),
            ),
          if (m.pendente && m.usuario == null)
            ListTile(
              leading: const Icon(Icons.send_outlined, color: Color(0xFF1565C0)),
              title: const Text('Reenviar o convite pelo WhatsApp'),
              subtitle: Text('Lembra ${m.nome} de criar a conta com ${m.email}'),
              onTap: () => Navigator.pop(c, 'reenviar'),
            ),
          if (!m.pendente)
            ListTile(
              leading: Icon(m.pausado ? Icons.play_circle_outline : Icons.pause_circle_outline,
                  color: const Color(0xFFE65100)),
              title: Text(m.pausado ? 'Liberar o acesso de novo' : 'Pausar o acesso'),
              subtitle: Text(m.pausado
                  ? 'A pessoa volta a abrir a fazenda'
                  : 'Férias ou afastamento: o login continua, mas não abre a fazenda'),
              onTap: () => Navigator.pop(c, 'pausar'),
            ),
          if (Db.registros('propriedades').length > 1)
            ListTile(
              leading: const Icon(Icons.home_work_outlined, color: Color(0xFF1565C0)),
              title: const Text('Fazendas que a pessoa vê'),
              subtitle: Text(m.fazendas == null
                  ? 'Todas as fazendas'
                  : m.fazendas!.map((id) => txt(Db.registro('propriedades', id)?['nome'])).join(', ')),
              onTap: () => Navigator.pop(c, 'fazendas'),
            ),
          if (m.usuario != null && m.uid != null)
            ListTile(
              leading: const Icon(Icons.lock_reset, color: Cores.oliva),
              title: const Text('Senha nova (esqueceu a senha)'),
              subtitle: Text('Usuário atual: ${m.usuario}'),
              onTap: () => Navigator.pop(c, 'senha'),
            ),
          ListTile(
            leading: const Icon(Icons.person_remove_outlined, color: Cores.alerta),
            title: const Text('Tirar da equipe', style: TextStyle(color: Cores.alerta)),
            onTap: () => Navigator.pop(c, 'remover'),
          ),
        ]),
      ),
    );
    if (op == null || op == m.papel || !mounted) return;
    if (op == 'senha') {
      await _novaSenhaPeao(m);
    } else if (op == 'whats') {
      await _whats(textoAcessoLogin(m.nome, m.usuario!));
    } else if (op == 'reenviar') {
      // Refaz o convite (caso tenha sumido) e abre o WhatsApp com o passo a passo.
      await _executar(() =>
          Equipe.convidar(dono: _dono, donoNome: _donoNome, email: m.email, nome: m.nome, papel: m.papel, fazendas: m.fazendas));
      await _whats(textoConvite(m.nome, m.email));
    } else if (op == 'pausar') {
      final ok = m.pausado ||
          await confirmar(context, 'Pausar o acesso de ${m.nome}?',
              'O login continua, mas a pessoa não abre a fazenda até você liberar. O que ela lançou continua.',
              ok: 'Pausar');
      if (ok) await _executar(() => Equipe.pausar(_dono, m, !m.pausado));
    } else if (op == 'fazendas') {
      final props = [...Db.registros('propriedades')]..sort((a, b) => txt(a['nome']).compareTo(txt(b['nome'])));
      final sel = {...?m.fazendas};
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
            title: Text('Fazendas que ${m.nome} vê'),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Nenhuma marcada = todas. A pessoa só abre, lança e vê o caixa das marcadas.',
                    style: TextStyle(fontSize: 13)),
                _MarcarFazendas(props, sel),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Salvar')),
            ],
          ),
      );
      if (ok == true) {
        await _executar(() => Equipe.limitarFazendas(_dono, m, sel.length == props.length ? null : sel.toList()));
        if (mounted) avisar(context, 'Vale na próxima vez que a pessoa abrir o app.');
      }
    } else if (op == 'remover') {
      final ok = await confirmar(context, 'Tirar ${m.nome} da equipe?',
          'A pessoa perde o acesso aos dados desta fazenda na hora. O que ela lançou continua.',
          ok: 'Tirar');
      if (ok) await _executar(() => Equipe.remover(_dono, m));
    } else {
      final falta = await _semVaga(op, trocando: m);
      if (falta != null) {
        if (mounted) avisar(context, falta);
        return;
      }
      await _executar(() => Equipe.mudarPapel(_dono, m, op));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Equipe e permissões')),
      body: AbsorbPointer(
        absorbing: _ocupado,
        // A tela abre na hora: com a última lista guardada (ou vazia) enquanto a nova chega.
        child: FutureBuilder<List<Membro>>(
          future: _lista,
          initialData: Equipe.ultima[_dono],
          builder: (context, s) {
            final carregando = s.connectionState != ConnectionState.done;
            if (s.hasError && s.data == null) {
              return Vazio('Precisa de internet para ver a equipe.\n${s.error}', icone: Icons.wifi_off);
            }
            final lista = s.data ?? const <Membro>[];
            final semana = Equipe.lancamentosRecentes();
            return ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 24), children: [
              if (_ocupado || carregando) const LinearProgressIndicator(),
              const SizedBox(height: 12),
              // Primeiro quem está na equipe; depois os botões, o histórico e o plano.
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                child: Text(
                  carregando && s.data == null ? 'USUÁRIOS DA FAZENDA' : 'USUÁRIOS DA FAZENDA (${lista.length})',
                  style: const TextStyle(color: Cores.olivaEscuro, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1),
                ),
              ),
              Card(
                margin: EdgeInsets.zero,
                color: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  if (lista.isEmpty)
                    ListTile(
                      leading: const CircleAvatar(
                          backgroundColor: Color(0xFFE8F3EA), child: Icon(Icons.group_add_outlined, color: Cores.oliva)),
                      title: Text(carregando ? 'Buscando a equipe...' : 'Ninguém na equipe ainda.'),
                      subtitle: carregando ? null : const Text('Crie um login ou convide pelo e-mail logo abaixo.'),
                    ),
                  for (final (i, m) in lista.indexed) ...[
                    if (i > 0) const Divider(height: 1, indent: 72),
                    _ItemMembro(m, lancou: m.uid == null ? null : semana[m.uid] ?? 0, onTap: () => _opcoes(m)),
                  ],
                ]),
              ),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: _BotaoEquipe(Icons.badge_outlined, 'Criar login', 'usuário e senha, sem e-mail',
                      const Color(0xFF2E7D32), _criarPeao),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _BotaoEquipe(Icons.forward_to_inbox_outlined, 'Convidar', 'pelo e-mail da pessoa',
                      const Color(0xFF1565C0), _convidar),
                ),
              ]),
              if (s.data != null) ...[const SizedBox(height: 8), _FaixaVagas(lista)],
              const SizedBox(height: 12),
              Card(
                margin: EdgeInsets.zero,
                color: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: const CircleAvatar(
                      backgroundColor: Color(0xFFFFF3E0), child: Icon(Icons.history, color: Color(0xFFE65100))),
                  title: const Text('Quem lançou o quê', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Tudo o que cada pessoa lançou fica marcado com o nome dela.'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoricoPage())),
                ),
              ),
              const SizedBox(height: 16),
              // Vagas do plano no fim; a tabela de preços fica em Meu plano.
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 6),
                child: Text('PLANO E VAGAS',
                    style: TextStyle(color: Cores.olivaEscuro, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1)),
              ),
              _CartaoPlano(lista, comTabela: false, margem: EdgeInsets.zero),
              const SizedBox(height: 12),
              const ComparativoPlanos(),
              if (Db.ehDono)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    icon: const Icon(Icons.workspace_premium_outlined),
                    label: const Text('Mudar de plano'),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MeuPlanoPage())),
                  ),
                ),
            ]);
          },
        ),
      ),
    );
  }
}

/// Uma pessoa da equipe: ícone da função num círculo colorido, nome, função e selo "ainda não entrou".
class _ItemMembro extends StatelessWidget {
  const _ItemMembro(this.m, {required this.onTap, this.lancou});
  final Membro m;
  final VoidCallback onTap;

  /// Lançamentos nos últimos 7 dias (null: ainda não entrou).
  final int? lancou;

  @override
  Widget build(BuildContext context) {
    final (icone, cor) = switch (m.papel) {
      'peao' => (Icons.agriculture_outlined, const Color(0xFF6D4C41)),
      'veterinario' => (Icons.medical_services_outlined, const Color(0xFF00838F)),
      'zootecnista' => (Icons.science_outlined, const Color(0xFF6A1B9A)),
      'contador' => (Icons.calculate_outlined, const Color(0xFF1565C0)),
      _ => (Icons.manage_accounts_outlined, const Color(0xFF2E7D32)),
    };
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: CircleAvatar(backgroundColor: cor.withValues(alpha: 0.12), child: Icon(icone, color: cor)),
      title: Text(m.nome.isEmpty ? m.email : m.nome, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _SeloEquipe(papeis[m.papel] ?? m.papel, cor, onTap: () => _explicarPapel(context, m.papel, cor)),
          if (m.pendente) const _SeloEquipe('ainda não entrou', Color(0xFFE65100)),
          if (m.pausado) const _SeloEquipe('acesso pausado', Color(0xFFC62828)),
          Text(m.usuario != null ? 'usuário ${m.usuario}' : m.email),
          if (lancou != null)
            Text(
              switch (lancou!) {
                0 => 'nada lançado em 7 dias',
                1 => '1 lançamento em 7 dias',
                final n => '$n lançamentos em 7 dias',
              },
              style: TextStyle(
                  color: lancou == 0 ? const Color(0xFF8A6D3B) : const Color(0xFF2E7D32), fontWeight: FontWeight.w600),
            ),
        ]),
      ),
      trailing: const Icon(Icons.more_vert),
      onTap: onTap,
    );
  }
}

/// O que cada função vê e pode lançar, ao tocar no selo.
Future<void> _explicarPapel(BuildContext context, String papel, Color cor) => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(papeis[papel] ?? papel, style: TextStyle(color: cor, fontWeight: FontWeight.w800)),
        content: Text(descricaoPapel[papel] ?? '', style: const TextStyle(fontSize: 16)),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendi'))],
      ),
    );

/// Caixinhas das fazendas; muda o conjunto [marcadas] direto.
class _MarcarFazendas extends StatefulWidget {
  const _MarcarFazendas(this.fazendas, this.marcadas);
  final List<Reg> fazendas;
  final Set<int> marcadas;

  @override
  State<_MarcarFazendas> createState() => _MarcarFazendasState();
}

class _MarcarFazendasState extends State<_MarcarFazendas> {
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (final p in widget.fazendas)
          if (p['id'] case final num id)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(txt(p['nome'])),
              value: widget.marcadas.contains(id.toInt()),
              onChanged: (v) =>
                  setState(() => v == true ? widget.marcadas.add(id.toInt()) : widget.marcadas.remove(id.toInt())),
            ),
      ]);
}

class _SeloEquipe extends StatelessWidget {
  const _SeloEquipe(this.texto, this.cor, {this.onTap});
  final String texto;
  final Color cor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final selo = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: cor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(texto, style: TextStyle(color: cor, fontSize: 12.5, fontWeight: FontWeight.w800)),
        if (onTap != null) ...[const SizedBox(width: 3), Icon(Icons.info_outline, size: 14, color: cor)],
      ]),
    );
    return onTap == null ? selo : GestureDetector(onTap: onTap, child: selo);
  }
}

/// Faixa embaixo dos botões: quantas vagas o plano ainda tem livres.
class _FaixaVagas extends StatelessWidget {
  const _FaixaVagas(this.lista);
  final List<Membro> lista;

  @override
  Widget build(BuildContext context) {
    final p = planoAtual();
    final livres = vagasLivres(p, Equipe.contagemPorPapel(lista));
    final cheio = livres != null && livres.isEmpty;
    final cor = cheio ? const Color(0xFFE65100) : const Color(0xFF2E7D32);
    final texto = switch (livres) {
      null => 'Vagas livres: sem limite no plano ${p.nome}.',
      '' => 'Sem vagas livres no plano ${p.nome}. Para pôr mais gente, mude de plano.',
      final v => 'Ainda cabem: $v.',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: cor.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(cheio ? Icons.block : Icons.event_seat_outlined, color: cor, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(texto, style: TextStyle(color: cor, fontSize: 14, fontWeight: FontWeight.w700))),
      ]),
    );
  }
}

/// Botão grande e colorido de Criar login / Convidar, com uma linha de explicação.
class _BotaoEquipe extends StatelessWidget {
  const _BotaoEquipe(this.icone, this.titulo, this.dica, this.cor, this.onTap);
  final IconData icone;
  final String titulo, dica;
  final Color cor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: cor,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icone, color: Colors.white, size: 28),
              const SizedBox(height: 8),
              Text(titulo, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
              Text(dica, style: const TextStyle(color: Colors.white70, fontSize: 13)),
            ]),
          ),
        ),
      );
}

/// Tabela lado a lado dos quatro planos: preço, animais, versão e vagas da equipe.
/// A coluna do plano atual fica destacada.
class ComparativoPlanos extends StatelessWidget {
  const ComparativoPlanos({super.key});

  static const _cores = [Color(0xFF558B2F), Color(0xFF00897B), Color(0xFF1565C0), Color(0xFF6A1B9A)];

  @override
  Widget build(BuildContext context) {
    final atual = planoAtual().nome;
    const planos = PlanoEito.todos;
    String vaga(PlanoEito q, String papel) => switch (q.maxPorPapel[papel] ?? 0) { 0 => '—', final n => '$n' };
    final linhas = <(String, List<String>)>[
      ('Por mês (R\$)', [for (final q in planos) q.mes]),
      ('Por ano (R\$)', [for (final q in planos) q.ano]),
      ('Animais', [for (final q in planos) q.maxAnimais == null ? 'sem limite' : 'até ${q.maxAnimais}']),
      ('Versão', [for (final q in planos) q.completo ? 'Completa' : 'Simples']),
      ('Gerente', [for (final q in planos) vaga(q, 'gerente')]),
      ('Veterinário', [for (final q in planos) vaga(q, 'veterinario')]),
      ('Zootecnista', [for (final q in planos) vaga(q, 'zootecnista')]),
      ('Contador', [for (final q in planos) vaga(q, 'contador')]),
      ('Peões', [for (final q in planos) vaga(q, 'peao')]),
    ];
    Widget celula(String texto, int col, {bool negrito = false}) {
      final meu = col >= 0 && planos[col].nome == atual;
      return Container(
        color: meu ? _cores[col].withValues(alpha: 0.10) : null,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
        alignment: col < 0 ? Alignment.centerLeft : Alignment.center,
        child: Text(texto,
            textAlign: col < 0 ? TextAlign.left : TextAlign.center,
            style: TextStyle(fontSize: 13.5, fontWeight: negrito || meu ? FontWeight.w800 : FontWeight.w500)),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text('Comparar os planos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          Table(
            columnWidths: const {0: FlexColumnWidth(1.25)},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder(horizontalInside: BorderSide(color: Colors.grey.shade200)),
            children: [
              TableRow(children: [
                const SizedBox.shrink(),
                for (final (i, q) in planos.indexed)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                    decoration: BoxDecoration(color: _cores[i], borderRadius: BorderRadius.circular(10)),
                    child: Column(children: [
                      Text(q.nome,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800)),
                      if (q.nome == atual)
                        const Text('seu plano',
                            style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                    ]),
                  ),
              ]),
              for (final (rotulo, valores) in linhas)
                TableRow(children: [
                  celula(rotulo, -1, negrito: true),
                  for (final (i, v) in valores.indexed) celula(v, i),
                ]),
            ],
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 10, 4, 4),
            child: Text('Vagas da equipe além do dono. Ao mudar de plano, seus animais e lançamentos continuam iguais.',
                style: TextStyle(fontSize: 13, color: Color(0xFF66736B))),
          ),
        ]),
      ),
    );
  }
}

// ---------------- Tarefas ----------------

class TarefasPage extends StatefulWidget {
  const TarefasPage({super.key});

  @override
  State<TarefasPage> createState() => _TarefasPageState();
}

class _TarefasPageState extends State<TarefasPage> {
  bool _feitas = false;

  @override
  Widget build(BuildContext context) {
    final peao = Db.ehCampo;
    return Pagina(
      titulo: 'Tarefas',
      fab: peao
          ? null
          : FloatingActionButton.extended(
              heroTag: null,
              icon: const Icon(Icons.add_task),
              label: const Text('Nova tarefa'),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TarefaFormPage())),
            ),
      corpo: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('A fazer'), icon: Icon(Icons.pending_actions)),
              ButtonSegment(value: true, label: Text('Feitas'), icon: Icon(Icons.task_alt)),
            ],
            selected: {_feitas},
            onSelectionChanged: (s) => setState(() => _feitas = s.first),
          ),
        ),
        if (!peao && !_feitas)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1B8A4B), foregroundColor: Colors.white),
                icon: const Icon(Icons.chat_outlined),
                label: const Text('Escrever como no WhatsApp'),
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => TarefaMensagemPage(equipe: Equipe.nomes(Equipe.atual?.dono ?? _uidAtual())))),
              ),
            ),
          ),
        Expanded(
          child: AoMudar<List<Reg>>(
            carregar: () async => tarefas(feitas: _feitas, paraUid: peao ? _uidAtual() : null),
            builder: (context, lista) {
              if (lista.isEmpty) {
                return Vazio(_feitas ? 'Nenhuma tarefa feita ainda.' : 'Nenhuma tarefa a fazer.',
                    icone: Icons.task_alt);
              }
              return ListView(padding: const EdgeInsets.only(bottom: 88), children: [
                for (final t in lista)
                  CheckboxListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    value: t['feita'] == true,
                    onChanged: (v) => concluirTarefa(t['id'] as int, v ?? false),
                    title: Text(txt(t['titulo']),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: tarefaAtrasada(t) ? Cores.alerta : null,
                        )),
                    subtitle: Text([
                      if (txt(t['obs']).isNotEmpty) txt(t['obs']),
                      txt(t['responsavel_nome']).isEmpty ? 'Qualquer um' : 'Para ${t['responsavel_nome']}',
                      if (t['prazo'] != null) '${tarefaAtrasada(t) ? 'Atrasada · ' : ''}até ${br(t['prazo'])}',
                      if (t['feita'] == true && t['feita_em'] != null)
                        'Feita ${_quando('${t['feita_em']}')}${txt(t['feita_nome']).isEmpty ? '' : ' por ${t['feita_nome']}'}',
                    ].join(' · ')),
                    secondary: peao
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => Navigator.push(
                                context, MaterialPageRoute(builder: (_) => TarefaFormPage(tarefa: t))),
                          ),
                  ),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}

class TarefaFormPage extends StatefulWidget {
  const TarefaFormPage({super.key, this.tarefa});
  final Reg? tarefa;

  @override
  State<TarefaFormPage> createState() => _TarefaFormPageState();
}

class _TarefaFormPageState extends State<TarefaFormPage> {
  late final _titulo = TextEditingController(text: txt(widget.tarefa?['titulo']));
  late final _obs = TextEditingController(text: txt(widget.tarefa?['obs']));
  late String? _prazo = widget.tarefa?['prazo'] as String?;
  late String? _responsavel = widget.tarefa?['responsavel'] as String?;
  Map<String, String> _pessoas = {};

  /// Tarefa de funcionário que não usa o app: só tem o nome dele.
  late bool _semAcesso = _responsavel == null && txt(widget.tarefa?['responsavel_nome']).isNotEmpty;

  @override
  void initState() {
    super.initState();
    final dono = Equipe.atual?.dono ?? _uidAtual();
    Equipe.nomes(dono).then((n) {
      if (mounted) setState(() => _pessoas = n);
    });
  }

  @override
  void dispose() {
    _titulo.dispose();
    _obs.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final titulo = _titulo.text.trim();
    if (titulo.isEmpty) {
      avisar(context, 'Diga o que precisa ser feito.');
      return;
    }
    await salvarTarefa({
      'titulo': titulo,
      'obs': nulo(_obs.text),
      'prazo': _prazo,
      'responsavel': _responsavel,
      'responsavel_nome': _responsavel == null ? (_semAcesso ? widget.tarefa!['responsavel_nome'] : null) : (_pessoas[_responsavel] ?? widget.tarefa?['responsavel_nome']),
    }, id: widget.tarefa?['id'] as int?);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _excluir() async {
    if (!await confirmar(context, 'Excluir a tarefa?', txt(widget.tarefa!['titulo']), ok: 'Excluir')) return;
    await Db.excluir('tarefas', widget.tarefa!['id'] as int);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final pessoas = {..._pessoas};
    if (_responsavel != null && !pessoas.containsKey(_responsavel)) {
      pessoas[_responsavel!] = txt(widget.tarefa?['responsavel_nome']);
    }
    return AvisoSairSemSalvar(child: Scaffold(
      appBar: AppBar(
        title: Text(widget.tarefa == null ? 'Nova tarefa' : 'Editar tarefa'),
        actions: [
          if (widget.tarefa != null) IconButton(icon: const Icon(Icons.delete_outline), onPressed: _excluir),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        campoTexto(_titulo, 'O que fazer (ex.: consertar a cerca do piquete 3)', foco: widget.tarefa == null),
        gap,
        campoTexto(_obs, 'Detalhes', linhas: 3),
        gap,
        DropdownButtonFormField<String?>(
          isExpanded: true,
          key: ValueKey('resp|$_responsavel|${pessoas.length}'),
          initialValue: _responsavel,
          decoration: const InputDecoration(labelText: 'Quem faz'),
          items: [
            DropdownMenuItem<String?>(
                value: null, child: Text(_semAcesso ? txt(widget.tarefa!['responsavel_nome']) : 'Qualquer um da equipe')),
            if (_semAcesso) const DropdownMenuItem<String?>(value: '', child: Text('Qualquer um da equipe')),
            for (final p in pessoas.entries) DropdownMenuItem<String?>(value: p.key, child: Text(p.value)),
          ],
          onChanged: (v) => setState(() {
            if (v == '') _semAcesso = false;
            _responsavel = v == '' ? null : v;
          }),
        ),
        gap,
        DateField(label: 'Prazo', value: _prazo, onChanged: (v) => setState(() => _prazo = v)),
        const SizedBox(height: 24),
        BotaoSalvar(onPressed: _salvar),
      ]),
    ));
  }
}

// ---------------- Quem lançou o quê ----------------

class HistoricoPage extends StatefulWidget {
  const HistoricoPage({super.key, this.doMenu = false});

  /// Aberta pelo menu lateral (com o menu e a faixa da propriedade).
  final bool doMenu;

  @override
  State<HistoricoPage> createState() => _HistoricoPageState();
}

class _HistoricoPageState extends State<HistoricoPage> {
  String? _uid;

  @override
  Widget build(BuildContext context) {
    final corpo = AoMudar<List<Lancamento>>(
        carregar: () async => lancamentos(),
        builder: (context, todos) {
          final pessoas = <String, String>{for (final l in todos) l.quemUid: l.quem};
          final lista = _uid == null ? todos : todos.where((l) => l.quemUid == _uid).toList();
          return ListView(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: DropdownButtonFormField<String?>(
                isExpanded: true,
                key: ValueKey('quem|$_uid|${pessoas.length}'),
                initialValue: pessoas.containsKey(_uid) ? _uid : null,
                decoration: const InputDecoration(labelText: 'Pessoa'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Todos')),
                  for (final p in pessoas.entries)
                    DropdownMenuItem<String?>(value: p.key, child: Text(p.value.isEmpty ? '(sem nome)' : p.value)),
                ],
                onChanged: (v) => setState(() => _uid = v),
              ),
            ),
            if (lista.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Nada registrado ainda. Os lançamentos passam a guardar quem lançou a partir desta versão.'),
              ),
            for (final l in lista)
              ListTile(
                dense: true,
                leading: Icon(l.alterou ? Icons.edit_note : Icons.add_circle_outline, color: Cores.oliva),
                title: Text('${l.oQue}${l.detalhe.isEmpty ? '' : ' · ${l.detalhe}'}'),
                subtitle: Text('${l.alterou ? 'Alterado' : 'Lançado'} por ${l.quem.isEmpty ? '?' : l.quem} · ${_quando(l.quando)}'),
              ),
          ]);
        },
      );
    if (widget.doMenu) return Pagina(titulo: 'Quem lançou o quê', corpo: corpo);
    return Scaffold(appBar: AppBar(title: const Text('Quem lançou o quê')), body: corpo);
  }
}


/// Cartão do plano (com a contagem da equipe, igual à tela Equipe) e a troca de plano.
class MeuPlanoPage extends StatefulWidget {
  const MeuPlanoPage({super.key});

  @override
  State<MeuPlanoPage> createState() => _MeuPlanoPageState();
}

class _MeuPlanoPageState extends State<MeuPlanoPage> {
  late final Future<List<Membro>> _lista = Equipe.membros(_uidAtual()).catchError((_) => <Membro>[]);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Meu plano')),
        body: FutureBuilder<List<Membro>>(
          future: _lista,
          builder: (context, s) => ListView(padding: const EdgeInsets.only(top: 12), children: [
            _CartaoPlano(s.data ?? const [], comTabela: false),
            const _MudarPlano(),
          ]),
        ),
      );
}

/// Os quatro planos para o dono escolher (por enquanto sem cobrança).
class _MudarPlano extends StatelessWidget {
  const _MudarPlano();

  Future<void> _escolher(BuildContext context, PlanoEito q) async {
    final uid = Plataforma.conta.value?['uid'] as String?;
    if (uid == null) return avisar(context, 'Conta ainda não carregada. Tente de novo em instantes.');
    // A equipe precisa caber no plano novo (senão quem passou do limite
    // continuaria entrando e lançando).
    try {
      final naEquipe = Equipe.contagemPorPapel(await Equipe.membros(uid));
      final sobra = [
        for (final e in naEquipe.entries)
          if (e.value > (q.maxPorPapel[e.key] ?? 0)) '${e.value - (q.maxPorPapel[e.key] ?? 0)} ${papeis[e.key] ?? e.key}',
      ];
      if (sobra.isNotEmpty) {
        if (context.mounted) {
          avisar(context, 'A equipe não cabe no ${q.titulo}: tire ${sobra.join(', ')} na Equipe antes de mudar.');
        }
        return;
      }
    } catch (_) {
      // Sem sinal para ler a equipe: segue (a troca de plano também precisa da nuvem).
    }
    if (!context.mounted) return;
    final ativos = animaisAtivos();
    final m = q.maxAnimais;
    if (Cobranca.ligada.value) {
      // Com a cobrança ligada, o plano só muda depois do Pix pago.
      if (m != null && ativos > m &&
          !await confirmar(context, 'O rebanho não cabe no ${q.titulo}',
              'A fazenda tem $ativos animais, acima do limite de $m. Depois de $diasDeTolerancia dias, novos cadastros ficam travados. Pagar mesmo assim?',
              ok: 'Pagar')) {
        return;
      }
      if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => PagarPixPage(plano: q)));
      return;
    }
    final ok = await confirmar(
      context,
      'Mudar para o ${q.titulo}?',
      '${q.resumoLimite[0].toUpperCase()}${q.resumoLimite.substring(1)}, ${q.versao}, equipe: ${q.resumoEquipe}. '
          'R\$ ${q.mes}/mês ou R\$ ${q.ano}/ano (sem cobrança por enquanto).'
          '${m != null && ativos > m ? '\n\nAtenção: a fazenda tem $ativos animais, acima do limite de $m. '
              'Depois de $diasDeTolerancia dias, novos cadastros ficam travados.' : ''}'
          '${Plataforma.conta.value?['plano'] == 'Teste' ? '\n\nO teste grátis termina agora e a fazenda passa para este plano.' : ''}'
          '\n\nSeus animais e lançamentos continuam iguais.',
      ok: 'Mudar',
    );
    if (!ok || !context.mounted) return;
    try {
      await Plataforma.mudarPlano(uid, q.nome);
      if (context.mounted) avisar(context, 'Pronto: agora a fazenda está no ${q.titulo}.');
    } catch (e) {
      if (context.mounted) avisar(context, 'Não deu para mudar agora (sem internet?). Tente de novo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: Plataforma.conta,
      builder: (context, conta, _) {
        if (!Db.ehDono || conta == null) return const SizedBox.shrink();
        if (conta['plano'] == 'Cortesia') {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Sua conta é cortesia, com tudo liberado. Para mudar, fale com o suporte.'),
          );
        }
        final atual = planoEfetivo(conta, DateTime.now(), cobrancaDesde: Cobranca.desde);
        return ValueListenableBuilder<bool>(
          valueListenable: Cobranca.ligada,
          builder: (context, cobrar, _) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(cobrar ? 'Pagar o plano com Pix' : 'Mudar de plano', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(cobrar
                ? 'Toque no plano para pagar com Pix (mensal ou anual). O plano muda sozinho assim que o pagamento cair.'
                : 'Por enquanto a mudança é livre, sem cobrança. Toque no plano que quer usar.'),
            const SizedBox(height: 12),
            for (final q in PlanoEito.todos)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: q.nome == atual ? const Color(0xFFEAF2E6) : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                        color: q.nome == atual ? Cores.oliva : const Color(0xFFDDE3DF), width: q.nome == atual ? 2.5 : 1),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    leading: Icon(q.nome == atual ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: Cores.oliva),
                    title: Text(q.titulo, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                    subtitle: Text('${q.resumoLimite} · ${q.versao}\nR\$ ${q.mes}/mês ou R\$ ${q.ano}/ano'),
                    isThreeLine: true,
                    trailing: q.nome == atual
                        ? Text(cobrar ? 'Atual\nRenovar' : 'Atual', textAlign: TextAlign.center,
                            style: const TextStyle(color: Cores.oliva, fontWeight: FontWeight.w800))
                        : cobrar
                            ? const Icon(Icons.qr_code_2, color: Cores.oliva)
                            : null,
                    onTap: q.nome == atual && !cobrar ? null : () => _escolher(context, q),
                  ),
                ),
              ),
          ]),
          ),
        );
      },
    );
  }
}

/// Plano da fazenda: preço, animais e pessoas usados em relação ao limite.
class _CartaoPlano extends StatelessWidget {
  const _CartaoPlano(this.equipe, {this.comTabela = true, this.margem = const EdgeInsets.fromLTRB(16, 4, 16, 12)});
  final List<Membro> equipe;
  final EdgeInsets margem;

  /// Mostra a tabela dos planos à venda (em Meu plano, a escolha logo abaixo já mostra).
  final bool comTabela;

  /// "1 de 2" ou, sem limite, "1 (sem limite)".
  static String _uso(int usado, int? max) => max == null || max >= 99 ? '$usado (sem limite)' : '$usado de $max';

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Object?>(
      valueListenable: Db.planoDaFazenda,
      builder: (context, _, __) {
        final p = planoAtual();
        final animais = animaisAtivos();
        final usados = Equipe.contagemPorPapel(equipe);
        final m = p.maxAnimais;
        final conta = Plataforma.conta.value;
        final teste = Db.ehDono && emTeste(conta, DateTime.now());
        final preco = teste
            ? 'Teste grátis${dataDe(conta?['teste_ate']) == null ? '' : ' até ${br(dataDe(conta!['teste_ate'])!.toIso8601String())}'}; '
                'depois, se não escolher um plano, a fazenda fica no ${PlanoEito.simples.titulo}'
            : p.mes.isEmpty
                ? 'Teste ou cortesia: tudo liberado'
                : 'R\$ ${p.mes} por mês ou R\$ ${p.ano} por ano';
        return Card(
          margin: margem,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.mes.isEmpty ? 'Plano ${p.nome}' : 'Plano ${p.titulo}', style: Theme.of(context).textTheme.titleLarge),
              Text(preco),
              if (p.mes.isNotEmpty) Text('App na ${p.versao}', style: const TextStyle(fontWeight: FontWeight.w600)),
              if (Db.ehDono && dataDe(conta?['plano_ate']) != null && p.mes.isNotEmpty)
                Text('${planoRebaixado(conta, DateTime.now(), Cobranca.desde) ? '${PlanoEito.de(conta!['plano']).titulo} vencido em' : 'Pago até'} ${br(dataDe(conta!['plano_ate'])!.toIso8601String())}',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: (diasParaVencer(conta, DateTime.now()) ?? 99) < 0 ? Cores.alerta : Cores.sucesso)),
              if (teste) ...[
                const SizedBox(height: 12),
                const Text('Versão do app no teste', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'simples', label: Text('Simples'), icon: Icon(Icons.touch_app_outlined)),
                    ButtonSegment(value: 'completa', label: Text('Completa'), icon: Icon(Icons.dashboard_customize_outlined)),
                  ],
                  selected: {p.completo ? 'completa' : 'simples'},
                  onSelectionChanged: (v) async {
                    try {
                      await Plataforma.trocarVersaoDoTeste(conta!['uid'] as String, v.first);
                    } catch (e) {
                      if (context.mounted) avisar(context, 'Não deu para trocar agora (sem internet?). Tente de novo.');
                    }
                  },
                ),
              ],
              const SizedBox(height: 12),
              Text('Animais: ${_uso(animais, m)}'),
              if (m != null) ...[
                const SizedBox(height: 4),
                LinearProgressIndicator(value: (animais / m).clamp(0, 1).toDouble()),
              ],
              const SizedBox(height: 12),
              Text(p.maxPorPapel.isEmpty ? 'Equipe: só o dono' : 'Pessoas (além do dono)'),
              for (final e in p.maxPorPapel.entries)
                Text('${papeis[e.key] ?? e.key}: ${_uso(usados[e.key] ?? 0, e.value)}'),
              if (comTabela) ...[
              const Divider(height: 24),
              const Text('Planos à venda'),
              for (final q in PlanoEito.todos)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${q.titulo}: R\$ ${q.mes} por mês ou R\$ ${q.ano} por ano; ${q.resumoLimite}; '
                      '${q.versao}; equipe: ${q.resumoEquipe}.'),
                ),
              const SizedBox(height: 8),
              const Text('Ao mudar de plano, seus animais e lançamentos continuam iguais.',
                  style: TextStyle(fontStyle: FontStyle.italic)),
              ],
            ]),
          ),
        );
      },
    );
  }
}
