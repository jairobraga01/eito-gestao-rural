// Chaves públicas dos serviços do Google usados pelo Eito. Nenhuma delas é
// segredo (todas vão no app de qualquer jeito); as secretas ficam só no
// console do Firebase. Enquanto uma chave estiver vazia, a função que depende
// dela fica escondida e o resto do app segue igual.

/// Firebase › Configurações do projeto › Cloud Messaging › Certificados push
/// da Web › par de chaves. Liga os "Avisos no celular".
const chaveVapid = '';

/// Chave do site do reCAPTCHA v3 (google.com/recaptcha/admin), a mesma
/// cadastrada em Firebase › App Check. O Google exige o App Check para a IA.
const chaveRecaptcha = '';

/// Modelo do Gemini usado no "Pergunte ao Eito" quando a pergunta não é uma
/// das que o app já responde sozinho. Flash-Lite: o mais barato.
const modeloIa = 'gemini-3.1-flash-lite';

/// Perguntas à IA por aparelho por dia (segura o custo).
const limiteIaPorDia = 30;

bool get avisosCelularDisponiveis => chaveVapid.isNotEmpty;
bool get iaDisponivel => chaveRecaptcha.isNotEmpty;
