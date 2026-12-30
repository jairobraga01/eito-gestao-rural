// Estrutura comum: menu lateral, faixa da propriedade e botão + com atalhos.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dados/ajuda_telas.dart';
import '../dados/cotacao_compra.dart';
import '../dados/db.dart';
import '../dados/equipe.dart';
import '../dados/painel_criador.dart';
import '../dados/plataforma.dart';
import '../dados/indicacoes.dart';
import '../dados/planos.dart';
import '../dados/preferencias_atalhos.dart';
import '../marca.dart';
import '../tema.dart';
import '../util/util.dart';
import '../widgets/barra_sincronia.dart';
import '../widgets/botao_instalar.dart';
import '../widgets/logo_eito.dart';
import 'animais.dart';
import 'atalhos_app.dart' show BarraInferior, lancarComDesfazer, mostrarAjustesTela;
import 'assistente.dart';
import 'avisos_email.dart';
import 'conta.dart';
import 'cotacao_compra.dart' show AlertaCotacaoRespondida, FaixaCotacaoRecebida;
import 'dispositivos.dart';
import 'lixeira.dart';
import '../dispositivos/instalar_stub.dart' if (dart.library.js_interop) '../dispositivos/instalar_web.dart' show atualizarApp;
import 'equipe.dart';
import 'financeiro.dart' show ContaFormPage;
import 'indicacoes.dart';
import 'criador.dart';
import 'lancamento_voz.dart';
import 'menu_extras.dart';
import 'lancar_documento.dart';
import 'lancar_whatsapp.dart';
import 'lotes.dart';
import 'modo_curral.dart';
import 'dia_a_dia.dart';
import 'modo_inseminacao.dart';
import 'painel_gado.dart';
import 'propriedades.dart';
import 'reproducao.dart';
import 'sanidade.dart';

/// Seção mostrada pelo menu lateral (índice em [itensMenu]).
class Nav {
  Nav._();
  static final secao = ValueNotifier<int>(0);

  /// Telas por onde a pessoa passou (para o botão Voltar). O Painel zera.
  static final historico = <int>[];

  /// Anota de onde veio e troca a seção (sem contar uso nem atalhos).
  static void trocar(int i) {
    if (i == secPainel) {
      historico.clear();
    } else if (i != secao.value) {
      historico.add(secao.value);
      if (historico.length > 30) historico.removeAt(0);
    }
    secao.value = i;
  }

  static void ir(int i) {
    trocar(i);
    if (i < itensMenu.length) PainelCriador.contarTela(itensMenu[i].$1);
    // O painel, a ajuda e o guia não entram no "Continuar".
    if (i != secPainel && i != secAjuda && i != secGuia) PreferenciasAtalhos.anotar(i);
  }

  /// Volta para a tela anterior do menu (sem anotar no histórico).
  static void voltar() {
    if (historico.isEmpty) return;
    secao.value = historico.removeLast();
  }

  /// Usuário logado (mostrado no menu).
  static User? usuario;

  /// Versão simples: mostrar no menu também o que fica na versão completa (com cadeado).
  static final mostrarTudo = ValueNotifier<bool>(false);
}

const itensMenu = <(String, IconData)>[
  ('Painel', Icons.dashboard_outlined),
  ('Minhas fazendas', Icons.home_work_outlined),
  ('Lotes', Icons.workspaces_outline),
  ('Animais', Icons.pets_outlined),
  ('Reprodução', Icons.favorite_border),
  ('Sanidade', Icons.vaccines_outlined),
  ('Produção leiteira', Icons.local_drink_outlined),
  ('Piquete/Pasto', Icons.fence),
  ('Pastagem', Icons.grass),
  ('Mapa e ocorrências', Icons.map_outlined),
  ('Gado comprado', Icons.arrow_circle_down_outlined),
  ('Gado vendido', Icons.arrow_circle_up_outlined),
  ('Quanto custa cada cabeça', Icons.attach_money),
  ('Dívidas e financiamentos', Icons.account_balance_outlined),
  ('Contas a pagar e receber', Icons.receipt_long_outlined),
  ('Fórmulas: Proteinados/Rações', Icons.agriculture_outlined),
  ('Estoque de insumos', Icons.inventory_2_outlined),
  ('Dieta do cocho', Icons.restaurant_outlined),
  ('Cotação da arroba', Icons.trending_up),
  ('Vender ou esperar', Icons.balance),
  ('Chuva', Icons.water_drop_outlined),
  ('Relatórios', Icons.bar_chart),
  ('Arquivos para o contador', Icons.ios_share),
  ('Backup', Icons.backup_outlined),
  ('Tarefas', Icons.task_alt),
  ('Quem lançou o quê', Icons.history),
  ('Relatório financeiro', Icons.summarize_outlined),
  ('Patrimônio', Icons.account_balance_wallet_outlined),
  ('Previsão do tempo (7 dias)', Icons.wb_sunny_outlined),
  ('Ajuda e suporte', Icons.support_agent),
  ('Pesagem', Icons.monitor_weight_outlined),
  ('Nascimentos', Icons.child_friendly_outlined),
  ('Mortes', Icons.heart_broken_outlined),
  ('Outras Causas', Icons.more_horiz),
  ('Todos os contatos', Icons.contacts_outlined),
  ('Guia do Usuário', Icons.menu_book_outlined),
  ('Estoque de Medicamentos', Icons.medication_outlined),
  ('Cotação de Medicamentos', Icons.request_quote_outlined),
  ('Cotação de Insumos', Icons.request_quote_outlined),
  ('Fornecedores de Medicamentos', Icons.local_shipping_outlined),
  ('Fornecedores de Insumos', Icons.local_shipping_outlined),
  ('Todos os fornecedores', Icons.contacts_outlined),
  ('Compradores', Icons.storefront_outlined),
  ('Cadastro de Medicamentos', Icons.medication_outlined),
  ('Cadastro de Insumos', Icons.inventory_2_outlined),
  ('Recuperação de Pastagens', Icons.eco_outlined),
  ('Correção de Pastagens', Icons.landscape_outlined),
  ('Modo Confinamento', Icons.fence),
  ('Pesar gado sem cadastro', Icons.scale_outlined),
  ('Contagem do gado', Icons.format_list_numbered),
  ('Máquinas e veículos', Icons.agriculture),
  ('Funcionários', Icons.badge_outlined),
  ('Romaneio do frigorífico', Icons.receipt_long_outlined),
  ('Brinco oficial (PNIB)', Icons.verified_outlined),
  ('Vacinação obrigatória', Icons.health_and_safety_outlined),
  ('Volumoso (silagem, feno, cana)', Icons.grass),
  ('Arrendamento e aluguel de pasto', Icons.handshake_outlined),
  ('Extrato do banco (OFX)', Icons.account_balance_outlined),
  ('Entrada/Saída de Insumos', Icons.swap_vert),
  ('Entrada/Saída de Medicamentos', Icons.swap_vert),
  ('Agenda Fiscal', Icons.request_quote_outlined),
  ('Números da fazenda', Icons.speed),
  ('Venda e embarque', Icons.local_shipping_outlined),
  ('Lucro e prejuízo', Icons.query_stats),
  ('Despesas e Pagamentos', Icons.payments_outlined),
  ('Receitas e Recebimentos', Icons.savings_outlined),
  ('Normas e Regulamentações', Icons.gavel_outlined),
  ('Agenda Sanitária', Icons.health_and_safety_outlined),
  ('Saldo em Caixa', Icons.account_balance_wallet),
  ('Fluxo de Caixa', Icons.waterfall_chart),
  ('Prestadores de Serviço', Icons.handyman_outlined),
];

// Índices usados pelos atalhos.
const secPainel = 0, secPropriedades = 1, secLotes = 2, secRebanho = 3, secReproducao = 4,
    secSanidade = 5, secLeite = 6, secPiquetes = 7, secPastagem = 8, secMapa = 9, secEntradas = 10, secVendas = 11,
    secCustos = 12, secDividas = 13, secContas = 14, secProteinado = 15, secEstoque = 16, secDieta = 17,
    secCotacao = 18, secVender = 19, secChuva = 20, secRelatorios = 21, secExportacoes = 22, secBackup = 23,
    secTarefas = 24, secHistorico = 25, secRelatorioFinanceiro = 26, secPatrimonio = 27, secClima = 28,
    secAjuda = 29, secPesagem = 30, secNascimentos = 31, secMortes = 32, secOutrasSaidas = 33, secContatos = 34, secGuia = 35, secMedicamentos = 36,
    secCotacaoMedicamentos = 37, secCotacaoInsumos = 38, secFornecedoresMedicamentos = 39,
    secFornecedoresInsumos = 40, secFornecedores = 41, secCompradores = 42, secCadastroMedicamentos = 43,
    secCadastroInsumos = 44, secRecuperacaoPastagem = 45, secCorrecaoPastagem = 46, secConfinamento = 47,
    secPesagemAvulsa = 48, secContagem = 49, secMaquinas = 50, secFuncionarios = 51, secRomaneio = 52, secPnib = 53, secSanidadeOficial = 54, secVolumoso = 55, secContratos = 56, secExtrato = 57,
    secMovInsumos = 58, secMovMedicamentos = 59, secFiscal = 60, secIndicadores = 61, secComercial = 62, secLucro = 63,
    secDespesas = 64, secReceitas = 65, secNormas = 66, secAgendaSanitaria = 67, secSaldoCaixa = 68, secFluxoCaixa = 69,
    secPrestadores = 70;

