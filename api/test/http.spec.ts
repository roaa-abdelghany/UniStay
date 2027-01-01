// The HTTP surface: sign-in by token, the status codes, and the Paymob callback, through a real Nest app.
import * as crypto from 'node:crypto';
import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { buildModule } from '../src/app.module';
import { FirebaseVerifier } from '../src/auth/firebase';
import { PrivateFilesService } from '../src/storage/private-files.service';
import { signToken, verifyToken } from '../src/auth/jwt';
import { CATALOG, NOW, callback, flat, makeWorld } from './harness';

const SECRET = 'x'.repeat(40);
const PROJECT = 'demo-unistay';
const firebaseKeys = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const pem = firebaseKeys.publicKey.export({ type: 'spki', format: 'pem' }).toString();
const b64 = (o: unknown) => Buffer.from(JSON.stringify(o)).toString('base64url');
type World = Awaited<ReturnType<typeof makeWorld>>;
let w: World;
let app: INestApplication;
const token = (sub: string, email = `${sub}@example.test`) => {
  const iat = Math.floor(w.clock.now / 1000);
  const h = b64({ alg: 'RS256', kid: 'k1', typ: 'JWT' });
  const p = b64({
    aud: PROJECT, iss: `https://securetoken.google.com/${PROJECT}`, sub, email, email_verified: true,
    iat, exp: iat + 3600, auth_time: iat,
  });
  const signature = crypto.sign('RSA-SHA256', Buffer.from(`${h}.${p}`), firebaseKeys.privateKey).toString('base64url');
  return `Bearer ${h}.${p}.${signature}`;
};

const provision = async (http: any, email: string, role: string, name = 'Some Person') => {
  const uid = `test-${email.split('@')[0]}`;
  const authorization = token(uid, email);
  await http.put('/v1/me').set('Authorization', authorization).send({ name, role }).expect(200);
  return { uid, authorization };
};

