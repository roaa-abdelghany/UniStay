'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createPaymob, sign, signedString, sameSignature, missingConfig } = require('../lib/payments/paymob');
const { providerFor, paymobConfigured } = require('../lib/payments');
const { startFakePaymob, callback, CONFIG } = require('./fake-paymob');

const payer = { name: 'Omar Hassan Ali', email: 'o@example.test', phone: '+201000000000' };

test('the signed text is the fields in order, empty where absent', () => {
  const obj = { amount_cents: 500, id: 7, order: { id: 3 }, success: true, source_data: { type: 'card' } };
  assert.equal(signedString(obj), '500' + '' + '' + '' + '' + '7' + '' + '' + '' + '' + '' + '' + '' + '3' + '' + '' + '' + '' + 'card' + 'true');
});

test('a signature checks only with the right secret, and an unsigned one never does', () => {
  const { query, body } = callback({ orderId: 'o1', amountEgp: 200 });
  assert.equal(sameSignature(sign(body.obj, CONFIG.hmacSecret), query.hmac), true);
  assert.equal(sameSignature(sign(body.obj, 'other'), query.hmac), false);
  assert.equal(sameSignature('', ''), false);
  assert.equal(sameSignature(undefined, 'abc'), false);
});

test('missing settings are named', () => {
  assert.equal(missingConfig({ ...CONFIG }), null);
  assert.equal(missingConfig({ ...CONFIG, hmacSecret: '' }), 'hmacSecret');
  assert.equal(missingConfig(undefined), 'apiKey');
  assert.equal(paymobConfigured({}), false);
  assert.equal(providerFor('paymob', { env: {} }), null);
  assert.equal(providerFor('manual', { env: {} }), null);
  assert.ok(providerFor('paymob', { env: { PAYMOB_API_KEY: 'a', PAYMOB_HMAC_SECRET: 'h', PAYMOB_INTEGRATION_ID: '1', PAYMOB_IFRAME_ID: '2' } }));
});

test('a checkout is made in three calls and carries our order id and the price in piastres', async () => {
  const gateway = await startFakePaymob();
  try {
    const paymob = createPaymob({ config: { ...CONFIG, baseUrl: gateway.baseUrl } });
    const checkout = await paymob.createCheckout({ id: 'order-1', finalPrice: 250 }, payer);
    assert.deepEqual(gateway.calls.map((c) => c.path), ['/api/auth/tokens', '/api/ecommerce/orders', '/api/acceptance/payment_keys']);
    assert.equal(gateway.calls[1].body.amount_cents, 25000);
    assert.equal(gateway.calls[1].body.merchant_order_id, 'order-1');
    assert.equal(gateway.calls[2].body.integration_id, 4242);
    assert.equal(gateway.calls[2].body.billing_data.first_name, 'Omar');
    assert.equal(gateway.calls[2].body.billing_data.last_name, 'Hassan Ali');
    assert.equal(checkout.providerRef, '9000');
    assert.equal(checkout.url, `${gateway.baseUrl}/api/acceptance/iframes/777?payment_token=pay-token-1`);
  } finally {
    await gateway.close();
  }
});

test('a rejected key or a failing gateway is an error, not a link', async () => {
  const gateway = await startFakePaymob();
  try {
    const wrong = createPaymob({ config: { ...CONFIG, apiKey: 'nope', baseUrl: gateway.baseUrl } });
    await assert.rejects(wrong.createCheckout({ id: 'o', finalPrice: 10 }, payer), { status: 401 });
  } finally {
    await gateway.close();
  }
  const broken = await startFakePaymob({ failOn: '/api/acceptance/payment_keys' });
  try {
    const paymob = createPaymob({ config: { ...CONFIG, baseUrl: broken.baseUrl } });
    await assert.rejects(paymob.createCheckout({ id: 'o', finalPrice: 10 }, payer), { status: 500 });
  } finally {
    await broken.close();
  }
});

test('an unset provider refuses to start a checkout', async () => {
  const paymob = createPaymob({ config: { apiKey: 'a' } });
  await assert.rejects(paymob.createCheckout({ id: 'o', finalPrice: 10 }, payer), /not set up/);
});

test('a signed success callback is read into our terms', () => {
  const paymob = createPaymob({ config: CONFIG });
  const { query, body } = callback({ orderId: 'o1', amountEgp: 200, id: 99 });
  const checked = paymob.verifyWebhook({ hmac: query.hmac, body });
  assert.equal(checked.valid, true);
  assert.deepEqual(checked.event, {
    transactionId: '99', orderId: 'o1', providerOrder: '9000', amountCents: 20000, currency: 'EGP',
    success: true, refunded: false, voided: false, parent: false,
  });
});

test('a forged, altered or malformed callback is not valid', () => {
  const paymob = createPaymob({ config: CONFIG });
  const { query, body } = callback({ orderId: 'o1', amountEgp: 200 });
  assert.equal(paymob.verifyWebhook({ hmac: callback({ orderId: 'o1', amountEgp: 200 }, 'wrong').query.hmac, body }).valid, false);
  const cheaper = JSON.parse(JSON.stringify(body));
  cheaper.obj.amount_cents = 100;
  assert.equal(paymob.verifyWebhook({ hmac: query.hmac, body: cheaper }).valid, false);
  assert.equal(paymob.verifyWebhook({ hmac: undefined, body }).valid, false);
  assert.equal(paymob.verifyWebhook({ hmac: query.hmac, body: {} }).valid, false);
  assert.equal(paymob.verifyWebhook({ hmac: query.hmac, body: null }).valid, false);
  assert.equal(createPaymob({ config: { ...CONFIG, hmacSecret: '' } }).verifyWebhook({ hmac: query.hmac, body }).valid, false);
});

test('pending, failed, voided and refunded callbacks are not successes', () => {
  const paymob = createPaymob({ config: CONFIG });
  const run = (over) => {
    const { query, body } = callback({ orderId: 'o1', amountEgp: 200, ...over });
    return paymob.verifyWebhook({ hmac: query.hmac, body }).event;
  };
  assert.equal(run({ success: false }).success, false);
  assert.equal(run({ pending: true }).success, false);
  assert.equal(run({ voided: true }).success, false);
  const refunded = run({ refunded: true });
  assert.equal(refunded.success, false);
  assert.equal(refunded.refunded, true);
});

test('a refund asks for the transaction and the amount in piastres', async () => {
  const gateway = await startFakePaymob();
  try {
    const paymob = createPaymob({ config: { ...CONFIG, baseUrl: gateway.baseUrl } });
    const result = await paymob.refund('1234', 120);
    assert.match(result.refundId, /^\d+$/);
    const last = gateway.calls.at(-1);
    assert.equal(last.path, '/api/acceptance/void_refund/refund');
    assert.deepEqual([last.body.transaction_id, last.body.amount_cents], [1234, 12000]);
  } finally {
    await gateway.close();
  }
});