/// Rebanho dividido em partes, cada uma com um título pequeno no menu.
const subgruposRebanho = <(String, List<int>)>[
  ('Animais e lotes', [secRebanho, secLotes, secPnib]),
  ('Manejo', [secReproducao, secSanidade, secSanidadeOficial, secPesagem, secPesagemAvulsa, secContagem, secLeite]),
  ('Gado que entrou', [secEntradas, secNascimentos]),
  ('Gado que saiu', [secVendas, secComercial, secRomaneio, secMortes, secOutrasSaidas]),
];

/// Tudo o que sai e tudo o que entra: um lugar só para cada um.
const grupoDespesas = 'Despesas e Pagamentos', grupoReceitas = 'Receitas e Recebimentos';
const grupoDiaADia = 'Dia a dia da fazenda';

/// Menu lateral agrupado por tópico (índices de [itensMenu]). Rebanho segue a
/// ordem de [subgruposRebanho].
const gruposMenu = <(String, IconData, List<int>)>[
  ('Rebanho', Icons.pets_outlined, [
    secRebanho, secLotes, secPnib, //
    secReproducao, secSanidade, secSanidadeOficial, secPesagem, secPesagemAvulsa, secContagem, secLeite, //
    secEntradas, secNascimentos, //
    secVendas, secComercial, secRomaneio, secMortes, secOutrasSaidas,
  ]),
  ('Pasto e fazenda', Icons.grass,
      [secPropriedades, secPiquetes, secPastagem, secMapa, secMaquinas, secRecuperacaoPastagem, secCorrecaoPastagem]),
  ('Clima', Icons.wb_sunny_outlined, [secChuva, secClima]),
  ('Nutrição', Icons.agriculture_outlined, [secProteinado, secDieta, secVolumoso]),
  ('Insumos', Icons.inventory_2_outlined, [secCadastroInsumos, secCotacaoInsumos, secMovInsumos, secEstoque]),
  ('Medicamentos', Icons.medication_outlined, [secCadastroMedicamentos, secCotacaoMedicamentos, secMovMedicamentos, secMedicamentos]),
  ('Fornecedores e compradores', Icons.local_shipping_outlined,
      [secFornecedoresMedicamentos, secFornecedoresInsumos, secFornecedores, secCompradores, secContatos]),
  // Despesas, Receitas, as Agendas e Normas têm um item só: o cartão abre a tela direto.
  (grupoDespesas, Icons.payments_outlined, [secDespesas]),
  (grupoReceitas, Icons.savings_outlined, [secReceitas]),
  ('Saldo em Caixa', Icons.account_balance_wallet, [secSaldoCaixa]),
  ('Financeiro', Icons.attach_money, [
    secContas, secFluxoCaixa, secLucro, secRelatorioFinanceiro, secPatrimonio, secCustos, secExtrato, secDividas, secContratos,
    secFuncionarios, secPrestadores,
  ]),
  ('Agenda Fiscal', Icons.request_quote_outlined, [secFiscal]),
  ('Agenda Sanitária', Icons.health_and_safety_outlined, [secAgendaSanitaria]),
  ('Normas e Regulamentações', Icons.gavel_outlined, [secNormas]),
  ('Preço do boi', Icons.trending_up, [secCotacao, secVender]),
  ('Relatórios e dados', Icons.bar_chart, [secIndicadores, secRelatorios, secExportacoes, secHistorico, secBackup]),
  // Abre a tela do Dia a dia direto, sem itens no menu.
  (grupoDiaADia, Icons.wb_twilight, []),
];

/// Outras palavras que acham a seção na busca do menu ("vacina" acha Sanidade).
const palavrasMenu = <int, String>{
  secRebanho: 'animal boi vaca bezerro gado cadastro brinco',
  secLotes: 'lote',
  secReproducao: 'prenhe prenhez iatf inseminacao diagnostico dg toque monta cobertura',
  secSanidade: 'vacina vacinacao remedio vermifugo carencia aplicacao',
  secSanidadeOficial: 'sanidade obrigatoria vacina aftosa brucelose raiva adab gta declaracao',
  secMedicamentos: 'vacina remedio',
  secCadastroMedicamentos: 'vacina remedio',
  secPesagem: 'peso balanca gmd ganho',
  secPesagemAvulsa: 'pesagem avulsa peso balanca',
  secContagem: 'contar drone video',
  secLeite: 'leite ordenha',
  secPnib: 'identificacao sisbov rastreabilidade chip rfid brinco oficial',
  secEntradas: 'entradas compras compra comprar entrada',
  secNascimentos: 'entradas parto bezerro cria maternidade',
  secVendas: 'saidas vendas venda vender saida gta frigorifico',
  secRomaneio: 'romaneio abate frigorifico',
  secComercial: 'embarque escala frigorifico trava termo b3 leilao caminhao frete reposicao gta habilitacao trace china precoce proposta',
  secMortes: 'morte morreu obito',
  secPiquetes: 'pasto piquete rodizio mudar',
  secPastagem: 'capim forragem',
  secMapa: 'mapa kml satelite',
  secChuva: 'pluviometro chuva',
  secClima: 'tempo previsao clima',
  secProteinado: 'racao sal mineral batida formular corte recria garrote leite creep bezerro concentrado',
  secDieta: 'cocho trato',
  secConfinamento: 'cocho trato engorda',
  secContas: 'financeiro pagar receber resumo dividas creditos',
  secDespesas: 'despesa gasto custo custas saida pagamento pagar conta boleto financeiro',
  secReceitas: 'receita receber recebimento entradas entrada dinheiro financeiro',
  secSaldoCaixa: 'saldo caixa dinheiro banco conta corrente extrato transferencia quanto tenho',
  secFluxoCaixa: 'fluxo caixa previsao previsto simular safra negativo mes a mes',
  secCustos: 'custos custo margem',
  secFuncionarios: 'folha salario diarista horista tarefeiro peao vaqueiro mao de obra recibo',
  secPrestadores: 'prestador servico fretista frete veterinario autonomo recibo',
  secLucro: 'lucro prejuizo por cabeca boi rendeu resultado dre margem rentabilidade equilibrio arroba produzida caixa previsto safra',
  secCotacao: 'mercado analise previsoes arroba b3 preco boi',
  secVender: 'arroba preco',
  secTarefas: 'tarefa equipe',
  secBackup: 'copia seguranca',
  secExportacoes: 'exportacoes gta lcdpr contador imposto',
  secFiscal: 'imposto funrural lcdpr ibs cbs calendario fiscal agenda prazos checklist itr ccir car reforma 2027 tributaria simular contribuinte declaracao comprador contador',
  secNormas: 'normas lei portaria sanitario pnib brucelose gta aftosa',
  secAgendaSanitaria: 'agenda sanitaria vacina vermifugo brucelose raiva clostridiose carrapato mosca reprodutivas calendario manejo',
  secRelatorios: 'relatorio pdf',
  secIndicadores: 'painel indicadores indicador gmd lotacao ua mortalidade desembolso nota relogio',
};

/// Outras palavras que acham o que está no menu mas não é uma seção
/// (modos, Ajustes do app e Minha Conta).
const palavrasForaDasSecoes = <String, String>{
  'Modo Curral': 'brete manejo servico',
  'Modo Inseminação': 'iatf ia protocolo diagnostico',
  'Lançar por voz': 'falar audio microfone',
  'Dúvidas? Pergunte ao Eito': 'pergunta assistente ajuda',
  grupoDiaADia: '',
  'Organizar o menu': 'ordem esconder arrumar',
  'Letra grande, sol forte e tela escura': 'fonte tamanho escuro noite modo ajustes',
  'Lixeira (o que foi apagado)': 'excluido recuperar restaurar desfazer',
  'Bastão e balança': 'bluetooth leitor chip aparelho conectar',
  'Atualizar o app': 'versao nova',
  'Avisos no celular e e-mail': 'notificacao alerta lembrete email',
  'Dados e senha da conta': 'trocar perfil nome telefone',
  'Equipe e permissões': 'convidar gerente peao usuario acesso',
  'Meu plano': 'assinatura preco pagar mensalidade',
  'Sair da conta': 'logout deslogar',
};

