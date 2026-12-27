import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'dados/db.dart';
import 'dados/equipe.dart';
import 'dados/cotacao_compra.dart';
import 'dados/plataforma.dart';
import 'dados/servicos_nuvem.dart';
import 'dispositivos/leitor_teclado.dart';
import 'firebase_options.dart';
import 'marca.dart';
import 'tema.dart';
import 'dados/preferencias_atalhos.dart' show PreferenciasTela;
import 'dados/lixeira.dart';
import 'util/util.dart' show mensageiro;
import 'telas/atalhos_app.dart' show abrirAtalhoDoIcone, abrirCurralDoPeao;
import 'telas/ajuda.dart';
import 'telas/backup.dart';
import 'telas/clima.dart';
import 'telas/patrimonio.dart';
import 'telas/pesagem_avulsa.dart';
import 'telas/base.dart';
import 'telas/ficha_animal.dart';
import 'telas/chuva.dart';
import 'telas/custos.dart';
import 'telas/cotacao_arroba.dart';
import 'telas/dividas.dart';
import 'telas/confinamento.dart';
import 'telas/dieta.dart';
import 'telas/entradas.dart';
import 'telas/equipe.dart';
import 'telas/estoque.dart';
import 'telas/inicio.dart';
import 'telas/login.dart';
import 'telas/financeiro.dart';
import 'telas/caixa.dart' show FluxoCaixaMensalPage;
import 'telas/contas_extras.dart' show SaldosPage;
import 'telas/funcionarios.dart';
import 'telas/maquinas.dart';
import 'telas/pnib.dart';
import 'telas/fiscal.dart';
import 'telas/painel_indicadores.dart';
import 'telas/romaneio.dart';
import 'telas/comercial.dart';
import 'telas/resultado.dart';
import 'telas/sanidade_oficial.dart';
import 'telas/volumoso.dart';
import 'telas/contratos.dart';
import 'telas/extrato.dart';
import 'telas/guia.dart';
import 'telas/lotes.dart';
import 'telas/mapa.dart';
import 'telas/animais.dart';
import 'telas/contatos.dart';
import 'telas/cotacao_compra.dart' show CotacoesCompraPage;
import 'telas/piquetes.dart';
import 'telas/producao_leite.dart';
import 'telas/propriedades.dart';
import 'telas/proteinado.dart';
import 'telas/relatorio_financeiro.dart';
import 'telas/relatorios.dart';
import 'telas/reproducao.dart';
import 'telas/sanidade.dart';
import 'telas/vendas.dart';
import 'telas/vender_esperar.dart';
import 'widgets/logo_eito.dart';
import 'widgets/tela_escura.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // App Check (reCAPTCHA v3): o Google exige para a IA do "Pergunte ao Eito".
  // Sem esperar: sem sinal, o app abre do mesmo jeito.
  if (iaDisponivel) {
    FirebaseAppCheck.instance
        .activate(providerWeb: ReCaptchaV3Provider(chaveRecaptcha))
        .catchError((Object _) {});
  }

  // Modo offline obrigatório: tudo é gravado primeiro no aparelho e a
  // nuvem recebe sozinha quando o celular pega sinal.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );
  // E-mails de verificação e recuperação de senha em português.
  await FirebaseAuth.instance.setLanguageCode('pt');

  // Bastão RFID e balança no modo teclado: escuta o app inteiro.
  LeitorTeclado.instancia.iniciar();

  // Letra grande e sol forte já valem na primeira tela.
  await PreferenciasTela.ler();
  await Lixeira.ligar();

  runApp(const EitoApp());
}

class EitoApp extends StatelessWidget {
  const EitoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([PreferenciasTela.letraGrande, PreferenciasTela.solForte, PreferenciasTela.escura]),
      builder: (context, _) =>
          _app(PreferenciasTela.letraGrande.value, PreferenciasTela.solForte.value, PreferenciasTela.escura.value),
    );
  }

  Widget _app(bool letraGrande, bool solForte, bool escura) {
    return MaterialApp(
      title: Marca.nome,
      scaffoldMessengerKey: mensageiro,
      debugShowCheckedModeBanner: false,
      theme: temaEito(solForte: solForte),
      // Letra grande aumenta tudo junto (textos e botões); sol forte põe o texto em negrito.
      builder: (context, filho) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: letraGrande
                ? TextScaler.linear(mq.textScaler.scale(1) * PreferenciasTela.fatorLetraGrande)
                : mq.textScaler,
            boldText: solForte || mq.boldText,
          ),
          child: comTelaEscura(escura, filho ?? const SizedBox.shrink()),
        );
      },
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const TelaCarregando();
          }
          final usuario = snap.data;
          if (usuario == null) return const TelaLogin();
          // A key garante dados novos se outra pessoa entrar.
          return CarregarDados(key: ValueKey(usuario.uid), usuario: usuario);
        },
      ),
    );
  }
}

