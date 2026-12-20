// PORTED from functions/lib/payments/paymob.js (see rules.ts). The same fake gateway tests run against it.
//
// Paymob (Accept) as a payment provider: a checkout link for an order, the check of the callback Paymob sends when
// a payment is processed, and refunds. Everything that touches the network goes through `fetch`, which is passed
// in, so the tests run against a fake gateway (test/fake-paymob.js) and need no account.
//
// The field names and the HMAC recipe follow Paymob's public documentation as known when this was written. They
// MUST be checked against a real test account before launch (docs/plans/06-paymob-go-live.md lists how).

import * as crypto from 'node:crypto';

export const DEFAULT_BASE = 'https://accept.paymob.com';

// The fields the callback signature covers, in the order Paymob concatenates them (alphabetical by name).
export const HMAC_FIELDS = [
  'amount_cents', 'created_at', 'currency', 'error_occured', 'has_parent_transaction', 'id', 'integration_id',
  'is_3d_secure', 'is_auth', 'is_capture', 'is_refunded', 'is_standalone_payment', 'is_voided', 'order.id', 'owner',
  'pending', 'source_data.pan', 'source_data.sub_type', 'source_data.type', 'success',
];

const pick = (obj, path) => path.split('.').reduce((o, k) => (o == null ? undefined : o[k]), obj);

/** The string Paymob signs for a transaction object `obj`. */
export function signedString(obj) {
  return HMAC_FIELDS.map((f) => {
    const v = pick(obj, f);
    return v === undefined || v === null ? '' : String(v);
  }).join('');
}

/** The expected signature of `obj` under `secret` (hex SHA-512 HMAC). */
export const sign = (obj, secret) => crypto.createHmac('sha512', secret).update(signedString(obj)).digest('hex');

/** Compares two hex signatures without leaking where they differ. */
export function sameSignature(a, b) {
  const x = Buffer.from(String(a || ''), 'utf8');
  const y = Buffer.from(String(b || ''), 'utf8');
  return x.length === y.length && x.length > 0 && crypto.timingSafeEqual(x, y);
}

/** What a missing setting is called, or null when Paymob is fully set up. */
export function missingConfig(config) {
  for (const key of ['apiKey', 'hmacSecret', 'integrationId', 'iframeId']) if (!config?.[key]) return key;
  return null;
}

export function createPaymob({ config, fetch = globalThis.fetch }) {
  const base = config.baseUrl || DEFAULT_BASE;

  async function post(path: string, body: any): Promise<any> {
    const res = await fetch(`${base}${path}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    let data: any = null;
    try {
      data = await res.json();
    } catch {
      data = null;
    }
    if (!res.ok || !data) {
      const error: any = new Error(`Paymob ${path} failed (${res.status})`);
      error.status = res.status;
      throw error;
    }
    return data;
  }

  const authToken = async () => (await post('/api/auth/tokens', { api_key: config.apiKey })).token;

  return {
    name: 'paymob',

    /**
     * A hosted checkout page for `order` ({ id, finalPrice }), paid by `payer` ({ name, email, phone }).
     * Resolves to { url, providerRef } where providerRef is Paymob's order id.
     */
    async createCheckout(order, payer) {
      const missing = missingConfig(config);
      if (missing) throw new Error(`Paymob is not set up (${missing}).`);
      const token = await authToken();
      const cents = order.finalPrice * 100;
      const registered = await post('/api/ecommerce/orders', {
        auth_token: token,
        delivery_needed: false,
        amount_cents: cents,
        currency: 'EGP',
        merchant_order_id: order.id,
        items: [],
      });
      const [first, ...rest] = String(payer.name || 'UniStay landlord').trim().split(/\s+/);
      const key = await post('/api/acceptance/payment_keys', {
        auth_token: token,
        amount_cents: cents,
        expiration: 3600,
        order_id: registered.id,
        currency: 'EGP',
        integration_id: Number(config.integrationId),
        billing_data: {
          first_name: first || 'NA',
          last_name: rest.join(' ') || 'NA',
          email: payer.email || 'NA',
          phone_number: payer.phone || 'NA',
          apartment: 'NA', floor: 'NA', street: 'NA', building: 'NA', shipping_method: 'NA',
          postal_code: 'NA', city: 'NA', country: 'EG', state: 'NA',
        },
      });
      return {
        url: `${base}/api/acceptance/iframes/${config.iframeId}?payment_token=${encodeURIComponent(key.token)}`,
        providerRef: String(registered.id),
      };
    },

    /**
     * Checks a callback. `hmac` is the signature from the query string, `body` the parsed JSON. Resolves to
     * { valid: false } or { valid: true, event } where event is what the callback says, in our terms.
     */
    verifyWebhook({ hmac, body }) {
      const obj = body && body.obj;
      if (!obj || typeof obj !== 'object' || !config.hmacSecret) return { valid: false };
      if (!sameSignature(sign(obj, config.hmacSecret), hmac)) return { valid: false };
      return {
        valid: true,
        event: {
          transactionId: String(obj.id),
          orderId: String(pick(obj, 'order.merchant_order_id') ?? ''),
          providerOrder: String(pick(obj, 'order.id') ?? ''),
          amountCents: Number(obj.amount_cents),
          currency: String(obj.currency || ''),
          success: obj.success === true && obj.pending !== true && obj.is_voided !== true && obj.is_refunded !== true,
          refunded: obj.is_refunded === true,
          voided: obj.is_voided === true,
          parent: obj.has_parent_transaction === true,
        },
      };
    },

    /** Refunds `amountEgp` of the transaction `transactionId`. Resolves to { refundId }. */
    async refund(transactionId, amountEgp) {
      const missing = missingConfig(config);
      if (missing) throw new Error(`Paymob is not set up (${missing}).`);
      const token = await authToken();
      const result = await post('/api/acceptance/void_refund/refund', {
        auth_token: token,
        transaction_id: Number(transactionId),
        amount_cents: amountEgp * 100,
      });
      if (result.success === false || result.is_refunded === false && result.success !== true) {
        throw new Error('Paymob did not accept the refund.');
      }
      return { refundId: String(result.id ?? '') };
    },
  };
}