/// Cada palavra digitada é o começo de alguma palavra do texto ("pes" acha
/// Pesagem, mas não "despesa").
bool combinaBusca(String digitado, String texto) {
  final palavras = semAcento(texto).split(RegExp(r'[\s/(),.:-]+'));
  return semAcento(digitado.trim())
      .split(RegExp(r'\s+'))
      .where((k) => k.isNotEmpty)
      .every((k) => palavras.any((w) => w.startsWith(k)));
}

/// Seções que acham o texto digitado na busca do menu, na ordem do menu.
List<int> buscarNoMenu(String texto) {
  final k = semAcento(texto.trim());
  if (k.isEmpty) return const [];
  final achou = <int>[];
  final ordem = [secPainel, secConfinamento, secTarefas, for (final g in gruposMenu) ...g.$3, secGuia, secAjuda];
  for (final i in ordem) {
    if (achou.contains(i)) continue;
    final grupo = [
      for (final g in gruposMenu)
        if (g.$3.contains(i)) g.$1,
      for (final g in subgruposRebanho)
        if (g.$2.contains(i)) g.$1,
    ].join(' ');
    if (combinaBusca(k, '${itensMenu[i].$1} ${palavrasMenu[i] ?? ''} $grupo')) achou.add(i);
  }
  return achou;
}

/// Favoritos do menu, guardados no aparelho.
class FavoritosMenu {
  FavoritosMenu._();
  static const _chave = 'favoritos_menu';
  static final lista = ValueNotifier<List<int>>(const []);
  static bool _lido = false;

  static Future<void> ler() async {
    if (_lido) return;
    _lido = true;
    try {
      final p = await SharedPreferences.getInstance();
      lista.value = [
        for (final t in p.getStringList(_chave) ?? const <String>[])
          if (int.tryParse(t) case final i? when i >= 0 && i < itensMenu.length) i,
      ];
    } catch (_) {}
  }

  static bool tem(int secao) => lista.value.contains(secao);

  /// Põe ou tira dos favoritos; devolve true se ficou favorito.
  static bool alternar(int secao) {
    final nova = [...lista.value];
    final ficou = !nova.remove(secao);
    if (ficou) nova.add(secao);
    lista.value = nova;
    SharedPreferences.getInstance()
        .then((p) => p.setStringList(_chave, [for (final i in nova) '$i']))
        .catchError((Object _) => false);
    return ficou;
  }
}

/// Seções que o peão vê: o serviço de campo, sem financeiro nem cadastros da fazenda.
const secoesPeao = {
  secPainel, secRebanho, secReproducao, secSanidade, secLeite, secPiquetes, secPastagem, secMapa, secChuva, secTarefas,
  secClima, secAjuda, secGuia, secPesagem, secPesagemAvulsa, secContagem, secNascimentos, secRecuperacaoPastagem, secCorrecaoPastagem,
  secMaquinas, secPnib, secSanidadeOficial, secVolumoso, secAgendaSanitaria,
};

/// Seções que o veterinário vê: rebanho, reprodução e sanidade.
const secoesVeterinario = {
  secPainel, secRebanho, secReproducao, secSanidade, secPesagem, secPesagemAvulsa, secContagem, secNascimentos, secMedicamentos, secMovMedicamentos, secTarefas, secClima, secAjuda, secGuia,
  secPnib, secSanidadeOficial, secNormas, secAgendaSanitaria,
};

/// Seções do zootecnista: rebanho, pesagem, nutrição e estoque.
const secoesZootecnista = {
  secPainel, secRebanho, secPesagem, secPesagemAvulsa, secContagem, secProteinado, secEstoque, secCadastroInsumos, secMovInsumos, secDieta, secConfinamento, secPiquetes, secPastagem, secTarefas,
  secClima, secAjuda, secGuia, secRecuperacaoPastagem, secCorrecaoPastagem, secPnib, secSanidadeOficial, secVolumoso, secAgendaSanitaria,
};

/// Seções do contador: lança o financeiro; vê compras, vendas, relatórios e exportações.
const secoesContador = {
  secPainel, secRelatorioFinanceiro, secCustos, secContas, secContatos, secDividas, secPatrimonio, secCotacao,
  secFornecedoresMedicamentos, secFornecedoresInsumos, secFornecedores, secCompradores,
  secEntradas, secVendas, secRelatorios, secExportacoes, secAjuda, secGuia, secFuncionarios, secRomaneio, secContratos, secExtrato, secFiscal, secIndicadores, secComercial, secLucro,
  secDespesas, secReceitas, secNormas, secSaldoCaixa, secFluxoCaixa, secPrestadores,
};

/// Seções só do dono (nem o gerente vê).
const secoesDono = {secRelatorioFinanceiro, secLucro};

/// Versão simples (plano Fazenda Simples): só o dia a dia do rebanho e um financeiro básico.
/// Em ordem, como aparece no menu curto.
const menuSimples = [
  secRebanho, secPesagem, secPesagemAvulsa, secContagem, secSanidade, secNascimentos, secEntradas, secVendas, secMortes, secOutrasSaidas,
  secDespesas, secReceitas, secSaldoCaixa, secContas, secCotacao, secIndicadores, secPropriedades, secBackup,
];

/// Seções abertas na versão simples (as do menu curto, mais painel, guia e ajuda).
const secoesSimples = {...menuSimples, secPainel, secGuia, secAjuda};

/// O app está na versão simples (Fazenda Simples)? Teste, Cortesia e os outros planos usam a completa.
bool get versaoSimples => !planoAtual().completo;

/// A seção fica fora da versão simples, mas o papel a veria na completa (aparece com cadeado).
bool foraDoPlano(int secao) => versaoSimples && !secoesSimples.contains(secao) && _papelVe(secao);

/// Se quem está usando pode abrir a seção (o dono vê tudo; o gerente, tudo menos o que é só do dono).
bool podeVer(int secao) {
  if (versaoSimples && !secoesSimples.contains(secao)) return false;
  return _papelVe(secao);
}

bool _papelVe(int secao) {
  if (Db.ehPeao) return secoesPeao.contains(secao);
  if (Db.ehVeterinario) return secoesVeterinario.contains(secao);
  if (Db.ehZootecnista) return secoesZootecnista.contains(secao);
  if (Db.ehContador) return secoesContador.contains(secao);
  return Db.ehDono || !secoesDono.contains(secao);
}

/// Convite para subir de plano ao tocar numa função da versão completa.
/// No teste grátis, o dono pode passar para a versão completa na hora.
Future<void> convidarParaSubir(BuildContext context, String funcao) async {
  const pro = PlanoEito.simplesPro;
  final conta = Plataforma.conta.value;
  final teste = Db.ehDono && emTeste(conta, DateTime.now());
  // Quem é da equipe não muda o plano: só avisa que é com o dono.
  if (!Db.ehDono) {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.lock_outline, color: Cores.oliva, size: 36),
        title: Text('$funcao está na versão completa'),
        content: const Text('O plano desta fazenda usa a versão simples. Para liberar, fale com o dono da fazenda.'),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendi'))],
      ),
    );
    return;
  }
  final escolha = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.lock_open, color: Cores.oliva, size: 36),
      title: Text('$funcao está na versão completa'),
      content: Text(teste
          ? 'Você está testando a versão simples. Pode passar agora para a versão completa (a do ${pro.titulo}), '
              'grátis até o fim do teste. Seus animais e lançamentos continuam iguais.'
          : 'Seu plano ${PlanoEito.simples.titulo} usa a versão simples do app, com o essencial do dia a dia.\n\n'
              'No ${pro.titulo} (R\$ ${pro.mes}/mês ou R\$ ${pro.ano}/ano, também ${pro.resumoLimite}) você libera todas as funções. '
              'Seus animais e lançamentos continuam iguais ao mudar de plano.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Agora não')),
        FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(teste ? 'Testar a completa' : 'Ver planos')),
      ],
    ),
  );
  if (escolha != true) return;
  if (!teste) {
    if (context.mounted) await Navigator.push(context, MaterialPageRoute(builder: (_) => const MeuPlanoPage()));
    return;
  }
  try {
    await Plataforma.trocarVersaoDoTeste(conta!['uid'] as String, 'completa');
    Nav.mostrarTudo.value = false;
  } catch (e) {
    if (context.mounted) avisar(context, 'Não deu para trocar agora (sem internet?). Tente de novo.');
  }
}

