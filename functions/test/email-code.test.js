'use strict';
const { describe, it } = require('node:test');
const assert = require('node:assert/strict');
const {
  TTL_MS, MAX_TRIES, CLAIM_MS, DAILY_CAP, isDemoProject, isTestMode, newCode, hashCode, matches, waitFor,
  recentHours, dailyCap, addressKey, sendCode, confirmCode, removeEmailCode, sweepEmailCodes,
} = require('../lib/email-code');

const SECOND = 1000;
const MINUTE = 60 * SECOND;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;
const NOON = Date.UTC(2026, 11, 1, 10);

/** Firestore as far as lib/email-code.js uses it. Transactions run one at a time. */
function fakeDb() {
  const docs = new Map(); // path -> { data, version }
  let version = 0;
  let queue = Promise.resolve();
  const copy = (v) => (v === undefined ? undefined : structuredClone(v));
  const snapshot = (path) => {
    const doc = docs.get(path);
    return {
      exists: Boolean(doc),
      updateTime: doc?.version,
      ref: ref(path),
      data: () => copy(doc?.data),
      get: (field) => copy(doc?.data[field]),
    };
  };
  const set = (path, data) => docs.set(path, { data: copy(data), version: ++version });
  function ref(path) {
    return {
      path,
      get: async () => snapshot(path),
      delete: async (precondition) => {
        if (precondition && docs.get(path)?.version !== precondition.lastUpdateTime) {
          throw Object.assign(new Error('FAILED_PRECONDITION'), { code: 9 });
        }
        docs.delete(path);
      },
    };
  }
  return {
    transactions: 0,
    doc: ref,
    runTransaction(body) {
      this.transactions += 1;
      const run = queue.then(async () => {
        const writes = [];
        const result = await body({
          get: async (r) => {
            assert.equal(writes.length, 0, 'a transaction reads before it writes');
            return snapshot(r.path);
          },
          set: (r, data) => writes.push(() => set(r.path, data)),
          delete: (r) => writes.push(() => docs.delete(r.path)),
        });
        writes.forEach((apply) => apply());
        return result;
      });
      queue = run.catch(() => {});
      return run;
    },
    collection: (name) => ({
      where: (field, op, value) => ({
        limit: (n) => ({
          get: async () => ({
            docs: [...docs.keys()]
              .filter((p) => p.startsWith(`${name}/`) && docs.get(p).data[field] <= value)
              .slice(0, n)
              .map(snapshot),
          }),
        }),
      }),
    }),
    put: set,
    read: (path) => copy(docs.get(path)?.data),
    paths: () => [...docs.keys()].sort(),
  };
}

/** Auth as far as it is used: accounts by uid. */
function fakeAuth(accounts = { u1: { email: 'sam@uni.example.test' } }) {
  const users = new Map(Object.entries(accounts));
  const auth = {
    updates: [],
    failUpdate: false,
    users,
    getUser: async (uid) => {
      const u = users.get(uid);
      if (!u) throw Object.assign(new Error('missing'), { code: 'auth/user-not-found' });
      return { uid, emailVerified: false, disabled: false, ...u };
    },
    updateUser: async (uid, changes) => {
      if (auth.failUpdate) throw Object.assign(new Error('down'), { code: 'auth/internal-error' });
      auth.updates.push({ uid, ...changes });
      users.set(uid, { ...users.get(uid), ...changes });
    },
  };
  return auth;
}

const DEMO = { FUNCTIONS_EMULATOR: 'true', GCLOUD_PROJECT: 'demo-unistay' };
const LIVE = { GCLOUD_PROJECT: 'unistay-live' };

