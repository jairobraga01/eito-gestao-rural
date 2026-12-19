const test = require('node:test');
const assert = require('node:assert');
const crypto = require('node:crypto');
const L = require('./logica');

test('preços batem com a tabela dos planos', () => {
  assert.equal(L.preco('Simples', 'mensal'), 9.9);
  assert.equal(L.preco('Plus', 'anual'), 599.9);
  assert.equal(L.preco('Cortesia', 'mensal'), null);
  assert.equal(L.preco('Média', 'semanal'), null);
});

test('vencimento soma a partir do vencimento atual ou de hoje', () => {
  const hoje = new Date(Date.UTC(2026, 0, 31, 12));
  assert.equal(L.vencimentoAposPagamento(null, hoje, 'mensal').toISOString().slice(0, 10), '2026-02-28');
  const atual = new Date(Date.UTC(2026, 2, 10, 12));
  assert.equal(L.vencimentoAposPagamento(atual, hoje, 'mensal').toISOString().slice(0, 10), '2026-04-10');
  assert.equal(L.vencimentoAposPagamento(null, hoje, 'anual').toISOString().slice(0, 10), '2027-01-31');
  const vencido = new Date(Date.UTC(2025, 11, 1, 12));
  assert.equal(L.vencimentoAposPagamento(vencido, hoje, 'mensal').toISOString().slice(0, 10), '2026-02-28');
});

test('pagamento só quita com aprovação, referência e valor certos', () => {
  const c = { uid: 'u1', plano: 'Média', periodo: 'mensal', valor: 29.9 };
  const ok = { status: 'approved', external_reference: 'u1|Média|mensal', transaction_amount: 29.9 };
  assert.ok(L.pagamentoQuita(ok, c));
  assert.ok(!L.pagamentoQuita({ ...ok, status: 'pending' }, c));
  assert.ok(!L.pagamentoQuita({ ...ok, external_reference: 'u2|Média|mensal' }, c));
  assert.ok(!L.pagamentoQuita({ ...ok, external_reference: 'u1|Plus|mensal' }, c));
  assert.ok(!L.pagamentoQuita({ ...ok, transaction_amount: 9.9 }, c));
});

test('assinatura do webhook', () => {
  const segredo = 'abc123';
  const ts = '1700000000';
  const manifesto = `id:123456;request-id:req-1;ts:${ts};`;
  const v1 = crypto.createHmac('sha256', segredo).update(manifesto).digest('hex');
  const base = { requestId: 'req-1', dataId: '123456', segredo };
  assert.ok(L.assinaturaValida({ ...base, assinatura: `ts=${ts},v1=${v1}` }));
  assert.ok(!L.assinaturaValida({ ...base, assinatura: `ts=${ts},v1=${'0'.repeat(64)}` }));
  assert.ok(!L.assinaturaValida({ ...base, dataId: '999', assinatura: `ts=${ts},v1=${v1}` }));
  assert.ok(!L.assinaturaValida({ ...base, assinatura: undefined }));
});

test('data no fuso de Brasília', () => {
  assert.equal(L.dataMercadoPago(new Date('2026-12-20T15:00:00.000Z')), '2026-12-20T12:00:00.000-03:00');
});
