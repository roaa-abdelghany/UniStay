'use strict';
// Reused phone numbers and documents (lib/identity.js), against in-memory stand-ins for Firestore,
// whose transactions overlap (one that read something since changed runs again), and for Storage.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { createHash } = require('node:crypto');
const {
  LISTED, REFRESH_LIMIT, samePhoneNumber, normalisePhone, phoneKey, documentKey, documentOwner, syncIdentity,
  backfillIdentity,
} = require('../lib/identity');

// ---------------------------------------------------------------- stand-ins

function fakeDb() {
  const docs = new Map(); // path -> { data, version }
  let clock = 0;
  const write = (path, data) => docs.set(path, { data: structuredClone(data), version: (clock += 1) });
  const snapshot = (path) => {
    const doc = docs.get(path);
    const data = doc && structuredClone(doc.data);
    return { id: path.split('/').pop(), ref: ref(path), exists: !!doc, data: () => data, get: (k) => data && data[k] };
  };
  function ref(path) {
    return { path, id: path.split('/').pop(), get: async () => snapshot(path) };
  }
  const query = (collection, filters = []) => ({
    where: (field, op, value) => {
      assert.equal(op, 'array-contains', `unsupported filter ${op}`);
      return query(collection, [...filters, [field, value]]);
    },
    select: () => query(collection, filters),
    run: () =>
      [...docs.keys()]
        .filter((p) => p.startsWith(`${collection}/`))
        .filter((p) => filters.every(([field, value]) => (docs.get(p).data[field] || []).includes(value)))
        .sort()
        .map(snapshot),
    get: async () => ({ docs: query(collection, filters).run() }),
  });
  // What a read saw, to tell at commit time whether it still holds.
  const seen = (target) =>
    JSON.stringify(
      (target.run ? target.run() : [snapshot(target.path)]).map((s) => [s.ref.path, docs.get(s.ref.path)?.version]),
    );
  const db = {
    doc: ref,
    collection: (name) => query(name),
    writes: [],
    conflicts: 0,
    /** When set, called before each transaction; it may throw. */
    beforeTransaction: null,
    async runTransaction(body) {
      if (db.beforeTransaction) await db.beforeTransaction();
      for (let attempt = 0; attempt < 25; attempt++) {
        const reads = [];
        const writes = [];
        const get = async (target) => {
          assert.equal(writes.length, 0, 'a transaction reads before it writes');
          reads.push([target, seen(target)]);
          const found = target.run ? { docs: target.run() } : snapshot(target.path);
          await new Promise((resolve) => setImmediate(resolve));
          return found;
        };
        const result = await body({
          get,
          getAll: (...targets) => Promise.all(targets.map(get)),
          set: (r, data) => writes.push([r.path, data]),
          update: (r, data) => writes.push([r.path, { ...docs.get(r.path).data, ...data }]),
          delete: (r) => writes.push([r.path, null]),
        });
        if (reads.some(([target, then]) => seen(target) !== then)) {
          db.conflicts += 1;
          continue;
        }
        for (const [path, data] of writes) {
          if (data) write(path, data);
          else docs.delete(path);
          db.writes.push(path);
        }
        return result;
      }
      throw new Error('ABORTED');
    },
    put: write,
    remove: (path) => docs.delete(path),
    read: (path) => docs.get(path) && structuredClone(docs.get(path).data),
    /** Everything under a collection, as { id: data }. */
    all: (collection) =>
      Object.fromEntries(query(collection).run().map((s) => [s.id, s.data()])),
  };
  return db;
}

const md5 = (content) => createHash('md5').update(content).digest('base64');

function fakeBucket() {
  const files = new Map(); // name -> content
  const bucket = {
    asked: [],
    put: (name, content) => files.set(name, content),
    remove: (name) => files.delete(name),
    file: (name) => ({
      async getMetadata() {
        bucket.asked.push(name);
        if (!files.has(name)) throw Object.assign(new Error('No such object'), { code: 404 });
        return [{ md5Hash: md5(files.get(name)) }];
      },
    }),
  };
  return bucket;
}

const path = (uid, name) => `verification_docs/${uid}/${name}`;

/**
 * An account with a profile and, unless `record` is false, a submission of `files`
 * ({ name: content }), stored.
 */
function account(db, bucket, uid, { phone = '', files = {}, record = true, status = 'pending' } = {}) {
  db.put(`users/${uid}`, { name: uid, role: 'student', phone });
  for (const [name, content] of Object.entries(files)) bucket.put(path(uid, name), content);
  if (!record) return;
  db.put(`verifications/${uid}`, {
    role: 'student', status, documents: Object.keys(files).map((name) => path(uid, name)),
  });
}