/// Se quem está usando lança o serviço de campo (Modo Curral e atalhos; o contador não).
bool get podeLancar => !Db.ehContador;

/// Abre o Modo Curral (atalho para lançar o serviço do curral).
void abrirModoCurral(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const ModoCurral()));

/// Abre o Modo Inseminação (IA/IATF e diagnóstico em série).
void abrirModoInseminacao(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const ModoInseminacao()));

Future<void> sairDaConta(BuildContext context) async {
  final pendentes = Db.pendentes.value;
  final ok = await confirmar(
    context,
    'Sair da conta?',
    pendentes == 0
        ? 'Para voltar, entre de novo com o mesmo e-mail e senha.'
        : 'Há $pendentes lançamento(s) ainda sem sinal. Entre de novo com esta mesma conta para que sejam enviados.',
    ok: 'Sair',
  );
  if (!ok) return;
  await encerrarSessao();
}

/// Limpeza comum a sair da conta, sair da equipe e excluir a conta.
Future<void> encerrarSessao({bool sair = true}) async {
  Plataforma.pararAvisos();
  CotacoesCompra.parar();
  await Db.encerrar();
  if (sair) await FirebaseAuth.instance.signOut();
  Indicacoes.esquecerAdmin();
}

class MenuLateral extends StatelessWidget {
  const MenuLateral({super.key, this.fixo = false});

  /// Texto do campo "Procurar função" no topo do menu.
  static final busca = TextEditingController();

  /// Menu sempre aberto ao lado (telas largas, como no computador).
  final bool fixo;

  @override
  Widget build(BuildContext context) {
    void fechar() {
      MenuLateral.busca.clear();
      if (!fixo) Navigator.pop(context);
    }

    Widget item(IconData icone, String texto, VoidCallback onTap, {bool atual = false, Color? cor}) {
      return _ItemMenu(icone: icone, texto: texto, onTap: onTap, atual: atual, cor: cor);
    }

    return Drawer(
      backgroundColor: _MenuCores.fundo,
      shape: fixo ? const RoundedRectangleBorder() : null,
      child: ListenableBuilder(
        listenable: Listenable.merge(
            [Nav.secao, Nav.mostrarTudo, busca, FavoritosMenu.lista, PendenciasMenu.selos, OrdemMenu.ordem, OrdemMenu.escondidos]),
        builder: (context, _) => _lista(context, Nav.secao.value, fechar, item),
      ),
    );
  }

