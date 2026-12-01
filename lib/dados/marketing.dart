// Material de divulgação do Eito, usado na aba Marketing do Painel do criador.
// Os arquivos ficam em web/marketing/ e saem em eitogestao.com.br/marketing/.
// Os posts e as legendas são gerados junto com as imagens; ao refazer o
// material, troque os arquivos e esta lista ao mesmo tempo.

const siteEito = 'https://eitogestao.com.br';
const linkFolder = '$siteEito/folder.html';

/// Arquivos para imprimir ou mandar: (nome, detalhe, arquivo em web/marketing/).
const materiaisMarketing = <({String nome, String detalhe, String arquivo})>[
  (nome: 'Livreto completo', detalhe: 'A5, 20 páginas, para ler no celular ou imprimir em casa.', arquivo: 'livreto-eito-A5.pdf'),
  (nome: 'Livreto completo para a gráfica', detalhe: 'A5 com 3 mm de sangria, 20 páginas.', arquivo: 'livreto-eito-A5-sangria-3mm.pdf'),
  (nome: 'Livreto resumido', detalhe: '4 páginas A5, para ler no celular.', arquivo: 'livreto-4pg-leitura.pdf'),
  (nome: 'Livreto resumido para imprimir', detalhe: 'Folha A4 frente e verso: imprima virando pela borda curta e dobre ao meio.', arquivo: 'livreto-4pg-impressao-A4.pdf'),
  (nome: 'Veterinários, zootecnistas e revendas', detalhe: 'A4, 2 páginas: o que o Eito faz pelo técnico, planos e como indicar.', arquivo: 'material-veterinarios-revendas.pdf'),
];

/// Posts 1080x1080 (em web/marketing/posts/) com a legenda pronta.
const postsMarketing = <({String arquivo, String titulo, String legenda})>[
  (arquivo: '01-capa.png', titulo: 'O caderno do rebanho no seu celular', legenda: 'O caderno do rebanho no seu celular. 🐂📱\nLança no curral, funciona sem sinal e mostra o resultado da fazenda. Teste 30 dias grátis.\nCrie sua conta: eitogestao.com.br\n#pecuaria #gadodecorte #agro #gestaorural #pecuaristas #eito'),
  (arquivo: '02-sem-sinal.png', titulo: 'Sem sinal no curral? Sem problema.', legenda: 'Sem sinal no curral? Sem problema. O Eito grava tudo no aparelho e envia sozinho quando a internet volta. Lance peso, vacina e tratamento na hora, sem perder nada.\neitogestao.com.br\n#agro #curral #pecuaria #manejo'),
  (arquivo: '03-curral.png', titulo: 'Bastão no brinco, ficha na tela.', legenda: 'Bastão no brinco, ficha na tela. No Modo Curral você lança peso, vacina, tratamento e escore corporal em segundos, e a fila do dia mostra o que ainda falta. Funciona com bastão de brinco eletrônico e balança.\neitogestao.com.br\n#brincoeletronico #manejo #pecuaria #agro'),
  (arquivo: '04-arroba.png', titulo: 'Quanto custa a arroba que você produz?', legenda: 'Quanto custa a arroba que você produz? O Eito mostra o custo por lote, por animal, por arroba e por cabeça-dia, com a margem. A cotação da arroba atualiza sozinha, e o app compara: vender agora ou esperar pelo ganho do lote?\neitogestao.com.br\n#arroba #pecuariadecorte #gestao #agro'),
  (arquivo: '05-lista.png', titulo: 'Tudo da fazenda num lugar só.', legenda: 'Reprodução e IATF, sanidade com carência, pasto e mapa, confinamento, insumos e medicamentos, compras, vendas, financeiro e equipe. Tudo da fazenda num lugar só.\neitogestao.com.br\n#gestaorural #agro #pecuaria #IATF'),
  (arquivo: '06-planos.png', titulo: 'Planos a partir de R\$ 9,90', legenda: 'Planos a partir de R\$ 9,90 por mês, e toda conta começa com 30 dias grátis.\nFazenda Simples (até 100 animais, versão simples) R\$ 9,90 · Simples PRO (até 100, completa) R\$ 19,90 · Média (até 300) R\$ 29,90 · Plus (sem limite) R\$ 59,90. No plano anual, a partir de R\$ 99,90.\nCrie sua conta: eitogestao.com.br\n#agro #pecuaria #gestaorural'),
  (arquivo: '07-confinamento.png', titulo: 'Confinamento com as contas na mão.', legenda: 'Modo Confinamento: faça a leitura de cocho (0 a 4) toda manhã e o Eito sugere o trato, lança o custo e tira do estoque. Na ficha do ciclo: GMD, consumo, conversão, diária, custo da arroba, saída prevista e margem.\neitogestao.com.br\n#confinamento #engorda #pecuariadecorte #agro'),
  (arquivo: '08-whatsapp.png', titulo: 'Mandou no WhatsApp? Já lançou.', legenda: 'Mandou os pesos no WhatsApp ou anotou no caderno? Cole a mensagem ou tire foto da anotação: o Eito lê, você confere e grava. Também aceita PDF, planilha e voz.\neitogestao.com.br\n#agro #pecuaria #tecnologianocampo'),
  (arquivo: '09-contagem.png', titulo: 'Contou o gado? O Eito confere.', legenda: 'Contagem do gado: na porteira com um toque por animal, numa foto (à mão ou automático) ou num vídeo de drone, e o Eito compara com o que espera para o pasto.\neitogestao.com.br\n#pecuaria #drone #manejo #agro'),
  (arquivo: '10-teste.png', titulo: 'Teste 30 dias grátis.', legenda: 'Comece hoje: toda conta do Eito começa com 30 dias grátis. Traga o rebanho que está no Excel ou no Calc e já saia lançando. Ao mudar de plano, nada se perde.\nCrie sua conta: eitogestao.com.br\n#agro #pecuaria #gestaorural #eito'),
];