/** A world with a clock the test moves and a mailer that records. */
function world({ env = LIVE, accounts, configured = true } = {}) {
  const w = {
    now: NOON,
    db: fakeDb(),
    auth: fakeAuth(accounts),
    mails: [],
    logs: [],
    mailerLoads: 0,
    failMail: null,
  };
  const log = (...args) => w.logs.push(JSON.stringify(args));
  w.deps = {
    db: w.db,
    auth: w.auth,
    env,
    logger: { info: log, warn: log, error: log },
    clock: () => w.now,
    loadMailer: () => {
      w.mailerLoads += 1;
      if (!configured) return null;
      return {
        sendCode: async (m) => {
          if (w.failMail) throw w.failMail;
          w.mails.push(m);
        },
      };
    },
  };
  w.send = (uid = 'u1', data = { fresh: true }) => sendCode(w.deps, { uid, data });
  w.confirm = (code, uid = 'u1') => confirmCode(w.deps, { uid, data: { code } });
  /** The code of the last email. */
  w.code = () => w.mails.at(-1).code;
  return w;
}

const wrong = (code) => String((Number(code) + 1) % 1000000).padStart(6, '0');
const rejects = (promise, code) => assert.rejects(promise, (e) => e.code === code, code);

describe('the test mode', () => {
  it('is the Functions emulator with a demo project, and nothing else', () => {
    assert.equal(isTestMode(DEMO), true);
    assert.equal(isTestMode({ ...DEMO, FIREBASE_CONFIG: '{"projectId":"demo-unistay"}' }), true);
    assert.equal(isTestMode({ FUNCTIONS_EMULATOR: 'true', FIREBASE_CONFIG: '{"projectId":"demo-x"}' }), true);
    for (const env of [
      {},
      { GCLOUD_PROJECT: 'demo-unistay' },
      { FUNCTIONS_EMULATOR: 'false', GCLOUD_PROJECT: 'demo-unistay' },
      { FUNCTIONS_EMULATOR: 'TRUE', GCLOUD_PROJECT: 'demo-unistay' },
      { FUNCTIONS_EMULATOR: '1', GCLOUD_PROJECT: 'demo-unistay' },
      { FUNCTIONS_EMULATOR: true, GCLOUD_PROJECT: 'demo-unistay' },
      { FUNCTIONS_EMULATOR: 'true' },
      { FUNCTIONS_EMULATOR: 'true', GCLOUD_PROJECT: 'unistay-live' },
      { FUNCTIONS_EMULATOR: 'true', GCLOUD_PROJECT: 'unistay-demo-' },
      { FUNCTIONS_EMULATOR: 'true', GCLOUD_PROJECT: 'demo' },
      { FUNCTIONS_EMULATOR: 'true', GCLOUD_PROJECT: 'DEMO-unistay' },
      // Any name of a real project spoils it.
      { ...DEMO, FIREBASE_CONFIG: '{"projectId":"unistay-live"}' },
      { ...DEMO, GCP_PROJECT: 'unistay-live' },
      { ...DEMO, FIREBASE_CONFIG: 'not json' },
    ]) {
      assert.equal(isTestMode(env), false, JSON.stringify(env));
    }
    assert.equal(isDemoProject({}), false);
    assert.equal(isDemoProject({ GCLOUD_PROJECT: 'demo-unistay' }), true);
  });

  it('answers with the code and sends nothing, without loading a mailer', async () => {
    const w = world({ env: DEMO });
    const sent = await w.send();
    assert.equal(sent.status, 'sent');
    assert.match(sent.testCode, /^\d{6}$/);
    assert.equal(w.mailerLoads, 0);
    assert.deepEqual(await w.confirm(sent.testCode), { status: 'verified' });
  });

  it('never puts the code in an answer anywhere else, whatever the request asks', async () => {
    for (const env of [
      LIVE,
      { GCLOUD_PROJECT: 'demo-unistay' },
      { FUNCTIONS_EMULATOR: 'true', GCLOUD_PROJECT: 'unistay-live' },
    ]) {
      const w = world({ env });
      const sent = await w.send('u1', { fresh: true, testCode: true, test: true, env: DEMO });
      assert.deepEqual(Object.keys(sent).sort(), ['expiresIn', 'retryAfter', 'status']);
      assert.ok(!JSON.stringify(sent).includes(w.code()));
      assert.equal(w.mails.length, 1);
      // With no sender set up, nothing is made at all.
      const bare = world({ env, configured: false });
      assert.deepEqual(await bare.send(), { status: 'unavailable' });
      assert.deepEqual(bare.db.paths(), []);
    }
  });
});

