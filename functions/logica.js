// Regras da cobrança que não dependem do Firebase nem do Mercado Pago
// (testadas em logica.test.js). Os preços repetem os de lib/dados/planos.dart:
// o valor da cobrança sai daqui, nunca do aparelho.
const crypto = require('node:crypto');

const PRECOS = {
  'Simples': { mensal: 9.9, anual: 99.9 },
  'Simples PRO': { mensal: 19.9, anual: 199.9 },
  'Média': { mensal: 29.9, anual: 299.9 },
  'Plus': { mensal: 59.9, anual: 599.9 },
};

/** Valor do plano no período, ou null se o plano ou o período não existem. */
function preco(plano, periodo) {
  const p = PRECOS[plano];
  if (!p || (periodo !== 'mensal' && periodo !== 'anual')) return null;
  return p[periodo];
}

/** Soma meses sem pular para o mês seguinte: 31/01 + 1 mês = 28/02 (igual ao app). */
function somaMeses(d, n) {
  const m = d.getUTCMonth() + n;
  const ano = d.getUTCFullYear() + Math.floor(m / 12);
  const mes = ((m % 12) + 12) % 12;
  const ultimo = new Date(Date.UTC(ano, mes + 1, 0)).getUTCDate();
  return new Date(Date.UTC(ano, mes, Math.min(d.getUTCDate(), ultimo), 12));
}

/**
 * Novo vencimento depois de pagar: conta a partir do vencimento atual, se
 * ainda não passou, ou de hoje (mesma regra de vencimentoAposPagamento no app).
 */
function vencimentoAposPagamento(atual, hoje, periodo) {
  const base = atual && atual > hoje ? atual : hoje;
  return somaMeses(base, periodo === 'anual' ? 12 : 1);
}

/** Texto que o Mercado Pago guarda junto do pagamento para sabermos de quem é. */
function referencia(uid, plano, periodo) {
  return `${uid}|${plano}|${periodo}`;
}

function lerReferencia(ref) {
  const [uid, plano, periodo] = String(ref || '').split('|');
  if (!uid || preco(plano, periodo) == null) return null;
  return { uid, plano, periodo };
}

/**
 * O pagamento do Mercado Pago quita a cobrança? Aprovado, Pix, da mesma
 * conta/plano/período e com o valor inteiro.
 */
function pagamentoQuita(pagamento, cobranca) {
  if (!pagamento || pagamento.status !== 'approved') return false;
  const ref = lerReferencia(pagamento.external_reference);
  if (!ref || ref.uid !== cobranca.uid || ref.plano !== cobranca.plano || ref.periodo !== cobranca.periodo) return false;
  return Number(pagamento.transaction_amount) + 0.001 >= Number(cobranca.valor);
}

/**
 * Confere a assinatura do aviso (webhook) do Mercado Pago: cabeçalho
 * x-signature "ts=...,v1=..." com HMAC-SHA256 de "id:<data.id>;request-id:<x-request-id>;ts:<ts>;".
 */
function assinaturaValida({ assinatura, requestId, dataId, segredo }) {
  if (!assinatura || !segredo || !dataId) return false;
  const partes = Object.fromEntries(
    String(assinatura).split(',').map((p) => p.split('=').map((s) => s.trim())).filter((p) => p.length === 2),
  );
  if (!partes.ts || !partes.v1) return false;
  const id = /^[a-z0-9]+$/i.test(String(dataId)) ? String(dataId).toLowerCase() : String(dataId);
  let manifesto = `id:${id};`;
  if (requestId) manifesto += `request-id:${requestId};`;
  manifesto += `ts:${partes.ts};`;
  const esperado = crypto.createHmac('sha256', segredo).update(manifesto).digest('hex');
  const a = Buffer.from(esperado);
  const b = Buffer.from(String(partes.v1));
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

/** Data no formato que o Mercado Pago pede, no horário de Brasília. */
function dataMercadoPago(d) {
  const br = new Date(d.getTime() - 3 * 3600 * 1000);
  return br.toISOString().replace('Z', '-03:00');
}

module.exports = {
  PRECOS, preco, somaMeses, vencimentoAposPagamento, referencia, lerReferencia, pagamentoQuita, assinaturaValida, dataMercadoPago,
};
