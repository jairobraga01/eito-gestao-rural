import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dados/equipe.dart';
import '../dispositivos/video_stub.dart' if (dart.library.js_interop) '../dispositivos/video_web.dart';
import '../dados/indicacoes.dart';
import '../dados/planos.dart';
import '../dados/plataforma.dart';
import '../marca.dart';
import '../tema.dart';
import '../util/telefone.dart';
import '../widgets/botao_instalar.dart';
import '../widgets/fundo_foto.dart';
import '../widgets/logo_eito.dart';
import '../widgets/relogio.dart';
import 'login_secoes.dart';
import '../widgets/tela_escura.dart';

class TelaLogin extends StatefulWidget {
  const TelaLogin({super.key});

  @override
  State<TelaLogin> createState() => _TelaLoginState();
}

class _TelaLoginState extends State<TelaLogin> {
  final _email = TextEditingController();
  final _senha = TextEditingController();
  /// Link de indicação (/?indicacao=codigo): o cupom aparece no topo e o código já vem preenchido.
  static final _cupom = codigoIndicacao(Uri.base.queryParameters['indicacao'] ?? '');
  final _indicacao = TextEditingController(text: _cupom);
  final _ddd = TextEditingController();
  final _telefone = TextEditingController();
  final _focoSenha = FocusNode();
  /// Link do diagnóstico grátis (/?cadastro=completa) já abre o cadastro na versão completa.
  static final _doDiagnostico = Uri.base.queryParameters['cadastro'] == 'completa';
  bool _criando = _doDiagnostico;
  bool _ocupado = false;
  bool _verSenha = false;
  String? _erro;

  /// Versão do app escolhida no cadastro: 'simples' ou 'completa'.
  String _versao = _doDiagnostico ? 'completa' : 'simples';

  /// Plano tocado na tela inicial (abre o cadastro com a versão dele).
  PlanoEito? _plano;
  final _chaveForm = GlobalKey();

  /// Toque num plano: abre "Criar conta" com a versão do plano e rola até o formulário.
  /// "Já sou cliente": volta o formulário para Entrar e rola até ele.
  void _irParaEntrar() {
    setState(() {
      _criando = false;
      _plano = null;
      _erro = null;
    });
    _rolarAteForm();
  }