/** Account deletion, as far as it matters here (lib/erase.js). */
async function erase(db, bucket, uid) {
  db.put(`deletedAccounts/${uid}`, { deletedAt: 1 });
  db.remove(`users/${uid}`);
  db.remove(`verifications/${uid}`);
  await syncIdentity(db, bucket, uid);
}

const flags = (db) => db.all('verificationFlags');
const both = (samePhone = [], sameDocument = []) => ({ samePhone, sameDocument });
const keysOf = (db, uid) =>
  Object.entries(db.all('identityKeys')).filter(([, k]) => k.accounts.includes(uid)).map(([id]) => id).sort();

// ---------------------------------------------------------------- phone numbers

test('the ways of writing one Egyptian number are one number', () => {
  const forms = [
    '01012345678', '010 1234 5678', '010-1234-5678', '(010) 1234.5678', ' 01012345678 ',
    '+201012345678', '+20 10 1234 5678', '+20 (0)10 1234 5678', '+2001012345678',
    '00201012345678', '0020 10 1234 5678', '002001012345678', '+00201012345678',
    '201012345678', '1012345678', '+010 1234 5678',
    // Arabic and extended Arabic digits, full-width ones, and direction marks around them.
    '٠١٠١٢٣٤٥٦٧٨',
    '+٢٠ ١٠ ١٢٣٤ ٥٦٧٨',
    '۰۰۲۰۱۰۱۲۳۴۵۶۷۸',
    '＋２０１０１２３４５６７８',
    '‏+20 101 234 5678‎',
  ];
  for (const form of forms) assert.equal(normalisePhone(form), '201012345678', JSON.stringify(form));
  assert.equal(new Set(forms.map(phoneKey)).size, 1);
});

test('a landline is the same with and without the country code; other numbers stay apart', () => {
  for (const form of ['02 2345 6789', '+20 2 2345 6789', '0020223456789']) {
    assert.equal(normalisePhone(form), '20223456789', form);
  }
  assert.equal(normalisePhone('+44 20 7946 0958'), '442079460958');
  assert.equal(normalisePhone('0044 20 7946 0958'), '442079460958');
  // A country code beginning 1 is not read as an Egyptian mobile.
  assert.equal(normalisePhone('+1 012 345 678'), '1012345678');
  assert.notEqual(normalisePhone('+1 012 345 678'), normalisePhone('1012345678'));
  const apart = ['01012345678', '01112345678', '01012345679', '+1 202 555 0143', '+966 10 1234 5678'];
  assert.equal(new Set(apart.map(phoneKey)).size, apart.length);
});

test('text holding no number to compare gives no key', () => {
  for (const none of [
    '', '   ', 'no phone', '123', '0100', '+20', '00000000000', '0'.repeat(20),
    '01012345678 / 01112345678', undefined, null, 1012345678, ['01012345678'],
  ]) {
    assert.equal(normalisePhone(none), '', String(none));
    assert.equal(phoneKey(none), null, String(none));
  }
});

test('a phone key is the SHA-256 of the normalised number, a document key the MD5 of the file', () => {
  const sha = createHash('sha256').update('201012345678').digest('hex');
  assert.equal(phoneKey('010 1234 5678'), `phone_${sha}`);
  const hex = createHash('md5').update('a file').digest('hex');
  assert.equal(documentKey(md5('a file')), `document_${hex}`);
  for (const none of [undefined, '', 'abc', 5]) assert.equal(documentKey(none), null);
});

test('only a file directly in an account folder is a verification document', () => {
  assert.equal(documentOwner('verification_docs/u1/a.jpg'), 'u1');
  for (const other of [
    'verification_docs/u1/', 'verification_docs//a.jpg', 'verification_docs/u1/x/a.jpg',
    'property_photos/u1/a.jpg', 'a.jpg', undefined,
  ]) {
    assert.equal(documentOwner(other), null, String(other));
  }
});

// ---------------------------------------------------------------- keys and flags