  Widget _lista(BuildContext context, int atual, VoidCallback fechar,
      Widget Function(IconData, String, VoidCallback, {bool atual, Color? cor}) item) {
    final simples = versaoSimples;
    // Item com cadeado: função da versão completa (abre o convite para subir de plano).
    Widget travado(IconData icone, String texto) => _ItemMenu(
          icone: icone,
          texto: texto,
          cor: _MenuCores.suave,
          seta: const Icon(Icons.lock_outline, color: _MenuCores.seta, size: 20),
          onTap: () {
            fechar();
            convidarParaSubir(context, texto);
          },
        );
    FavoritosMenu.ler();
    OrdemMenu.ler();
    PendenciasMenu.atualizar();
    // Item de uma seção: segurar o dedo põe ou tira dos favoritos (estrela).
    Widget secao(int i, {String? texto}) => _ItemMenu(
          icone: itensMenu[i].$2,
          texto: texto ?? itensMenu[i].$1,
          atual: i == atual,
          seta: FavoritosMenu.tem(i) ? const Icon(Icons.star, color: Color(0xFFF9A825), size: 20) : null,
          onTap: () {
            fechar();
            Nav.ir(i);
          },
          onLongPress: () {
            final ficou = FavoritosMenu.alternar(i);
            avisar(context, ficou ? '${itensMenu[i].$1} está nos favoritos.' : '${itensMenu[i].$1} saiu dos favoritos.');
          },
        );
    final topo = ClipPath(
              clipper: const _CurvaTopo(),
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [_MenuCores.topo, _MenuCores.topo2],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 20, 20, 44),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(children: [
                      LogoEito(tamanho: 44),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(Marca.nome,
                            style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    ValueListenableBuilder<Reg?>(
                      valueListenable: Db.prop,
                      builder: (c, p, _) => Text(txt(p?['nome']),
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                    if (Nav.usuario?.email != null)
                      Text(Nav.usuario!.email!, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 8),
                    // Quem está usando: função e plano, num selo claro.
                    ValueListenableBuilder<String?>(
                      valueListenable: Db.planoDaFazenda,
                      builder: (c, _, _) => Wrap(spacing: 6, runSpacing: 4, children: [
                        _SeloTopo(Icons.person_outline,
                            Db.ehDono ? 'Dono' : (papeis[Equipe.atual?.papel] ?? 'Equipe')),
                        _SeloTopo(Icons.workspace_premium_outlined, planoAtual().titulo),
                      ]),
                    ),
                    if (Equipe.atual != null)
                      Text(
                          '${papeis[Equipe.atual!.papel] ?? ''} · fazenda de '
                          '${Equipe.atual!.donoNome.isEmpty ? 'outra conta' : Equipe.atual!.donoNome}',
                          style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  ],
                ),
              ),
            );
    final procurar = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: TextField(
        controller: MenuLateral.busca,
        decoration: InputDecoration(
          isDense: true,
          prefixIcon: const Icon(Icons.search),
          hintText: 'Procurar função',
          suffixIcon: MenuLateral.busca.text.isEmpty
              ? IconButton(icon: const Icon(Icons.mic_none), tooltip: 'Procurar falando', onPressed: () => procurarPorVoz(context))
              : IconButton(icon: const Icon(Icons.close), tooltip: 'Limpar', onPressed: MenuLateral.busca.clear),
          filled: true,
          fillColor: const Color(0xFFF1F4F2),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        ),
      ),
    );
    void abrir(Widget p) {
      fechar();
      Navigator.push(context, MaterialPageRoute(builder: (_) => p));
    }

    final ajustes = <(IconData, String, Color, VoidCallback)>[
      (Icons.tune, 'Organizar o menu', const Color(0xFF00897B), () {
        fechar();
        Navigator.push(context, MaterialPageRoute(builder: (_) => const OrganizarMenuPage()));
      }),
      (Icons.format_size, 'Letra grande, sol forte e tela escura', const Color(0xFF5E35B1), () {
        fechar();
        mostrarAjustesTela(context);
      }),
      (Icons.delete_outline, 'Lixeira (o que foi apagado)', const Color(0xFF6D4C41), () {
        fechar();
        Navigator.push(context, MaterialPageRoute(builder: (_) => const LixeiraPage()));
      }),
      (Icons.bluetooth, 'Bastão e balança', const Color(0xFF1565C0), () {
        fechar();
        Navigator.push(context, MaterialPageRoute(builder: (_) => const TelaDispositivos()));
      }),
    ];
    final conta = <(IconData, String, Color, VoidCallback)>[
      (Icons.system_update_alt, 'Atualizar o app', Cores.oliva, () {
        fechar();
        atualizarApp();
      }),
      if (Db.ehDono)
        (Icons.mark_email_unread_outlined, 'Avisos no celular e e-mail', const Color(0xFFE65100), () {
          fechar();
          Navigator.push(context, MaterialPageRoute(builder: (_) => const AvisosEmailPage()));
        }),
      (Icons.manage_accounts_outlined, 'Dados e senha da conta', const Color(0xFF455A64), () {
        fechar();
        Navigator.push(context, MaterialPageRoute(builder: (_) => const TelaConta()));
      }),
      if (Db.ehDono && !simples)
        (Icons.group_outlined, 'Equipe e permissões', const Color(0xFF00838F), () {
          fechar();
          Navigator.push(context, MaterialPageRoute(builder: (_) => const EquipePage()));
        }),
      if (Db.ehDono)
        (Icons.workspace_premium_outlined, 'Meu plano', const Color(0xFFB8860B), () {
          fechar();
          Navigator.push(context, MaterialPageRoute(builder: (_) => const MeuPlanoPage()));
        }),
    ];
    if (MenuLateral.busca.text.trim().isNotEmpty) {
      final achou = buscarNoMenu(MenuLateral.busca.text).where(podeVer).toList();
      // O que está no menu mas não é seção: modos, Dia a dia, ajustes e conta.
      final outros = <(IconData, String, String, VoidCallback)>[
        for (final (icone, nome, pode, acao) in [
          (Icons.contactless_outlined, 'Modo Curral', podeLancar, () {
            fechar();
            abrirModoCurral(context);
          }),
          (Icons.favorite_border, 'Modo Inseminação', podeLancar && !simples, () {
            fechar();
            abrirModoInseminacao(context);
          }),
          (Icons.mic, 'Lançar por voz', podeLancar, () => abrir(const LancamentoVozPage())),
          (Icons.question_answer_outlined, 'Dúvidas? Pergunte ao Eito', true, () => abrir(const AssistentePage())),
          (Icons.wb_twilight, grupoDiaADia, !simples && !Db.ehContador, () => abrir(const DiaADiaPage())),
        ])
          if (pode) (icone, nome, palavrasForaDasSecoes[nome] ?? '', acao),
        if (!simples && !Db.ehContador)
          for (final (_, itens) in itensDiaADia())
            for (final (icone, _, nome, explica, tela) in itens) (icone, nome, explica, () => abrir(tela)),
        for (final (icone, nome, _, acao) in [...ajustes, ...conta]) (icone, nome, palavrasForaDasSecoes[nome] ?? '', acao),
        (Icons.logout, 'Sair da conta', palavrasForaDasSecoes['Sair da conta']!, () {
          fechar();
          sairDaConta(context);
        }),
      ].where((o) => combinaBusca(MenuLateral.busca.text, '${o.$2} ${o.$3}')).toList();
      return ListView(padding: EdgeInsets.zero, children: [
        topo,
        procurar,
        _RotuloMenu(achou.isEmpty && outros.isEmpty ? 'Nada encontrado' : 'Encontrado'),
        for (final i in achou) secao(i),
        for (final (icone, nome, _, acao) in outros) _ItemMenu(icone: icone, texto: nome, onTap: acao),
        if (achou.isEmpty && outros.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Text('Tente outra palavra, como "vacina", "peso", "chuva" ou "venda".',
                style: TextStyle(color: _MenuCores.suave)),
          ),
      ]);
    }
    final favoritos = FavoritosMenu.lista.value.where(podeVer).toList();
    return ListView(
          padding: EdgeInsets.zero,
          children: [
            topo,
            procurar,
            if (favoritos.isNotEmpty) ...[
              const _RotuloMenu('Meus favoritos'),
              _GradeMenu([
                for (final i in favoritos)
                  (itensMenu[i].$2, itensMenu[i].$1, corDaSecao(i), () {
                    fechar();
                    Nav.ir(i);
                  }),
              ]),
            ] else
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 10, 20, 0),
                child: Row(children: [
                  Icon(Icons.star, color: Color(0xFFF9A825), size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Segure o dedo num item do menu para ele ficar aqui, nos favoritos.',
                        style: TextStyle(color: _MenuCores.suave, fontSize: 14)),
                  ),
                ]),
              ),
            const _RotuloMenu('Principal'),
            item(itensMenu[0].$2, itensMenu[0].$1, () {
              fechar();
              Nav.ir(0);
            }, atual: atual == 0),
            // Modo Curral: atalho, abre por cima do app.
            if (podeLancar) Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Material(
                color: Cores.laranja.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(12),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  leading: const Icon(Icons.contactless_outlined, color: _MenuCores.titulo),
                  title: const Text('Modo Curral',
                      style: TextStyle(color: _MenuCores.titulo, fontSize: 16, fontWeight: FontWeight.w800)),
                  subtitle: const Text('Lançar o serviço do curral', style: TextStyle(color: _MenuCores.suave)),
                  onTap: () {
                    fechar();
                    abrirModoCurral(context);
                  },
                ),
              ),
            ),
            // Versão simples: lançar por voz em destaque, logo abaixo do Modo Curral.
            if (podeLancar && simples) Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Material(
                color: const Color(0xFF6A1B9A).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  leading: const Icon(Icons.mic, color: Color(0xFF6A1B9A)),
                  title: const Text('Lançar por voz',
                      style: TextStyle(color: Color(0xFF6A1B9A), fontSize: 16, fontWeight: FontWeight.w800)),
                  subtitle: const Text('Fale e o app anota no lugar certo', style: TextStyle(color: _MenuCores.suave)),
                  onTap: () {
                    fechar();
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const LancamentoVozPage()));
                  },
                ),
              ),
            ),
            // Modo Inseminação: logo abaixo do Modo Curral.
            if (podeLancar && !simples) Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Material(
                color: Cores.azul.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  leading: const Icon(Icons.favorite_border, color: Cores.azul),
                  title: const Text('Modo Inseminação',
                      style: TextStyle(color: Cores.azul, fontSize: 16, fontWeight: FontWeight.w800)),
                  subtitle: const Text('IA, IATF e diagnóstico', style: TextStyle(color: _MenuCores.suave)),
                  onTap: () {
                    fechar();
                    abrirModoInseminacao(context);
                  },
                ),
              ),
            ),
            // Modo Confinamento: logo abaixo do Modo Inseminação.
            if (podeVer(secConfinamento)) Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Material(
                color: Cores.olivaClaro.withValues(alpha: atual == secConfinamento ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(12),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  leading: Icon(itensMenu[secConfinamento].$2, color: Cores.olivaEscuro),
                  title: const Text('Modo Confinamento',
                      style: TextStyle(color: Cores.olivaEscuro, fontSize: 16, fontWeight: FontWeight.w800)),
                  subtitle: const Text('Curral, cocho, trato e resultado', style: TextStyle(color: _MenuCores.suave)),
                  onTap: () {
                    fechar();
                    Nav.ir(secConfinamento);
                  },
                ),
              ),
            ),
            if (podeVer(secTarefas)) secao(secTarefas),
            item(Icons.question_answer_outlined, 'Dúvidas? Pergunte ao Eito', () {
              fechar();
              Navigator.push(context, MaterialPageRoute(builder: (_) => const AssistentePage()));
            }),
            const _RotuloMenu('Fazenda'),
            // Versão simples: lista curta, sem grupos.
            if (simples)
              for (final i in menuSimples.where(podeVer))
                secao(i),
            if (simples)
              _ItemMenu(
                icone: Nav.mostrarTudo.value ? Icons.visibility_off_outlined : Icons.apps,
                texto: Nav.mostrarTudo.value ? 'Esconder as outras funções' : 'Mostrar todas as funções',
                cor: Cores.oliva,
                onTap: () => Nav.mostrarTudo.value = !Nav.mostrarTudo.value,
              ),
            if (simples && Nav.mostrarTudo.value) ...[
              const _RotuloMenu('Na versão completa'),
              if (podeLancar) travado(Icons.favorite_border, 'Modo Inseminação'),
              if (foraDoPlano(secConfinamento)) travado(itensMenu[secConfinamento].$2, 'Modo Confinamento'),
              if (foraDoPlano(secTarefas)) travado(itensMenu[secTarefas].$2, itensMenu[secTarefas].$1),
              for (final (titulo, icone, todos) in gruposMenu)
                if (todos.where(foraDoPlano).toSet().toList() case final itens when itens.isNotEmpty)
                  _GrupoMenu(
                    key: ValueKey('travado_$titulo'),
                    icone: icone,
                    titulo: titulo,
                    ativo: false,
                    children: [for (final i in itens) travado(itensMenu[i].$2, itensMenu[i].$1)],
                  ),
              if (Db.ehDono) travado(Icons.group_outlined, 'Equipe e permissões'),
            ],
            if (!simples)
            for (final (titulo, icone, todos) in gruposOrdenados())
              // Caderno, recados, ponto, conferência e as contas rápidas (uma tela só).
              if (titulo == grupoDiaADia) ...[
                if (!Db.ehContador)
                  _GrupoMenu(
                    key: ValueKey('menu_$titulo'),
                    icone: icone,
                    titulo: titulo,
                    ativo: false,
                    selo: PendenciasMenu.selos.value[titulo] ?? 0,
                    dicaSelo: PendenciasMenu.explica[titulo],
                    abrir: () => abrir(const DiaADiaPage()),
                    children: const [],
                  ),
              ] else if (todos.where(podeVer).toList() case final itens when itens.isNotEmpty)
              _GrupoMenu(
                key: ValueKey('menu_$titulo'),
                icone: icone,
                titulo: titulo,
                ativo: itens.contains(atual),
                selo: PendenciasMenu.selos.value[titulo] ?? 0,
                dicaSelo: PendenciasMenu.explica[titulo],
                lancar: lancarDoGrupo(context, titulo, fechar),
                dicaLancar: dicaLancar[titulo],
                abrir: itens.length == 1 && titulo != 'Rebanho'
                    ? () {
                        fechar();
                        Nav.ir(itens.first);
                      }
                    : null,
                children: titulo == 'Rebanho'
                    ? [
                        for (final (sub, secoes) in subgruposRebanho)
                          if (secoes.where(itens.contains).toList() case final daqui when daqui.isNotEmpty) ...[
                            _SubtituloMenu(sub),
                            for (final i in daqui) secao(i),
                          ],
                      ]
                    : [for (final i in itens) secao(i)],
              ),
            // Ferramentas e conta em lista, como os itens de Rebanho.
            _GrupoMenu(
              key: const ValueKey('menu_Ferramentas'),
              icone: Icons.build_outlined,
              titulo: 'Ajustes do app',
              ativo: false,
              children: [
            _ListaMenu(ajustes),
            FutureBuilder<bool>(
              future: Indicacoes.souAdmin(),
              builder: (c, s) => s.data == true
                  ? _ListaMenu([
                      (Icons.admin_panel_settings_outlined, 'Gestão de Clientes', Cores.azul, () {
                        fechar();
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const CriadorPage()));
                      }),
                      (Icons.dashboard_outlined, 'Relatório Gado Guaraí', const Color(0xFF2E7D32), () {
                        fechar();
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const PainelGadoPage()));
                      }),
                      (Icons.card_giftcard_outlined, 'Códigos de indicação', const Color(0xFFAD1457), () {
                        fechar();
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const IndicacoesPage()));
                      }),
                    ])
                  : const SizedBox.shrink(),
            ),
              ],
            ),
            _GrupoMenu(
              key: const ValueKey('menu_Ajuda e Informações'),
              icone: Icons.help_outline,
              titulo: 'Ajuda e Informações',
              ativo: false,
              sempreAberto: true,
              children: [
            _ListaMenu([
              (itensMenu[secAjuda].$2, itensMenu[secAjuda].$1, const Color(0xFF0277BD), () {
                fechar();
                Nav.ir(secAjuda);
              }),
              (itensMenu[secGuia].$2, itensMenu[secGuia].$1, const Color(0xFF2E7D32), () {
                fechar();
                Nav.ir(secGuia);
              }),
            ]),
              ],
            ),
            _GrupoMenu(
              key: const ValueKey('menu_Minha Conta'),
              icone: Icons.person_outline,
              titulo: 'Minha Conta',
              ativo: false,
              sempreAberto: true,
              children: [
            _ListaMenu(conta),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _MenuCores.sair,
                  side: BorderSide(color: _MenuCores.sair.withValues(alpha: 0.5)),
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                icon: const Icon(Icons.logout),
                label: const Text('Sair da conta'),
                onPressed: () {
                  fechar();
                  sairDaConta(context);
                },
              ),
            ),
            const SizedBox(height: 16),
          ],
        );
  }
}

