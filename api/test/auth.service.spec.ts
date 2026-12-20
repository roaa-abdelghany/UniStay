import { verifyToken } from '../src/auth/jwt';
import { HttpsError } from '../src/common/errors';
import { hashPassword, verifyPassword } from '../src/identity/password';
import { NOW, makeWorld } from './harness';

type World = Awaited<ReturnType<typeof makeWorld>>;
let w: World;
beforeEach(async () => { w = await makeWorld({ withGateway: false }); });

const code = (p: Promise<unknown>) => p.then(() => 'ok', (e: HttpsError) => e.code);
const good = { email: 'Sara@Example.test ', password: 'a-long-enough-pass', name: 'Sara Ali', role: 'student' };

describe('passwords', () => {
  it('are hashed with a random salt, checked in constant form, and wrong ones fail', async () => {
    const a = await hashPassword('correct horse battery');
    const b = await hashPassword('correct horse battery');
    expect(a).not.toBe(b);
    expect(a.startsWith('scrypt$16384$8$1$')).toBe(true);
    expect(a).not.toContain('correct');
    expect(await verifyPassword('correct horse battery', a)).toBe(true);
    expect(await verifyPassword('correct horse batterz', a)).toBe(false);
    expect(await verifyPassword('x', undefined)).toBe(false);
    expect(await verifyPassword('x', 'plain-text')).toBe(false);
    expect(await verifyPassword('x', 'scrypt$a$b$c$d$e')).toBe(false);
  });
});

describe('registering', () => {
  it('makes an account, stores only a hash, and signs in at once', async () => {
    const s = await w.auth.register(good);
    expect(s.user).toMatchObject({ role: 'student', name: 'Sara Ali', email: 'sara@example.test' });
    expect(verifyToken(s.accessToken, 'x'.repeat(40), NOW)?.sub).toBe(s.user.id);
    const stored = (await w.identity.user(s.user.id))!;
    expect(stored.passwordHash).toMatch(/^scrypt\$/);
    expect(JSON.stringify(stored)).not.toContain(good.password);
  });

  it('refuses bad emails, short or silly passwords, bad names, an admin role, and a second account on the same email', async () => {
    for (const bad of [
      { ...good, email: 'nope' }, { ...good, email: 'a@b' }, { ...good, password: 'short' },
      { ...good, password: 'aaaaaaaaaaaa' }, { ...good, password: 'sara@example.test'.padEnd(12, 'x').slice(0, 9) },
      { ...good, name: 'S' }, { ...good, role: 'admin' }, { ...good, role: undefined }, null,
    ]) expect(await code(w.auth.register(bad))).toBe('invalid-argument');
    await w.auth.register(good);
    expect(await code(w.auth.register({ ...good, email: 'SARA@example.test' }))).toBe('already-exists');
  });
});

describe('signing in', () => {
  beforeEach(async () => { await w.auth.register(good); });

  it('works with the right password, in any letter case of the email', async () => {
    expect((await w.auth.login({ email: 'SARA@example.test', password: good.password })).user.name).toBe('Sara Ali');
  });

  it('says the same thing for a wrong password and an unknown email', async () => {
    const a = await w.auth.login({ email: 'sara@example.test', password: 'wrong-wrong-wrong' }).catch((e) => e);
    const b = await w.auth.login({ email: 'who@example.test', password: 'wrong-wrong-wrong' }).catch((e) => e);
    expect([a.code, a.message]).toEqual([b.code, b.message]);
    expect(a.code).toBe('unauthenticated');
  });

  it('slows guessing: five wrong tries on an email block even the right password for a while', async () => {
    for (let i = 0; i < 5; i++) await w.auth.login({ email: 'sara@example.test', password: 'wrong-wrong-wrong' }).catch(() => undefined);
    expect(await code(w.auth.login({ email: 'sara@example.test', password: good.password }))).toBe('resource-exhausted');
    w.clock.now += 16 * 60 * 1000;
    expect(await code(w.auth.login({ email: 'sara@example.test', password: good.password }))).toBe('ok');
  });

  it('a suspended account cannot sign in or refresh', async () => {
    const s = await w.auth.login({ email: 'sara@example.test', password: good.password });
    w.db.users.get(s.user.id)!.suspended = true;
    expect(await code(w.auth.login({ email: 'sara@example.test', password: good.password }))).toBe('permission-denied');
    expect(await code(w.auth.refresh(s.refreshToken))).toBe('unauthenticated');
  });
});

describe('staying signed in', () => {
  it('a refresh token is used once: it gives a new pair and the old one stops working', async () => {
    const s = await w.auth.register(good);
    const next = await w.auth.refresh(s.refreshToken);
    expect(next.refreshToken).not.toBe(s.refreshToken);
    expect(next.user.id).toBe(s.user.id);
    expect(await code(w.auth.refresh(next.refreshToken))).toBe('ok');
  });

  it('using a spent token again ends the whole sign-in, even the newest token', async () => {
    const s = await w.auth.register(good);
    const next = await w.auth.refresh(s.refreshToken);
    expect(await code(w.auth.refresh(s.refreshToken))).toBe('unauthenticated');
    expect(await code(w.auth.refresh(next.refreshToken))).toBe('unauthenticated');
  });

  it('two refreshes at the same moment give one new pair, not two', async () => {
    const s = await w.auth.register(good);
    const results = await Promise.all([w.auth.refresh(s.refreshToken).catch((e) => e), w.auth.refresh(s.refreshToken).catch((e) => e)]);
    expect(results.filter((r) => r instanceof HttpsError).length).toBeGreaterThanOrEqual(1);
  });

  it('expires after 30 days, and junk is refused', async () => {
    const s = await w.auth.register(good);
    expect(await code(w.auth.refresh('junk'))).toBe('unauthenticated');
    expect(await code(w.auth.refresh(undefined))).toBe('unauthenticated');
    w.clock.now += 31 * 86400000;
    expect(await code(w.auth.refresh(s.refreshToken))).toBe('unauthenticated');
  });

  it('logging out ends the sign-in; "me" needs a sign-in and says whether the account is an administrator', async () => {
    const s = await w.auth.register(good);
    await w.auth.logout(s.refreshToken);
    expect(await code(w.auth.refresh(s.refreshToken))).toBe('unauthenticated');
    await w.auth.logout('never-issued-token-value-xx');
    expect(await code(w.auth.me(undefined))).toBe('unauthenticated');
    expect(await w.auth.me(s.user.id)).toMatchObject({ role: 'student', admin: false });
    w.db.admins.add(s.user.id);
    expect((await w.auth.me(s.user.id)).admin).toBe(true);
  });
});