  void _rolarAteForm() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _chaveForm.currentContext;
        if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
      });

  void _escolherPlano(PlanoEito? p) {
    setState(() {
      _plano = p;
      _criando = true;
      _erro = null;
      _versao = p == null || p.completo ? 'completa' : 'simples';
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _chaveForm.currentContext;
      if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _senha.dispose();
    _indicacao.dispose();
    _ddd.dispose();
    _telefone.dispose();
    _focoSenha.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final email = _email.text.trim(), senha = _senha.text;
    if (email.isEmpty || senha.isEmpty) {
      setState(() => _erro = 'Preencha o e-mail e a senha.');
      return;
    }
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      if (_criando) {
        final fone = telefoneBr(_ddd.text, _telefone.text);
        if (fone == null) {
          setState(() => _erro = 'Informe o telefone com DDD, ex.: 62 e 99928-5293.');
          return;
        }
        // Código de indicação: só passa um código já cadastrado.
        Indicacao? indicacao;
        if (codigoIndicacao(_indicacao.text).isNotEmpty) {
          try {
            indicacao = await Indicacoes.buscar(_indicacao.text);
          } catch (e) {
            setState(() => _erro = 'Sem internet para conferir o código de indicação. Tente de novo.');
            return;
          }
          if (indicacao == null) {
            setState(() => _erro = 'Código inexistente, deixe em branco.');
            return;
          }
        }
        // O telefone vai para a conta nova logo que ela nasce; se o cadastro
        // falhar (e-mail já usado), não pode ir parar na conta que já existe.
        Plataforma.telefoneNovo = fone;
        Plataforma.versaoNova = _versao;
        Plataforma.planoInteresse = _plano?.nome;
        final UserCredential cred;
        try {
          cred = await auth.createUserWithEmailAndPassword(email: email, password: senha);
        } catch (_) {
          Plataforma.telefoneNovo = null;
          rethrow;
        }
        if (indicacao != null) await _guardarIndicacao(cred.user, indicacao);
        try {
          await cred.user?.sendEmailVerification();
        } catch (e) {
          debugPrint('Eito: e-mail de verificação não saiu: $e');
        }
      } else {
        // Peão entra só com o usuário (sem @).
        await auth.signInWithEmailAndPassword(email: emailDoLogin(email), password: senha);
      }
    } on FirebaseAuthMultiFactorException catch (e) {
      await _segundaEtapa(e);
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _erro = _mensagem(e));
      _tentarDeNovo();
    } catch (e) {
      // Qualquer outro erro do navegador também libera a tela para tentar de novo.
      if (mounted) setState(() => _erro = 'Não foi possível entrar. Confira a senha e tente de novo.');
      _tentarDeNovo();
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// Depois de um erro: limpa a senha e devolve o cursor ao campo, para digitar de novo
  /// (no celular, o Enter tira o foco e o campo podia não voltar a abrir o teclado).
  void _tentarDeNovo() {
    if (!mounted) return;
    _senha.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focoSenha.requestFocus();
    });
  }

  /// Verificação em duas etapas: pede o código de 6 dígitos do app autenticador.
  Future<void> _segundaEtapa(FirebaseAuthMultiFactorException e) async {
    final hint = e.resolver.hints.whereType<TotpMultiFactorInfo>().firstOrNull;
    if (hint == null) {
      setState(() => _erro = 'Esta conta usa um segundo passo que o Eito ainda não aceita.');
      return;
    }
    final ctrl = TextEditingController();
    final codigo = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Verificação em duas etapas'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(labelText: 'Código de 6 dígitos do app autenticador'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Entrar')),
        ],
      ),
    );
    ctrl.dispose();
    if (codigo == null || codigo.trim().isEmpty) return;
    try {
      final prova = await TotpMultiFactorGenerator.getAssertionForSignIn(hint.uid, codigo.trim());
      await e.resolver.resolveSignIn(prova);
    } on FirebaseAuthException catch (x) {
      if (mounted) setState(() => _erro = x.code == 'invalid-verification-code' ? 'Código errado ou vencido.' : _mensagem(x));
    } catch (_) {
      if (mounted) setState(() => _erro = 'Não foi possível conferir o código. Tente de novo.');
    }
  }

  /// Guarda o código de indicação no perfil, para contar as adesões por código.
  Future<void> _guardarIndicacao(User? user, Indicacao indicacao) async {
    if (user == null) return;
    try {
      await Indicacoes.registrarAdesao(user.uid, user.email, indicacao);
    } catch (e) {
      // A conta já foi criada; sem o código ela continua valendo.
      debugPrint('Eito: não deu para guardar a indicação: $e');
    }
  }

  Future<void> _esqueciSenha() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _erro = 'Digite seu e-mail acima para receber o link de nova senha.');
      return;
    }
    if (!email.contains('@')) {
      setState(() => _erro = 'Login de peão: peça ao dono da fazenda uma senha nova (Equipe › toque no seu nome › Senha nova).');
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Enviamos um link para $email. Confira também o spam.')),
      );
    } on FirebaseAuthException catch (e) {
      setState(() => _erro = _mensagem(e));
    }
  }

  String _mensagem(FirebaseAuthException e) => switch (e.code) {
        'invalid-email' => 'E-mail inválido.',
        'user-disabled' => 'Esta conta foi desativada.',
        'user-not-found' || 'wrong-password' || 'invalid-credential' => 'E-mail ou senha incorretos.',
        'email-already-in-use' => 'Já existe uma conta com este e-mail. Toque em "Já tenho conta".',
        'weak-password' => 'A senha precisa ter pelo menos 6 caracteres.',
        'network-request-failed' =>
          'Sem internet. O primeiro acesso precisa de sinal; depois o Eito funciona sem internet.',
        'too-many-requests' => 'Muitas tentativas. Aguarde alguns minutos.',
        _ => 'Não foi possível entrar (${e.code}).',
      };

  @override
  Widget build(BuildContext context) {
    final largo = MediaQuery.sizeOf(context).width >= 900;
    if (largo) {
      // Computador: foto no painel lateral, formulário à direita.
      return Scaffold(
        backgroundColor: Cores.olivaEscuro,
        body: Row(children: [
          Expanded(
            flex: 6,
            child: FundoFoto(
              escurecer: 0.15,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(40),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: _Marca(escolhido: _plano, onPlano: _escolherPlano, cupom: _cupom),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: Stack(children: [
              Positioned.fill(child: _conteudo(mostrarMarca: false)),
              const Positioned(right: 24, bottom: 24, child: BotaoWhatsApp()),
            ]),
          ),
        ]),
      );
    }
    // Celular: foto de fundo inteira, escurecida para o formulário aparecer.
    return Scaffold(
      backgroundColor: Cores.olivaEscuro,
      body: FundoFoto(
        escurecer: 0.55,
        child: Stack(children: [
          Positioned.fill(child: _conteudo(mostrarMarca: true)),
          // Botão fixo no rodapé: fica à vista enquanto a pessoa rola a página.
          if (!_criando && MediaQuery.viewInsetsOf(context).bottom == 0)
            Positioned(left: 0, right: 0, bottom: 0, child: _BarraTestar(onTestar: () => _escolherPlano(_plano))),
          if (MediaQuery.viewInsetsOf(context).bottom == 0)
            Positioned(right: 16, bottom: _criando ? 16 : 96, child: const BotaoWhatsApp()),
        ]),
      ),
    );
  }

  Widget _conteudo({required bool mostrarMarca}) {
    return SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 20, 20, mostrarMarca ? 100 : 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(children: [
                if (mostrarMarca) ...[
                  _Marca(escolhido: _plano, onPlano: _escolherPlano, onEntrar: _irParaEntrar, cupom: _cupom),
                  const SizedBox(height: 20),
                ] else ...[
                  const LogoEito(tamanho: 72),
                  const SizedBox(height: 20),
                ],
                Container(
                  key: _chaveForm,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: Cores.palha, borderRadius: BorderRadius.circular(20)),
                  child: AutofillGroup(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(_criando ? 'Criar conta' : 'Entrar',
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                      if (_criando && _plano != null) ...[
                        const SizedBox(height: 10),
                        _PlanoEscolhido(_plano!, onTrocar: () => setState(() => _plano = null)),
                      ],
                      const SizedBox(height: 16),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        style: const TextStyle(fontSize: 20),
                        decoration: const InputDecoration(labelText: 'E-mail (peão: usuário)', prefixIcon: Icon(Icons.email_outlined)),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _senha,
                        focusNode: _focoSenha,
                        obscureText: !_verSenha,
                        autofillHints: [_criando ? AutofillHints.newPassword : AutofillHints.password],
                        onSubmitted: (_) => _enviar(),
                        style: const TextStyle(fontSize: 20),
                        decoration: InputDecoration(
                          labelText: 'Senha',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _verSenha ? 'Esconder senha' : 'Mostrar senha',
                            icon: Icon(_verSenha ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => _verSenha = !_verSenha),
                          ),
                        ),
                      ),
                      if (_criando) ...[
                        const SizedBox(height: 14),
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SizedBox(
                            width: 96,
                            child: TextField(
                              controller: _ddd,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.next,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
                              style: const TextStyle(fontSize: 20),
                              decoration: const InputDecoration(labelText: 'DDD', hintText: '62'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _telefone,
                              keyboardType: TextInputType.phone,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.telephoneNumberNational],
                              inputFormatters: const [FormatoNumeroTelefone()],
                              style: const TextStyle(fontSize: 20),
                              decoration: const InputDecoration(
                                  labelText: 'Telefone', hintText: '99928-5293', prefixIcon: Icon(Icons.phone_outlined)),
                            ),
                          ),
                        ]),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _indicacao,
                          textInputAction: TextInputAction.done,
                          autocorrect: false,
                          onSubmitted: (_) => _enviar(),
                          style: const TextStyle(fontSize: 20),
                          decoration: const InputDecoration(
                            labelText: 'Código de indicação (opcional)',
                            hintText: 'Ex.: pequeno',
                            helperText: 'Com código: $descontoIndicacao% de desconto na assinatura.',
                            prefixIcon: Icon(Icons.card_giftcard_outlined),
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text('Prefere o app simples ou completo?',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        EscolhaVersao(valor: _versao, onChanged: (v) => setState(() => _versao = v)),
                        const SizedBox(height: 6),
                        const Text('Os 30 dias de teste são grátis nas duas. Dá para trocar depois em "Meu plano".',
                            style: TextStyle(color: Cores.tinta, fontSize: 14)),
                      ],
                      if (_erro != null) ...[
                        const SizedBox(height: 12),
                        Text(_erro!, style: const TextStyle(color: Cores.alerta, fontSize: 16, fontWeight: FontWeight.w600)),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Cores.laranja, foregroundColor: Cores.azul),
                        onPressed: _ocupado ? null : _enviar,
                        child: _ocupado
                            ? const SizedBox(
                                width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3))
                            : Text(_criando ? 'CRIAR CONTA' : 'ENTRAR'),
                      ),
                      const SizedBox(height: 8),
                      const BotaoInstalar(claro: true),
                      TextButton(
                        onPressed: _ocupado ? null : () => setState(() {
                              _criando = !_criando;
                              _erro = null;
                            }),
                        child: Text(_criando ? 'Já tenho conta' : 'Criar uma conta nova',
                            style: const TextStyle(fontSize: 17)),
                      ),
                      if (!_criando)
                        TextButton(
                          onPressed: _ocupado ? null : _esqueciSenha,
                          child: const Text('Esqueci a senha', style: TextStyle(fontSize: 17)),
                        ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
    );
  }
}

