'use strict';
// Student cards and their backfill script, against a small stand-in for Firestore and Auth.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { accountCreatedAt, syncStudentCard } = require('../lib/student-cards');
const { backfill } = require('../scripts/backfill-student-cards');

const MADE = 1700000000000; // when a profile document was created
const JOINED = 'Mon, 15 Sep 2025 10:00:00 GMT';

/** An in-memory Firestore holding `seed` (path to data): what these writes and queries use. */
function fakeDb(seed) {
  const store = new Map(Object.entries(seed).map(([path, data]) => [path, { ...data }]));
  const writes = [];
  const snapshot = (path) => {
    const data = store.get(path);
    return {
      id: path.split('/').pop(),
      exists: data !== undefined,
      data: () => (data === undefined ? undefined : { ...data }),
      get: (field) => data?.[field],
      createTime: data === undefined ? undefined : { toMillis: () => MADE },
    };
  };
  const query = (collection, filters) => ({
    where: (field, _, value) => query(collection, [...filters, [field, value]]),
    get: async () => ({
      docs: [...store.keys()]
        .filter((path) => path.startsWith(`${collection}/`) && path.split('/').length === 2)
        .filter((path) => filters.every(([field, value]) => store.get(path)[field] === value))
        .map(snapshot),
    }),
  });
  return {
    store,
    writes,
    doc: (path) => ({ path }),
    collection: (name) => query(name, []),
    runTransaction: async (body) =>
      body({
        get: async (r) => snapshot(r.path),
        set: (r, data) => {
          writes.push(r.path);
          store.set(r.path, { ...data });
        },
        delete: (r) => {
          writes.push(r.path);
          store.delete(r.path);
        },
      }),
  };
}

function fakeAuth(accounts) {
  return {
    asked: [],
    async getUser(uid) {
      this.asked.push(uid);
      if (!accounts.includes(uid)) throw Object.assign(new Error('no user'), { code: 'auth/user-not-found' });
      return { uid, metadata: { creationTime: JOINED } };
    },
  };
}

// A profile with everything a card must leave out.
const student = (over = {}) => ({
  name: 'Sara Adel',
  email: 'sara@cu.edu.eg',
  phone: '0100000000',
  role: 'student',
  university: 'Cairo University, Giza',
  budget: 3500,
  preferredGender: 'Female',
  preferredType: 'Private Room',
  avatarUrl: 'https://pictures.test/sara.jpg',
  favorites: ['p1'],
  recentSearches: ['Dokki'],
  recentlyViewed: ['p1'],
  pushEnabled: true,
  language: 'ar',
  ...over,
});

const joinedAt = accountCreatedAt(fakeAuth(['s1', 's2']));
const sync = (db, uid = 's1', over = {}) => syncStudentCard(db, uid, { joinedAt, ...over });
const cardIn = (db, uid = 's1') => db.store.get(`studentCards/${uid}`);

test('a card holds the five fields and nothing else of the profile', async () => {
  const db = fakeDb({ 'users/s1': student() });
  assert.equal(await sync(db), 'created');
  assert.deepEqual(cardIn(db), {
    name: 'Sara Adel',
    avatarUrl: 'https://pictures.test/sara.jpg',
    university: 'Cairo University, Giza',
    memberSince: Date.parse(JOINED),
    verified: false,
  });
});

test('a repeat writes nothing, and the creation time is asked once', async () => {
  const db = fakeDb({ 'users/s1': student() });
  const auth = fakeAuth(['s1']);
  const options = { joinedAt: accountCreatedAt(auth) };
  await syncStudentCard(db, 's1', options);
  assert.equal(await syncStudentCard(db, 's1', options), 'present');
  // A change the card does not show writes nothing either.
  db.store.set('users/s1', student({ budget: 9000, phone: '0111' }));
  assert.equal(await syncStudentCard(db, 's1', options), 'present');
  assert.equal(db.writes.length, 1);
  assert.deepEqual(auth.asked, ['s1']);
});

test('the card follows the profile, and keeps the moment the account was made', async () => {
  const db = fakeDb({ 'users/s1': student() });
  await sync(db);
  db.store.set('users/s1', student({ name: 'Sarah', university: 'Ain Shams University', avatarUrl: null }));
  assert.equal(await sync(db), 'updated');
  assert.deepEqual(cardIn(db), {
    name: 'Sarah',
    avatarUrl: null,
    university: 'Ain Shams University',
    memberSince: Date.parse(JOINED),
    verified: false,
  });
});

test('verified only while the verification record is approved', async () => {
  const db = fakeDb({ 'users/s1': student() });
  for (const [status, verified] of [
    ['pending', false], ['approved', true], ['revoked', false], ['resubmit', false], ['rejected', false],
  ]) {
    db.store.set('verifications/s1', { status });
    await sync(db);
    assert.equal(cardIn(db).verified, verified, status);
  }
  db.store.set('verifications/s1', { status: 'approved' });
  await sync(db);
  db.store.delete('verifications/s1');
  await sync(db);
  assert.equal(cardIn(db).verified, false);
});

