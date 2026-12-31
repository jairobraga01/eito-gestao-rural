import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../tema.dart';
import 'base.dart';

/// Um assunto do guia: título, resumo e passos numerados.
typedef _Assunto = (IconData, String, String, List<String>);

const _assuntos = <_Assunto>[
  (Icons.rocket_launch_outlined, 'Primeiros passos', 'Deixe a fazenda pronta para lançar.', [
    'Crie a conta com e-mail e senha, escolha a versão simples ou completa e confirme o e-mail que chega na caixa de entrada.',
    'Em Propriedades, confira o nome da fazenda e preencha CAR, matrícula, NIRF/CIB, CCIR e inscrição estadual e anexe, por ano (pode ter mais de um arquivo no mesmo ano), ADA, CAR, CCIR, ITR, CAFIR, CNIR, DCR, Certidão Negativa de Débitos do imóvel rural, Cadastro MAPA e SEMAD-SISBI. Esses dados saem no relatório da fazenda, nos dossiês e no LCDPR/IR.',
    'Cadastre os piquetes/pastos em Piquete/Pasto e os lotes em Lotes.',
    'Coloque os animais: um a um em Animais, ou de uma vez pelo ícone de planilha (Excel, Calc ou CSV).',
    'Chame a equipe em Equipe e permissões, no menu.',
  ]),
  (Icons.workspace_premium_outlined, 'Planos e versões', 'Simples ou completa, conforme o tamanho da fazenda.', [
    'Toda conta nova começa no teste grátis de 30 dias.',
    'Fazenda Simples (até 100 animais) usa a versão simples: menu curto com o dia a dia do rebanho e um financeiro básico.',
    'Fazenda Simples PRO (até 100), Fazenda Média (até 300) e Fazenda Plus (acima de 300) usam a versão completa, com todas as funções.',
    'Na versão simples, toque em Mostrar todas as funções para ver o que a completa tem. As funções com cadeado abrem o convite para mudar de plano.',
    'O dono troca de plano em Menu › Meu plano. Os dados são os mesmos: ao mudar, nada se perde.',
  ]),
  (Icons.menu, 'Como o menu está organizado', 'Onde fica cada coisa.', [
    'No topo do menu, digite em Procurar função para achar qualquer tela (ex.: "vacina", "chuva", "GTA").',
    'O "+" ao lado da seta lança direto (animal, chuva, insumo, medicamento, despesa ou receita). Tocar no nome ou na seta só abre.',
    'Em Ajustes do app › Organizar o menu, mude a ordem dos cartões ou esconda os que não usa.',
    'Segure o dedo numa função do menu para pôr ou tirar dos Meus favoritos, que ficam logo no começo.',
    'Rebanho, em quatro partes: Animais e lotes; Manejo (reprodução, sanidade, pesagem, contagem, leite); Entradas (compras e nascimentos); Saídas (vendas, romaneio de abate, mortes e outras causas).',
    'Pasto e fazenda: propriedades, piquetes, pastagem, mapa, máquinas e a recuperação ou correção de pastagens. Clima fica logo abaixo.',
    'Nutrição: fórmulas, dieta do cocho e volumoso.',
    'Insumos e Medicamentos: cada um com Cadastro, Cotação, Entrada/Saída e Estoque.',
    'Fornecedores e compradores, Financeiro, Agenda Fiscal, Agenda Sanitária, Normas e Regulamentações, Preço do boi e Relatórios e dados.',
  ]),
  (Icons.pets_outlined, 'Cadastrar animais', 'Individual, em planilha ou gado sem brinco.', [
    'Menu › Rebanho › Animais › botão de novo animal.',
    'Preencha brinco (ou deixe vazio para numeração automática), sexo, categoria, raça, nascimento, lote e pasto.',
    'Para vários de uma vez, toque no ícone de planilha, baixe o modelo, preencha e escolha o arquivo. Aceita Excel (.xlsx), Calc (.ods) e CSV; o cabeçalho pode estar em qualquer das 30 primeiras linhas.',
    'Para tirar uma foto, abra a ficha do animal e use o ícone de câmera.',
    'Também dá para trazer o backup do app Gado Guaraí em Relatório financeiro.',
  ]),
  (Icons.touch_app_outlined, 'Modo Curral', 'Para trabalhar o gado no brete.', [
    'No Painel, toque em Modo Curral.',
    'Encoste o bastão no brinco, ou digite o número, e a ficha do animal abre.',
    'Lance peso, vacina, tratamento ou escore de condição corporal; o peso da balança entra direto.',
    'A Fila do dia mostra o que está vencido ou programado. Risque cada item ao fazer.',
  ]),
  (Icons.monitor_weight_outlined, 'Pesagem e vacinação em série', 'O lote inteiro de uma vez.', [
    'No Painel, escolha Pesagem em série ou Vacinação em série.',
    'Escolha o lote ou o pasto/piquete (e, na vacinação, o produto e a data).',
    'Passe animal por animal, pelo brinco ou pelo bastão. O ganho médio diário é calculado sozinho.',
    'Também dá para ditar o lançamento pelo modo de voz.',
  ]),
  (Icons.scale_outlined, 'Pesar gado sem cadastro', 'Pesar gado que não está cadastrado.', [
    'Menu › Rebanho › Pesar gado sem cadastro. Serve para conferir um lote na compra, na venda ou de um vizinho.',
    'Lance os pesos pelo teclado, pela balança, por voz ou importe uma planilha, foto ou PDF.',
    'O resumo mostra total, média, menor e maior peso, em kg e em arrobas, e vai pronto para o WhatsApp.',
    'Cada peso fica salvo na hora, mesmo sem sinal. Nada entra no rebanho.',
  ]),
  (Icons.format_list_numbered, 'Contagem do gado', 'Contar no curral, na foto ou no vídeo.', [
    'Menu › Rebanho › Contagem do gado.',
    'Na porteira, toque a cada animal que passa. Numa foto, toque em cada cabeça ou use a contagem automática.',
    'No vídeo (de drone ou celular), marque a linha que o gado cruza e o app conta quem passa.',
    'Compare com o número que o Eito espera para o pasto.',
  ]),
  (Icons.favorite_border, 'Inseminação e reprodução', 'Do protocolo ao parto.', [
    'Menu › Reprodução para ver protocolos, estação de monta e resultados.',
    'Cadastre o sêmen com preço por dose e estoque.',
    'No Painel, abra o Modo Inseminação, leia o brinco e registre IA, IATF ou TE com sêmen, inseminador e protocolo.',
    'Depois, use o diagnóstico em série para marcar prenhe ou vazia. O parto previsto aparece sozinho.',
    'Nas vazias, use a ressincronização ou o repasse com touro.',
    'Usa planilha no curral? Em Protocolos de IATF, toque no ícone de planilha, baixe o modelo (D0, retirada, IATF, DG1, DG2 e descarte) e importe de novo a cada manejo.',
  ]),
  (Icons.vaccines_outlined, 'Sanidade e carência', 'Vacinas, tratamentos e prazos.', [
    'Menu › Rebanho › Sanidade › novo manejo (vacina, vermífugo, tratamento).',
    'Informe o produto, a data e, se tiver, a carência em dias.',
    'O animal em carência aparece com aviso e o Eito alerta se você for vender para abate antes do prazo.',
    'O calendário sanitário pronto lembra as vacinas na Fila do dia.',
    'Em Vacinação obrigatória, controle brucelose, raiva e a declaração de rebanho do estado. Em Brinco oficial (PNIB), siga o cronograma e o plano de ação, veja quem já é obrigado e use Vincular no curral para ligar o brinco homologado a cada animal. Em Agenda Fiscal, acompanhe a agenda, o calendário do ano, o checklist do mês e os impostos; em Agenda Sanitária, o calendário de vacinas, vermífugo e manejo do ano com o checklist do mês; em Normas e Regulamentações, as obrigações sanitárias e as normas em vigor.',
  ]),
  (Icons.child_friendly_outlined, 'Nascimentos', 'Registrar a cria.', [
    'Menu › Rebanho › Entradas › Nascimentos › novo.',
    'Escolha a mãe (e o pai, se souber), o sexo, o peso e o brinco.',
    'A cria entra no rebanho já ligada à mãe, e a genealogia é montada.',
  ]),
  (Icons.arrow_circle_down_outlined, 'Gado comprado', 'Entrada de animais comprados.', [
    'Menu › Rebanho › Entradas › Compras › nova compra.',
    'Informe o fornecedor, a quantidade, o valor, a comissão, a nota e o frete.',
    'Para pagar a prazo, marque as parcelas; elas vão para Contas a pagar e receber.',
    'Os animais comprados entram no rebanho e o custo é somado ao lote.',
  ]),
  (Icons.arrow_circle_up_outlined, 'Vendas, mortes e outras saídas', 'Tirar animais do rebanho.', [
    'Menu › Rebanho › Saídas › Vendas › nova venda: escolha os animais, o comprador e o preço por arroba ou por cabeça.',
    'Informe os descontos (Funrural, Fundepec, nota, frete) e veja o lucro da venda.',
    'Em Romaneio do frigorífico, lance o romaneio do frigorífico e veja o rendimento de carcaça real.',
    'Em Mortes, escolha a causa na lista; o resumo mostra a mortalidade.',
    'Em Outras Causas, lance consumo, doação ou outras saídas.',
  ]),
  (Icons.chat_outlined, 'Lançar do WhatsApp, foto ou PDF', 'Sem digitar de novo.', [
    'No Painel, toque em Lançar do WhatsApp e cole a mensagem com os pesos ou o manejo.',
    'Em Lançar por foto ou PDF, escolha a foto da anotação ou o arquivo, ou copie um print e toque em Colar foto ou print; o Eito lê e mostra para você conferir antes de gravar.',
    'Também dá para ditar qualquer lançamento pelo microfone.',
    'Em Lançar do WhatsApp também serve a lista de despesas: "Lançamentos de Despesa em 22/12:" e, embaixo, uma por linha com fornecedor, descrição e valor. Toque no lápis para abrir a ficha completa da despesa e marque Geral ou Gado.',
  ]),
  (Icons.fence, 'Pastos, mapa e rodízio', 'Onde o gado está.', [
    'Menu › Pasto e fazenda › Piquete/Pasto: cadastre área e animais de cada um.',
    'Para mudar o lote todo de pasto, toque em Mudar todos de pasto e escolha o destino.',
    'No Mapa, desenhe o contorno tocando nos cantos, andando com o GPS ou importando arquivo KML do Google Earth.',
    'O rodízio mostra dias de ocupação e de descanso, e a lotação aparece em UA/ha.',
    'Em Recuperação ou Correção de Pastagens, lance calagem, adubação, plantio e outros serviços com custo.',
    'Em Máquinas e veículos, controle horímetro, abastecimento, óleo, revisão e gastos.',
  ]),
  (Icons.agriculture_outlined, 'Nutrição e batidas', 'Fórmulas, dieta e volumoso.', [
    'No Painel ou em Fórmulas, toque em Corte, Recria, Leite ou Ração Creep e escolha o tipo da fase (proteinado, semiconfinamento, lactação, pré-parto...) ou a meta. Diga os ingredientes, e o Eito monta a mistura mais barata, com quanto dar, quanto custa e se vale mais que a ração pronta.',
    'Menu › Nutrição › Fórmulas: Proteinados/Rações: suas fórmulas ficam dentro do ícone de cada gado. Em Nova fórmula, monte a sua com os ingredientes e a quantidade, e escolha a batida de 500 ou 1.000 kg.',
    'No Estoque de insumos, toque em Gerar batida, escolha a fórmula e quantas batidas: o Eito mostra o custo com os preços de hoje, baixa o estoque e guarda a batida.',
    'Em Histórico de batidas, veja cada batida e como o custo do quilo evoluiu.',
    'Em Dieta do cocho, monte a dieta de cada piquete e lance o trato do dia.',
    'Em Volumoso, controle a produção e o estoque de silagem, feno, capineira e cana.',
  ]),
  (Icons.fence, 'Modo Confinamento', 'Engorda no cocho com as contas na mão.', [
    'Antes de comprar, toque em Simular antes de comprar: raça, peso, preço e dieta viram lucro por cabeça, rentabilidade ao mês e o máximo a pagar no boi magro. Salve e compare os lotes.',
    'No menu Principal, abra o Modo Confinamento e crie um ciclo por curral (lote, peso de entrada, dieta e meta).',
    'Toda manhã, faça a leitura de cocho (nota de 0 a 4): o app sugere o trato, lança o custo e tira do estoque.',
    'A ficha do ciclo mostra GMD, consumo, diária, custo da arroba, saída prevista e margem, com relatório em PDF.',
    'No cadastro do ciclo, ligue Dieta em fases para o app avisar o dia de trocar, e divida o trato em quantas vezes quiser.',
    'Ração até a saída mostra o que falta comprar; Comparar ciclos mostra qual curral, dieta e época deu mais lucro.',
  ]),
  (Icons.inventory_2_outlined, 'Insumos', 'Milho, sorgo, sal, ração e ingredientes.', [
    'Menu › Insumos › Cadastro de Insumos: cadastre cada produto com unidade, embalagem, preço e fornecedor.',
    'Em Cotação de Insumos, marque os itens e peça preço aos fornecedores pelo WhatsApp; as respostas aparecem lado a lado.',
    'Em Entrada/Saída de Insumos, lance o que chegou e o que saiu (uso, perda, vencido, doação). A batida e o trato já dão baixa sozinhos.',
    'Em Estoque de insumos, veja o saldo e os avisos de falta e validade. Toque no insumo para lançar o preço ou acertar pela contagem do depósito.',
  ]),
  (Icons.medication_outlined, 'Medicamentos', 'Vacinas, remédios e vermífugos.', [
    'Menu › Medicamentos › Cadastro de Medicamentos. Use o mesmo nome da sanidade (ex.: Aftosa) para a baixa ser automática a cada aplicação.',
    'Em Cotação de Medicamentos, peça preço aos fornecedores pelo WhatsApp.',
    'Em Entrada/Saída de Medicamentos, lance as compras e as saídas fora da sanidade.',
    'Em Estoque de Medicamentos, acompanhe saldo, validade e estoque mínimo nos avisos.',
  ]),
  (Icons.local_shipping_outlined, 'Fornecedores e compradores', 'Contatos para cotar, comprar e vender.', [
    'Menu › Cadastro de Fornecedores (de insumos, de medicamentos ou todos) e Cadastro de Compradores.',
    'Importe a lista de uma planilha (Excel, Calc ou CSV), exporte em CSV ou copie de outra propriedade. Os repetidos são ignorados.',
  ]),
  (Icons.attach_money, 'Financeiro', 'Custos, contas e resultado.', [
    'Menu › Financeiro › Quanto custa cada cabeça para ver custo por lote, por arroba e margem.',
    'Em Contas a pagar e receber, lance vencimentos e marque o que foi pago.',
    'Em Extrato do banco (OFX), importe o extrato e confira com as contas.',
    'Em Funcionários, lance diárias, salários e adiantamentos. Fretista e outros autônomos ficam em Prestadores de Serviço. Em Contratos, guarde pastoreio, arrendamento e parceria.',
    'Em Patrimônio, cadastre os bens da fazenda. Em Dívidas e financiamentos, os financiamentos e garantias.',
    'Em Relatório financeiro (só o dono), veja o resultado do ano e compare anos; use o botão de PDF para imprimir.',
  ]),
  (Icons.trending_up, 'Preço do boi', 'Arroba do dia e hora de vender.', [
    'Menu › Preço do boi › Cotação da arroba: o quadro da B3 atualiza sozinho nos dias úteis; a arroba da sua praça você lança aqui e é ela que vale nos custos.',
    'Em Vender ou esperar, compare o preço de hoje com o ganho do lote para decidir a hora da venda.',
  ]),
  (Icons.bar_chart, 'Relatórios e documentos', 'Para o veterinário, o contador e a Agrodefesa.', [
    'Menu › Relatórios e dados › Números da fazenda: desembolso por cabeça/mês, GMD, lotação (UA/ha), mortalidade e valor médio de venda em relógios verde, amarelo e vermelho, com a nota da fazenda. Toque num relógio para ver como é calculado e como melhorar.',
    'Menu › Relatórios › escolha mensal ou anual.',
    'O relatório da fazenda em PDF resume o rebanho e a propriedade.',
    'Em Arquivos para o contador, gere planilhas para o contador, o LCDPR e o resumo para a GTA com as faixas do SIDAGO.',
    'Em Arquivos para o contador → Imposto de Renda, veja os quadros da atividade rural do IRPF (receitas e despesas mês a mês, resultado, rebanho, bens e dívidas) e baixe a planilha.',
    'O resumo da semana vira texto pronto para enviar pelo WhatsApp.',
  ]),
  (Icons.groups_outlined, 'Equipe e permissões', 'Quem vê e faz o quê.', [
    'Menu › Equipe e permissões.',
    'Para peão, toque em Criar login e defina usuário e senha. Para os demais, use Convidar pelo e-mail.',
    'Escolha o papel: gerente, veterinário, zootecnista, contador ou peão. Cada plano tem um limite de pessoas por papel.',
    'Em Quem lançou o quê, veja tudo o que cada pessoa registrou.',
  ]),
  (Icons.backup_outlined, 'Backup e segurança', 'Seus dados protegidos.', [
    'Menu › Backup: toque em "Copiar backup" e cole no WhatsApp ou no e-mail para guardar todo o rebanho e os lançamentos.',
    'Em Minha conta, troque senha e e-mail e ative a verificação em duas etapas com um aplicativo autenticador.',
    'O app funciona sem sinal e envia sozinho quando a internet volta. A faixa no topo mostra quantos lançamentos esperam: toque nela para ver quais.',
    'Quando sai versão nova, o app se atualiza sozinho.',
  ]),
];