/// Tela inicial: logomarca no topo, vantagens, diagnóstico, planos, prévia e perguntas.
class _Marca extends StatelessWidget {
  const _Marca({required this.escolhido, required this.onPlano, this.onEntrar, this.cupom = ''});
  final PlanoEito? escolhido;

  /// Código que veio no link de indicação ('' quando não veio).
  final String cupom;
  final ValueChanged<PlanoEito?> onPlano;

  /// Só no celular: no computador o formulário já aparece ao lado.
  final VoidCallback? onEntrar;

  @override
  Widget build(BuildContext context) {
    const frase = TextStyle(color: Cores.tinta, fontSize: 17, height: 1.35);
    return Column(children: [
      if (cupom.isNotEmpty) ...[
        CartaoCupom(codigo: cupom, onUsar: () => onPlano(escolhido)),
        const SizedBox(height: 12),
      ],
      Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        decoration: BoxDecoration(color: const Color(0xFFFAFBFA), borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: SemEscurecer(child: Image.asset('assets/logo/eito_logomarca.jpg', width: 230, semanticLabel: Marca.nome))),
          const SizedBox(height: 14),
          Center(
            child: Container(
                width: 56, height: 3, decoration: BoxDecoration(color: Cores.laranja, borderRadius: BorderRadius.circular(2))),
          ),
          const SizedBox(height: 12),
          const Center(child: SeloGoias()),
          const SizedBox(height: 12),
          const Text(Marca.slogan,
              textAlign: TextAlign.center,
              style: TextStyle(color: Cores.olivaEscuro, fontSize: 20, height: 1.3, fontWeight: FontWeight.w700)),
          for (final t in Marca.apresentacao) ...[
            const SizedBox(height: 12),
            Text(t, textAlign: TextAlign.center, style: frase),
          ],
          const SizedBox(height: 14),
          const Text(Marca.fechamento,
              textAlign: TextAlign.center,
              style: TextStyle(color: Cores.olivaEscuro, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            decoration: BoxDecoration(color: const Color(0xFFEAF2E6), borderRadius: BorderRadius.circular(14)),
            child: const Column(children: [
              Text(Marca.nome,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Cores.olivaEscuro, fontSize: 17, fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text(Marca.descricao,
                  textAlign: TextAlign.center, style: TextStyle(color: Cores.tinta, fontSize: 15, height: 1.4)),
            ]),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Cores.laranja,
              foregroundColor: Cores.azul,
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: () => onPlano(escolhido),
            icon: const Icon(Icons.rocket_launch_outlined),
            label: const Text('TESTAR 30 DIAS GRÁTIS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          ),
          if (onEntrar != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Cores.olivaEscuro,
                side: const BorderSide(color: Cores.olivaEscuro, width: 2),
                minimumSize: const Size.fromHeight(50),
              ),
              onPressed: onEntrar,
              icon: const Icon(Icons.login),
              label: const Text('JÁ SOU CLIENTE · ENTRAR', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ),
          ],
          const SizedBox(height: 8),
          const Text('Sem cartão de crédito. Funciona no celular e no computador.',
              textAlign: TextAlign.center, style: TextStyle(color: Cores.tinta, fontSize: 13.5)),
          const SizedBox(height: 12),
          const Center(child: SeloGooglePlay()),
        ]),
      ),
      const SizedBox(height: 12),
      const _Vantagens(),
      const SizedBox(height: 12),
      const TresPassos(),
      const SizedBox(height: 12),
      const PlanilhaXEito(),
      const SizedBox(height: 16),
      const _Titulo('O Eito para você'),
      const CartoesPerfil(),
      const SizedBox(height: 16),
      const _Titulo('Descubra como está sua fazenda'),
      const CartaoDiagnostico(),
      const SizedBox(height: 10),
      const CartaoAgendaFiscal(),
      const SizedBox(height: 10),
      const CartaoAgendaFiscal(sanitaria: true),
      const SizedBox(height: 16),
      const _Titulo('Planos'),
      CalculadoraPlano(onPlano: onPlano),
      const SizedBox(height: 12),
      _Promocao(escolhido: escolhido, onPlano: onPlano),
      const SizedBox(height: 12),
      const FaixaConfianca(),
      const SizedBox(height: 16),
      const PreviaDoApp(),
      const SizedBox(height: 12),
      const _ConhecaEito(),
      const SizedBox(height: 16),
      const PerguntasFrequentes(),
      const SizedBox(height: 10),
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: BotaoWhatsApp.verde,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
        ),
        onPressed: BotaoWhatsApp.abrir,
        icon: const Icon(Icons.chat),
        label: const Text('Ficou com dúvida? Fale com a gente', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
      ),
    ]);
  }
}

