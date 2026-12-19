// Cobrança dos planos do Eito por Pix, pelo Mercado Pago.
//
//   pix            o app pede um Pix (acao "criar") ou pede para conferir um já
//                  feito (acao "conferir"). Exige o login do Firebase.
//   pixAviso       o Mercado Pago avisa aqui quando um pagamento muda (webhook).
//
// Quando o pagamento é aprovado, a função grava (uma vez só, mesmo que o aviso
// chegue repetido): cobrancas/{id} aprovada, pagamentos/mp-{id} (aparece no
// Painel do criador), contas/{uid} com o plano e o novo vencimento (plano_ate)
// e uma linha em contas_historico.
//
// Segredos (Secret Manager): MP_ACCESS_TOKEN (credencial de produção do
// Mercado Pago) e MP_WEBHOOK_SECRET (assinatura secreta dos webhooks). Veja COBRANCA.md.
const { onRequest } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const logger = require('firebase-functions/logger');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue, Timestamp } = require('firebase-admin/firestore');
const { getAuth } = require('firebase-admin/auth');
const L = require('./logica');

initializeApp();
const db = getFirestore();

const MP_ACCESS_TOKEN = defineSecret('MP_ACCESS_TOKEN');
const MP_WEBHOOK_SECRET = defineSecret('MP_WEBHOOK_SECRET');

const REGIAO = 'southamerica-east1';
const URL_AVISO = `https://${REGIAO}-caderneta-rebanho.cloudfunctions.net/pixAviso`;
const VALIDADE_MIN = 60 * 24; // o QR Code vale 24 horas
const ORIGENS = ['https://eitogestao.com.br', 'https://www.eitogestao.com.br', 'https://caderneta-rebanho.web.app',
  'https://caderneta-rebanho.firebaseapp.com', /^http:\/\/localhost(:\d+)?$/];

async function mercadoPago(caminho, { metodo = 'GET', corpo, chave } = {}) {
  const r = await fetch(`https://api.mercadopago.com${caminho}`, {
    method: metodo,
    headers: {
      Authorization: `Bearer ${MP_ACCESS_TOKEN.value()}`,
      'Content-Type': 'application/json',
      ...(chave ? { 'X-Idempotency-Key': chave } : {}),
    },
    body: corpo ? JSON.stringify(corpo) : undefined,
  });
  const json = await r.json().catch(() => ({}));
  if (!r.ok) {
    logger.error('Mercado Pago recusou', { caminho, status: r.status, json });
    throw new Error(`Mercado Pago respondeu ${r.status}`);
  }
  return json;
}

/** Aplica o pagamento aprovado (idempotente). Devolve a cobrança como ficou. */
async function quitar(id, pagamento) {
  const refCobranca = db.collection('cobrancas').doc(String(id));
  return db.runTransaction(async (t) => {
    const cSnap = await t.get(refCobranca);
    if (!cSnap.exists) throw new Error('Cobrança não encontrada');
    const c = cSnap.data();
    if (c.status === 'approved') return c;
    if (!L.pagamentoQuita(pagamento, c)) {
      const status = pagamento?.status || c.status;
      if (status !== c.status) t.update(refCobranca, { status, atualizado_em: FieldValue.serverTimestamp() });
      return { ...c, status };
    }
    const refConta = db.collection('contas').doc(c.uid);
    const conta = (await t.get(refConta)).data() || {};
    const agora = new Date();
    const atual = conta.plano === c.plano && conta.plano_ate ? conta.plano_ate.toDate() : null;
    const vence = L.vencimentoAposPagamento(atual, agora, c.periodo);
    const valeAte = Timestamp.fromDate(vence);
    const pagoEm = pagamento.date_approved ? new Date(pagamento.date_approved) : agora;
    const agoraServ = FieldValue.serverTimestamp();
    t.update(refConta, { plano: c.plano, plano_ate: valeAte, status: 'ativa', plano_mudado_em: agoraServ });
    t.set(db.collection('pagamentos').doc(`mp-${id}`), {
      uid: c.uid, email: c.email || conta.email || '', plano: c.plano, periodo: c.periodo,
      valor: Number(pagamento.transaction_amount), forma: 'Pix (Mercado Pago)',
      data: Timestamp.fromDate(pagoEm), vale_ate: valeAte, criado_em: agoraServ, mp_id: String(id),
      taxa: Number(pagamento.fee_details?.reduce?.((s, f) => s + Number(f.amount || 0), 0) || 0),
    });
    t.set(db.collection('contas_historico').doc(), {
      uid: c.uid, acao: 'Pagamento', por: 'Pix automático',
      detalhe: `R$ ${Number(pagamento.transaction_amount).toFixed(2).replace('.', ',')} · ${c.plano} ${c.periodo} · Pix`,
      em: agoraServ,
    });
    const nova = { status: 'approved', vale_ate: valeAte, pago_em: Timestamp.fromDate(pagoEm), atualizado_em: agoraServ };
    t.update(refCobranca, nova);
    return { ...c, ...nova };
  });
}

