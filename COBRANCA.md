# Cobrança dos planos por Pix (Mercado Pago)

Como funciona: em **Meu plano**, o dono toca no plano e escolhe mensal ou anual.
O app pede o Pix à função `pix` (functions/index.js), que cria o pagamento no
Mercado Pago e devolve o QR Code e o copia e cola (vale 24 horas). Quando o Pix
cai, o Mercado Pago avisa a função `pixAviso`, que confere o pagamento lá e:

- muda o plano da conta e o vencimento (`contas/{uid}.plano` e `plano_ate`);
- grava o pagamento em `pagamentos/mp-{id}` (aparece no Painel do criador);
- anota em `contas_historico`.

O app mostra "Pagamento confirmado!" na hora. Se o aviso atrasar, o botão
"Já paguei, conferir agora" pergunta direto ao Mercado Pago.

Aviso de vencimento: 7 dias antes de `plano_ate`, o painel do dono mostra uma
faixa laranja; vencido, vermelha. Plano pago escolhido sem pagamento também avisa.
Sem pagamento, **7 dias depois de vencer** a fazenda passa a valer como Fazenda Simples
(versão simples, até 100 animais). Nada é apagado e o plano contratado fica guardado
em `contas/{uid}.plano`: ao pagar, ele volta na hora. Quem já estiver vencido, ou num
plano pago sem pagamento, quando a chave for ligada tem 7 dias a partir desse dia.
Teste, Cortesia e plano dado pelo criador sem data de fim não mudam.

A cobrança fica **desligada** até o criador ligar no Painel do criador ›
Visão geral › "Cobrança por Pix". Desligada, tudo funciona como antes (troca
livre de plano). Ligada, as regras do Firestore só deixam o plano mudar pelo pagamento.

## Configurar (uma vez)

1. **Firebase no plano Blaze** (as funções precisam). Console do Firebase ›
   Uso e faturamento › Modificar plano. Com o uso do Eito, o custo deve ficar perto de zero.
2. **Conta no Mercado Pago** com chave Pix cadastrada.
3. Em mercadopago.com.br/developers › Suas integrações › **Criar aplicação**
   (Pagamentos online). Ative as **credenciais de produção** e copie o
   **Access Token** (começa com `APP_USR-`).
4. Na mesma aplicação, **Webhooks › Configurar notificações**, modo produção:
   - URL: `https://southamerica-east1-caderneta-rebanho.cloudfunctions.net/pixAviso`
   - Evento: **Pagamentos**
   - Salve e copie a **assinatura secreta**.
5. No GitHub, em Settings › Secrets and variables › Actions › New repository secret:
   - `MP_ACCESS_TOKEN` = o Access Token
   - `MP_WEBHOOK_SECRET` = a assinatura secreta
6. Dê à conta de serviço `github-deploy` (Google Cloud › IAM) os papéis:
   **Cloud Functions Admin**, **Cloud Run Admin**, **Secret Manager Admin**,
   **Service Account User** e **Cloud Build Editor**.
7. Rode de novo o workflow "Publicar o Eito" (Actions › Run workflow). O passo
   "Publicar a cobrança por Pix" publica as funções.
8. Faça um Pix de teste no plano Simples (R$ 9,90) com a sua conta e, se der
   certo, ligue a cobrança no Painel do criador.

Taxa do Mercado Pago no Pix: 0,99% (R$ 0,10 no plano de R$ 9,90), dinheiro na hora.
