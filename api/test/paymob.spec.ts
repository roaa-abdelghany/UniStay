// The ported Paymob provider, against the same fake gateway the Cloud Functions' tests use, and the signature
// checked against the original implementation.
import { createPaymob, sign, sameSignature } from '../src/payments/paymob';

// eslint-disable-next-line @typescript-eslint/no-require-imports
const jsPaymob = require('../../functions/lib/payments/paymob');
// eslint-disable-next-line @typescript-eslint/no-require-imports
const { startFakePaymob, callback, CONFIG } = require('../../functions/test/fake-paymob');

const payer = { name: 'Omar Hassan Ali', email: 'o@example.test', phone: '+201000000000' };

describe('paymob provider (ported)', () => {
  it('signs exactly like the Cloud Functions version', () => {
    const { body } = callback({ orderId: 'o1', amountEgp: 200, id: 99 });
    expect(sign(body.obj, 'secret')).toBe(jsPaymob.sign(body.obj, 'secret'));
    const { query } = callback({ orderId: 'o1', amountEgp: 200, id: 99 });
    expect(sameSignature(sign(body.obj, CONFIG.hmacSecret), query.hmac)).toBe(true);
    expect(sameSignature('', '')).toBe(false);
  });

  it('reads a good callback and refuses a forged or altered one', () => {
    const paymob = createPaymob({ config: CONFIG });
    const { query, body } = callback({ orderId: 'o1', amountEgp: 200, id: 99 });
    const ok: any = paymob.verifyWebhook({ hmac: query.hmac, body });
    expect(ok.valid).toBe(true);
    expect(ok.event).toMatchObject({ transactionId: '99', orderId: 'o1', amountCents: 20000, success: true });
    expect(paymob.verifyWebhook({ hmac: callback({ orderId: 'o1', amountEgp: 200 }, 'wrong').query.hmac, body }).valid).toBe(false);
    const cheaper = JSON.parse(JSON.stringify(body));
    cheaper.obj.amount_cents = 100;
    expect(paymob.verifyWebhook({ hmac: query.hmac, body: cheaper }).valid).toBe(false);
    expect(paymob.verifyWebhook({ hmac: query.hmac, body: null }).valid).toBe(false);
  });

  it('makes a checkout and a refund against the gateway', async () => {
    const gateway = await startFakePaymob();
    try {
      const paymob = createPaymob({ config: { ...CONFIG, baseUrl: gateway.baseUrl } });
      const checkout = await paymob.createCheckout({ id: 'order-1', finalPrice: 250 }, payer);
      expect(gateway.calls.map((c: any) => c.path)).toEqual(['/api/auth/tokens', '/api/ecommerce/orders', '/api/acceptance/payment_keys']);
      expect(gateway.calls[1].body.amount_cents).toBe(25000);
      expect(checkout.url).toContain('/api/acceptance/iframes/777?payment_token=');
      const refund = await paymob.refund('1234', 120);
      expect(refund.refundId).toMatch(/^\d+$/);
      expect(gateway.calls.at(-1).body).toMatchObject({ transaction_id: 1234, amount_cents: 12000 });
    } finally {
      await gateway.close();
    }
  });

  it('an error from the gateway is an error, never a link', async () => {
    const gateway = await startFakePaymob({ failOn: '/api/acceptance/payment_keys' });
    try {
      const paymob = createPaymob({ config: { ...CONFIG, baseUrl: gateway.baseUrl } });
      await expect(paymob.createCheckout({ id: 'o', finalPrice: 10 }, payer)).rejects.toMatchObject({ status: 500 });
    } finally {
      await gateway.close();
    }
  });
});