test('two accounts with one phone and one file are flagged on both sides; a third is not', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a', { phone: '010 1234 5678', files: { 'id.jpg': 'same picture', 'e.jpg': 'a only' } });
  await syncIdentity(db, bucket, 'a');
  assert.deepEqual(flags(db), {});
  assert.equal(keysOf(db, 'a').length, 3);

  account(db, bucket, 'b', { phone: '+20 10 1234 5678', files: { 'other-name.png': 'same picture' } });
  account(db, bucket, 'c', { phone: '01199999999', files: { 'id.jpg': 'c only' } });
  await syncIdentity(db, bucket, 'b');
  await syncIdentity(db, bucket, 'c');
  assert.deepEqual(flags(db), { a: both(['b'], ['b']), b: both(['a'], ['a']) });
});

test('a key holds account ids only: no number, file name or readable value', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a', { phone: '01012345678', files: { 'national-id-1-0.jpg': 'picture' } });
  await syncIdentity(db, bucket, 'a');
  for (const [id, data] of Object.entries(db.all('identityKeys'))) {
    assert.match(id, /^(phone_[0-9a-f]{64}|document_[0-9a-f]{32})$/);
    assert.deepEqual(data, { accounts: ['a'] });
  }
});

test('each kind of sharing is listed apart, with every other account once, in order', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'c', { phone: '01012345678', files: { '1.jpg': 'x', '2.jpg': 'y' } });
  account(db, bucket, 'a', { phone: '01012345678' });
  // Shares both files with c, and sends one of them twice.
  account(db, bucket, 'b', { phone: '01299999999', files: { '1.jpg': 'y', '2.jpg': 'x', '3.jpg': 'x' } });
  for (const uid of ['c', 'a', 'b']) await syncIdentity(db, bucket, uid);
  assert.deepEqual(flags(db), { a: both(['c']), b: both([], ['c']), c: both(['a'], ['b']) });
  // The same file twice, or in two submissions, is not another account's.
  assert.equal(keysOf(db, 'b').length, 3);
});

test('nothing is recorded for an account without a verification record', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a', { phone: '01012345678', record: false });
  account(db, bucket, 'b', { phone: '01012345678', files: { 'x.jpg': 'x' } });
  await syncIdentity(db, bucket, 'a');
  await syncIdentity(db, bucket, 'b');
  await syncIdentity(db, bucket, 'nobody');
  await syncIdentity(db, bucket, '');
  await syncIdentity(db, bucket, 'a/b');
  assert.deepEqual(keysOf(db, 'a'), []);
  assert.deepEqual(flags(db), {});
});

test('only stored files in the account folder are fingerprinted', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a');
  bucket.put(path('b', 'theirs.jpg'), 'theirs');
  bucket.put(path('a', 'unlisted.jpg'), 'never submitted');
  db.put('verifications/a', {
    status: 'approved',
    documents: ['National ID', path('b', 'theirs.jpg'), path('a', 'gone.jpg'), 7],
  });
  await syncIdentity(db, bucket, 'a');
  assert.deepEqual(keysOf(db, 'a'), []);
  assert.deepEqual(bucket.asked, [path('a', 'gone.jpg')]);
});

test('a file named before it is uploaded is fingerprinted by a later run', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a', { files: { 'x.jpg': 'x' } });
  account(db, bucket, 'b', { files: { 'x.jpg': 'x' } });
  bucket.remove(path('b', 'x.jpg'));
  await syncIdentity(db, bucket, 'a');
  await syncIdentity(db, bucket, 'b');
  assert.deepEqual(flags(db), {});
  bucket.put(path('b', 'x.jpg'), 'x');
  await syncIdentity(db, bucket, 'b');
  assert.deepEqual(flags(db), { a: both([], ['b']), b: both([], ['a']) });
});

test('a failure to look a file up changes nothing and is passed on, to be tried again', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a', { phone: '01012345678', files: { 'x.jpg': 'x' } });
  const broken = { file: () => ({ getMetadata: async () => { throw Object.assign(new Error('unavailable'), { code: 503 }); } }) };
  await assert.rejects(syncIdentity(db, broken, 'a'), /unavailable/);
  assert.deepEqual(db.writes, []);
});

test('without a bucket the phone number is fingerprinted and no file', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a', { phone: '01012345678', files: { 'x.jpg': 'x' } });
  await syncIdentity(db, null, 'a');
  assert.equal(keysOf(db, 'a').length, 1);
});

