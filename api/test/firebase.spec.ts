import * as crypto from 'node:crypto';
import request from 'supertest';
import { Test } from '@nestjs/testing';
import { buildModule } from '../src/app.module';
import { FirebaseVerifier } from '../src/auth/firebase';
import { signToken } from '../src/auth/jwt';
import { NOW, makeWorld } from './harness';

const PROJECT = 'demo-unistay';
const pair = () => crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const pem = (k: crypto.KeyObject) => k.export({ type: 'spki', format: 'pem' }).toString();
const b64 = (o: unknown) => Buffer.from(JSON.stringify(o)).toString('base64url');

function token(priv: crypto.KeyObject, over: Record<string, unknown> = {}, header: Record<string, unknown> = {}, nowMs = NOW) {
  const h = b64({ alg: 'RS256', kid: 'k1', typ: 'JWT', ...header });
  const iat = Math.floor(nowMs / 1000);
  const p = b64({ aud: PROJECT, iss: `https://securetoken.google.com/${PROJECT}`, sub: 'student', iat, exp: iat + 3600, auth_time: iat, ...over });
  const sig = crypto.sign('RSA-SHA256', Buffer.from(`${h}.${p}`), priv).toString('base64url');
  return `${h}.${p}.${sig}`;
}

describe('Firebase sign-in tokens', () => {
  const good = pair();
  const other = pair();
  let fetches: number;
  let clock: { now: number };
  const verifier = (keys: Record<string, string> = { k1: pem(good.publicKey) }, maxAgeMs = 3600_000) => {
    fetches = 0;
    clock = { now: NOW };
    return new FirebaseVerifier(PROJECT, () => clock.now, async () => { fetches++; return { keys, maxAgeMs }; });
  };

  it('accepts a good token and gives the user id', async () => {
    expect((await verifier().verify(token(good.privateKey)))?.uid).toBe('student');
  });

  it.each([
    ['signed by another key', () => token(other.privateKey)],
    ['unknown key id', () => token(good.privateKey, {}, { kid: 'zzz' })],
    ['wrong algorithm', () => token(good.privateKey, {}, { alg: 'HS256' })],
    ['no algorithm', () => token(good.privateKey, {}, { alg: 'none' })],
    ['wrong project (aud)', () => token(good.privateKey, { aud: 'other-project' })],
    ['wrong issuer', () => token(good.privateKey, { iss: 'https://securetoken.google.com/other' })],
    ['expired', () => token(good.privateKey, { exp: Math.floor(NOW / 1000) - 1 })],
    ['from the future', () => token(good.privateKey, { iat: Math.floor(NOW / 1000) + 3600, exp: Math.floor(NOW / 1000) + 7200 })],
    ['no subject', () => token(good.privateKey, { sub: '' })],
    ['subject too long', () => token(good.privateKey, { sub: 'x'.repeat(129) })],
    ['junk', () => 'a.b.c'],
    ['empty', () => ''],
  ])('refuses a token that is %s', async (_n, make) => {
    expect(await verifier().verify(make())).toBeNull();
  });

  it('a tampered body fails the signature', async () => {
    const [h, , s] = token(good.privateKey).split('.');
    const forged = b64({ aud: PROJECT, iss: `https://securetoken.google.com/${PROJECT}`, sub: 'admin', iat: Math.floor(NOW / 1000), exp: Math.floor(NOW / 1000) + 3600 });
    expect(await verifier().verify(`${h}.${forged}.${s}`)).toBeNull();
  });

  it('keeps Google\'s keys until they expire, and refetches once a minute at most for an unknown key', async () => {
    const v = verifier();
    await v.verify(token(good.privateKey));
    await v.verify(token(good.privateKey));
    expect(fetches).toBe(1);
    await v.verify(token(good.privateKey, {}, { kid: 'new' }));
    expect(fetches).toBe(1); // within a minute of the last fetch: no new request
    clock.now += 61_000;
    await v.verify(token(good.privateKey, {}, { kid: 'new' }, clock.now));
    expect(fetches).toBe(2);
    clock.now += 2 * 3600_000;
    await v.verify(token(good.privateKey, {}, {}, clock.now));
    expect(fetches).toBe(3);
  });

  it('never throws when Google cannot be reached', async () => {
    const v = new FirebaseVerifier(PROJECT, () => NOW, async () => { throw new Error('offline'); });
    expect(await v.verify(token(good.privateKey))).toBeNull();
  });

  it('needs a project id', () => {
    expect(() => new FirebaseVerifier('')).toThrow();
  });
});

describe('the API with Firebase tokens', () => {
  it('Firebase tokens open "me"; API-issued tokens are no longer accepted', async () => {
    const w = await makeWorld({ withGateway: false });
    const k = pair();
    const mod = await Test.createTestingModule({
      imports: [buildModule({
        identity: w.identity, listings: w.listingStore, market: w.marketStore, chat: w.chatStore, store: w.store, db: w.db,
        now: () => NOW,
        firebase: new FirebaseVerifier(PROJECT, () => NOW, async () => ({ keys: { k1: pem(k.publicKey) }, maxAgeMs: 3600_000 })),
      })],
    }).compile();
    const app = mod.createNestApplication();
    await app.init();
    try {
      const http = request(app.getHttpServer());
      const me = await http.get('/v1/me').set('Authorization', `Bearer ${token(k.privateKey, { sub: 'owner' })}`).expect(200);
      expect(me.body).toMatchObject({ id: 'owner', role: 'landlord' });
      await http.get('/v1/me').set('Authorization', `Bearer ${signToken({ sub: 'student' }, 'x'.repeat(40), 3600, NOW)}`).expect(401);
      await http.get('/v1/me').set('Authorization', `Bearer ${token(pair().privateKey, { sub: 'owner' })}`).expect(401);
      await http.get('/v1/me').expect(401);
      const newcomerToken = token(k.privateKey, { sub: 'newcomer', email: 'new@example.test' });
      await http.get('/v1/me').set('Authorization', `Bearer ${newcomerToken}`).expect(401);
      await http.put('/v1/me').set('Authorization', `Bearer ${newcomerToken}`)
        .send({ name: 'New Person', role: 'student' }).expect(200, { id: 'newcomer', role: 'student', name: 'New Person' });
      const created = await http.get('/v1/me').set('Authorization', `Bearer ${newcomerToken}`).expect(200);
      expect(created.body).toMatchObject({ id: 'newcomer', role: 'student', admin: false });
    } finally {
      await app.close();
    }
  });
});