/// Liga os dados do usuário (cópia no aparelho + nuvem) antes de abrir o app.
class CarregarDados extends StatefulWidget {
  const CarregarDados({super.key, required this.usuario});
  final User usuario;

  @override
  State<CarregarDados> createState() => _CarregarDadosState();
}

class _CarregarDadosState extends State<CarregarDados> {
  late Future<void> _pronto;

  @override
  void initState() {
    super.initState();
    Nav.historico.clear();
    Nav.secao.value = secPainel;
    _pronto = _iniciar();
  }

  /// Abre os dados do próprio usuário ou, se ele está numa equipe, os do dono.
  Future<void> _iniciar() async {
    var u = widget.usuario;
    final peao = ehLoginDePeao(u.email);
    // Quem acabou de confirmar o e-mail precisa de um token novo para ler o convite.
    if (!peao && !u.emailVerified) {
      try {
        // Com limite de tempo: sem sinal, a abertura não pode ficar parada aqui.
        await u.reload().timeout(const Duration(seconds: 5));
        u = FirebaseAuth.instance.currentUser ?? u;
        if (u.emailVerified) await u.getIdToken(true).timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
    final acesso = await Equipe.procurarAcesso(u.uid, u.email, aceitar: _aceitarConvite);
    if (acesso == null && peao) {
      throw 'Este login não está ligado a nenhuma fazenda. Fale com o dono.';
    }
    await Db.iniciar(u.uid,
        dono: acesso?.dono,
        papel: acesso?.papel ?? 'dono',
        nome: acesso?.nome ?? u.displayName ?? u.email ?? '',
        fazendas: acesso?.fazendas);
    await Plataforma.registrarAcesso(u, dono: acesso?.dono, papel: acesso?.papel ?? 'dono');
    Plataforma.iniciarAvisos(u.uid);
    if (Db.ehDono) Plataforma.acertarEmailDosAvisos(u);
    if (!Db.ehCampo) CotacoesCompra.iniciar();
    // O veterinário abre direto na reprodução.
    if (Db.ehVeterinario) Nav.secao.value = secReproducao;
    if (Db.ehZootecnista) Nav.secao.value = secDieta;
    if (Db.ehContador) Nav.secao.value = secRelatorioFinanceiro;
  }

  /// Pergunta antes de entrar na equipe de outra pessoa.
  Future<bool> _aceitarConvite(String donoNome, String papel) async {
    if (!mounted) return false;
    final quem = donoNome.isEmpty ? 'Um produtor' : donoNome;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Convite para a equipe'),
        content: Text('$quem convidou você para trabalhar na fazenda como ${papeis[papel] ?? papel}.\n\n'
            'Ao aceitar, o app abre os dados dessa fazenda. Só aceite se conhece quem convidou.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('RECUSAR')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ACEITAR')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _pronto,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return const TelaCarregando(mensagem: 'Carregando o rebanho…');
        }
        if (s.hasError || Db.prop.value == null) {
          return Scaffold(
            backgroundColor: Cores.olivaEscuro,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const LogoEito(tamanho: 88),
                  const SizedBox(height: 16),
                  Text(s.hasError ? 'Não foi possível abrir os dados.\n${s.error}' : 'Não foi possível abrir os dados.\nConfira o sinal e tente de novo.',
                      textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18)),
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Cores.laranja, foregroundColor: Cores.azul),
                    onPressed: () => setState(() => _pronto = _iniciar()),
                    child: const Text('TENTAR DE NOVO'),
                  ),
                  TextButton(
                    onPressed: () => FirebaseAuth.instance.signOut(),
                    child: const Text('Sair da conta', style: TextStyle(color: Colors.white70)),
                  ),
                ]),
              ),
            ),
          );
        }
        return Inicio(usuario: widget.usuario);
      },
    );
  }
}

/// Mostra a seção escolhida no menu lateral. O botão Voltar leva ao Painel.
/// Encostar o bastão no brinco em qualquer seção abre a ficha rápida do animal.
class Inicio extends StatefulWidget {
  const Inicio({super.key, required this.usuario});
  final User usuario;

  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  VoidCallback? _cancelarLeitor;