describe('the code', () => {
  it('is six digits, over the whole range', () => {
    const codes = Array.from({ length: 4000 }, newCode);
    assert.ok(codes.every((c) => /^\d{6}$/.test(c)));
    assert.ok(codes.some((c) => c.startsWith('0')));
    assert.ok(codes.some((c) => c.startsWith('9')));
    assert.ok(new Set(codes).size > 3900);
  });

  it('is stored only as a salted hash, with its address and its end', async () => {
    const w = world();
    await w.send();
    const record = w.db.read('emailCodes/u1');
    assert.deepEqual(Object.keys(record).sort(), ['createdAt', 'email', 'expiresAt', 'hash', 'purgeAt', 'salt', 'tries']);
    assert.equal(record.email, 'sam@uni.example.test');
    assert.equal(record.expiresAt - record.createdAt, TTL_MS);
    assert.equal(TTL_MS, 10 * MINUTE);
    assert.equal(record.hash, hashCode(w.code(), record.salt));
    // Nothing stored holds the code.
    for (const path of w.db.paths()) assert.ok(!JSON.stringify(w.db.read(path)).includes(`"${w.code()}"`));
    // Another account, or another time, hashes the same code differently.
    w.now += MINUTE;
    await w.send();
    assert.notEqual(w.db.read('emailCodes/u1').salt, record.salt);
  });

  it('matches only itself', () => {
    const record = { salt: 'ab12', hash: hashCode('123456', 'ab12') };
    assert.equal(matches(record, '123456'), true);
    assert.equal(matches(record, '123457'), false);
    assert.equal(matches({ salt: 'ab12' }, '123456'), false);
    assert.equal(matches({ ...record, hash: 'ab' }, '123456'), false);
  });
});

