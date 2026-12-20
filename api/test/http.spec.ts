// The HTTP surface: sign-in by token, the status codes, and the Paymob callback, through a real Nest app.
import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { buildModule } from '../src/app.module';
import { signToken, verifyToken } from '../src/auth/jwt';
import { CATALOG, NOW, callback, flat, makeWorld } from './harness';

const SECRET = 'x'.repeat(40);
type World = Awaited<ReturnType<typeof makeWorld>>;
let w: World;
let app: INestApplication;
const token = (sub: string) => `Bearer ${signToken({ sub }, SECRET, 3600, NOW)}`;

beforeEach(async () => {
  w = await makeWorld();
  const mod = await Test.createTestingModule({
    imports: [buildModule({ notifier: { tell: async (n) => void w.notices.push(n) }, store: w.store, now: () => w.clock.now, providers: w.providers, secret: SECRET })],
  }).compile();
  app = mod.createNestApplication();
  await app.init();
});
afterEach(async () => {
  await app.close();
  await w.close();
});

describe('tokens', () => {
  it('accept only HS256 tokens signed with the secret, not expired', () => {
    expect(verifyToken(signToken({ sub: 'u1' }, SECRET, 60, NOW), SECRET, NOW)?.sub).toBe('u1');
    expect(verifyToken(signToken({ sub: 'u1' }, SECRET, 60, NOW), 'other-secret', NOW)).toBeNull();
    expect(verifyToken(signToken({ sub: 'u1' }, SECRET, 60, NOW), SECRET, NOW + 61_000)).toBeNull();
    expect(verifyToken(signToken({}, SECRET, 60, NOW), SECRET, NOW)).toBeNull();
    const none = `${Buffer.from('{"alg":"none"}').toString('base64url')}.${Buffer.from('{"sub":"admin","exp":99999999999}').toString('base64url')}.`;
    expect(verifyToken(none, SECRET, NOW)).toBeNull();
    expect(verifyToken('junk', SECRET)).toBeNull();
  });
});

describe('the API', () => {
  it('answers health without signing in', async () => {
    await request(app.getHttpServer()).get('/health').expect(200, { status: 'ok' });
  });

  it('refuses calls with no token or a bad one, with the same error codes as the functions', async () => {
    const r = await request(app.getHttpServer()).post('/v1/billing/orders').send({ itemId: 'pro' }).expect(401);
    expect(r.body.error.code).toBe('unauthenticated');
    await request(app.getHttpServer()).post('/v1/billing/orders').set('Authorization', 'Bearer nope').send({ itemId: 'pro' }).expect(401);
    await request(app.getHttpServer()).post('/v1/billing/orders').set('Authorization', token('student')).send({ itemId: 'pro' }).expect(403);
  });

  it('buys, shows the order, and an administrator approves it', async () => {
    const http = request(app.getHttpServer());
    const bought = await http.post('/v1/billing/orders').set('Authorization', token('owner')).send({ itemId: 'boost7', propertyId: 'p1', finalPrice: 1 }).expect(201);
    expect(bought.body).toMatchObject({ status: 'pending_payment', finalPrice: 200 });
    const mine = await http.get('/v1/billing/orders').set('Authorization', token('owner')).expect(200);
    expect(mine.body).toHaveLength(1);
    await http.post(`/v1/billing/orders/${bought.body.orderId}/review`).set('Authorization', token('owner')).send({ decision: 'approve' }).expect(403);
    const ok = await http.post(`/v1/billing/orders/${bought.body.orderId}/review`).set('Authorization', token('admin')).send({ decision: 'approve' }).expect(201);
    expect(ok.body).toMatchObject({ status: 'paid', receiptNo: 'UNI-2026-000001' });
    await http.get('/v1/billing/admin/orders?status=paid').set('Authorization', token('admin')).expect(200);
    await http.get('/v1/billing/admin/orders').set('Authorization', token('owner')).expect(403);
  });

  it('one landlord cannot touch another landlord order', async () => {
    const http = request(app.getHttpServer());
    const bought = await http.post('/v1/billing/orders').set('Authorization', token('owner')).send({ itemId: 'pro' }).expect(201);
    await http.post(`/v1/billing/orders/${bought.body.orderId}/cancel`).set('Authorization', token('other')).expect(403);
    await http.post(`/v1/billing/orders/${bought.body.orderId}/pay-online`).set('Authorization', token('other')).expect(403);
  });

  it('the catalog is for signed-in users to read and administrators to change', async () => {
    const http = request(app.getHttpServer());
    await http.get('/v1/billing/catalog').expect(401);
    await http.get('/v1/billing/catalog').set('Authorization', token('owner')).expect(200);
    await http.put('/v1/billing/catalog').set('Authorization', token('owner')).send(CATALOG).expect(403);
    await http.put('/v1/billing/catalog').set('Authorization', token('admin')).send({ items: [{ id: 'Bad Id' }] }).expect(400);
    await http.put('/v1/billing/catalog').set('Authorization', token('admin')).send(CATALOG).expect(200);
  });

  it('the Paymob callback needs no sign-in, only a valid signature', async () => {
    const http = request(app.getHttpServer());
    const bought = await http.post('/v1/billing/orders').set('Authorization', token('owner')).send({ itemId: 'boost7', propertyId: 'p1' }).expect(201);
    await http.post(`/v1/billing/orders/${bought.body.orderId}/pay-online`).set('Authorization', token('owner')).expect(201);
    const providerOrder = Number((await w.store.order(bought.body.orderId))!.providerRef);
    const bad = callback({ orderId: bought.body.orderId, amountEgp: 200, id: 55, providerOrder }, 'wrong');
    await http.post(`/v1/webhooks/paymob?hmac=${bad.query.hmac}`).send(bad.body).expect(401);
    expect((await w.store.order(bought.body.orderId))!.status).toBe('pending_payment');
    const good = callback({ orderId: bought.body.orderId, amountEgp: 200, id: 55, providerOrder });
    await http.post(`/v1/webhooks/paymob?hmac=${good.query.hmac}`).send(good.body).expect(200);
    expect((await w.store.order(bought.body.orderId))!.status).toBe('paid');
    await http.post(`/v1/webhooks/paymob?hmac=${good.query.hmac}`).send(good.body).expect(200);
    expect(w.notices.filter((n) => n.code === 'order_paid').length).toBe(1);
  });

  it('the callback answers 503 when Paymob is not set up', async () => {
    w.setProvider(null);
    const c = callback({ orderId: 'x', amountEgp: 1, id: 1 });
    await request(app.getHttpServer()).post(`/v1/webhooks/paymob?hmac=${c.query.hmac}`).send(c.body).expect(503);
  });
});

void flat;
