'use strict';

// A stand-in for Paymob's Accept API for tests: the endpoints the provider calls, on a local port. It records
// what it was asked and can sign a callback the way Paymob does.

const http = require('node:http');
const { sign } = require('../lib/payments/paymob');

const CONFIG = { apiKey: 'api-key', hmacSecret: 'hmac-secret', integrationId: '4242', iframeId: '777' };

async function startFakePaymob({ failOn } = {}) {
  const calls = [];
  let nextOrder = 9000;
  let nextTxn = 5000;
  const server = http.createServer((req, res) => {
    let raw = '';
    req.on('data', (c) => { raw += c; });
    req.on('end', () => {
      const body = raw ? JSON.parse(raw) : {};
      calls.push({ path: req.url, body });
      const send = (status, data) => {
        res.writeHead(status, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify(data));
      };
      if (failOn === req.url) return send(500, { detail: 'boom' });
      if (req.url === '/api/auth/tokens') {
        return body.api_key === CONFIG.apiKey ? send(201, { token: 'auth-token' }) : send(401, { detail: 'bad key' });
      }
      if (body.auth_token !== 'auth-token') return send(401, { detail: 'no token' });
      if (req.url === '/api/ecommerce/orders') return send(201, { id: nextOrder++ });
      if (req.url === '/api/acceptance/payment_keys') return send(201, { token: 'pay-token-1' });
      if (req.url === '/api/acceptance/void_refund/refund') return send(201, { id: nextTxn++, success: true, is_refunded: true });
      return send(404, {});
    });
  });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  return {
    baseUrl: `http://127.0.0.1:${server.address().port}`,
    calls,
    close: () => new Promise((r) => { server.close(r); server.closeAllConnections(); }),
  };
}

/** A transaction callback as Paymob sends it, with its signature: { query: { hmac }, body: { obj } }. */
function callback({ orderId, providerOrder = 9000, amountEgp, success = true, pending = false, refunded = false, voided = false, id = 1234, parent = false }, secret = CONFIG.hmacSecret) {
  const obj = {
    amount_cents: amountEgp * 100,
    created_at: '2026-12-21T10:00:00.000000',
    currency: 'EGP',
    error_occured: false,
    has_parent_transaction: parent,
    id,
    integration_id: Number(CONFIG.integrationId),
    is_3d_secure: true,
    is_auth: false,
    is_capture: false,
    is_refunded: refunded,
    is_standalone_payment: true,
    is_voided: voided,
    order: { id: providerOrder, merchant_order_id: orderId },
    owner: 1,
    pending,
    source_data: { pan: '2346', sub_type: 'MasterCard', type: 'card' },
    success,
  };
  return { query: { hmac: sign(obj, secret) }, body: { type: 'TRANSACTION', obj } };
}

module.exports = { startFakePaymob, callback, CONFIG };