describe('sending', () => {
  it('needs a signed-in account that exists, has an address and is not disabled', async () => {
    const w = world({ accounts: { off: { email: 'a@b.test', disabled: true }, phone: {} } });
    await rejects(sendCode(w.deps, { uid: undefined, data: {} }), 'unauthenticated');
    await rejects(w.send('gone'), 'unauthenticated');
    await rejects(w.send('off'), 'permission-denied');
    await rejects(w.send('phone'), 'failed-precondition');
    assert.deepEqual(w.db.paths(), []);
    assert.equal(w.mails.length, 0);
  });

  it('goes to the address of the account, never to one the request names', async () => {
    const w = world();
    await w.send('u1', {
      fresh: true, email: 'victim@x.test', to: 'victim@x.test', uid: 'u2', language: 'ar',
    });
    assert.deepEqual(w.mails, [{ to: 'sam@uni.example.test', code: w.code(), language: 'ar' }]);
    w.now += MINUTE;
    await w.send('u1', { fresh: true, language: '<script>' });
    assert.equal(w.mails[1].language, 'en');
  });

  it('says an account verified already is, and drops what is left of a code', async () => {
    const w = world();
    await w.send();
    w.auth.users.get('u1').emailVerified = true;
    assert.deepEqual(await w.send(), { status: 'verified' });
    assert.equal(w.db.read('emailCodes/u1'), undefined);
    assert.equal(w.mails.length, 1);
  });

  it('replaces the earlier code', async () => {
    const w = world();
    await w.send();
    const first = w.code();
    w.now += MINUTE;
    await w.send();
    if (first !== w.code()) assert.equal((await w.confirm(first)).status, 'wrong');
    assert.equal((await w.confirm(w.code())).status, 'verified');
  });

  it('without fresh, leaves a good code alone and sends nothing', async () => {
    const w = world();
    assert.equal((await w.send('u1', {})).status, 'sent');
    w.now += 20 * SECOND;
    assert.deepEqual(await w.send('u1', {}), {
      status: 'sent', existing: true, retryAfter: 40, expiresIn: 580,
    });
    w.now += 5 * MINUTE;
    assert.equal((await w.send('u1', {})).retryAfter, 0);
    assert.equal(w.mails.length, 1);
    // Once it has ended, or is dead, a new one goes.
    w.now += 5 * MINUTE;
    assert.equal((await w.send('u1', {})).existing, undefined);
    assert.equal(w.mails.length, 2);
    for (let i = 0; i < MAX_TRIES; i += 1) await w.confirm(wrong(w.code()));
    w.now += MINUTE;
    await w.send('u1', {});
    assert.equal(w.mails.length, 3);
  });

  it('sends at most one a minute', async () => {
    const w = world();
    assert.equal((await w.send()).retryAfter, 60);
    w.now += 59 * SECOND;
    assert.deepEqual(await w.send(), { status: 'wait', retryAfter: 1, hasCode: true });
    assert.equal(w.mails.length, 1);
    w.now += SECOND;
    assert.equal((await w.send()).status, 'sent');
    assert.equal(w.mails.length, 2);
  });

  it('a refused call changes nothing: it neither counts nor replaces', async () => {
    const w = world();
    await w.send();
    const before = w.db.paths().map((p) => [p, w.db.read(p)]);
    for (let i = 0; i < 20; i += 1) await w.send();
    assert.deepEqual(w.db.paths().map((p) => [p, w.db.read(p)]), before);
  });

  it('sends at most five in any hour', async () => {
    const w = world();
    for (let i = 0; i < 4; i += 1) {
      assert.equal((await w.send()).status, 'sent');
      w.now += MINUTE;
    }
    // The fifth says how long the next one must wait.
    assert.deepEqual(await w.send(), { status: 'sent', retryAfter: 56 * 60, expiresIn: 600 });
    w.now += 5 * MINUTE;
    assert.deepEqual(await w.send(), { status: 'wait', retryAfter: 51 * 60, hasCode: true });
    w.now += 6 * MINUTE;
    assert.deepEqual(await w.send(), { status: 'wait', retryAfter: 45 * 60, hasCode: false });
    w.now = NOON + HOUR - SECOND;
    assert.equal((await w.send()).status, 'wait');
    w.now = NOON + HOUR;
    assert.equal((await w.send()).status, 'sent');
    assert.equal(w.mails.length, 6);
  });

  it('sends at most ten in any day', async () => {
    const w = world();
    for (let i = 0; i < 10; i += 1) {
      w.now = NOON + i * 15 * MINUTE;
      assert.equal((await w.send()).status, 'sent', `send ${i + 1}`);
    }
    w.now = NOON + 5 * HOUR;
    assert.deepEqual(await w.send(), { status: 'wait', retryAfter: 19 * 3600, hasCode: false });
    w.now = NOON + DAY;
    assert.equal((await w.send()).status, 'sent');
    assert.equal(w.mails.length, 11);
  });

  it('counts calls made at once one by one: one email', async () => {
    const w = world();
    const answers = await Promise.all(Array.from({ length: 20 }, () => w.send()));
    assert.equal(answers.filter((a) => a.status === 'sent').length, 1);
    assert.equal(answers.filter((a) => a.status === 'wait').length, 19);
    assert.equal(w.mails.length, 1);
  });

  it('keeps the limit with the address when the account is deleted and made again', async () => {
    const w = world({ accounts: { u1: { email: 'v.ictim+a@gmail.com' } } });
    await w.send();
    await removeEmailCode(w.db, 'u1');
    assert.equal(w.db.read('emailCodes/u1'), undefined);
    assert.equal(w.db.read('emailCodeLimits/uid_u1'), undefined);
    w.auth.users.delete('u1');
    // The same inbox written another way, under another account.
    w.auth.users.set('u2', { email: 'victim+b@googlemail.com' });
    assert.deepEqual(await w.send('u2'), { status: 'wait', retryAfter: 60, hasCode: false });
    assert.equal(w.mails.length, 1);
    // The record under the address holds no address.
    assert.ok(w.db.paths().every((p) => !p.includes('victim') && !p.includes('@')));
  });

  it('keeps the limit with the account when its address changes', async () => {
    const w = world();
    await w.send();
    w.auth.users.get('u1').email = 'other@uni.example.test';
    assert.deepEqual(await w.send(), { status: 'wait', retryAfter: 60, hasCode: false });
  });

  it('knows one inbox by its writing', () => {
    assert.equal(addressKey('A.B+x@Gmail.com'), addressKey('ab@googlemail.com'));
    assert.equal(addressKey('a+1@uni.edu'), addressKey('A@uni.edu'));
    assert.notEqual(addressKey('a.b@uni.edu'), addressKey('ab@uni.edu'));
    assert.notEqual(addressKey('a@uni.edu'), addressKey('a@uni.org'));
  });

  it('stops at the project\'s daily cap, and goes on as the day moves', async () => {
    const accounts = Object.fromEntries(Array.from({ length: 5 }, (_, i) => [`p${i}`, { email: `p${i}@x.test` }]));
    const w = world({ accounts, env: { ...LIVE, EMAIL_DAILY_CAP: '3' } });
    for (let i = 0; i < 3; i += 1) assert.equal((await w.send(`p${i}`)).status, 'sent');
    assert.deepEqual(await w.send('p3'), { status: 'unavailable' });
    // Nothing is made or counted for the refused one.
    assert.equal(w.db.read('emailCodes/p3'), undefined);
    assert.equal(w.db.read('emailCodeLimits/uid_p3'), undefined);
    assert.equal(w.mails.length, 3);
    // One who holds a good code keeps it.
    assert.equal((await w.send('p0', {})).existing, true);
    w.now += 22 * HOUR;
    assert.equal((await w.send('p3')).status, 'unavailable');
    w.now += 2 * HOUR;
    assert.equal((await w.send('p3')).status, 'sent');
  });

  it('counts the cap exactly when many accounts ask at once', async () => {
    const accounts = Object.fromEntries(Array.from({ length: 12 }, (_, i) => [`p${i}`, { email: `p${i}@x.test` }]));
    const w = world({ accounts, env: { ...LIVE, EMAIL_DAILY_CAP: '5' } });
    await Promise.all(Object.keys(accounts).map((uid) => w.send(uid)));
    assert.equal(w.mails.length, 5);
  });

  it('caps at 450 a day unless told otherwise', () => {
    assert.equal(DAILY_CAP, 450);
    assert.equal(dailyCap({}), 450);
    assert.equal(dailyCap({ EMAIL_DAILY_CAP: '' }), 450);
    assert.equal(dailyCap({ EMAIL_DAILY_CAP: 'many' }), 450);
    assert.equal(dailyCap({ EMAIL_DAILY_CAP: '-1' }), 450);
    assert.equal(dailyCap({ EMAIL_DAILY_CAP: '90' }), 90);
    assert.equal(dailyCap({ EMAIL_DAILY_CAP: '0' }), 0);
    const hour = Math.floor(NOON / HOUR);
    assert.deepEqual(
      recentHours({ [hour]: 1, [hour - 23]: 2, [hour - 24]: 4, x: 8 }, NOON), { [hour]: 1, [hour - 23]: 2 },
    );
  });

  it('counts the cap and the limits in one transaction', async () => {
    const w = world();
    await w.send();
    assert.equal(w.db.transactions, 1);
  });

  it('after a failed email, removes the code that never left and says so, giving nothing away', async () => {
    const w = world();
    w.failMail = Object.assign(new Error('535 for sam@uni.example.test'), { stage: 'auth', reply: 535 });
    assert.deepEqual(await w.send(), { status: 'failed', retryAfter: 60 });
    assert.equal(w.db.read('emailCodes/u1'), undefined);
    // It counts: a sender that fails is not called again and again.
    assert.equal((await w.send()).status, 'wait');
    const logged = w.logs.join('\n');
    assert.match(logged, /auth/);
    assert.ok(!logged.includes('sam@uni'));
  });

  it('keeps a code that may have left', async () => {
    const w = world();
    w.failMail = Object.assign(new Error('timeout'), { stage: 'message', mayHaveSent: true });
    assert.equal((await w.send()).status, 'failed');
    assert.ok(w.db.read('emailCodes/u1').hash);
  });

  it('logs neither the address nor the code', async () => {
    const w = world({ env: { ...LIVE, EMAIL_DAILY_CAP: '1' } });
    await w.send();
    await w.confirm(wrong(w.code()));
    w.now += MINUTE;
    await w.send();
    await w.confirm(w.code());
    const logged = w.logs.join('\n');
    assert.ok(!logged.includes('sam@uni') && !logged.includes(w.code()));
  });
});