/// Cores do menu lateral: fundo branco, topo verde em degradê e ícones finos cinza-escuro.
class _MenuCores {
  _MenuCores._();
  static const fundo = Colors.white;
  static const topo = Cores.olivaEscuro;
  static const topo2 = Cores.oliva;
  static const titulo = Cores.olivaEscuro;
  static const texto = Color(0xFF1F2A24);
  static const icone = Color(0xFF2F3A34);
  static const suave = Color(0xFF66736B);
  static const rotulo = Color(0xFF8A968F);
  /// Cor do cartão de cada grupo do menu (fundo claro, ícone e título na cor).
  static const corGrupo = <String, Color>{
    'Rebanho': Color(0xFF2E7D32),
    'Pasto e fazenda': Color(0xFF558B2F),
    'Clima': Color(0xFF0277BD),
    'Nutrição': Color(0xFF8D6E00),
    'Insumos': Color(0xFF6D4C41),
    'Medicamentos': Color(0xFF00838F),
    'Fornecedores e compradores': Color(0xFF4527A0),
    grupoDespesas: Color(0xFFC62828),
    grupoReceitas: Color(0xFF2E7D32),
    'Saldo em Caixa': Color(0xFF1565C0),
    'Financeiro': Color(0xFF00695C),
    'Agenda Fiscal': Color(0xFF283593),
    'Agenda Sanitária': Color(0xFF00695C),
    'Normas e Regulamentações': Color(0xFF5D4037),
    'Ajustes do app': Color(0xFF5E35B1),
    grupoDiaADia: Color(0xFF00897B),
    'Ajuda e Informações': Color(0xFF0277BD),
    'Minha Conta': Color(0xFF546E7A),
    'Preço do boi': Color(0xFFE65100),
    'Relatórios e dados': Color(0xFF455A64),
  };
  static const seta = Color(0xFFB0B8B3);
  static const sair = Cores.alerta;
}

/// Borda de baixo do topo do menu: desce da direita para a esquerda, em curva.
class _CurvaTopo extends CustomClipper<Path> {
  const _CurvaTopo();

  @override
  Path getClip(Size s) => Path()
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height - 44)
    ..quadraticBezierTo(s.width * 0.45, s.height - 8, s.width * 0.18, s.height - 4)
    ..quadraticBezierTo(0, s.height, 0, s.height - 30)
    ..close();

  @override
  bool shouldReclip(_CurvaTopo oldClipper) => false;
}

/// Cartões coloridos, dois por linha: ícone num círculo e o nome embaixo.
class _GradeMenu extends StatelessWidget {
  const _GradeMenu(this.itens);
  final List<(IconData, String, Color, VoidCallback)> itens;

  @override
  Widget build(BuildContext context) {
    Widget cartao((IconData, String, Color, VoidCallback) i) {
      final (icone, texto, cor, onTap) = i;
      return Material(
        color: cor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 104),
            padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: cor.withValues(alpha: 0.18),
                child: Icon(icone, color: cor, size: 24),
              ),
              const SizedBox(height: 10),
              Text(texto,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, height: 1.2, fontWeight: FontWeight.w700, color: Color.lerp(cor, Colors.black, 0.25))),
            ]),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Column(children: [
        for (var k = 0; k < itens.length; k += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Quando sobra um sozinho no fim, ele ocupa a linha toda.
                Expanded(child: cartao(itens[k])),
                if (k + 1 < itens.length) ...[
                  const SizedBox(width: 10),
                  Expanded(child: cartao(itens[k + 1])),
                ],
              ]),
            ),
          ),
      ]),
    );
  }
}

/// Itens de um grupo em lista simples (ícone e nome), como os de Rebanho.
class _ListaMenu extends StatelessWidget {
  const _ListaMenu(this.itens);
  final List<(IconData, String, Color, VoidCallback)> itens;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (final (icone, texto, _, onTap) in itens) _ItemMenu(icone: icone, texto: texto, onTap: onTap),
      ]);
}

/// Rótulo de seção do menu (como "SGD" no exemplo).
class _RotuloMenu extends StatelessWidget {
  const _RotuloMenu(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 20, 6),
        child: Text(texto.toUpperCase(),
            style: const TextStyle(
                color: _MenuCores.rotulo, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
      );
}

/// Linha do menu: ícone fino, texto escuro sem negrito e bem espaçado.
class _ItemMenu extends StatelessWidget {
  const _ItemMenu(
      {required this.icone,
      required this.texto,
      required this.onTap,
      this.atual = false,
      this.cor,
      this.seta,
      this.onLongPress});
  final IconData icone;

  final String texto;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool atual;
  final Color? cor;
  final Widget? seta;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: atual ? Cores.oliva.withValues(alpha: 0.16) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Icon(icone, size: 26, color: cor ?? (atual ? Cores.oliva : _MenuCores.icone)),
              const SizedBox(width: 20),
              Expanded(
                child: Text(texto,
                    style: TextStyle(
                      fontSize: 17,
                      color: cor ?? (atual ? _MenuCores.titulo : _MenuCores.texto),
                      fontWeight: atual ? FontWeight.w700 : FontWeight.w400,
                    )),
              ),
              if (seta != null) seta!,
            ]),
          ),
        ),
      ),
    );
  }
}