/// Mensagens prontas para o WhatsApp: (para quem, texto).
const mensagensMarketing = <({String para, String texto})>[
  (
    para: 'Pecuarista',
    texto: 'Fala, [nome]! Conhece o Eito? É um aplicativo para controlar o rebanho pelo celular: lança no curral mesmo sem sinal, '
        'controla vacina, pesagem, IATF, confinamento, pasto, estoque e as contas da fazenda. Dá até para lançar mandando a mensagem '
        'do WhatsApp ou a foto do caderno. São 30 dias grátis e depois planos a partir de R\$ 9,90 por mês. Dá uma olhada: $linkFolder',
  ),
  (
    para: 'Veterinário ou zootecnista',
    texto: 'Olá, [nome]! Sou do Eito, um app de gestão de rebanho que funciona sem sinal no curral. O veterinário tem acesso próprio na '
        'fazenda do cliente: Modo Inseminação, protocolos com hormônios, diagnóstico em série, estação de monta, concepção por fator, '
        'sanidade e confinamento, sem ver o financeiro do produtor. Posso te mandar um código de indicação: seus clientes ganham 20% '
        'de desconto. Veja o que o app faz: $linkFolder',
  ),
  (
    para: 'Revenda ou cooperativa',
    texto: 'Olá, [nome]! O Eito é um app de gestão de rebanho para o pecuarista controlar gado, estoque de sal, ração e medicamentos, '
        'vacinas e as contas da fazenda, mesmo sem sinal. Planos a partir de R\$ 9,90 por mês e 30 dias grátis. Com o código de '
        'indicação da sua loja, o cliente ganha 20% de desconto. Posso deixar o material impresso com vocês? $linkFolder',
  ),
];

/// Roteiro do vídeo curto, cena por cena: (tempo, imagem, fala).
const roteiroVideo = <({String tempo, String imagem, String fala})>[
  (tempo: '0-4s', imagem: 'Peão no curral, caderno amassado e caneta na mão', fala: 'Ainda anota o gado no caderno?'),
  (tempo: '4-8s', imagem: 'Celular tirando foto da página do caderno', fala: 'Tira foto da anotação, ou cola a mensagem do WhatsApp: o Eito lê e lança.'),
  (tempo: '8-14s', imagem: 'Bastão encostando no brinco e a ficha abrindo', fala: 'No curral, encosta o bastão no brinco e a ficha abre.'),
  (tempo: '14-19s', imagem: 'Tela lançando peso, vacina e escore', fala: 'Peso, vacina e tratamento na hora.'),
  (tempo: '19-24s', imagem: 'Celular sem sinal e depois enviando', fala: 'Sem sinal? Tudo fica gravado e sobe sozinho quando a internet volta.'),
  (tempo: '24-31s', imagem: 'Telas de parto previsto, confinamento e custo da arroba', fala: 'Parto previsto, confinamento, custo da arroba e as contas. Tudo num lugar só.'),
  (tempo: '31-36s', imagem: 'Tela de planos', fala: '30 dias grátis. Depois, a partir de R\$ 9,90 por mês.'),
  (tempo: '36-40s', imagem: 'Logo e site', fala: 'Eito Gestão Rural. O caderno do rebanho no seu celular. eitogestao.com.br'),
];

const roteiroCurto = 'Gado no curral, sem sinal, sem caderno. Encosta o bastão ou manda a foto da anotação, e o Eito faz a conta. '
    'Eito Gestão Rural, 30 dias grátis e depois a partir de R\$ 9,90 por mês. eitogestao.com.br';

/// Plano de 4 semanas: (semana, tarefas).
const planoDivulgacao = <({String semana, List<String> tarefas})>[
  (semana: 'Semana 1', tarefas: ['Imprimir o livreto.', 'Postar a capa e o vídeo.', 'Mandar a mensagem para 30 pecuaristas.']),
  (semana: 'Semana 2', tarefas: ['Visitar 5 veterinários com o material e criar o código de indicação de cada um.', 'Postar "sem sinal", "curral" e "WhatsApp".']),
  (semana: 'Semana 3', tarefas: ['Ir a um leilão ou evento com o livreto e o QR code.', 'Postar "arroba", "confinamento" e "contagem".']),
  (semana: 'Semana 4', tarefas: ['Postar "tudo num lugar só", "planos" e "teste 30 dias".', 'Conferir as contas novas e os códigos que trouxeram cadastros.']),
];