test('document fingerprints outlive the files, and a later submission adds to them', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a', { files: { 'old.jpg': 'first' }, status: 'approved' });
  await syncIdentity(db, bucket, 'a');
  // The daily job removes the file and takes it off the record; then new documents are sent.
  bucket.remove(path('a', 'old.jpg'));
  db.put('verifications/a', { status: 'expired', documents: [] });
  await syncIdentity(db, bucket, 'a');
  bucket.put(path('a', 'new.jpg'), 'second');
  db.put('verifications/a', { status: 'pending', documents: [path('a', 'new.jpg')] });
  await syncIdentity(db, bucket, 'a');
  assert.equal(keysOf(db, 'a').length, 2);

  account(db, bucket, 'b', { files: { 'copy.jpg': 'first' } });
  await syncIdentity(db, bucket, 'b');
  assert.deepEqual(flags(db), { a: both([], ['b']), b: both([], ['a']) });
});

// ---------------------------------------------------------------- a changed phone number

/** Three accounts: a and b share a number, c has another. */
async function three() {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a', { phone: '01011111111' });
  account(db, bucket, 'b', { phone: '01011111111' });
  account(db, bucket, 'c', { phone: '01022222222' });
  for (const uid of ['a', 'b', 'c']) await syncIdentity(db, bucket, uid);
  assert.deepEqual(flags(db), { a: both(['b']), b: both(['a']) });
  return { db, bucket };
}

const rename = (db, uid, phone) => db.put(`users/${uid}`, { ...db.read(`users/${uid}`), phone });

test('a changed number moves the key and the warnings, on every side', async () => {
  const { db, bucket } = await three();
  rename(db, 'a', '+20 10 2222 2222');
  await syncIdentity(db, bucket, 'a');
  assert.deepEqual(flags(db), { a: both(['c']), c: both(['a']) });
  assert.deepEqual(keysOf(db, 'a'), [phoneKey('01022222222')]);
  assert.deepEqual(db.read(`identityKeys/${phoneKey('01011111111')}`), { accounts: ['b'] });

  // To a number nobody else has, then to none: the key nobody holds goes.
  rename(db, 'a', '01033333333');
  await syncIdentity(db, bucket, 'a');
  assert.deepEqual(flags(db), {});
  rename(db, 'a', '');
  await syncIdentity(db, bucket, 'a');
  assert.deepEqual(keysOf(db, 'a'), []);
  assert.equal(db.read(`identityKeys/${phoneKey('01033333333')}`), undefined);
});

test('a document warning stays when the phone warning goes', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  for (const uid of ['a', 'b']) {
    account(db, bucket, uid, { phone: '01011111111', files: { 'x.jpg': 'x' } });
    await syncIdentity(db, bucket, uid);
  }
  rename(db, 'a', '01044444444');
  await syncIdentity(db, bucket, 'a');
  assert.deepEqual(flags(db), { a: both([], ['b']), b: both([], ['a']) });
});

test('the same number written another way writes nothing, and neither does a repeat', async () => {
  const { db, bucket } = await three();
  db.writes.length = 0;
  rename(db, 'a', '+20 101 111 1111');
  for (const uid of ['a', 'b', 'c', 'a']) await syncIdentity(db, bucket, uid);
  assert.deepEqual(db.writes, []);
});

test('a removed profile gives up its phone key and keeps its documents', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  for (const uid of ['a', 'b']) {
    account(db, bucket, uid, { phone: '01011111111', files: { 'x.jpg': 'x' } });
    await syncIdentity(db, bucket, uid);
  }
  db.remove('users/a');
  await syncIdentity(db, bucket, 'a');
  assert.deepEqual(flags(db), { a: both([], ['b']), b: both([], ['a']) });
});

test('a late run follows the number as it is now, not as it was', async () => {
  const { db, bucket } = await three();
  rename(db, 'a', '01022222222');
  // Changed back before the first change was handled.
  rename(db, 'a', '01011111111');
  await syncIdentity(db, bucket, 'a');
  await syncIdentity(db, bucket, 'a');
  assert.deepEqual(flags(db), { a: both(['b']), b: both(['a']) });
});

test('accounts handled at once end with the warnings of both sides', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  const uids = ['a', 'b', 'c', 'd'];
  for (const uid of uids) account(db, bucket, uid, { phone: '01011111111', files: { 'x.jpg': 'x' } });
  await Promise.all(uids.map((uid) => syncIdentity(db, bucket, uid)));
  assert.ok(db.conflicts > 0, 'the runs overlapped');
  for (const uid of uids) {
    const others = uids.filter((other) => other !== uid);
    assert.deepEqual(flags(db)[uid], both(others, others), uid);
  }
});