/// Guia do Usuário: passo a passo de cada função do Eito.
class GuiaPage extends StatelessWidget {
  const GuiaPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Pagina(
      titulo: 'Guia do Usuário',
      corpo: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Toque num assunto para ver o passo a passo. As telas citadas ficam no menu lateral.'),
        ),
        for (final (icone, titulo, resumo, passos) in _assuntos)
          ExpansionTile(
            leading: Icon(icone, color: Cores.oliva),
            title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(resumo),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedAlignment: Alignment.centerLeft,
            children: [
              for (var i = 0; i < passos.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('${i + 1}. ${passos[i]}'),
                ),
            ],
          ),
        ListTile(
          leading: const Icon(Icons.menu_book_outlined, color: Cores.oliva),
          title: const Text('Folder completo do Eito', style: TextStyle(fontWeight: FontWeight.w700)),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => launchUrl(Uri.base.resolve('/folder.html'), webOnlyWindowName: '_blank'),
        ),
        ListTile(
          leading: const Icon(Icons.support_agent, color: Cores.oliva),
          title: const Text('Ainda com dúvida? Ajuda e suporte', style: TextStyle(fontWeight: FontWeight.w700)),
          onTap: () => Nav.ir(secAjuda),
        ),
      ]),
    );
  }
}