/// "Conheça o Eito": folder completo e vídeo de 30 segundos, lado a lado.
class _ConhecaEito extends StatelessWidget {
  const _ConhecaEito();

  static void _abrir(String caminho) => launchUrl(Uri.base.resolve(caminho), webOnlyWindowName: '_blank');

  /// Vídeo numa janela por cima da tela; se não der, abre a página do vídeo.
  /// Vídeo de 30 segundos no YouTube (Short do canal do Eito).
  static const youtubeVideo = 'XvZL2mIC2ig';

  static void _video() {
    if (!abrirJanelaVideo('yt:$youtubeVideo', 'Eito em 30 segundos')) {
      launchUrl(Uri.parse('https://youtube.com/shorts/$youtubeVideo'), mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget botao(IconData icone, String titulo, String sub, Color cor, VoidCallback aoTocar) => Expanded(
          child: Material(
            color: cor,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: aoTocar,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 14, 10, 14),
                child: Column(children: [
                  Icon(icone, color: Colors.white, size: 34),
                  const SizedBox(height: 6),
                  Text(titulo,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 2),
                  Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13)),
                ]),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(color: const Color(0xFFFAFBFA), borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Conheça o Eito',
            textAlign: TextAlign.center,
            style: TextStyle(color: Cores.olivaEscuro, fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            botao(Icons.menu_book, '1. Folder completo', 'Todas as funções', const Color(0xFF2E7D32), () => _abrir('/folder.html')),
            const SizedBox(width: 10),
            botao(Icons.play_circle_fill, '2. Assista ao vídeo', '30 segundos', const Color(0xFFC62828), _video),
          ]),
        ),
      ]),
    );
  }
}