/// Título pequeno de uma parte dentro de um grupo (ex.: Entradas, dentro de Rebanho).
class _SubtituloMenu extends StatelessWidget {
  const _SubtituloMenu(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(24, 10, 16, 2),
        child: Text(texto.toUpperCase(),
            style: const TextStyle(color: Cores.olivaEscuro, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
      );
}

/// Grupo expansível com seta ">" que gira ao abrir.
class _GrupoMenu extends StatefulWidget {
  const _GrupoMenu(
      {super.key,
      required this.icone,
      required this.titulo,
      required this.ativo,
      required this.children,
      this.abrir,
      this.selo = 0,
      this.dicaSelo,
      this.lancar,
      this.dicaLancar,
      this.sempreAberto = false});
  final IconData icone;

  /// Grupo que fica sempre aberto, sem recolher (Ajuda e Informações, Minha Conta).
  final bool sempreAberto;
  /// Número de pendências (selo vermelho) e o que ele quer dizer.
  final int selo;
  final String? dicaSelo;
  /// Botão "+" que lança direto (ex.: despesa) e a dica dele.
  final VoidCallback? lancar;
  final String? dicaLancar;

  /// Só um grupo aberto por vez: o título do que está aberto.
  static final aberto = ValueNotifier<String?>(null);
  /// Grupo de um item só: tocar abre a tela direto, sem expandir.
  final VoidCallback? abrir;
  final String titulo;
  final bool ativo;
  final List<Widget> children;

  @override
  State<_GrupoMenu> createState() => _GrupoMenuState();
}

class _GrupoMenuState extends State<_GrupoMenu> {
  // Antes de tocar em algum grupo, fica aberto o grupo da tela atual.
  bool get aberto =>
      widget.sempreAberto ||
      (_GrupoMenu.aberto.value == null ? widget.ativo : _GrupoMenu.aberto.value == widget.titulo);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: _GrupoMenu.aberto,
        builder: (context, _, _) => _cartao(context),
      );

  Widget _cartao(BuildContext context) {
    // Cada grupo é um cartão colorido, como os modos do topo do menu.
    final cor = corDoGrupo(widget.titulo);
    final aberto = this.aberto;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Material(
          color: cor.withValues(alpha: widget.ativo && !aberto ? 0.20 : 0.12),
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          // O nome com a seta e o "+" são dois toques separados, lado a lado.
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: InkWell(
                  onTap: widget.sempreAberto ? null : widget.abrir ?? () => _GrupoMenu.aberto.value = aberto ? '' : widget.titulo,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, widget.lancar == null ? 16 : 10, widget.lancar == null ? 12 : 2, widget.lancar == null ? 16 : 10),
                    child: Row(children: [
                      // Com o "+", o selo vai em cima do ícone para sobrar lugar ao nome.
                      Badge(
                        isLabelVisible: widget.selo > 0 && widget.lancar != null,
                        offset: const Offset(2, -8),
                        backgroundColor: const Color(0xFFD32F2F),
                        textColor: Colors.white,
                        label: Text(widget.selo > 99 ? '99+' : '${widget.selo}',
                            semanticsLabel: '${widget.selo} ${widget.dicaSelo ?? 'pendência(s)'}'),
                        child: Icon(widget.icone, size: 28, color: cor),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Text(widget.titulo,
                            // Com a letra grande, "Recebimentos" ainda cabe inteiro ao lado do "+".
                            textScaler: widget.lancar == null
                                ? null
                                : MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.1),
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: cor)),
                      ),
                      if (widget.selo > 0 && widget.lancar == null)
                        Tooltip(
                          message: '${widget.selo} ${widget.dicaSelo ?? 'pendência(s)'}',
                          child: Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            constraints: const BoxConstraints(minWidth: 24),
                            decoration: BoxDecoration(color: const Color(0xFFD32F2F), borderRadius: BorderRadius.circular(12)),
                            child: Text(widget.selo > 99 ? '99+' : '${widget.selo}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
                          ),
                        ),
                      if (!widget.sempreAberto)
                        AnimatedRotation(
                          turns: aberto && widget.abrir == null ? 0.25 : 0,
                          duration: const Duration(milliseconds: 180),
                          child: Icon(Icons.chevron_right, color: cor, size: 26),
                        ),
                    ]),
                  ),
                ),
              ),
              if (widget.lancar != null) ...[
                VerticalDivider(width: 1, thickness: 1, indent: 10, endIndent: 10, color: cor.withValues(alpha: 0.35)),
                Tooltip(
                  message: widget.dicaLancar ?? 'Lançar',
                  child: InkWell(
                    onTap: widget.lancar,
                    child: SizedBox(
                      width: 60,
                      height: 60, // mesma altura dos outros cartões
                      child: Center(
                        child: CircleAvatar(
                          radius: 20,
                          backgroundColor: cor,
                          foregroundColor: Colors.white,
                          child: const Icon(Icons.add, size: 20),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 180),
        alignment: Alignment.topCenter,
        child: aberto && widget.abrir == null
            ? Container(
                margin: const EdgeInsets.only(left: 24, right: 12, top: 2, bottom: 6),
                padding: const EdgeInsets.symmetric(vertical: 4),
                // Itens do grupo num tom bem mais claro da cor do cartão.
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(10),
                  border: Border(left: BorderSide(color: cor.withValues(alpha: 0.45), width: 3)),
                ),
                child: Column(children: widget.children),
              )
            : const SizedBox(width: double.infinity),
      ),
    ]);
  }
}

/// Selo claro no topo do menu (função e plano de quem está usando).
class _SeloTopo extends StatelessWidget {
  const _SeloTopo(this.icone, this.texto);
  final IconData icone;
  final String texto;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(texto, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
        ]),
      );
}

/// Cor do cartão de um grupo do menu.
Color corDoGrupo(String titulo) => _MenuCores.corGrupo[titulo] ?? Cores.olivaEscuro;

/// Cor de uma seção: a do grupo em que ela está.
Color corDaSecao(int secao) {
  for (final g in gruposMenu) {
    if (g.$3.contains(secao)) return corDoGrupo(g.$1);
  }
  return Cores.olivaEscuro;
}

/// Janela com a explicação curta da tela e o caminho para o Guia completo.
void mostrarAjudaDaTela(BuildContext context, String titulo, String ajuda) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.help_outline, color: Cores.oliva, size: 28),
            const SizedBox(width: 10),
            Expanded(child: Text(titulo, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 14),
          Text(ajuda, style: const TextStyle(fontSize: 17, height: 1.45)),
          const SizedBox(height: 18),
          Row(children: [
            TextButton.icon(
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Ver o Guia completo'),
              onPressed: () {
                Navigator.pop(c);
                Nav.ir(secGuia);
              },
            ),
            const Spacer(),
            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Entendi')),
          ]),
        ]),
      ),
    ),
  );
}

/// Faixa com a propriedade atual; tocar troca de propriedade.
class PropriedadeBar extends StatelessWidget {
  const PropriedadeBar({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Reg?>(
      valueListenable: Db.prop,
      builder: (context, p, _) => Material(
        color: Cores.olivaEscuro,
        child: InkWell(
          onTap: () => escolherPropriedade(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.home_work_outlined, color: Colors.white70),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    txt(p?['nome']).toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white, letterSpacing: 0.4, fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down, color: Cores.laranja, size: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> escolherPropriedade(BuildContext context) async {
  final props = await Db.propriedades();
  if (!context.mounted) return;
  final op = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Escolha a propriedade', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          for (final p in props)
            ListTile(
              leading: Icon(p['id'] == Db.pid ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: Cores.oliva),
              title: Text(txt(p['nome'])),
              subtitle: Text('${p['qtd']} animal(is)${txt(p['uf']).isEmpty ? '' : ' · ${p['uf']}'}'),
              onTap: () => Navigator.pop(c, p['id']),
            ),
          if (Db.podeGravar('propriedades')) ...[
          const Divider(),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Adicionar propriedade'),
            onTap: () => Navigator.pop(c, 'nova'),
          ),
          ],
        ],
      ),
    ),
  );
  if (op is int) {
    await Db.selecionarPropriedade(op);
  } else if (op == 'nova' && context.mounted) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const PropriedadeFormPage()));
  }
}

/// Tela principal de uma seção: barra do Eito, menu lateral e faixa da propriedade.
/// Em telas largas (computador), o menu fica sempre aberto à esquerda.
class Pagina extends StatelessWidget {
  const Pagina(
      {super.key, required this.titulo, required this.corpo, this.fab, this.acoes, this.atalhosTopo = true});
  final String titulo;
  final Widget corpo;
  final Widget? fab;

  /// Mostra o microfone e o Modo Curral na barra de cima (o Painel já tem os dois no + e embaixo).
  final bool atalhosTopo;
  final List<Widget>? acoes;