test('a number changed while a run is under way ends as the newest records say', async () => {
  const { db, bucket } = await three();
  const first = syncIdentity(db, bucket, 'a');
  await new Promise((resolve) => setImmediate(resolve));
  rename(db, 'a', '01022222222');
  await Promise.all([first, syncIdentity(db, bucket, 'a')]);
  assert.deepEqual(flags(db), { a: both(['c']), c: both(['a']) });
});

test('a run that fails part way is completed by the next', async () => {
  // After the keys have moved, and after each of the warnings concerned.
  for (let done = 1; done <= 3; done++) {
    const { db, bucket } = await three();
    rename(db, 'a', '01022222222');
    let left = done;
    db.beforeTransaction = async () => {
      if (left-- === 0) throw new Error('unavailable');
    };
    await assert.rejects(syncIdentity(db, bucket, 'a'), /unavailable/);
    db.beforeTransaction = null;
    await syncIdentity(db, bucket, 'a');
    assert.deepEqual(flags(db), { a: both(['c']), c: both(['a']) }, `${done} transaction(s) done`);
  }
});

// ---------------------------------------------------------------- account deletion

test('a deleted account leaves every key and warning', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a', { phone: '01011111111', files: { 'x.jpg': 'x', 'mine.jpg': 'a only' } });
  account(db, bucket, 'b', { phone: '01011111111' });
  account(db, bucket, 'c', { phone: '01022222222', files: { 'x.jpg': 'x' } });
  for (const uid of ['a', 'b', 'c']) await syncIdentity(db, bucket, uid);
  assert.deepEqual(flags(db), { a: both(['b'], ['c']), b: both(['a']), c: both([], ['a']) });

  await erase(db, bucket, 'a');
  assert.deepEqual(flags(db), {});
  assert.deepEqual(keysOf(db, 'a'), []);
  assert.ok(Object.values(db.all('identityKeys')).every((k) => k.accounts.length > 0));
  assert.equal(keysOf(db, 'b').length, 1);
  assert.equal(keysOf(db, 'c').length, 2);
  // Delivered again.
  db.writes.length = 0;
  await syncIdentity(db, bucket, 'a');
  assert.deepEqual(db.writes, []);
});

test('nothing is recorded again for a deleted account, whatever arrives late', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a', { phone: '01011111111', files: { 'x.jpg': 'x' } });
  // The deletion has begun; the profile and record are still there.
  db.put('deletedAccounts/a', { deletedAt: 1 });
  await syncIdentity(db, bucket, 'a');
  assert.deepEqual(db.all('identityKeys'), {});
});

test('a deletion that overlaps a submission leaves nothing of the account', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'b', { phone: '01011111111' });
  await syncIdentity(db, bucket, 'b');
  account(db, bucket, 'a', { phone: '01011111111' });
  const submitted = syncIdentity(db, bucket, 'a');
  await new Promise((resolve) => setImmediate(resolve));
  await Promise.all([submitted, erase(db, bucket, 'a')]);
  assert.deepEqual(flags(db), {});
  assert.deepEqual(keysOf(db, 'a'), []);
});

// ---------------------------------------------------------------- records from before

test('the backfill reports first, then records the keys and warnings of existing records', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  account(db, bucket, 'a', { phone: '01011111111', files: { 'x.jpg': 'x' }, status: 'approved' });
  account(db, bucket, 'b', { phone: '+20 10 1111 1111', status: 'revoked' });
  account(db, bucket, 'c', { phone: '', files: { 'x.jpg': 'x', 'gone.jpg': 'y' } });
  bucket.remove(path('c', 'gone.jpg'));
  account(db, bucket, 'alone', { phone: '01022222222' });
  account(db, bucket, 'unsubmitted', { phone: '01011111111', record: false });
  // a: phone and file; b: phone; c: one file; alone: phone.
  const report = { records: 4, added: 5, flagged: 3 };

  assert.deepEqual(await backfillIdentity(db, bucket, { apply: false }), report);
  assert.deepEqual(db.writes, []);
  assert.deepEqual(await backfillIdentity(db, bucket), report);
  assert.deepEqual(flags(db), { a: both(['b'], ['c']), b: both(['a']), c: both([], ['a']) });
  // Again: nothing is added or written.
  db.writes.length = 0;
  assert.deepEqual(await backfillIdentity(db, bucket), { ...report, added: 0 });
  assert.deepEqual(db.writes, []);
});

test('the backfill report counts what a changed number and a deleted account will leave', async () => {
  const { db, bucket } = await three();
  rename(db, 'a', '01033333333');
  db.put('deletedAccounts/c', { deletedAt: 1 });
  db.writes.length = 0;
  assert.deepEqual(await backfillIdentity(db, bucket, { apply: false }), { records: 3, added: 1, flagged: 0 });
  assert.deepEqual(db.writes, []);
});