/// Selo "Disponível no Google Play", que abre a ficha do app na loja.
class SeloGooglePlay extends StatelessWidget {
  const SeloGooglePlay({super.key});

  static const pacote = 'br.com.eitogestao.app';

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => launchUrl(Uri.parse('https://play.google.com/store/apps/details?id=$pacote'),
              mode: LaunchMode.externalApplication),
          child: const Padding(
            padding: EdgeInsets.fromLTRB(12, 8, 18, 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.shop, color: Color(0xFF34A853), size: 32),
              SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('DISPONÍVEL NO', style: TextStyle(color: Colors.white, fontSize: 12.5, letterSpacing: .8)),
                Text('Google Play', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w700, height: 1.1)),
              ]),
            ]),
          ),
        ),
      );
}

/// Botão redondo do WhatsApp de atendimento, flutuando no canto da tela.
class BotaoWhatsApp extends StatelessWidget {
  const BotaoWhatsApp({super.key});

  static const verde = Color(0xFF25D366);

  static void abrir() => launchUrl(
        Uri.parse('https://wa.me/${Marca.whatsapp}?text=${Uri.encodeComponent('Olá! Quero saber mais sobre o Eito.')}'),
        mode: LaunchMode.externalApplication,
      );

  @override
  Widget build(BuildContext context) => const Tooltip(
        message: 'Fale com a gente no WhatsApp',
        child: Material(
          color: verde,
          shape: CircleBorder(side: BorderSide(color: Colors.white, width: 3)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: CircleBorder(),
            onTap: abrir,
            child: SizedBox(width: 60, height: 60, child: Icon(Icons.chat, color: Colors.white, size: 34)),
          ),
        ),
      );
}

/// Título de seção da tela inicial, em branco sobre a foto.
class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Row(children: [
          Container(width: 4, height: 22, decoration: BoxDecoration(color: Cores.laranja, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Expanded(
            child: Text(texto,
                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900, shadows: [
                  Shadow(color: Colors.black54, blurRadius: 6),
                ])),
          ),
        ]),
      );
}