describe('confirming', () => {
  it('marks the account verified with the address the code went to, and removes the code', async () => {
    const w = world();
    await w.send();
    assert.deepEqual(await w.confirm(w.code()), { status: 'verified' });
    assert.deepEqual(w.auth.updates, [{ uid: 'u1', email: 'sam@uni.example.test', emailVerified: true }]);
    assert.equal(w.db.read('emailCodes/u1'), undefined);
  });

  it('refuses what is not six digits without counting a try', async () => {
    const w = world();
    await w.send();
    for (const code of [undefined, null, 123456, '12345', '1234567', '12345a', ' 123456', '123 456', '١٢٣٤٥٦', ['123456'], {}]) {
      await rejects(confirmCode(w.deps, { uid: 'u1', data: { code } }), 'invalid-argument');
    }
    await rejects(confirmCode(w.deps, { uid: 'u1', data: null }), 'invalid-argument');
    assert.equal(w.db.read('emailCodes/u1').tries, 0);
  });

  it('needs a signed-in, enabled account', async () => {
    const w = world({ accounts: { off: { email: 'a@b.test', disabled: true } } });
    await rejects(w.confirm('123456', ''), 'unauthenticated');
    await rejects(w.confirm('123456', 'gone'), 'unauthenticated');
    await rejects(w.confirm('123456', 'off'), 'permission-denied');
  });

  it('allows five wrong tries, then the code is dead even when right', async () => {
    const w = world();
    await w.send();
    const code = w.code();
    assert.equal(MAX_TRIES, 5);
    for (const left of [4, 3, 2, 1]) {
      assert.deepEqual(await w.confirm(wrong(code)), { status: 'wrong', triesLeft: left });
    }
    assert.deepEqual(await w.confirm(wrong(code)), { status: 'tooMany' });
    assert.equal(w.db.read('emailCodes/u1').hash, undefined);
    assert.deepEqual(await w.confirm(code), { status: 'tooMany' });
    assert.equal(w.auth.updates.length, 0);
    // A new code starts afresh.
    w.now += MINUTE;
    await w.send();
    assert.equal((await w.confirm(w.code())).status, 'verified');
  });

  it('counts guesses made at once one by one', async () => {
    const w = world();
    await w.send();
    const code = w.code();
    const guesses = Array.from({ length: 40 }, (_, i) => String((Number(code) + i + 1) % 1000000).padStart(6, '0'));
    const answers = await Promise.all([...guesses, code].map((g) => w.confirm(g)));
    assert.equal(answers.filter((a) => a.status === 'wrong').length, 4);
    assert.equal(answers.filter((a) => a.status === 'tooMany').length, 37);
    assert.equal(w.auth.updates.length, 0);
  });

  it('lets one of many right calls made at once through', async () => {
    const w = world();
    await w.send();
    const results = await Promise.allSettled(Array.from({ length: 8 }, () => w.confirm(w.code())));
    assert.equal(results.filter((r) => r.value?.status === 'verified').length >= 1, true);
    assert.equal(w.auth.updates.length, 1);
    for (const r of results.filter((x) => x.status === 'rejected')) assert.equal(r.reason.code, 'aborted');
  });

  it('cannot be used twice', async () => {
    const w = world();
    await w.send();
    const code = w.code();
    await w.confirm(code);
    // Verified already: the same answer, and nothing more is done.
    assert.deepEqual(await w.confirm(code), { status: 'verified' });
    assert.equal(w.auth.updates.length, 1);
    // Unverified again with another address: the old code is gone.
    w.auth.users.set('u1', { email: 'next@x.test' });
    assert.deepEqual(await w.confirm(code), { status: 'expired' });
    assert.equal(w.auth.updates.length, 1);
  });

  it('ends after ten minutes', async () => {
    const w = world();
    await w.send();
    w.now += TTL_MS - 1;
    assert.equal((await w.confirm(wrong(w.code()))).status, 'wrong');
    w.now += 1;
    assert.deepEqual(await w.confirm(w.code()), { status: 'expired' });
    assert.equal(w.db.read('emailCodes/u1'), undefined);
    assert.equal(w.auth.updates.length, 0);
  });

  it('says there is no code when none was asked for', async () => {
    assert.deepEqual(await world().confirm('123456'), { status: 'expired' });
  });

  it('is refused once the account has another address', async () => {
    const w = world();
    await w.send();
    w.auth.users.get('u1').email = 'victim@uni.example.test';
    assert.deepEqual(await w.confirm(w.code()), { status: 'expired' });
    assert.equal(w.auth.updates.length, 0);
    assert.equal(w.db.read('emailCodes/u1'), undefined);
  });

  it('marks only the proven address, should it change while the code is judged', async () => {
    const w = world();
    await w.send();
    const update = w.auth.updateUser;
    w.auth.updateUser = async (uid, changes) => {
      w.auth.users.get(uid).email = 'victim@uni.example.test';
      await update(uid, changes);
    };
    await w.confirm(w.code());
    const after = await w.auth.getUser('u1');
    assert.deepEqual([after.email, after.emailVerified], ['sam@uni.example.test', true]);
  });

  it('never accepts another account\'s code', async () => {
    const w = world({ accounts: { u1: { email: 'a@x.test' }, u2: { email: 'b@x.test' } } });
    await w.send('u1');
    const code = w.code();
    assert.deepEqual(await w.confirm(code, 'u2'), { status: 'expired' });
    await w.send('u2');
    if (w.code() !== code) assert.equal((await w.confirm(code, 'u2')).status, 'wrong');
    assert.equal(w.auth.updates.length, 0);
  });

  it('gives the code back when the account could not be marked', async () => {
    const w = world();
    await w.send();
    w.auth.failUpdate = true;
    await rejects(w.confirm(w.code()), 'unavailable');
    assert.equal(w.db.read('emailCodes/u1').claimedAt, undefined);
    assert.equal(w.db.read('emailCodes/u1').tries, 0);
    w.auth.failUpdate = false;
    assert.equal((await w.confirm(w.code())).status, 'verified');
  });

  it('frees a code whose run died', async () => {
    const w = world();
    await w.send();
    w.db.put('emailCodes/u1', { ...w.db.read('emailCodes/u1'), claimedAt: w.now });
    await rejects(w.confirm(w.code()), 'aborted');
    await rejects(w.confirm(wrong(w.code())), 'aborted');
    w.now += CLAIM_MS;
    assert.equal((await w.confirm(w.code())).status, 'verified');
  });
});