async function criar(uid, email, { plano, periodo }) {
  const valor = L.preco(plano, periodo);
  if (valor == null) return { status: 400, corpo: { erro: 'Plano ou período inválido.' } };
  const conta = (await db.collection('contas').doc(uid).get()).data();
  if (!conta) return { status: 404, corpo: { erro: 'Conta não encontrada.' } };
  if (conta.plano === 'Cortesia') return { status: 400, corpo: { erro: 'Conta cortesia não paga plano.' } };

  // Reaproveita um Pix ainda válido do mesmo plano e período (evita um QR novo a cada toque).
  const abertas = await db.collection('cobrancas').where('uid', '==', uid).where('status', '==', 'pending').get();
  const agora = Date.now();
  for (const d of abertas.docs) {
    const c = d.data();
    if (c.plano === plano && c.periodo === periodo && c.valor === valor && c.expira_em?.toMillis() > agora + 10 * 60 * 1000) {
      return { status: 200, corpo: { id: d.id, ...resumo(c) } };
    }
  }

  const expira = new Date(agora + VALIDADE_MIN * 60 * 1000);
  const p = await mercadoPago('/v1/payments', {
    metodo: 'POST',
    chave: `${uid}-${plano}-${periodo}-${Math.floor(agora / 60000)}`,
    corpo: {
      transaction_amount: valor,
      description: `Eito Gestão · Fazenda ${plano} (${periodo})`,
      payment_method_id: 'pix',
      payer: { email: email || conta.email },
      external_reference: L.referencia(uid, plano, periodo),
      notification_url: URL_AVISO,
      date_of_expiration: L.dataMercadoPago(expira),
    },
  });
  const tx = p.point_of_interaction?.transaction_data || {};
  const c = {
    uid, email: email || conta.email || '', plano, periodo, valor, status: p.status || 'pending',
    qr: tx.qr_code || '', qr_base64: tx.qr_code_base64 || '', link: tx.ticket_url || '',
    expira_em: Timestamp.fromDate(expira), criado_em: FieldValue.serverTimestamp(),
  };
  await db.collection('cobrancas').doc(String(p.id)).set(c);
  return { status: 200, corpo: { id: String(p.id), ...resumo({ ...c, expira_em: c.expira_em }) } };
}

function resumo(c) {
  return {
    plano: c.plano, periodo: c.periodo, valor: c.valor, status: c.status, qr: c.qr, qr_base64: c.qr_base64,
    expira_em: c.expira_em?.toDate?.().toISOString?.() || null,
  };
}

async function conferir(uid, id) {
  const snap = await db.collection('cobrancas').doc(String(id)).get();
  if (!snap.exists || snap.data().uid !== uid) return { status: 404, corpo: { erro: 'Cobrança não encontrada.' } };
  if (snap.data().status === 'approved') return { status: 200, corpo: { id, status: 'approved' } };
  const pagamento = await mercadoPago(`/v1/payments/${encodeURIComponent(id)}`);
  const c = await quitar(id, pagamento);
  return { status: 200, corpo: { id, status: c.status } };
}

exports.pix = onRequest({ region: REGIAO, cors: ORIGENS, secrets: [MP_ACCESS_TOKEN], maxInstances: 5 }, async (req, res) => {
  if (req.method !== 'POST') return res.status(405).json({ erro: 'Use POST.' });
  const token = String(req.get('Authorization') || '').replace(/^Bearer\s+/i, '');
  let usuario;
  try {
    usuario = await getAuth().verifyIdToken(token);
  } catch {
    return res.status(401).json({ erro: 'Entre na sua conta de novo.' });
  }
  try {
    const { acao, id, plano, periodo } = req.body || {};
    const r = acao === 'conferir' ? await conferir(usuario.uid, id) : await criar(usuario.uid, usuario.email, { plano, periodo });
    return res.status(r.status).json(r.corpo);
  } catch (e) {
    logger.error('pix', e);
    return res.status(502).json({ erro: 'Não foi possível falar com o Mercado Pago agora. Tente de novo.' });
  }
});

exports.pixAviso = onRequest({ region: REGIAO, secrets: [MP_ACCESS_TOKEN, MP_WEBHOOK_SECRET], maxInstances: 5 }, async (req, res) => {
  const dataId = req.query['data.id'] || req.body?.data?.id;
  const tipo = req.query.type || req.body?.type || req.query.topic;
  if (tipo !== 'payment' || !dataId) return res.status(200).send('ignorado');
  const ok = L.assinaturaValida({
    assinatura: req.get('x-signature'), requestId: req.get('x-request-id'), dataId, segredo: MP_WEBHOOK_SECRET.value(),
  });
  if (!ok) {
    logger.warn('Aviso com assinatura inválida', { dataId });
    return res.status(401).send('assinatura inválida');
  }
  try {
    const existe = await db.collection('cobrancas').doc(String(dataId)).get();
    if (!existe.exists) return res.status(200).send('não é do Eito');
    // Nunca confia no corpo do aviso: busca o pagamento no Mercado Pago.
    const pagamento = await mercadoPago(`/v1/payments/${encodeURIComponent(dataId)}`);
    await quitar(dataId, pagamento);
    return res.status(200).send('ok');
  } catch (e) {
    logger.error('pixAviso', e);
    return res.status(500).send('erro'); // o Mercado Pago tenta de novo
  }
});