/// Dois cartões para escolher a versão do app: simples ou completa.
class EscolhaVersao extends StatelessWidget {
  const EscolhaVersao({super.key, required this.valor, required this.onChanged});
  final String valor;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget opcao(String v, IconData icone, String titulo, String texto) {
      final marcado = valor == v;
      return Expanded(
        child: Material(
          color: marcado ? const Color(0xFFEAF2E6) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: marcado ? Cores.oliva : const Color(0xFFDDE3DF), width: marcado ? 2.5 : 1),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => onChanged(v),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(icone, color: Cores.olivaEscuro, size: 26),
                  const Spacer(),
                  Icon(marcado ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: Cores.oliva),
                ]),
                const SizedBox(height: 6),
                Text(titulo, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Cores.olivaEscuro)),
                const SizedBox(height: 4),
                Text(texto, style: const TextStyle(fontSize: 13.5, color: Cores.tinta, height: 1.3)),
              ]),
            ),
          ),
        ),
      );
    }

    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        opcao('simples', Icons.touch_app_outlined, 'Simples',
            'Só o essencial: animais, pesagem, vacinas, compras, vendas e contas. Botões grandes e voz.'),
        const SizedBox(width: 10),
        opcao('completa', Icons.dashboard_customize_outlined, 'Completo',
            'Tudo: inseminação, confinamento, estoque, dieta, equipe, LCDPR e relatórios.'),
      ]),
    );
  }
}

/// Faixa da promoção de assinatura, no topo da tela de login.
class _Promocao extends StatelessWidget {
  const _Promocao({required this.escolhido, required this.onPlano});
  final PlanoEito? escolhido;
  final ValueChanged<PlanoEito?> onPlano;


  Widget _cartaoPlano(PlanoEito p, bool marcado) => Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            elevation: marcado ? 6 : 1,
            child: InkWell(
              onTap: () => onPlano(p),
              child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: marcado ? Cores.oliva : Colors.transparent, width: 3),
            ),
            child: Column(children: [
              Text(p.titulo,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Cores.tinta, fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(p.maxAnimais == null ? 'acima de 300 animais' : 'até ${p.maxAnimais} animais',
                  textAlign: TextAlign.center, style: const TextStyle(color: Cores.tinta, fontSize: 13)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: p.completo ? Cores.olivaEscuro : const Color(0xFFEAF2E6),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(p.versao,
                    style: TextStyle(
                        color: p.completo ? Colors.white : Cores.olivaEscuro, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('R\$ ${p.mes}',
                    style: const TextStyle(color: Cores.olivaEscuro, fontSize: 22, fontWeight: FontWeight.w900)),
              ),
              const Text('por mês', style: TextStyle(color: Cores.tinta, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('ou R\$ ${p.ano}/ano',
                    style: const TextStyle(color: Cores.tinta, fontSize: 13, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: marcado ? Cores.olivaEscuro : Cores.oliva,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(marcado ? Icons.check_circle : Icons.touch_app, color: Colors.white, size: 16),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(marcado ? 'Escolhido' : 'Começar grátis',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
            ]),
          ),
            ),
          );

  @override
  Widget build(BuildContext context) {
    Widget plano(PlanoEito p) {
      final marcado = escolhido == p;
      final destaque = p == PlanoEito.media;
      return Expanded(child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
        Padding(padding: const EdgeInsets.only(top: 10), child: _cartaoPlano(p, marcado)),
        if (destaque)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xFFD84315), borderRadius: BorderRadius.circular(20)),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.star, color: Cores.laranja, size: 14),
                  SizedBox(width: 3),
                  Text('MAIS ESCOLHIDO',
                      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: .5)),
                ]),
              ),
            ),
          ),
      ]));
    }


    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Cores.laranja, borderRadius: BorderRadius.circular(20)),
      child: Column(children: [
        const Text('ASSINE HOJE',
            style: TextStyle(color: Cores.olivaEscuro, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
        const SizedBox(height: 10),
        // Dois por linha no celular: quatro lado a lado ficariam apertados.
        for (final linha in [PlanoEito.todos.sublist(0, 2), PlanoEito.todos.sublist(2)]) ...[
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              plano(linha[0]),
              const SizedBox(width: 8),
              plano(linha[1]),
            ]),
          ),
          const SizedBox(height: 8),
        ],
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .7), borderRadius: BorderRadius.circular(12)),
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.savings_outlined, color: Color(0xFFD84315)),
            SizedBox(width: 6),
            Flexible(
              child: Text('No plano anual, cerca de 2 meses saem grátis',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFBF360C), fontSize: 15, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Cores.olivaEscuro,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(52),
          ),
          onPressed: () => onPlano(escolhido),
          icon: const Icon(Icons.rocket_launch_outlined),
          label: const Text('TESTAR 30 DIAS GRÁTIS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        ),
        const SizedBox(height: 4),
        const Text('Toque num plano para começar. Sem cartão de crédito.',
            textAlign: TextAlign.center, style: TextStyle(color: Cores.olivaEscuro, fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        const Text('Com código de indicação: $descontoIndicacao% de desconto.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Cores.olivaEscuro, fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        const Text('Promoção por tempo limitado.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Cores.olivaEscuro, fontSize: 16, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}


/// Convite para baixar a Agenda Fiscal (web/calendario-fiscal.html) ou a
/// Agenda Sanitária do Pecuarista (web/agenda-sanitaria.html).
class CartaoAgendaFiscal extends StatelessWidget {
  const CartaoAgendaFiscal({super.key, this.sanitaria = false});
  final bool sanitaria;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => launchUrl(Uri.base.resolve(sanitaria ? '/agenda-sanitaria.html' : '/calendario-fiscal.html'),
            webOnlyWindowName: '_blank'),
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: sanitaria ? const Color(0xFFE0F2F1) : Cores.laranja,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: sanitaria ? const Color(0xFF004D40) : Cores.olivaEscuro, width: 2),
          ),
          child: Row(children: [
            Icon(sanitaria ? Icons.health_and_safety_outlined : Icons.event_note,
                color: sanitaria ? const Color(0xFF004D40) : Cores.azul, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(sanitaria ? 'Agenda Sanitária do Pecuarista 2027' : 'Agenda Fiscal do Pecuarista 2027',
                    style: TextStyle(
                        color: sanitaria ? const Color(0xFF004D40) : Cores.azul, fontWeight: FontWeight.w900, fontSize: 17)),
                Text(
                    sanitaria
                        ? 'Rebanho sadio, porteira aberta. PDF grátis com vacinas, vermífugo, brucelose e checklist do mês.'
                        : 'Nenhum prazo passa da porteira. PDF grátis com IR, ITR, CCIR, Funrural e checklist do mês.',
                    style: const TextStyle(color: Cores.tinta, fontSize: 13.5)),
              ]),
            ),
            Icon(Icons.download, color: sanitaria ? const Color(0xFF004D40) : Cores.azul),
          ]),
        ),
      ),
    );
  }
}