test('an approval past its end is not verified, before the daily job marks it', async () => {
  for (const [expiresAt, verified] of [[Date.now() - 1000, false], [Date.now() + 60000, true], [0, true]]) {
    const db = fakeDb({ 'users/s': student(), 'verifications/s': { status: 'approved', expiresAt } });
    await syncStudentCard(db, 's', { joinedAt: async () => MADE });
    assert.equal(db.store.get('studentCards/s').verified, verified, `${expiresAt}`);
  }
});

test('what the profile owner wrote is bounded, and only a web address is a picture', async () => {
  const db = fakeDb({
    'users/s1': student({ name: 'n'.repeat(500), university: 'u'.repeat(5000), avatarUrl: 'javascript:alert(1)' }),
  });
  await sync(db);
  assert.equal(cardIn(db).name.length, 100);
  assert.equal(cardIn(db).university.length, 200);
  assert.equal(cardIn(db).avatarUrl, null);
  for (const avatarUrl of [`https://x.test/${'a'.repeat(2000)}`, 42, { url: 'https://x.test/a' }, undefined]) {
    db.store.set('users/s1', student({ avatarUrl, name: { first: 'x' }, university: undefined }));
    await sync(db);
    assert.deepEqual([cardIn(db).avatarUrl, cardIn(db).name, cardIn(db).university], [null, '', '']);
  }
});

test('a stored card with anything more is written again without it', async () => {
  const db = fakeDb({ 'users/s1': student() });
  await sync(db);
  db.store.set('studentCards/s1', { ...cardIn(db), phone: '0100000000' });
  assert.equal(await sync(db), 'updated');
  assert.equal('phone' in cardIn(db), false);
});

test('no card for a landlord, a missing profile or a deleted account, and an old one goes', async () => {
  const stale = { name: 'Old', avatarUrl: null, university: '', memberSince: 1, verified: false };
  for (const seed of [
    { 'users/s1': student({ role: 'landlord' }) },
    {},
    { 'users/s1': student(), 'deletedAccounts/s1': { deletedAt: 1 } },
  ]) {
    const db = fakeDb(seed);
    assert.equal(await sync(db), 'none');
    assert.equal(db.writes.length, 0);
    db.store.set('studentCards/s1', stale);
    assert.equal(await sync(db), 'removed');
    assert.equal(cardIn(db), undefined);
  }
});

test('without an Auth account the profile creation time stands in; another Auth failure is thrown', async () => {
  const db = fakeDb({ 'users/s9': student() });
  await sync(db, 's9');
  assert.equal(cardIn(db, 's9').memberSince, MADE);

  const broken = accountCreatedAt({ getUser: async () => { throw Object.assign(new Error('down'), { code: 'auth/internal-error' }); } });
  const other = fakeDb({ 'users/s1': student() });
  await assert.rejects(syncStudentCard(other, 's1', { joinedAt: broken }), /down/);
  assert.equal(other.writes.length, 0);
});

const stored = {
  'users/s1': student(),
  'users/s2': student({ name: 'Mona' }),
  'users/s3': student({ name: 'Gone' }),
  'users/ll1': student({ name: 'Hana', role: 'landlord' }),
  'deletedAccounts/s3': { deletedAt: 1 },
  'verifications/s2': { status: 'approved' },
  // Out of date, and one of an account that no longer exists.
  'studentCards/s2': { name: 'Mo', avatarUrl: null, university: '', memberSince: 5, verified: false },
  'studentCards/gone': { name: 'Left', avatarUrl: null, university: '', memberSince: 5, verified: false },
};

test('the card backfill reports in a dry run and writes nothing', async () => {
  const db = fakeDb(stored);
  assert.deepEqual(await backfill(db, fakeAuth(['s1', 's2']), false), {
    students: 3, created: 1, updated: 1, removed: 1, present: 0,
  });
  assert.equal(db.writes.length, 0);
});

test('the card backfill writes, mends and removes, once', async () => {
  const db = fakeDb(stored);
  await backfill(db, fakeAuth(['s1', 's2']), true);
  assert.deepEqual([...db.store.keys()].filter((k) => k.startsWith('studentCards/')).sort(),
    ['studentCards/s1', 'studentCards/s2']);
  assert.equal(cardIn(db, 's1').memberSince, Date.parse(JOINED));
  assert.deepEqual([cardIn(db, 's2').name, cardIn(db, 's2').verified, cardIn(db, 's2').memberSince], ['Mona', true, 5]);

  const written = db.writes.length;
  assert.deepEqual(await backfill(db, fakeAuth(['s1', 's2']), true), {
    students: 3, created: 0, updated: 0, removed: 0, present: 2,
  });
  assert.equal(db.writes.length, written);
});