  @override
  Widget build(BuildContext context) {
    final largo = MediaQuery.sizeOf(context).width >= 1000;
    final conteudo = Column(children: [
      const BarraSincronia(),
      const BotaoInstalar(),
      const FaixaComunicados(),
      const FaixaCotacaoRecebida(),
      const PropriedadeBar(),
      Expanded(child: corpo),
    ]);
    return Scaffold(
      drawer: largo ? null : const MenuLateral(),
      // No celular, Painel, Animais, Fila do dia, Curral e Menu ficam sempre embaixo.
      bottomNavigationBar: largo ? null : const BarraInferior(),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        // Menu com nome escrito: o ícone sozinho passa despercebido. Tela
        // aberta de outra (ou vinda de outra seção) mostra Voltar; no celular
        // o Menu continua na barra de baixo.
        leading: Navigator.of(context).canPop() || Nav.historico.isNotEmpty
            ? BotaoVoltar(largo: largo)
            : (largo ? null : const BotaoMenu()),
        leadingWidth: Navigator.of(context).canPop() || Nav.historico.isNotEmpty ? (largo ? 112 : 118) : (largo ? null : 128),
        titleSpacing: largo ? null : 4,
        title: Text(titulo),
        actions: [
          // No celular, os botões da direita rolam de lado em vez de cobrir o Menu.
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: largo ? double.infinity : MediaQuery.sizeOf(context).width - 140),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                ...?acoes,
                // "?" explica a tela em poucas linhas.
                if (ajudaDaTela(titulo) case final ajuda?)
                  IconButton(
                    tooltip: 'Para que serve esta tela?',
                    icon: const Icon(Icons.help_outline),
                    onPressed: () => mostrarAjudaDaTela(context, titulo, ajuda),
                  ),
                const AlertaCotacaoRespondida(),
                const SininhoAvisos(),
                // Voz em qualquer tela: fala o lançamento e o app grava no lugar certo.
                if (podeLancar && atalhosTopo)
                  IconButton(
                    tooltip: 'Lançar por voz',
                    icon: const Icon(Icons.mic, color: Cores.laranja),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LancamentoVozPage())),
                  ),
                if (podeLancar && atalhosTopo)
                  IconButton(
                    tooltip: 'Modo Curral',
                    icon: const Icon(Icons.contactless_outlined, color: Cores.laranja),
                    onPressed: () => abrirModoCurral(context),
                  ),
              ]),
            ),
          ),
        ],
      ),
      floatingActionButton: fab,
      body: largo
          ? Row(children: [
              const SizedBox(width: 290, child: MenuLateral(fixo: true)),
              const VerticalDivider(width: 1),
              Expanded(child: conteudo),
            ])
          : conteudo,
    );
  }
}

/// Botão do topo que volta para a tela anterior, com o nome escrito.
class BotaoVoltar extends StatelessWidget {
  const BotaoVoltar({super.key, this.largo = false});
  final bool largo;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
      child: Material(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: const Key('botao-voltar'),
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            final nav = Navigator.of(context);
            if (nav.canPop()) {
              nav.maybePop();
            } else {
              Nav.voltar();
            }
          },
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Row(children: [
              Icon(Icons.arrow_back, color: Colors.white, size: 26),
              SizedBox(width: 4),
              Expanded(
                child: Text('Voltar', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Botão do topo que abre o menu lateral, com o nome escrito.
class BotaoMenu extends StatelessWidget {
  const BotaoMenu({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 0, 6),
      child: Material(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => Scaffold.of(context).openDrawer(),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Row(children: [
              Icon(Icons.menu, color: Colors.white, size: 26),
              SizedBox(width: 4),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Menu', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, height: 1.1)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('(Clique/Aperte Aqui)',
                        style: TextStyle(color: Cores.laranja, fontSize: 12, fontWeight: FontWeight.w700, height: 1.1)),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Botão + que abre os atalhos de cadastro.
class AcoesFab extends StatelessWidget {
  const AcoesFab({super.key});

  /// (rótulo, ícone, cor, tela, tabelas que o lançamento grava). As cores são as
  /// mesmas dos atalhos do painel, para reconhecer sem ler.
  static final _itens = <(String, IconData, Color, Widget Function(), List<String>)>[
    ('Modo Curral', Icons.contactless_outlined, Cores.olivaEscuro, () => const ModoCurral(), ['pesagens']),
    ('Lançar por voz', Icons.mic, const Color(0xFF6A1B9A), () => const LancamentoVozPage(), ['pesagens']),
    ('Lançar do WhatsApp', Icons.chat_outlined, const Color(0xFF2E7D32), () => const LancarWhatsAppPage(),
        ['pesagens']),
    ('Lançar por foto ou PDF', Icons.document_scanner_outlined, const Color(0xFF5D4037),
        () => const LancarDocumentoPage(), ['estoque']),
    ('Receita', Icons.trending_up, Cores.sucesso, () => const ContaFormPage(receita: true), ['contas']),
    ('Despesa', Icons.trending_down, Cores.alerta, () => const ContaFormPage(), ['contas']),
    ('Propriedade', Icons.home_work_outlined, const Color(0xFF558B2F), () => const PropriedadeFormPage(),
        ['propriedades']),
    ('Lote', Icons.workspaces_outline, Cores.olivaEscuro, () => const LoteFormPage(), ['lotes']),
    ('Animal', Icons.pets, const Color(0xFF2E7D32), () => const AnimalFormPage(), ['animais']),
    ('Nascimento', Icons.child_friendly_outlined, const Color(0xFF6A1B9A), () => const NascimentoFormPage(),
        ['animais', 'reproducoes']),
    ('Reprodução', Icons.favorite_border, const Color(0xFFAD1457), () => const ReproducaoFormPage(),
        ['reproducoes']),
    ('Sanidade', Icons.vaccines_outlined, const Color(0xFF00796B), () => const SanidadeFormPage(), ['sanidade']),
    ('Pesagem', Icons.monitor_weight_outlined, const Color(0xFF1565C0), () => const PesagemFormPage(),
        ['pesagens']),
  ];

  /// Modos (várias gravações seguidas, cada um com o seu desfazer): abrem sem o aviso de Desfazer.
  static const _modos = {'Modo Curral', 'Lançar por voz', 'Lançar do WhatsApp', 'Lançar por foto ou PDF'};

  /// Atalhos que a versão simples não mostra.
  static const _soCompleta = {'Lançar do WhatsApp', 'Lançar por foto ou PDF', 'Lote', 'Reprodução'};

  void _abrir(BuildContext context) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar',
      barrierColor: Colors.black54,
      pageBuilder: (c, _, __) => SafeArea(
        child: Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Material(
              type: MaterialType.transparency,
              child: SingleChildScrollView(
                reverse: true, // em tela baixa, começa pelo fim, com o X à vista
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final (texto, icone, cor, tela, _) in _itens
                        .where((it) => it.$5.every(Db.podeGravar) && !(versaoSimples && _soCompleta.contains(it.$1))))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4, right: 4),
                        child: InkWell(
                          onTap: () {
                            Navigator.pop(c);
                            // Cadastros e lançamentos de uma tela: aviso com Desfazer ao voltar.
                            if (_modos.contains(texto)) {
                              Navigator.push(context, MaterialPageRoute(builder: (_) => tela()));
                            } else {
                              lancarComDesfazer(context, texto, tela());
                            }
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(texto.toUpperCase(),
                                    style: TextStyle(color: cor, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
                              ),
                              const SizedBox(width: 12),
                              CircleAvatar(
                                radius: 20,
                                backgroundColor: cor,
                                child: Icon(icone, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    FloatingActionButton(
                      heroTag: null,
                      onPressed: () => Navigator.pop(c),
                      child: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => !podeLancar
      ? const SizedBox.shrink()
      : FloatingActionButton(
          heroTag: null,
          tooltip: 'Adicionar',
          onPressed: () => _abrir(context),
          child: const Icon(Icons.add, size: 32),
        );
}

/// Sininho: respostas novas nos chamados de suporte.
class SininhoAvisos extends StatelessWidget {
  const SininhoAvisos({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: Plataforma.naoLidos,
        builder: (context, n, _) => IconButton(
          tooltip: n == 0 ? 'Ajuda e suporte' : '$n resposta(s) nova(s) do suporte',
          icon: Badge(
            isLabelVisible: n > 0,
            label: Text('$n'),
            child: Icon(n > 0 ? Icons.notifications_active : Icons.notifications_none),
          ),
          onPressed: () => Nav.ir(secAjuda),
        ),
      );
}

/// Comunicados do Eito numa faixa no topo (pode fechar).
class FaixaComunicados extends StatelessWidget {
  const FaixaComunicados({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<Map<String, dynamic>>>(
        valueListenable: Plataforma.avisos,
        builder: (context, avisos, _) => Column(children: [
          for (final a in avisos)
            Material(
              color: Cores.azul,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                child: Row(children: [
                  const Icon(Icons.campaign_outlined, color: Cores.laranja),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        if ('${a['titulo'] ?? ''}'.isNotEmpty)
                          TextSpan(text: '${a['titulo']}  ', style: const TextStyle(fontWeight: FontWeight.w800)),
                        TextSpan(text: '${a['texto'] ?? ''}'),
                      ]),
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Plataforma.fecharAviso('${a['id']}'),
                  ),
                ]),
              ),
            ),
        ]),
      );
}