/// Convite do diagnóstico grátis, no topo da tela inicial (antes do login).
class CartaoDiagnostico extends StatelessWidget {
  const CartaoDiagnostico({super.key});

  void _abrir() => launchUrl(Uri.base.resolve('/diagnostico.html'), webOnlyWindowName: '_blank');

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _abrir,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF002776), Color(0xFF0B4AA8)]),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Cores.laranja, width: 2),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Relogio(posicao: 0.78, limites: (0.35, 0.6), tamanho: 74),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(color: Cores.laranja, borderRadius: BorderRadius.circular(20)),
                    child: const Text('GRÁTIS',
                        style: TextStyle(color: Cores.azul, fontWeight: FontWeight.w900, fontSize: 13, letterSpacing: 1)),
                  ),
                  const SizedBox(height: 4),
                  const Text('Diagnóstico da sua fazenda',
                      style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900, height: 1.15)),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            const Text(
              'Responda em 3 minutos e veja na hora a nota da sua fazenda: custo por cabeça, ganho de peso, '
              'lotação, mortalidade e preço de venda, com os pontos para melhorar.',
              style: TextStyle(color: Color(0xFFDCE6FF), fontSize: 15, height: 1.35),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Cores.laranja,
                foregroundColor: Cores.azul,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: _abrir,
              icon: const Icon(Icons.speed),
              label: const Text('FAZER MEU DIAGNÓSTICO', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ),
            const SizedBox(height: 6),
            const Text('Sem cadastro. Não precisa ser assinante.',
                textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFB8C8F0), fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}

/// Faixa no cadastro com o plano tocado na tela inicial.
class _PlanoEscolhido extends StatelessWidget {
  const _PlanoEscolhido(this.plano, {required this.onTrocar});
  final PlanoEito plano;
  final VoidCallback onTrocar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFE4F4E8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Cores.oliva, width: 1.5),
      ),
      child: Row(children: [
        const Icon(Icons.check_circle, color: Cores.oliva),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${plano.titulo} · R\$ ${plano.mes}/mês',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Cores.olivaEscuro)),
            const Text('Começa com 30 dias grátis. Paga só se continuar.',
                style: TextStyle(fontSize: 13, color: Cores.tinta)),
          ]),
        ),
        TextButton(onPressed: onTrocar, child: const Text('Trocar')),
      ]),
    );
  }
}

