# Eito na Google Play

O app Android é uma "casca" (TWA, Trusted Web Activity) que abre o eitogestao.com.br em tela cheia, sem barra do navegador. Tudo que for publicado no site aparece no app na hora; só é preciso enviar versão nova à loja se mudar o ícone, o nome ou os atalhos.

- Pacote: `br.com.eitogestao.app`
- Projeto Android: `play-store/android/` (gerado pelo Bubblewrap a partir do `web/manifest.json`; config em `twa-manifest.json`)
- Ligação site ↔ app: `web/.well-known/assetlinks.json`
- Política de privacidade: https://eitogestao.com.br/privacidade.html
- Excluir conta e dados: https://eitogestao.com.br/excluir-conta.html
- Imagens da ficha: `play-store/ficha/`
- Gerar o arquivo .aab: Actions › **Gerar app Android** › Run workflow (precisa dos segredos abaixo)

## Passo a passo

### 1. Criar a conta de desenvolvedor (US$ 25, uma vez só)
1. Entre em https://play.google.com/console/signup com a conta **eitogestaorural@gmail.com**.
2. Escolha **Uso pessoal / Individual** (conta de organização pede D-U-N-S e CNPJ).
3. Preencha nome, endereço e telefone, pague os US$ 25 no cartão e envie o documento (RG ou CNH) para a verificação de identidade. A verificação costuma levar de 1 a 3 dias.

### 2. Cadastrar a chave no GitHub (uma vez só)
Em https://github.com/jairobraga01/eito-gestao-rural/settings/secrets/actions › **New repository secret**, crie dois segredos:

| Nome | Valor |
|---|---|
| `EITO_KEYSTORE_BASE64` | todo o texto do arquivo `segredo-EITO_KEYSTORE_BASE64.txt` |
| `EITO_KEYSTORE_SENHA` | a senha que está em `LEIA-guarde-esta-chave.txt` |

Os dois arquivos estão na pasta do projeto `eito/play-store/chave/`. **Guarde também uma cópia** do `eito-upload.keystore` e da senha num lugar seguro (pendrive, Google Drive). Sem eles, as atualizações precisam de troca de chave pelo suporte do Google.

### 3. Gerar o app
1. No GitHub: **Actions › Gerar app Android › Run workflow**.
2. Quando ficar verde (uns 5 minutos), abra a execução e baixe **eito-android-N** (zip com o `.aab` e um `.apk`).
3. O `.apk` instala direto num celular Android para testar antes.

### 4. Criar o app no Play Console
1. **Criar app**: nome "Eito Gestão Rural", idioma Português (Brasil), App, Gratuito.
2. Em **Painel › Configurar o app**, responda (textos prontos em `ficha-da-loja.md`):
   - Acesso ao app: precisa de login → informe uma conta de teste (e-mail e senha) com uma fazenda de exemplo.
   - Anúncios: não.
   - Classificação do conteúdo: questionário (categoria Utilitário/Produtividade; nada de violência etc.).
   - Público-alvo: 18 anos ou mais.
   - Segurança dos dados: respostas em `ficha-da-loja.md`.
   - Política de privacidade: https://eitogestao.com.br/privacidade.html
   - Exclusão de conta: https://eitogestao.com.br/excluir-conta.html
   - App de governo / financeiro / saúde: não.
3. **Ficha principal da loja**: textos de `ficha-da-loja.md`, ícone `icone-512.png`, gráfico `grafico-destaque-1024x500.png` e as telas `tela-1.png` a `tela-7.png`.

### 5. Teste fechado (obrigatório para conta pessoal nova)
Contas pessoais novas só liberam a produção depois de um **teste fechado com pelo menos 12 testadores por 14 dias seguidos**.
1. **Testar › Teste fechado › Criar faixa**, envie o `.aab` e mande para revisão.
2. Em **Testadores**, crie uma lista com os e-mails Gmail de 12 ou mais pessoas (família, vizinhos, vaqueiros, veterinário). Cada um precisa abrir o link de participação, aceitar e instalar o app, e ficar inscrito os 14 dias.
3. Na primeira vez que enviar o `.aab`, vá em **Configuração › Integridade do app › Assinatura do app** e copie o **SHA-256 do certificado da chave de assinatura do app**. Mande para o Claude: ele entra no `assetlinks.json`. Sem isso, o app instalado pela loja mostra a barra do navegador no topo.
4. Passados os 14 dias, **Painel › Solicitar acesso à produção**, responda o questionário e, liberado, promova a versão para Produção.

### 6. Versões novas
Só quando mudar ícone, nome, cores ou atalhos: rode de novo o workflow (o número da versão sobe sozinho) e envie o `.aab` novo em Produção › Criar nova versão.

### Cobrança
Hoje o app não cobra nada dentro dele, então não há regra de pagamento a cumprir. Antes de pôr a cobrança por Pix dentro do app Android, conferir a regra de pagamentos da Google Play no Brasil (mudou em 2026 com o acordo do CADE).
