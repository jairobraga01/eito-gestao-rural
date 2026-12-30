// Ajuda curta de cada tela: o botão "?" no topo mostra para que a tela serve
// e o que fazer primeiro, em poucas linhas e sem palavra difícil.

/// Explicação curta pelo título da tela. Null quando a tela não tem.
String? ajudaDaTela(String titulo) => ajudaTelas[titulo];

const ajudaTelas = <String, String>{
  'Painel': 'É a tela de início. Mostra o total de cabeças, o que pede atenção hoje e os atalhos.\n'
      'Em "Hoje na fazenda", toque num item para resolver; "Ver tudo" mostra o resto.\n'
      'Toque num atalho para abrir a função. "Mais atalhos" mostra os outros e o lápis escolhe quais aparecem.\n'
      'Quer só 6 botões grandes? Menu › Ajustes do app › Letra grande e sol forte › Início simples.',
  'Animais': 'Lista de todos os animais da fazenda.\n'
      'Toque num animal para ver a ficha completa. O botão + cadastra um animal novo.\n'
      'Use a lupa para procurar pelo brinco ou pelo nome.',
  'Lotes': 'Lote é um grupo de animais que você maneja junto (por exemplo, "Bezerros 2026").\n'
      'Crie o lote e depois coloque os animais nele. Vacina e pesagem podem ser lançadas no lote inteiro.',
  'Reprodução': 'Aqui ficam as inseminações, as montas e os diagnósticos de prenhez.\n'
      'Para lançar no curral, use o Modo Inseminação, no começo do menu.',
  'Sanidade': 'Vacinas, vermífugos e remédios dados ao gado.\n'
      'Toque em "Manejo" para lançar. Dá para lançar num animal, num lote ou num pasto inteiro de uma vez.\n'
      'O app avisa a carência antes da venda.',
  'Vacinação obrigatória': 'Brucelose, raiva e a declaração de rebanho do seu estado.\n'
      'Cadastre as datas do estado e o app avisa antes do prazo vencer.',
  'Pesagem': 'Pesos dos animais cadastrados.\n'
      'Toque em "Pesagem" para pesar um animal ou um lote. Pode usar a balança por Bluetooth ou digitar.\n'
      'O app calcula o ganho de peso por dia (GMD).',
  'Pesar gado sem cadastro': 'Para pesar gado que não está no app: lote de compra, de venda ou de vizinho.\n'
      'Digite ou fale os pesos. O app soma e mostra o total em quilos e em arrobas.',
  'Contagem do gado': 'Conte o gado tocando na tela, por foto ou por vídeo.\n'
      'No fim, o app compara com o número que deveria ter.',
  'Produção leiteira': 'Litros de leite tirados por dia, por vaca ou do rebanho todo.',
  'Gado comprado': 'Animais que entraram na fazenda por compra.\n'
      'Toque em "Nova compra", informe quantos, o peso e o valor. Os animais entram no rebanho sozinhos.',
  'Nascimentos': 'Bezerros que nasceram na fazenda.\n'
      'Toque em "Registrar nascimento" e diga quem é a mãe. O bezerro entra no rebanho.',
  'Gado vendido': 'Animais que saíram por venda.\n'
      'Toque em "Nova venda", escolha os animais e informe o peso e o valor. O app calcula o lucro.',
  'Mortes': 'Animais que morreram. Informe a causa: isso ajuda a evitar novas perdas.',
  'Outras Causas': 'Saídas que não são venda nem morte: consumo, doação, troca, empréstimo ou sumiço.',
  'Venda e embarque': 'Tudo para preparar uma venda: escala do frigorífico, caminhão, GTA e propostas.',
  'Romaneio do frigorífico': 'O papel que o frigorífico devolve depois do abate.\n'
      'Lance ou fotografe o romaneio para ver o rendimento de carcaça e comparar frigoríficos.',
  'Brinco oficial (PNIB)': 'O brinco oficial do governo (rastreabilidade).\n'
      'Mostra o prazo para a sua fazenda e o que falta fazer. "Vincular no curral" liga o brinco oficial a cada animal.',
  'Minhas fazendas': 'As fazendas da sua conta.\n'
      'Toque numa fazenda para editar os dados e guardar os documentos (CAR, CCIR, ITR e outros).',
  'Piquete/Pasto': 'Os pastos e piquetes da fazenda.\n'
      'Cadastre cada pasto com a área. O app mostra quantos animais estão em cada um e quando mudar.',
  'Pastagem': 'Como está o capim de cada pasto e quantos animais ele aguenta.',
  'Mapa da fazenda': 'O mapa com os pastos e os pontos marcados (cocho, aguada, cerca quebrada).',
  'Chuva': 'Anote a chuva do pluviômetro todo dia. O app soma por mês e por ano.',
  'Previsão do tempo (7 dias)': 'A previsão de chuva e temperatura da sua fazenda para os próximos 7 dias.',
  'Fórmulas: Proteinados/Rações': 'As receitas de ração, sal e proteinado da fazenda.\n'
      'Toque em Corte, Recria, Leite ou Ração Creep e escolha o tipo de ração da fase para o app montar a mistura mais barata, ou monte a sua. '
      'O app calcula o custo por quilo.',
  'Dieta do cocho': 'Quanto trato vai em cada cocho por dia.',
  'Volumoso (silagem, feno, cana)': 'Controle da silagem, do feno e da cana: quanto tem e quanto está saindo.',
  'Despesas e Pagamentos': 'Tudo que sai: contas, casa da fazenda, funcionários, prestadores, máquinas, custos e gado comprado.\n'
      'Toque no + para lançar. Dá para fotografar o boleto ou o comprovante.',
  'Receitas e Recebimentos': 'Tudo que entra: gado vendido, arrendamento e outros recebimentos.\nToque no + para lançar.',
  'Contas a pagar e receber': 'Resumo do que a fazenda deve e do que tem para receber.',
  'Lucro e prejuízo': 'Mostra se a fazenda deu lucro ou prejuízo no ano, e onde o dinheiro foi.\n'
      'Toque em "Ver cabeça por cabeça" para saber quanto cada animal vendido deixou.',
  'Quanto custa cada cabeça': 'Quanto custa manter cada animal e cada arroba produzida.\n'
      'Precisa das despesas lançadas para fazer a conta.',
  'Relatório financeiro': 'Resumo do dinheiro da fazenda, mês a mês.',
  'Dívidas e financiamentos': 'Financiamentos, empréstimos e o que está dado em garantia.',
  'Arrendamento e aluguel de pasto': 'Contratos de arrendamento, aluguel de pasto e parceria.',
  'Funcionários': 'Quem é de carteira assinada, diarista, horista ou tarefeiro. Aqui saem os pagamentos, o recibo e a folha.',
  'Prestadores de Serviço': 'Fretista, veterinário e outros que trabalham por conta própria. Não entram na folha.\n'
      'Toque no nome para ver os pagamentos e emitir o recibo.',
  'Patrimônio': 'Os bens da fazenda: terra, máquinas, benfeitorias e gado.',
  'Cotação da arroba': 'O preço da arroba do boi hoje.\nLance o preço da sua região: é ele que vale nas contas.',
  'Vender ou esperar': 'Compara vender o gado agora ou esperar mais um tempo engordando.',
  'Números da fazenda': 'Cinco números que mostram como a fazenda vai: custo, ganho de peso, lotação, mortes e preço de venda.\n'
      'Verde está bom, amarelo pede atenção e vermelho precisa melhorar.',
  'Relatórios': 'Relatórios prontos para ver, imprimir ou mandar no WhatsApp.',
  'Arquivos para o contador': 'Planilhas prontas para o contador, o livro caixa (LCDPR) e o Imposto de Renda.',
  'Backup': 'Cópia de segurança de todos os dados. Guarde de vez em quando.',
  'Tarefas': 'Os serviços do dia: vacinas, partos e manejos que vencem.\nMarque cada um quando terminar.',
  'Agenda Fiscal': 'Prazos de impostos e documentos do ano. O app avisa antes de vencer.',
  'Agenda Sanitária': 'Calendário de vacinas, vermífugos e manejos do ano, mês a mês.',
};