/// Rodapé fixo do celular com o convite para o teste grátis.
class _BarraTestar extends StatelessWidget {
  const _BarraTestar({required this.onTestar});
  final VoidCallback onTestar;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black38, blurRadius: 12, offset: Offset(0, -2))],
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Cores.laranja,
                  foregroundColor: Cores.azul,
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: onTestar,
                icon: const Icon(Icons.rocket_launch_outlined),
                label: const Text('TESTAR 30 DIAS GRÁTIS', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quatro vantagens do Eito com ícones coloridos.
class _Vantagens extends StatelessWidget {
  const _Vantagens();

  static const _itens = [
    (Icons.wifi_off, 'Funciona sem internet no curral', Color(0xFF1565C0)),
    (Icons.bluetooth, 'Balança e bastão Bluetooth', Color(0xFF6A1B9A)),
    (Icons.mic_none, 'Lança por voz e pelo WhatsApp', Color(0xFFD84315)),
    (Icons.verified_user_outlined, 'Seus dados protegidos', Color(0xFF2E7D32)),
  ];

  @override
  Widget build(BuildContext context) {
    Widget item((IconData, String, Color) v) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              CircleAvatar(radius: 18, backgroundColor: v.$3, child: Icon(v.$1, color: Colors.white, size: 20)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(v.$2,
                    style: const TextStyle(color: Cores.tinta, fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.2)),
              ),
            ]),
          ),
        );
    return Column(children: [
      for (final (n, linha) in [_itens.sublist(0, 2), _itens.sublist(2)].indexed) ...[
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            item(linha[0]),
            const SizedBox(width: 8),
            item(linha[1]),
          ]),
        ),
        if (n == 0) const SizedBox(height: 8),
      ],
    ]);
  }
}

/// Telas do app que passam sozinhas (as mesmas da Google Play).
class PreviaDoApp extends StatefulWidget {
  const PreviaDoApp({super.key, this.automatico = true});

  /// Passa de tela sozinho (desligado nos testes).
  final bool automatico;

  @override
  State<PreviaDoApp> createState() => _PreviaDoAppState();
}

class _PreviaDoAppState extends State<PreviaDoApp> {
  static const total = 7;
  final _paginas = PageController(viewportFraction: .62);
  Timer? _timer;
  int _atual = 0;

  @override
  void initState() {
    super.initState();
    if (widget.automatico) {
      _timer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (!_paginas.hasClients) return;
        _paginas.animateToPage((_atual + 1) % total,
            duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _paginas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Cores.olivaEscuro, Cores.oliva], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(children: [
        const Text('Veja o Eito por dentro',
            style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        SizedBox(
          height: 380,
          child: PageView.builder(
            controller: _paginas,
            itemCount: total,
            onPageChanged: (i) => setState(() => _atual = i),
            itemBuilder: (_, i) => AnimatedScale(
              scale: i == _atual ? 1 : .9,
              duration: const Duration(milliseconds: 300),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SemEscurecer(child: Image.asset('assets/imagens/telas/tela-${i + 1}.jpg', fit: BoxFit.contain)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < total; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == _atual ? 20 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == _atual ? Cores.laranja : Colors.white54,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
        ]),
      ]),
    );
  }
}

/// Dúvidas de quem ainda não assinou.
class PerguntasFrequentes extends StatelessWidget {
  const PerguntasFrequentes({super.key});

  static const perguntas = [
    ('Preciso de cartão de crédito para testar?',
        'Não. Os 30 dias de teste são grátis e não pedem cartão.'),
    ('Funciona sem internet?',
        'Sim. Depois do primeiro acesso com sinal, você lança no curral sem internet e o Eito envia tudo sozinho quando o sinal volta.'),
    ('Tem para iPhone e Android?',
        'Sim. O Eito abre no navegador de qualquer celular, tablet ou computador e pode ser instalado na tela inicial pelo botão "Instalar app".'),
    ('Posso trocar de plano ou parar quando quiser?',
        'Sim. Você troca de plano em "Meu plano" e não há fidelidade.'),
    ('Meus dados ficam seguros?',
        'Ficam na nuvem do Google (Firebase), com cópia no aparelho. Só você e quem você convidar para a equipe veem a fazenda, e dá para ligar a verificação em duas etapas.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFAFBFA),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Text('Perguntas frequentes',
              style: TextStyle(color: Cores.olivaEscuro, fontSize: 20, fontWeight: FontWeight.w900)),
        ),
        for (final (p, r) in perguntas)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 8),
              childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              iconColor: Cores.oliva,
              title: Text(p, style: const TextStyle(color: Cores.tinta, fontSize: 16, fontWeight: FontWeight.w700)),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(r, style: const TextStyle(color: Cores.tinta, fontSize: 15, height: 1.4)),
                ),
              ],
            ),
          ),
      ]),
      ),
    );
  }
}