describe('cleanup', () => {
  it('removes ended codes and old limits, and keeps the rest', async () => {
    const w = world({ accounts: { u1: { email: 'a@x.test' }, u2: { email: 'b@x.test' } } });
    await w.send('u1');
    w.now += DAY + 2 * HOUR;
    await w.send('u2');
    await sweepEmailCodes(w.db, w.now);
    assert.deepEqual(w.db.paths(), [
      'emailCodeLimits/all',
      `emailCodeLimits/to_${addressKey('b@x.test')}`,
      'emailCodeLimits/uid_u2',
      'emailCodes/u2',
    ]);
  });

  it('keeps a document written after it was read', async () => {
    const w = world();
    await w.send();
    const collection = w.db.collection;
    w.db.collection = (name) => {
      const query = collection(name);
      return {
        where: (...a) => ({
          limit: (n) => ({
            get: async () => {
              const found = await query.where(...a).limit(n).get();
              found.docs.forEach((d) => w.db.put(d.ref.path, { ...d.data(), purgeAt: d.get('purgeAt') }));
              return found;
            },
          }),
        }),
      };
    };
    await sweepEmailCodes(w.db, NOON + 2 * DAY);
    assert.equal(w.db.paths().length, 4);
  });

  it('waits nothing for an account with no sends', () => {
    assert.equal(waitFor(undefined, NOON), 0);
    assert.equal(waitFor(['x', NOON - 2 * DAY], NOON), 0);
  });
});