beforeEach(async () => {
  w = await makeWorld();
  const mod = await Test.createTestingModule({
    imports: [buildModule({
      identity: w.identity, listings: w.listingStore, market: w.marketStore, chat: w.chatStore, db: w.db,
      privateFiles: w.privateFiles, objectStorage: w.objectStorage, verifications: w.verificationStore,
      notifier: { tell: async (n) => void w.notices.push(n) }, store: w.store, now: () => w.clock.now,
      providers: w.providers,
      firebase: new FirebaseVerifier(PROJECT, () => w.clock.now, async () => ({ keys: { k1: pem }, maxAgeMs: 3600_000 })),
    })],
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

  it('refuses calls with no Firebase token or a bad one, with the same error codes as the functions', async () => {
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

  it('only administrators can approve, reject or refund orders', async () => {
    const http = request(app.getHttpServer());
    const approval = await http.post('/v1/billing/orders').set('Authorization', token('owner'))
      .send({ itemId: 'boost7', propertyId: 'p1' }).expect(201);

    await http.post(`/v1/billing/orders/${approval.body.orderId}/review`)
      .set('Authorization', token('owner')).send({ decision: 'approve' }).expect(403);
    await http.post(`/v1/billing/orders/${approval.body.orderId}/review`)
      .set('Authorization', token('owner')).send({ decision: 'reject', reason: 'Wrong listing' }).expect(403);

    await http.post(`/v1/billing/orders/${approval.body.orderId}/review`)
      .set('Authorization', token('admin')).send({ decision: 'approve' }).expect(201);
    await http.post(`/v1/billing/orders/${approval.body.orderId}/refund`)
      .set('Authorization', token('owner')).send({ reason: 'Wrong listing' }).expect(403);
    await http.post(`/v1/billing/orders/${approval.body.orderId}/refund`)
      .set('Authorization', token('admin')).send({ reason: 'Wrong listing' }).expect(201, {
        status: 'refunded',
        manual: true,
      });

    const rejection = await http.post('/v1/billing/orders').set('Authorization', token('owner'))
      .send({ itemId: 'pro' }).expect(201);
    const invalidReceipt = Buffer.from('GIF89a');
    const receiptObjectsBefore = w.objectStorage.objects.size;
    await expect(app.get(PrivateFilesService).uploadReceipt('owner', true, rejection.body.orderId, {
      buffer: invalidReceipt,
      size: invalidReceipt.length,
      originalname: 'receipt.gif',
    })).rejects.toMatchObject({ code: 'invalid-argument' });
    const largeReceipt = Buffer.alloc(5 * 1024 * 1024);
    largeReceipt.set([137, 80, 78, 71, 13, 10, 26, 10]);
    await expect(app.get(PrivateFilesService).uploadReceipt('owner', true, rejection.body.orderId, {
      buffer: largeReceipt,
      size: largeReceipt.length,
      originalname: 'receipt.png',
    })).rejects.toMatchObject({ code: 'resource-exhausted' });
    expect(w.objectStorage.objects.size).toBe(receiptObjectsBefore);
    await http.post(`/v1/billing/orders/${rejection.body.orderId}/receipt`)
      .set('Authorization', token('owner'))
      .attach('file', Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), { filename: 'receipt.png', contentType: 'image/png' })
      .expect(201);
    const receiptPath = (await w.store.order(rejection.body.orderId))!.receiptPath as string;
    await http.get('/v1/billing/receipt-url').set('Authorization', token('owner'))
      .query({ path: receiptPath }).expect(403);
    const receiptLink = await http.get('/v1/billing/receipt-url').set('Authorization', token('admin'))
      .query({ path: receiptPath }).expect(200);
    expect(receiptLink.body.expiresIn).toBe(60);
    await http.post(`/v1/billing/orders/${rejection.body.orderId}/review`)
      .set('Authorization', token('owner')).send({ decision: 'reject', reason: 'Wrong amount' }).expect(403);
    await http.post(`/v1/billing/orders/${rejection.body.orderId}/review`)
      .set('Authorization', token('admin')).send({ decision: 'reject', reason: 'Wrong amount' }).expect(201);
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

describe('Firebase accounts and listings over HTTP', () => {
  const mk = (over: object = {}) => ({ title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any', ...over });

  it('creates a PostgreSQL profile from a Firebase identity and exposes its admin status', async () => {
    const http = request(app.getHttpServer());
    const user = await provision(http, 'sara@example.test', 'landlord', 'Sara Ali');
    const me = await http.get('/v1/me').set('Authorization', user.authorization).expect(200);
    expect(me.body).toMatchObject({ id: user.uid, role: 'landlord', email: 'sara@example.test', admin: false });
    await http.put('/v1/me').set('Authorization', user.authorization).send({ name: 'Sara Updated', role: 'student' }).expect(200);
    expect((await http.get('/v1/me').set('Authorization', user.authorization).expect(200)).body.role).toBe('landlord');
    w.db.admins.add(user.uid);
    expect((await http.get('/v1/me').set('Authorization', user.authorization).expect(200)).body.admin).toBe(true);

    await http.post('/v1/auth/register').send({ email: 'nope@example.test', password: 'long-password', role: 'student' }).expect(404);
    await http.post('/v1/auth/login').send({ email: 'sara@example.test', password: 'long-password' }).expect(404);
    await http.post('/v1/auth/refresh').send({ refreshToken: 'unused-token' }).expect(404);
    await http.post('/v1/auth/logout').send({ refreshToken: 'unused-token' }).expect(404);
    await http.get('/v1/me').set('Authorization', `Bearer ${signToken({ sub: user.uid }, SECRET, 3600, w.clock.now)}`).expect(401);
  });

  it('a landlord lists a place, students search it without the phone, and a student cannot list', async () => {
    const http = request(app.getHttpServer());
    const landlord = await provision(http, 'landlord@example.test', 'landlord');
    const student = await provision(http, 'pupil@example.test', 'student');
    const L = landlord.authorization;
    const S = student.authorization;
    await http.post('/v1/listings').set('Authorization', S).send(mk()).expect(403);
    await http.post('/v1/listings').send(mk()).expect(401);
    await http.post('/v1/listings').set('Authorization', L).send(mk({ monthlyRent: -5 })).expect(400);
    const made = await http.post('/v1/listings').set('Authorization', L).send(mk({ landlordPhone: '+20 100 000 0000', featured: true })).expect(201);
    const found = await http.get('/v1/listings?q=sunny&maxRent=4000').expect(200);
    expect(found.body.total).toBe(1);
    expect(found.body.items[0]).toMatchObject({ title: 'Sunny room', featured: false });
    expect(found.body.items[0].landlordPhone).toBeUndefined();
    expect((await http.get(`/v1/listings/${made.body.id}`).set('Authorization', L).expect(200)).body.landlordPhone).toBe('+20 100 000 0000');
    await http.patch(`/v1/listings/${made.body.id}`).set('Authorization', S).send({ monthlyRent: 1 }).expect(403);
    await http.patch(`/v1/listings/${made.body.id}`).set('Authorization', L).send({ monthlyRent: 2500 }).expect(200);
    expect((await http.get('/v1/my/listings').set('Authorization', L).expect(200)).body[0].monthlyRent).toBe(2500);
    await http.delete(`/v1/listings/${made.body.id}`).set('Authorization', S).expect(403);
    await http.delete(`/v1/listings/${made.body.id}`).set('Authorization', L).expect(200);
    await http.get(`/v1/listings/${made.body.id}`).expect(404);
  });
});

describe('private verification files and admin decisions', () => {
  const png = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);

  it('keeps verification documents private and limits decisions and signed links to admins', async () => {
    const http = request(app.getHttpServer());
    const first = await provision(http, 'verify-one@example.test', 'student', 'One Student');
    const second = await provision(http, 'verify-two@example.test', 'student', 'Two Student');
    const upload = await http.post('/v1/verifications/me/documents')
      .set('Authorization', first.authorization)
      .attach('file', png, { filename: 'enrolment-one.png', contentType: 'image/png' })
      .expect(201);
    const path = upload.body.path as string;
    expect(w.objectStorage.objects.has(path)).toBe(true);

    await http.put('/v1/verifications/me').set('Authorization', first.authorization)
      .send({ documents: [path] }).expect(200);
    await http.get('/v1/admin/verifications?status=pending')
      .set('Authorization', first.authorization).expect(403);
    const queue = await http.get('/v1/admin/verifications?status=pending')
      .set('Authorization', token('admin')).expect(200);
    expect(queue.body).toEqual([expect.objectContaining({
      userId: first.uid, role: 'student', status: 'pending', documents: [path],
    })]);

    await http.post(`/v1/admin/verifications/${first.uid}/decision`)
      .set('Authorization', first.authorization).send({ status: 'approved' }).expect(403);
    await http.get('/v1/admin/verifications/document-url')
      .set('Authorization', first.authorization).query({ path }).expect(403);
    const signed = await http.get('/v1/admin/verifications/document-url')
      .set('Authorization', token('admin')).query({ path }).expect(200);
    expect(signed.body.expiresIn).toBe(60);
    expect(signed.body.url).toContain('expires=60');

    const reused = await http.post('/v1/verifications/me/documents')
      .set('Authorization', second.authorization)
      .attach('file', png, { filename: 'enrolment-two.png', contentType: 'image/png' })
      .expect(201);
    await http.put('/v1/verifications/me').set('Authorization', second.authorization)
      .send({ documents: [reused.body.path] }).expect(200);
    const flags = await http.get(`/v1/admin/verifications/${first.uid}/flags`)
      .set('Authorization', token('admin')).expect(200);
    expect(flags.body.sameDocument).toContain(second.uid);

    await http.post(`/v1/admin/verifications/${first.uid}/decision`)
      .set('Authorization', token('admin')).send({ status: 'approved' }).expect(201);
    expect((await http.get('/v1/verifications/me')
      .set('Authorization', first.authorization).expect(200)).body.status).toBe('approved');
  });

  it('rejects invalid and oversized uploads before storing them and enforces admin approval', async () => {
    const http = request(app.getHttpServer());
    const landlord = await provision(http, 'verify-landlord@example.test', 'landlord');
    w.db.users.get(landlord.uid)!.suspended = true;
    await http.post('/v1/verifications/me/documents')
      .set('Authorization', landlord.authorization)
      .attach('file', Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), { filename: 'enrolment.png', contentType: 'image/png' })
      .expect(403);
    w.db.users.get(landlord.uid)!.suspended = false;
    await http.post('/v1/verifications/me/documents')
      .set('Authorization', landlord.authorization)
      .attach('file', Buffer.from('not an image'), { filename: 'national-id.png', contentType: 'image/png' })
      .expect(400);
    const tooLarge = Buffer.alloc(8 * 1024 * 1024);
    tooLarge.set([137, 80, 78, 71, 13, 10, 26, 10]);
    const storedBefore = w.objectStorage.objects.size;
    await expect(app.get(PrivateFilesService).uploadVerification(landlord.uid, true, {
      buffer: tooLarge,
      size: tooLarge.length,
      originalname: 'enrolment.png',
    })).rejects.toMatchObject({ code: 'resource-exhausted' });
    expect(w.objectStorage.objects.size).toBe(storedBefore);

    await http.put('/v1/admin/verifications/enforcement')
      .set('Authorization', token('admin')).send({ enforced: true }).expect(200);
    const listing = { title: 'A room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any' };
    await http.post('/v1/listings').set('Authorization', landlord.authorization).send(listing).expect(403);

    await http.post(`/v1/admin/verifications/${landlord.uid}/decision`)
      .set('Authorization', token('admin')).send({ status: 'approved' }).expect(201);
    await http.post('/v1/listings').set('Authorization', landlord.authorization).send(listing).expect(201);
  });
});

describe('bookings, reviews and favourites over HTTP', () => {
  it('a student asks to visit, the landlord accepts, and favourites work', async () => {
    const http = request(app.getHttpServer());
    const L = (await provision(http, 'newlandlord@example.test', 'landlord')).authorization;
    const S = (await provision(http, 'newstudent@example.test', 'student')).authorization;
    const place = (await http.post('/v1/listings').set('Authorization', L).send({ title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any' }).expect(201)).body.id;
    const ask = { propertyId: place, kind: 'visit', date: '2026-12-25', timeSlot: '10:00 AM' };
    await http.post('/v1/bookings').send(ask).expect(401);
    await http.post('/v1/bookings').set('Authorization', L).send(ask).expect(403);
    await http.post('/v1/bookings').set('Authorization', S).send({ ...ask, date: '2020-01-01' }).expect(400);
    const made = await http.post('/v1/bookings').set('Authorization', S).send(ask).expect(201);
    await http.post('/v1/bookings').set('Authorization', S).send(ask).expect(409);
    await http.patch(`/v1/bookings/${made.body.id}`).set('Authorization', S).send({ status: 'Accepted' }).expect(403);
    await http.patch(`/v1/bookings/${made.body.id}`).set('Authorization', L).send({ status: 'Accepted' }).expect(200);
    expect((await http.get('/v1/bookings').set('Authorization', L).expect(200)).body[0]).toMatchObject({ status: 'Accepted', studentName: 'Some Person' });
    await http.put(`/v1/favourites/${place}`).set('Authorization', S).expect(200);
    expect((await http.get('/v1/favourites').set('Authorization', S).expect(200)).body.length).toBe(1);
    await http.delete(`/v1/favourites/${place}`).set('Authorization', S).expect(200);
    await http.post(`/v1/listings/${place}/reviews`).set('Authorization', S).send({ rating: 5, comment: 'x', categories: {} }).expect(400);
    expect((await http.get(`/v1/listings/${place}/reviews`).set('Authorization', S).expect(200)).body).toEqual([]);
  });
});

describe('chat, blocking and support over HTTP', () => {
  it('writes, reads, blocks and asks support', async () => {
    const http = request(app.getHttpServer());
    const L = (await provision(http, 'chatlandlord@example.test', 'landlord')).authorization;
    const S = (await provision(http, 'chatstudent@example.test', 'student')).authorization;
    const boss = await provision(http, 'supportadmin@example.test', 'student');
    w.db.admins.add(boss.uid);
    const place = (await http.post('/v1/listings').set('Authorization', L).send({ title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any' }).expect(201)).body.id;
    await http.post('/v1/messages').send({ propertyId: place, text: 'hi' }).expect(401);
    const sent = await http.post('/v1/messages').set('Authorization', S).send({ propertyId: place, text: 'Is it free?' }).expect(201);
    const threads = (await http.get('/v1/threads').set('Authorization', L).expect(200)).body;
    expect(threads[0]).toMatchObject({ unread: 1, lastMessage: 'Is it free?' });
    const msgs = (await http.get(`/v1/threads/${sent.body.threadId}/messages`).set('Authorization', L).expect(200)).body;
    expect(msgs.length).toBe(1);
    await http.get(`/v1/threads/${sent.body.threadId}/messages`).set('Authorization', (await provision(http, 'nosy@example.test', 'student')).authorization).expect(404);
    const studentId = threads[0].withId;
    await http.put(`/v1/blocks/${studentId}`).set('Authorization', L).expect(200);
    await http.post('/v1/messages').set('Authorization', S).send({ propertyId: place, text: 'again' }).expect(403);
    await http.delete(`/v1/blocks/${studentId}`).set('Authorization', L).expect(200);
    const t = await http.post('/v1/support/tickets').set('Authorization', S).send({ subject: 'Help', category: 'other', text: 'Please help' }).expect(201);
    expect((await http.get(`/v1/support/tickets/${t.body.id}`).set('Authorization', S).expect(200)).body.messages.length).toBe(1);
    await http.get('/v1/admin/support/tickets').set('Authorization', S).expect(403);
    await http.get('/v1/admin/support/tickets').set('Authorization', boss.authorization).expect(200);
    await http.post(`/v1/support/tickets/${t.body.id}/messages`).set('Authorization', L).send({ text: 'Not your ticket' }).expect(404);
    await http.patch(`/v1/support/tickets/${t.body.id}`).set('Authorization', S).send({ status: 'answered' }).expect(403);
    await http.post(`/v1/support/tickets/${t.body.id}/messages`).set('Authorization', boss.authorization).send({ text: 'We can help.' }).expect(201);
    expect((await http.get('/v1/admin/support/tickets').set('Authorization', boss.authorization).expect(200)).body[0])
      .toMatchObject({ id: t.body.id, status: 'answered', unread: true, fromSupport: true });
    await http.patch(`/v1/support/tickets/${t.body.id}`).set('Authorization', boss.authorization).send({ status: 'closed' }).expect(200);
    expect((await http.get('/v1/admin/support/tickets').set('Authorization', boss.authorization).expect(200)).body[0])
      .toMatchObject({ id: t.body.id, status: 'closed' });
    await http.get(`/v1/support/tickets/${t.body.id}`).set('Authorization', L).expect(404);
  });
});

describe('admin over HTTP', () => {
  it('reports, people and numbers are for administrators only', async () => {
    const http = request(app.getHttpServer());
    const owner = await provision(http, 'adminlandlord@example.test', 'landlord');
    const boss = await provision(http, 'boss@example.test', 'student');
    const kid = await provision(http, 'kid@example.test', 'student');
    w.db.admins.add(boss.uid);
    const [O, B, K] = [owner.authorization, boss.authorization, kid.authorization];
    const place = (await http.post('/v1/listings').set('Authorization', O).send({ title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any' }).expect(201)).body.id;
    await http.post(`/v1/listings/${place}/report`).set('Authorization', K).send({ reason: 'Fake' }).expect(201);
    await http.post(`/v1/listings/${place}/report`).set('Authorization', K).send({ reason: 'Fake' }).expect(409);
    await http.get('/v1/admin/stats').set('Authorization', K).expect(403);
    await http.get('/v1/admin/stats').expect(401);
    const stats = (await http.get('/v1/admin/stats').set('Authorization', B).expect(200)).body;
    expect(stats.openReports).toBe(1);
    expect(stats.listings.total).toBeGreaterThanOrEqual(1);
    expect((await http.get('/v1/admin/reports?status=open').set('Authorization', B).expect(200)).body.length).toBe(1);
    expect((await http.get('/v1/admin/users?q=kid').set('Authorization', B).expect(200)).body[0].email).toBe('kid@example.test');
    const detailUrl = `/v1/admin/users/${kid.uid}`;
    await http.get(detailUrl).set('Authorization', K).expect(403);
    const detail = await http.get(detailUrl).set('Authorization', B).expect(200);
    expect(detail.body).toMatchObject({ id: kid.uid, suspended: false });
    expect(detail.body.passwordHash).toBeUndefined();
    await http.post(`/v1/admin/users/${kid.uid}/suspended`).set('Authorization', B).send({ suspended: true }).expect(400);
    await http.post(`/v1/admin/users/${kid.uid}/suspended`).set('Authorization', B).send({ suspended: true, reason: 'Repeated spam' }).expect(201);
    expect((await http.get(detailUrl).set('Authorization', B).expect(200)).body).toMatchObject({
      suspended: true, suspensionReason: 'Repeated spam', suspensionAdminId: boss.uid,
    });
    await http.post('/v1/messages').set('Authorization', K).send({ propertyId: place, text: 'hi' }).expect(403);
    await http.post(`/v1/admin/users/${kid.uid}/suspended`).set('Authorization', B).send({ suspended: false }).expect(201);
    expect((await http.get(detailUrl).set('Authorization', B).expect(200)).body).toMatchObject({ suspended: false });
  });

  it('closes every report kind and deletes reported bookings through admin routes', async () => {
    const http = request(app.getHttpServer());
    const owner = await provision(http, 'reports-owner@example.test', 'landlord');
    const boss = await provision(http, 'reports-admin@example.test', 'student');
    const student = await provision(http, 'reports-student@example.test', 'student');
    w.db.admins.add(boss.uid);
    const place = (await http.post('/v1/listings').set('Authorization', owner.authorization).send({
      title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki',
      university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any',
    }).expect(201)).body.id;
    const booking = (await http.post('/v1/bookings').set('Authorization', student.authorization).send({
      propertyId: place, kind: 'visit', date: '2026-12-25', timeSlot: '10:00 AM',
    }).expect(201)).body.id;

    await http.delete(`/v1/admin/bookings/${booking}`).set('Authorization', student.authorization).expect(403);
    await http.get(`/v1/bookings/${booking}`).set('Authorization', boss.authorization).expect(200);
    await http.delete(`/v1/admin/bookings/${booking}`).set('Authorization', boss.authorization).expect(200);
    await http.get(`/v1/bookings/${booking}`).set('Authorization', boss.authorization).expect(404);

    const reportKinds = [
      { kind: 'message', route: 'message-reports', status: 'resolved' },
      { kind: 'review', route: 'review-reports', status: 'resolved' },
      { kind: 'booking', route: 'booking-reports', status: 'dismissed' },
    ];
    for (const [index, report] of reportKinds.entries()) {
      const id = `${report.kind}-${index}__${student.uid}`;
      w.db.messageReports.set(id, {
        kind: report.kind, status: 'open', createdAt: index,
        reporterId: student.uid, reason: 'Test report',
      });
      const path = `/v1/admin/${report.route}/${id}`;
      const listed = await http.get(`/v1/admin/${report.route}`).set('Authorization', boss.authorization).expect(200);
      expect(listed.body).toEqual([expect.objectContaining({ id, status: 'open' })]);
      await http.patch(path).set('Authorization', student.authorization).send({ status: report.status }).expect(403);
      await http.patch(path).set('Authorization', boss.authorization).send({ status: report.status }).expect(200);
      expect(w.db.messageReports.get(id)?.status).toBe(report.status);
    }
  });

  it('moderates listings and rejects inspection marks for stale listing details', async () => {
    const http = request(app.getHttpServer());
    const owner = await provision(http, 'inspect-owner@example.test', 'landlord');
    const boss = await provision(http, 'inspect-admin@example.test', 'student');
    const student = await provision(http, 'inspect-student@example.test', 'student');
    w.db.admins.add(boss.uid);
    const listing = await http.post('/v1/listings').set('Authorization', owner.authorization)
      .send({ title: 'Sunny room', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza', monthlyRent: 3000, type: 'Private Room', gender: 'Any' })
      .expect(201);
    const details = {
      title: 'Sunny room',
      address: '12 Tahrir St',
      university: 'Cairo University, Giza',
      lat: null,
      lng: null,
    };
    const today = new Date(w.clock.now).toISOString().slice(0, 10);
    const inspectionUrl = `/v1/admin/listings/${listing.body.id}/inspection`;
    await http.post(inspectionUrl).set('Authorization', student.authorization).send({
      expected: details, inspection: { date: today, note: 'Checked' },
    }).expect(403);
    await http.post(inspectionUrl).set('Authorization', boss.authorization).send({
      expected: details, inspection: { date: '2026-02-30', note: '' },
    }).expect(400);
    await http.post(inspectionUrl).set('Authorization', boss.authorization).send({
      expected: details, inspection: { date: today, note: 'Checked' },
    }).expect(201);
    await http.patch(`/v1/listings/${listing.body.id}`).set('Authorization', owner.authorization).send({ address: '13 Tahrir St' }).expect(200);
    await http.post(inspectionUrl).set('Authorization', boss.authorization).send({
      expected: details, inspection: null,
    }).expect(409);
    const changed = { ...details, address: '13 Tahrir St' };
    await http.post(inspectionUrl).set('Authorization', boss.authorization).send({
      expected: changed, inspection: null,
    }).expect(201);
  });
});