// ---------------------------------------------------------------- many accounts on one number

const crowdId = (i) => `u${String(i).padStart(3, '0')}`;

/** `count` accounts with one phone number, recorded in the order of their ids. */
async function crowd(count) {
  const db = fakeDb();
  const bucket = fakeBucket();
  for (let i = 0; i < count; i++) {
    account(db, bucket, crowdId(i), { phone: '01012345678' });
    await syncIdentity(db, bucket, crowdId(i));
  }
  return { db, bucket };
}

/** The accounts whose flags were worked out, counted by the transactions that read them. */
function countRefreshed(db) {
  const seen = { refreshed: 0 };
  db.beforeTransaction = () => {
    seen.refreshed += 1;
  };
  return seen;
}

test('a warning names a limited number of accounts and says that there are more', async () => {
  const { db } = await crowd(LISTED + 5);
  const all = flags(db);
  assert.equal(Object.keys(all).length, LISTED + 5);
  for (const [uid, flag] of Object.entries(all)) {
    assert.equal(flag.samePhone.length, LISTED, uid);
    assert.ok(!flag.samePhone.includes(uid), uid);
    assert.equal(flag.samePhoneMore, true, uid);
    assert.ok(!('sameDocumentMore' in flag), uid);
  }
  const exact = await crowd(LISTED + 1);
  for (const flag of Object.values(flags(exact.db))) {
    assert.equal(flag.samePhone.length, LISTED);
    assert.ok(!('samePhoneMore' in flag));
  }
});

test('joining or leaving a crowded number works out a limited number of accounts', async () => {
  const { db, bucket } = await crowd(LISTED * 4);
  const count = countRefreshed(db);
  account(db, bucket, 'newcomer', { phone: '01012345678' });
  assert.deepEqual(await syncIdentity(db, bucket, 'newcomer'), { pending: false });
  // One transaction for the keys, one for each account looked at again.
  assert.ok(count.refreshed <= LISTED + 4, `${count.refreshed}`);
  assert.equal(flags(db).newcomer.samePhoneMore, true);

  count.refreshed = 0;
  rename(db, 'newcomer', '01299999999');
  assert.deepEqual(await syncIdentity(db, bucket, 'newcomer'), { pending: false });
  assert.ok(count.refreshed <= LISTED + 4, `${count.refreshed}`);
  assert.equal(flags(db).newcomer, undefined);
});

test('one named by many accounts leaves them over several runs, each of them limited', async () => {
  const many = REFRESH_LIMIT * 2 + 30;
  const { db, bucket } = await crowd(many);
  const first = crowdId(0);
  rename(db, first, '01299999999');
  const count = countRefreshed(db);
  let runs = 0;
  for (let pending = true; pending; runs++) {
    assert.ok(runs < 10);
    count.refreshed = 0;
    ({ pending } = await syncIdentity(db, bucket, first));
    assert.ok(count.refreshed <= REFRESH_LIMIT + 1, `${count.refreshed}`);
  }
  assert.equal(runs, 3);
  assert.ok(Object.values(flags(db)).every((flag) => !flag.samePhone.includes(first)));
  assert.equal(Object.keys(flags(db)).length, many - 1);
});

test('a deletion takes the account out of every warning at once', async () => {
  const { db, bucket } = await crowd(REFRESH_LIMIT + 30);
  const first = crowdId(0);
  db.put(`deletedAccounts/${first}`, { deletedAt: 1 });
  db.remove(`users/${first}`);
  db.remove(`verifications/${first}`);
  assert.deepEqual(await syncIdentity(db, bucket, first, { all: true }), { pending: false });
  assert.ok(Object.values(flags(db)).every((flag) => !flag.samePhone.includes(first)));
});

test('a phone number written another way is the same number; another one or a new profile is not', () => {
  const snap = (phone) => ({ exists: phone !== undefined, get: () => phone });
  const same = (before, after) => samePhoneNumber({ before: snap(before), after: snap(after) });
  assert.equal(same('010 1234 5678', '+20 10-1234-5678'), true);
  assert.equal(same('', 'none'), true);
  assert.equal(same('01012345678', '01112345678'), false);
  assert.equal(same('01012345678', ''), false);
  assert.equal(same(undefined, ''), false);
  assert.equal(same('01012345678', undefined), false);
});