  @override
  void initState() {
    super.initState();
    Nav.usuario = widget.usuario;
    _cancelarLeitor = LeitorTeclado.instancia.assinar(_aoLer);
    Db.recusado.addListener(_avisarRecusa);
    // Aberto por um atalho do ícone do app (segurar o dedo no ícone do Eito).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      abrirCurralDoPeao(context, Uri.base);
      abrirAtalhoDoIcone(context, Uri.base);
    });
  }

  @override
  void dispose() {
    _cancelarLeitor?.call();
    Db.recusado.removeListener(_avisarRecusa);
    super.dispose();
  }

  /// O papel não pode gravar o que tentou: avisa em vez de "salvar" e sumir depois.
  void _avisarRecusa() {
    final msg = Db.recusado.value;
    if (msg == null || !mounted) return;
    Db.recusado.value = null;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), backgroundColor: Cores.alerta, duration: const Duration(seconds: 6)));
  }

  Future<void> _aoLer(String codigo) async {
    // Só age se nenhuma outra tela estiver aberta por cima.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    await abrirPorCodigo(context, codigo);
  }

  static Widget _pagina(int i) => switch (i) {
        secPropriedades => const PropriedadesPage(),
        secLotes => const LotesPage(),
        secRebanho => const AnimaisPage(),
        secReproducao => const ReproducaoPage(),
        secSanidade => const SanidadePage(),
        secLeite => const ProducaoLeitePage(),
        secPiquetes => const PiquetesPage(),
        secPastagem => const PastagemPage(),
        secRecuperacaoPastagem => const RecuperacaoPastagemPage(grupo: 'Recuperação'),
        secCorrecaoPastagem => const RecuperacaoPastagemPage(grupo: 'Correção'),
        secMapa => const MapaPage(),
        secEntradas => const EntradasPage(),
        secVendas => const SaidasPage(),
        secCustos => const CustosPage(),
        secDividas => const DividasPage(),
        secContas => const ResumoContasPage(),
        secDespesas => const ContasPage(tipo: 'Despesa'),
        secReceitas => const ContasPage(tipo: 'Receita'),
        secSaldoCaixa => const SaldosPage(),
        secFluxoCaixa => const FluxoCaixaMensalPage(),
        secProteinado => const ProteinadoPage(),
        secEstoque => const EstoquePage(),
        secMedicamentos => const EstoquePage(medicamentos: true),
        secCotacaoMedicamentos => const CotacoesCompraPage(tipo: tipoMedicamentos),
        secCotacaoInsumos => const CotacoesCompraPage(tipo: tipoInsumos),
        secFornecedores => const ContatosPage(tipo: 'Fornecedor'),
        secFornecedoresMedicamentos => const ContatosPage(fornece: 'Medicamentos'),
        secFornecedoresInsumos => const ContatosPage(fornece: 'Insumos'),
        secCompradores => const ContatosPage(tipo: 'Comprador'),
        secCadastroMedicamentos => const CadastroProdutosPage(medicamentos: true),
        secCadastroInsumos => const CadastroProdutosPage(),
        secDieta => const DietaPage(),
        secConfinamento => const ConfinamentoPage(),
        secCotacao => const CotacaoArrobaPage(),
        secVender => const VenderEsperarPage(),
        secChuva => const ChuvaPage(),
        secRelatorios => const RelatoriosPage(),
        secExportacoes => const ExportacoesPage(doMenu: true),
        secBackup => const BackupPage(),
        secTarefas => const TarefasPage(),
        secHistorico => const HistoricoPage(doMenu: true),
        secRelatorioFinanceiro => const RelatorioFinanceiroPage(),
        secPatrimonio => const PatrimonioPage(),
        secClima => const ClimaPage(),
        secAjuda => const AjudaPage(),
        secPesagem => const PesagensPage(),
        secPesagemAvulsa => const PesagemAvulsaPage(doMenu: true),
        secContagem => const ContagemPage(doMenu: true),
        secMaquinas => const MaquinasPage(),
        secFuncionarios => const FuncionariosPage(),
        secPrestadores => const PrestadoresPage(),
        secRomaneio => const RomaneioPage(),
        secComercial => const ComercialPage(),
        secLucro => const ResultadoPage(),
        secPnib => const PnibPage(),
        secFiscal => const FiscalPage(),
        secNormas => const NormasPage(),
        secAgendaSanitaria => const AgendaSanitariaPage(),
        secIndicadores => const PainelIndicadoresPage(),
        secSanidadeOficial => const SanidadeOficialPage(),
        secVolumoso => const VolumosoPage(),
        secContratos => const ContratosPage(),
        secExtrato => const ExtratoPage(),
        secMovInsumos => const MovimentosEstoquePage(),
        secMovMedicamentos => const MovimentosEstoquePage(medicamentos: true),
        secNascimentos => const NascimentosPage(),
        secMortes => const SaidasPage(tipo: TipoSaidas.mortes),
        secOutrasSaidas => const SaidasPage(tipo: TipoSaidas.outras),
        secContatos => const ContatosPage(),
        secGuia => const GuiaPage(),
        _ => const InicioPage(),
      };

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Nav.secao,
      builder: (context, i, _) => PopScope(
        canPop: i == secPainel,
        onPopInvokedWithResult: (saiu, _) {
          if (!saiu) Nav.ir(secPainel);
        },
        child: KeyedSubtree(key: ValueKey(i), child: _pagina(podeVer(i) ? i : secPainel)),
      ),
    );
  }
}
