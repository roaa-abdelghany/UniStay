'use strict';
// Expiry of approvals and removal of identity documents (lib/verification.js), against in-memory
// stand-ins for Firestore and Storage. As in the Admin SDK, a transaction holds the documents it
// has read: another write to one of them waits until the transaction ends.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  RETENTION_DAYS, approvalEnd, expireApproval, expireApprovals, removeDocuments, removeOldDocuments,
  removeUnsentDocuments, dailyUpkeep, dateApprovals,
} = require('../lib/verification');

const DAY = 24 * 60 * 60 * 1000;
const HOUR = 60 * 60 * 1000;
const NOW = Date.UTC(2027, 0, 15, 1);
const ago = (days) => NOW - days * DAY;

// ---------------------------------------------------------------- stand-ins

const compare = {
  '==': (a, b) => a === b,
  '>': (a, b) => typeof a === typeof b && a > b,
  '>=': (a, b) => typeof a === typeof b && a >= b,
  '<=': (a, b) => typeof a === typeof b && a <= b,
  in: (a, b) => b.includes(a),
};
const stamp = (ms) => ({ toMillis: () => ms });
const tick = () => new Promise((resolve) => setImmediate(resolve));

function fakeDb() {
  const docs = new Map(); // path -> { data, updated }
  const locks = new Map(); // path -> promise that settles when the holder ends
  const db = {
    /** The server's clock: the updateTime of every write. */
    clock: NOW,
    writes: [],
    transactions: 0,
  };
  const apply = (path, data, merge, at) => {
    const old = docs.get(path);
    docs.set(path, { data: merge && old ? { ...old.data, ...data } : { ...data }, updated: at ?? db.clock });
    db.writes.push(path);
  };
  const snapshot = (path) => {
    const doc = docs.get(path);
    const data = doc && structuredClone(doc.data);
    return {
      id: path.split('/').pop(),
      ref: ref(path),
      exists: !!doc,
      updateTime: doc && stamp(doc.updated),
      data: () => data,
      get: (key) => data && data[key],
    };
  };
  function ref(path) {
    return { path, id: path.split('/').pop(), get: async () => snapshot(path) };
  }
  const query = (collection, { filters = [], order = null, size = Infinity, after = null } = {}) => {
    const next = (change) => query(collection, { filters, order, size, after, ...change });
    const key = (path) => [order ? docs.get(path)?.data[order] : 0, path];
    const less = (a, b) => (a[0] === b[0] ? a[1] < b[1] : a[0] < b[0]);
    return {
      where: (field, op, value) => next({ filters: [...filters, [field, op, value]] }),
      orderBy: (field) => next({ order: field }),
      limit: (n) => next({ size: n }),
      select: () => next({}),
      // The position is taken from the snapshot, as the real cursor is.
      startAfter: (last) => next({ after: [order ? last.get(order) : 0, last.ref.path] }),
      get: async () => ({
        docs: [...docs.keys()]
          .filter((p) => p.startsWith(`${collection}/`) && !p.slice(collection.length + 1).includes('/'))
          .filter((p) => filters.every(([f, op, v]) => compare[op](docs.get(p).data[f], v)))
          .filter((p) => !after || less(after, key(p)))
          .sort((a, b) => (less(key(a), key(b)) ? -1 : 1))
          .slice(0, size)
          .map(snapshot),
      }),
    };
  };
  Object.assign(db, {
    doc: ref,
    collection: (name) => query(name),
    async runTransaction(body) {
      db.transactions += 1;
      const held = [];
      const writes = [];
      const get = async (target) => {
        while (locks.has(target.path)) await locks.get(target.path);
        let release;
        locks.set(target.path, new Promise((resolve) => (release = resolve)));
        held.push([target.path, release]);
        return snapshot(target.path);
      };
      const unlock = () => {
        for (const [path, release] of held.splice(0)) {
          locks.delete(path);
          release();
        }
      };
      try {
        const result = await body({
          get,
          getAll: async (...targets) => {
            const found = [];
            for (const t of targets) found.push(await get(t));
            return found;
          },
          set: (r, data) => writes.push([r.path, data, false]),
          update: (r, data) => {
            assert.ok(docs.has(r.path), `${r.path} does not exist`);
            writes.push([r.path, data, true]);
          },
        });
        for (const [path, data, merge] of writes) apply(path, data, merge);
        return result;
      } finally {
        unlock();
      }
    },
    /** A client's write: it waits for a transaction that holds the document. */
    async submit(path, data) {
      while (locks.has(path)) await locks.get(path);
      apply(path, data, false);
    },
    put: (path, data, at) => apply(path, data, false, at),
    remove: (path) => docs.delete(path),
    read: (path) => docs.get(path) && structuredClone(docs.get(path).data),
    paths: (prefix) => [...docs.keys()].filter((p) => p.startsWith(prefix)),
  });
  return db;
}

function fakeBucket() {
  const files = new Map(); // name -> { timeCreated, generation }
  let generation = 0;
  const bucket = {
    /** Every deletion that removed a file. */
    deleted: [],
    listings: [],
    /** Called, and awaited, before each deletion. */
    beforeDelete: null,
    put(name, createdMs) {
      generation += 1;
      files.set(name, { timeCreated: new Date(createdMs).toISOString(), generation: String(generation) });
    },
    names: () => [...files.keys()].sort(),
    /** With a delimiter, the folders under the prefix come in place of their files. */
    async getFiles({ prefix, delimiter, maxResults = 1000, pageToken = 0, autoPaginate }) {
      assert.equal(autoPaginate, false);
      bucket.listings.push(prefix);
      const names = bucket.names().filter((n) => n.startsWith(prefix));
      const folder = (n) => delimiter && n.indexOf(delimiter, prefix.length) >= 0;
      const prefixes = [...new Set(
        names.filter(folder).map((n) => n.slice(0, n.indexOf(delimiter, prefix.length) + 1)),
      )];
      const all = [...prefixes.map((p) => ({ folder: p })), ...names.filter((n) => !folder(n)).map((name) => ({ name }))];
      const page = all.slice(pageToken, pageToken + maxResults);
      const next = pageToken + maxResults;
      return [
        page.filter((e) => e.name).map(({ name }) => ({ name, metadata: { ...files.get(name) } })),
        next < all.length ? { prefix, delimiter, maxResults, autoPaginate, pageToken: next } : null,
        { prefixes: page.filter((e) => e.folder).map((e) => e.folder) },
      ];
    },
    file: (name, options = {}) => ({
      async delete({ ignoreNotFound } = {}) {
        assert.ok(options.generation, `${name} is deleted by generation`);
        if (bucket.beforeDelete) await bucket.beforeDelete(name);
        const stored = files.get(name);
        if (!stored || stored.generation !== options.generation) {
          assert.ok(ignoreNotFound, `${name} was not found`);
          return;
        }
        files.delete(name);
        bucket.deleted.push(name);
      },
    }),
  };
  return bucket;
}

const path = (uid, name) => `verification_docs/${uid}/${name}`;

const record = (over = {}) => ({
  role: 'student',
  status: 'approved',
  fullName: 'Sam',
  documents: [],
  note: '',
  submittedAt: ago(42),
  reviewedAt: ago(41),
  reviewedBy: 'admin1',
  ...over,
});

/**
 * An account decided `days` ago on documents uploaded the day before, with a record written when it
 * was decided.
 */
function decided(db, bucket, uid, { days = 31, status = 'approved', files = ['a.jpg', 'b.jpg'], ...over } = {}) {
  const documents = files.map((f) => path(uid, f));
  for (const name of documents) bucket.put(name, ago(days + 1));
  db.put(`verifications/${uid}`, record({
    status, documents, submittedAt: ago(days + 1), reviewedAt: ago(days), ...over,
  }), over.reviewedAt ?? ago(days));
  return documents;
}

/** The record a new submission replaces the old one with. */
const submission = (uid, ...files) => record({
  status: 'pending', documents: files.map((f) => path(uid, f)), submittedAt: NOW, reviewedAt: 0, reviewedBy: '',
});

const profile = (db, uid) => db.put(`users/${uid}`, { name: 'Sam', role: 'student' });
const notices = (db, uid) => db.paths(`users/${uid}/notifications/`);

// ---------------------------------------------------------------- when an approval ends

test("a student's approval ends at the start in Cairo of the next 1 October at least 60 days away", () => {
  // 1 October is in Cairo's summer time (UTC+3), so it begins at 21:00 UTC the day before.
  const october = (year) => Date.UTC(year, 8, 30, 21);
  // The same cases are in packages/unistay_domain/test/verification_test.dart.
  const cases = [
    [Date.UTC(2026, 0, 15, 12), 2026],
    [Date.UTC(2026, 5, 30, 12), 2026],
    [Date.UTC(2026, 7, 2, 12), 2026],
    [Date.UTC(2026, 7, 3, 12), 2027],
    [Date.UTC(2026, 7, 2, 20, 59, 59), 2026],
    [Date.UTC(2026, 7, 2, 21), 2027],
    [Date.UTC(2026, 8, 30, 12), 2027],
    [Date.UTC(2026, 9, 1, 12), 2027],
    [Date.UTC(2026, 10, 30, 12), 2027],
    [Date.UTC(2026, 11, 31, 22, 30), 2027],
    [Date.UTC(2027, 7, 2, 12), 2027],
    [Date.UTC(2027, 7, 3, 12), 2028],
    [Date.UTC(2028, 7, 2, 12), 2028],
  ];
  for (const [at, year] of cases) {
    assert.equal(approvalEnd('student', at), october(year), new Date(at).toISOString());
  }
});

test("a landlord's approval does not end", () => {
  assert.equal(approvalEnd('landlord', NOW), 0);
});

// ---------------------------------------------------------------- expiry

test('an approval whose end has come expires, with one notice; the decision date and documents stay', async () => {
  const db = fakeDb();
  profile(db, 's');
  const before = record({ expiresAt: NOW, documents: [path('s', 'a.jpg')] });
  db.put('verifications/s', before, before.reviewedAt);
  assert.deepEqual(await expireApprovals(db, NOW), { expired: 1, failed: [] });
  assert.deepEqual(db.read('verifications/s'), { ...before, status: 'expired', reviewedBy: 'system' });
  const [notice, ...others] = notices(db, 's');
  assert.equal(others.length, 0);
  const entry = db.read(notice);
  assert.equal(entry.code, 'verification_expired');
  assert.equal(entry.type, 'match');
  assert.equal(entry.read, false);
  assert.match(entry.body, /expired/);
});

test('nothing else expires: a later end, none, or another status', async () => {
  const db = fakeDb();
  const kept = {
    later: record({ expiresAt: NOW + 1 }),
    never: record({ expiresAt: 0 }),
    absent: record(),
    pending: record({ status: 'pending', expiresAt: ago(1) }),
    revoked: record({ status: 'revoked', expiresAt: ago(1) }),
    rejected: record({ status: 'rejected', expiresAt: ago(1) }),
    resubmit: record({ status: 'resubmit', expiresAt: ago(1) }),
    expired: record({ status: 'expired', expiresAt: ago(1), reviewedBy: 'system' }),
  };
  for (const [uid, data] of Object.entries(kept)) {
    profile(db, uid);
    db.put(`verifications/${uid}`, data);
  }
  db.writes.length = 0;
  assert.deepEqual(await expireApprovals(db, NOW), { expired: 0, failed: [] });
  assert.deepEqual(db.writes, []);
  // Nor when asked directly, for an account without a record among them.
  for (const uid of [...Object.keys(kept), 'nobody']) assert.equal(await expireApproval(db, uid, NOW), false, uid);
  assert.deepEqual(db.writes, []);
});

test('expiry is safe to repeat and to run twice at once: one change and one notice', async () => {
  const db = fakeDb();
  profile(db, 's');
  db.put('verifications/s', record({ expiresAt: ago(1) }), ago(41));
  const both = await Promise.all([expireApprovals(db, NOW), expireApprovals(db, NOW)]);
  assert.equal(both[0].expired + both[1].expired, 1);
  assert.equal(notices(db, 's').length, 1);
  // A notice the account has deleted since is not written again.
  db.remove(notices(db, 's')[0]);
  db.writes.length = 0;
  assert.deepEqual(await expireApprovals(db, NOW + DAY), { expired: 0, failed: [] });
  assert.deepEqual(db.writes, []);
});

test('a newer decision made after the job found the record is not overwritten', async () => {
  for (const newer of [
    record({ expiresAt: NOW + 300 * DAY, reviewedAt: NOW }),
    record({ expiresAt: 0, reviewedAt: NOW }),
    record({ status: 'revoked', note: 'No', reviewedAt: NOW }),
    submission('s', 'new.jpg'),
  ]) {
    const db = fakeDb();
    profile(db, 's');
    db.put('verifications/s', record({ expiresAt: ago(1) }), ago(41));
    // Between the query and the transaction.
    const run = db.runTransaction.bind(db);
    db.runTransaction = (body) => {
      db.put('verifications/s', newer);
      return run(body);
    };
    assert.deepEqual(await expireApprovals(db, NOW), { expired: 0, failed: [] });
    assert.deepEqual(db.read('verifications/s'), newer);
    assert.equal(notices(db, 's').length, 0);
  }
});

test('a decision written while an expiry is under way waits for it and stands', async () => {
  const db = fakeDb();
  profile(db, 's');
  db.put('verifications/s', record({ expiresAt: ago(1) }), ago(41));
  const newer = record({ expiresAt: NOW + 300 * DAY, reviewedAt: NOW });
  const expiry = expireApproval(db, 's', NOW);
  await tick(); // the transaction holds the record by now
  await Promise.all([expiry, db.submit('verifications/s', newer)]);
  assert.equal(await expiry, true);
  assert.deepEqual(db.read('verifications/s'), newer);
});

test('an account without a profile expires without a notice, and more than a page all expire', async () => {
  const db = fakeDb();
  for (let i = 0; i < 650; i++) db.put(`verifications/u${i}`, record({ expiresAt: ago(1 + (i % 3)) }));
  assert.deepEqual(await expireApprovals(db, NOW), { expired: 650, failed: [] });
  assert.equal(db.paths('users/').length, 0);
  assert.equal(db.read('verifications/u649').status, 'expired');
});

// ---------------------------------------------------------------- document retention

test('30 days after any decision the documents go and the record no longer lists them', async () => {
  assert.equal(RETENTION_DAYS, 30);
  const db = fakeDb();
  const bucket = fakeBucket();
  const statuses = ['approved', 'rejected', 'resubmit', 'revoked', 'expired'];
  for (const status of statuses) decided(db, bucket, status, { status, days: 30 });
  assert.deepEqual(await removeOldDocuments(db, bucket, NOW), { accounts: 5, files: 10, failed: [] });
  assert.deepEqual(bucket.names(), []);
  for (const status of statuses) {
    const after = db.read(`verifications/${status}`);
    assert.deepEqual(after.documents, [], status);
    // Nothing else of the decision changes, and no field is added.
    assert.deepEqual(after, record({
      status, documents: [], submittedAt: ago(31), reviewedAt: ago(30),
    }), status);
  }
});

test('before the 30 days are over nothing is listed per account, removed or written', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  const files = decided(db, bucket, 's', { days: 30, reviewedAt: ago(30) + 1 });
  db.writes.length = 0;
  assert.deepEqual(await removeOldDocuments(db, bucket, NOW), { accounts: 0, files: 0, failed: [] });
  assert.equal(await removeDocuments(db, bucket, 's', NOW), 0);
  assert.deepEqual(bucket.names(), files);
  assert.deepEqual(db.writes, []);
});

test('a pending record is never touched, whatever its files and dates', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  decided(db, bucket, 'plain', { status: 'pending', reviewedAt: 0 });
  // Written by hand with a decision date: still waiting for a decision.
  decided(db, bucket, 'odd', { status: 'pending', days: 90 });
  // Files with no record at all: nothing was decided about them.
  bucket.put(path('nobody', 'a.jpg'), ago(500));
  const stored = bucket.names();
  db.writes.length = 0;
  assert.deepEqual(await removeOldDocuments(db, bucket, NOW), { accounts: 0, files: 0, failed: [] });
  for (const uid of ['plain', 'odd', 'nobody']) assert.equal(await removeDocuments(db, bucket, uid, NOW), 0, uid);
  assert.deepEqual(bucket.names(), stored);
  assert.deepEqual(db.writes, []);
});

test('only files created before the decision go: unlisted ones too, never one created since', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  decided(db, bucket, 's', { status: 'resubmit', files: ['listed.jpg'] });
  const at = db.read('verifications/s').reviewedAt;
  bucket.put(path('s', 'never-submitted.jpg'), at - 1);
  bucket.put(path('s', 'earlier/nested.jpg'), at - DAY);
  bucket.put(path('s', 'at-the-decision.jpg'), at);
  bucket.put(path('s', 'just-after.jpg'), at + 1);
  bucket.put(path('s', 'today.jpg'), NOW);
  // Another account whose id begins the same way, and other folders.
  bucket.put(path('s2', 'a.jpg'), ago(500));
  bucket.put('property_photos/s/a.jpg', ago(500));
  assert.deepEqual(await removeOldDocuments(db, bucket, NOW), { accounts: 1, files: 3, failed: [] });
  assert.deepEqual(bucket.names(), [
    'property_photos/s/a.jpg',
    path('s', 'at-the-decision.jpg'),
    path('s', 'just-after.jpg'),
    path('s', 'today.jpg'),
    path('s2', 'a.jpg'),
  ]);
  assert.deepEqual(db.read('verifications/s').documents, []);
});

test('a listed file that is newer than the decision stays listed, and so does a plain name', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  decided(db, bucket, 's', { files: ['old.jpg'] });
  const newer = path('s', 'newer.jpg');
  bucket.put(newer, ago(1));
  db.put('verifications/s', {
    ...db.read('verifications/s'),
    documents: [path('s', 'old.jpg'), newer, 'National ID'],
  }, ago(31));
  await removeOldDocuments(db, bucket, NOW);
  assert.deepEqual(db.read('verifications/s').documents, [newer, 'National ID']);
  assert.deepEqual(bucket.names(), [newer]);
  // Nothing is left to do: the next run writes and deletes nothing.
  db.writes.length = 0;
  const transactions = db.transactions;
  assert.deepEqual(await removeOldDocuments(db, bucket, NOW + DAY), { accounts: 0, files: 0, failed: [] });
  assert.deepEqual(db.writes, []);
  assert.equal(db.transactions, transactions);
});

test('an expiry does not restart the 30 days', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  // Documents already due when the approval expires: the same run removes them.
  decided(db, bucket, 'due', { days: 200, expiresAt: ago(1) });
  // Decided 10 days ago, expiring now: due 20 days from now, not 30.
  const files = decided(db, bucket, 'young', { days: 10, files: ['c.jpg'], expiresAt: ago(1) });
  for (const uid of ['due', 'young']) profile(db, uid);
  assert.deepEqual(await dailyUpkeep(db, bucket, NOW), { expired: 2, accounts: 1, files: 2, unsent: 0 });
  assert.deepEqual(bucket.names(), files);
  assert.equal(db.read('verifications/young').reviewedAt, ago(10));
  assert.deepEqual(await dailyUpkeep(db, bucket, NOW + 20 * DAY - 1), { expired: 0, accounts: 0, files: 0, unsent: 0 });
  assert.deepEqual(await dailyUpkeep(db, bucket, NOW + 20 * DAY), { expired: 0, accounts: 1, files: 1, unsent: 0 });
  assert.deepEqual(bucket.names(), []);
});

test("an administrator's clock that runs ahead does not reach files uploaded after the decision", async () => {
  const ahead = 6 * HOUR;
  for (const expiresAt of [undefined, ago(1)]) {
    const db = fakeDb();
    const bucket = fakeBucket();
    const [old] = decided(db, bucket, 's', { days: 40, files: ['old.jpg'] });
    // The server stored the decision 40 days ago; the device called it six hours later.
    db.put('verifications/s', {
      ...db.read('verifications/s'), reviewedAt: ago(40) + ahead, ...(expiresAt ? { expiresAt } : {}),
    }, ago(40));
    const since = path('s', 'uploaded-an-hour-after.jpg');
    bucket.put(since, ago(40) + HOUR);
    // Twice: the job's own writes move the record's time, not the decision's.
    for (const at of [NOW, NOW + DAY]) {
      await expireApprovals(db, at);
      await removeOldDocuments(db, bucket, at);
      assert.equal(db.read('verifications/s').reviewedAt, ago(40), `${expiresAt}`);
    }
    assert.deepEqual(bucket.names(), [since]);
    assert.ok(!bucket.names().includes(old));
  }
});

test('a submission stored after the job found the record stops it: nothing is removed', async () => {
  // With new files, and naming files that were uploaded before the decision.
  for (const named of [['new.jpg'], ['a.jpg', 'orphan.jpg']]) {
    const db = fakeDb();
    const bucket = fakeBucket();
    decided(db, bucket, 's', { status: 'resubmit' });
    bucket.put(path('s', 'orphan.jpg'), ago(40));
    const run = db.runTransaction.bind(db);
    db.runTransaction = (body) => {
      bucket.put(path('s', 'new.jpg'), NOW);
      db.put('verifications/s', submission('s', ...named));
      return run(body);
    };
    const stored = ['a.jpg', 'b.jpg', 'new.jpg', 'orphan.jpg'].map((f) => path('s', f));
    assert.deepEqual(await removeOldDocuments(db, bucket, NOW), { accounts: 0, files: 0, failed: [] });
    assert.deepEqual(bucket.names(), stored);
    assert.deepEqual(db.read('verifications/s'), submission('s', ...named));
  }
});

test('a submission arriving while files are being deleted loses nothing and is not overwritten', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  decided(db, bucket, 's', { status: 'rejected' });
  const next = submission('s', 'new-1.jpg', 'new-2.jpg');
  let stored;
  let storedDuringJob = false;
  bucket.beforeDelete = async () => {
    bucket.beforeDelete = null;
    // The account uploads its new files, then sends the record, which the transaction holds.
    bucket.put(path('s', 'new-1.jpg'), NOW);
    bucket.put(path('s', 'new-2.jpg'), NOW);
    stored = db.submit('verifications/s', next).then(() => (storedDuringJob = bucket.deleted.length < 2));
    await tick();
  };
  assert.deepEqual(await removeOldDocuments(db, bucket, NOW), { accounts: 1, files: 2, failed: [] });
  await stored;
  assert.equal(storedDuringJob, false);
  assert.deepEqual(bucket.names(), [path('s', 'new-1.jpg'), path('s', 'new-2.jpg')]);
  assert.deepEqual(db.read('verifications/s'), next);
  // And the next run leaves the pending record alone.
  await removeOldDocuments(db, bucket, NOW + 100 * DAY);
  assert.deepEqual(bucket.names(), [path('s', 'new-1.jpg'), path('s', 'new-2.jpg')]);
});

test('with more files than one transaction takes, a submission in between stops the rest', async () => {
  for (const interrupted of [false, true]) {
    const db = fakeDb();
    const bucket = fakeBucket();
    const files = Array.from({ length: 250 }, (_, i) => `f${String(i).padStart(3, '0')}.jpg`);
    decided(db, bucket, 's', { status: 'resubmit', files });
    let waiting;
    if (interrupted) {
      bucket.beforeDelete = async () => {
        bucket.beforeDelete = null;
        // Queued behind the first transaction, so stored before the second reads the record.
        bucket.put(path('s', 'new.jpg'), NOW);
        waiting = db.submit('verifications/s', submission('s', 'new.jpg'));
      };
    }
    assert.equal(await removeDocuments(db, bucket, 's', NOW), interrupted ? 100 : 250);
    await waiting;
    assert.equal(bucket.names().length, interrupted ? 151 : 0);
    if (interrupted) assert.deepEqual(db.read('verifications/s'), submission('s', 'new.jpg'));
    else assert.deepEqual(db.read('verifications/s').documents, []);
  }
});

test('a file stored again under the same name between the listing and the deletion is kept', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  const [a] = decided(db, bucket, 's', { files: ['a.jpg'] });
  bucket.beforeDelete = async () => {
    bucket.beforeDelete = null;
    bucket.put(a, NOW);
  };
  await removeDocuments(db, bucket, 's', NOW);
  assert.deepEqual(bucket.names(), [a]);
  assert.deepEqual(bucket.deleted, []);
});

test('a failed deletion keeps the record listing the files, stops no other account, and is retried', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  const stuck = decided(db, bucket, 'a');
  decided(db, bucket, 'b', { days: 32 });
  profile(db, 'a');
  db.put('verifications/e', record({ expiresAt: ago(1) }), ago(41));
  bucket.beforeDelete = async (name) => {
    if (name === stuck[1]) throw new Error('unavailable');
  };
  await assert.rejects(dailyUpkeep(db, bucket, NOW), /incomplete: 1 account/);
  // The other account and the expiry were done.
  assert.deepEqual(db.read('verifications/b').documents, []);
  assert.equal(db.read('verifications/e').status, 'expired');
  assert.deepEqual(db.read('verifications/a').documents, stuck);
  assert.deepEqual(bucket.names(), [stuck[1]]);

  bucket.beforeDelete = null;
  assert.deepEqual(await dailyUpkeep(db, bucket, NOW), { expired: 0, accounts: 1, files: 1, unsent: 0 });
  assert.deepEqual(db.read('verifications/a').documents, []);
});

test('documents go only after the step before removal has run, and stay when it fails', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  const documents = decided(db, bucket, 's');
  const seen = [];
  const failing = async (uid) => {
    seen.push([uid, bucket.names().length]);
    throw new Error('unavailable');
  };
  await assert.rejects(dailyUpkeep(db, bucket, NOW, failing), /incomplete: 1 account/);
  assert.deepEqual(bucket.names(), documents);
  assert.deepEqual(db.read('verifications/s').documents, documents);

  const working = async (uid) => seen.push([uid, bucket.names().length]);
  assert.deepEqual(await dailyUpkeep(db, bucket, NOW, working), { expired: 0, accounts: 1, files: 2, unsent: 0 });
  assert.deepEqual(seen, [['s', 2], ['s', 2]]);
});

test('a record still listing files that are gone is cleared by the next run', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  db.put('verifications/s', record({ documents: [path('s', 'gone.jpg')] }), ago(41));
  assert.deepEqual(await removeOldDocuments(db, bucket, NOW), { accounts: 0, files: 0, failed: [] });
  assert.deepEqual(db.read('verifications/s').documents, []);
});

test('more files and records than one page are all dealt with', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  for (let i = 0; i < 320; i++) decided(db, bucket, `u${i}`, { days: 31 + i, files: ['a.jpg', 'b.jpg'] });
  assert.deepEqual(await removeOldDocuments(db, bucket, NOW), { accounts: 320, files: 640, failed: [] });
  assert.deepEqual(bucket.names(), []);
});

test('accounts are listed one at a time, never all their files at once', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  for (const uid of ['a', 'b']) decided(db, bucket, uid);
  const asked = [];
  const list = bucket.getFiles;
  bucket.getFiles = (query) => {
    asked.push([query.prefix, query.delimiter ?? '']);
    return list(query);
  };
  await dailyUpkeep(db, bucket, NOW);
  assert.deepEqual(bucket.names(), []);
  assert.deepEqual(asked.filter(([prefix, delimiter]) => prefix === 'verification_docs/' && !delimiter), []);
});

test('an account that takes too long is left for the next run, and the others are still done', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  const many = Array.from({ length: 250 }, (_, i) => `f${String(i).padStart(3, '0')}.jpg`);
  // The older decision, so the first the job takes.
  decided(db, bucket, 'huge', { days: 90, files: many });
  decided(db, bucket, 'small');
  // Each deletion of the large account's files takes a second; the others take none.
  let time = 0;
  bucket.beforeDelete = async (name) => {
    if (name.startsWith(path('huge', ''))) time += 1000;
  };
  const limits = { clock: () => time, accountMs: 30 * 1000 };
  assert.deepEqual(await removeOldDocuments(db, bucket, NOW, undefined, limits), {
    accounts: 2, files: 102, failed: [],
  });
  assert.equal(bucket.names().length, 150);
  assert.ok(bucket.names().every((n) => n.startsWith(path('huge', ''))));
  // Its record still lists the files until all are gone; later runs finish.
  assert.equal(db.read('verifications/huge').documents.length, 250);
  await removeOldDocuments(db, bucket, NOW, undefined, limits);
  assert.equal(bucket.names().length, 50);
  await removeOldDocuments(db, bucket, NOW, undefined, limits);
  assert.deepEqual(bucket.names(), []);
  assert.deepEqual(db.read('verifications/huge').documents, []);
});

test('a job past its end takes no further account', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  decided(db, bucket, 's');
  bucket.put(path('nobody', 'a.jpg'), ago(500));
  const late = { clock: () => 10, until: 10 };
  assert.deepEqual(await removeOldDocuments(db, bucket, NOW, undefined, late), { accounts: 0, files: 0, failed: [] });
  assert.deepEqual(await removeUnsentDocuments(db, bucket, NOW, late), { files: 0, failed: [] });
  assert.equal(bucket.names().length, 3);
});

// ---------------------------------------------------------------- files no decision covers

test('files never sent are deleted 30 days after their upload, and not before', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  // No record at all.
  bucket.put(path('never', 'old.jpg'), ago(31));
  bucket.put(path('never', 'young.jpg'), ago(30) + 1);
  // Uploaded after the decision and not sent since.
  decided(db, bucket, 'later', { days: 100, files: [] });
  bucket.put(path('later', 'after.jpg'), ago(99));
  bucket.put(path('later', 'recent.jpg'), ago(2));
  assert.deepEqual(await dailyUpkeep(db, bucket, NOW), { expired: 0, accounts: 0, files: 0, unsent: 2 });
  assert.deepEqual(bucket.names(), [path('later', 'recent.jpg'), path('never', 'young.jpg')]);
});

test('a file a pending record names is never deleted; others of that account are, once old', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  bucket.put(path('s', 'named.jpg'), ago(500));
  bucket.put(path('s', 'left-over.jpg'), ago(500));
  bucket.put(path('s', 'new.jpg'), ago(1));
  db.put('verifications/s', submission('s', 'named.jpg'), ago(500));
  assert.deepEqual(await removeUnsentDocuments(db, bucket, NOW), { files: 1, failed: [] });
  assert.deepEqual(bucket.names(), [path('s', 'named.jpg'), path('s', 'new.jpg')]);
});

test('what was there at a decision keeps the time that decision gives it', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  // Uploaded 60 days ago, decided 10 days ago: the retention removes them 20 days from now.
  const files = decided(db, bucket, 's', { days: 10 });
  bucket.put(path('s', 'unlisted.jpg'), ago(60));
  for (const name of files) bucket.put(name, ago(60));
  assert.deepEqual(await removeUnsentDocuments(db, bucket, NOW), { files: 0, failed: [] });
  assert.equal(bucket.names().length, 3);
  assert.deepEqual(await dailyUpkeep(db, bucket, NOW + 20 * DAY), { expired: 0, accounts: 1, files: 3, unsent: 0 });
});

test('a submission stored after the files were listed keeps those it names', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  bucket.put(path('s', 'a.jpg'), ago(40));
  bucket.put(path('s', 'b.jpg'), ago(40));
  const run = db.runTransaction.bind(db);
  db.runTransaction = (body) => {
    db.put('verifications/s', submission('s', 'a.jpg'));
    return run(body);
  };
  assert.deepEqual(await removeUnsentDocuments(db, bucket, NOW), { files: 1, failed: [] });
  assert.deepEqual(bucket.names(), [path('s', 'a.jpg')]);
});

test('unsent files: every page and account is dealt with, and a failure stops no other', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  for (let i = 0; i < 250; i++) bucket.put(path('big', `f${String(i).padStart(3, '0')}.jpg`), ago(31 + (i % 2) * -29));
  for (const uid of ['a', 'stuck', 'z']) bucket.put(path(uid, 'a.jpg'), ago(40));
  bucket.beforeDelete = async (name) => {
    if (name === path('stuck', 'a.jpg')) throw new Error('unavailable');
  };
  assert.deepEqual(await removeUnsentDocuments(db, bucket, NOW), { files: 127, failed: ['stuck'] });
  assert.equal(bucket.names().length, 126);
});

// ---------------------------------------------------------------- approvals from before

test('approved students without an end get one, after a report that writes nothing', async () => {
  const db = fakeDb();
  const end = approvalEnd('student', NOW);
  const records = {
    plain: record(),
    zero: record({ expiresAt: 0 }),
    dated: record({ expiresAt: NOW + DAY }),
    landlord: record({ role: 'landlord' }),
    pending: record({ status: 'pending', reviewedAt: 0 }),
    revoked: record({ status: 'revoked' }),
  };
  for (const [uid, data] of Object.entries(records)) db.put(`verifications/${uid}`, data, ago(41));
  db.writes.length = 0;
  assert.equal(await dateApprovals(db, { now: NOW, apply: false }), 2);
  assert.deepEqual(db.writes, []);
  assert.equal(await dateApprovals(db, { now: NOW }), 2);
  for (const uid of ['plain', 'zero']) {
    assert.deepEqual(db.read(`verifications/${uid}`), { ...records[uid], expiresAt: end }, uid);
  }
  for (const uid of ['dated', 'landlord', 'pending', 'revoked']) {
    assert.deepEqual(db.read(`verifications/${uid}`), records[uid], uid);
  }
  assert.equal(await dateApprovals(db, { now: NOW }), 0);
});

// ---------------------------------------------------------------- settled records

/** The ids of the records the database is asked for, by a query or one at a time. */
function recordReads(db) {
  const read = [];
  const { doc, collection } = db;
  const query = (q) => ({
    ...q,
    ...Object.fromEntries(['where', 'orderBy', 'limit', 'select', 'startAfter'].map(
      (step) => [step, (...a) => query(q[step](...a))],
    )),
    get: async () => {
      const found = await q.get();
      read.push(...found.docs.map((d) => d.id));
      return found;
    },
  });
  db.collection = (name) => (name === 'verifications' ? query(collection(name)) : collection(name));
  db.doc = (path) => {
    const ref = doc(path);
    if (!path.startsWith('verifications/')) return ref;
    return { ...ref, get: async () => (read.push(ref.id), ref.get()) };
  };
  return read;
}

/** Records with nothing left to do: expired or decided long ago, their files gone. */
function settled(db) {
  db.put('verifications/expired-before', record({ status: 'expired', expiresAt: ago(100), reviewedAt: ago(400) }), ago(400));
  db.put('verifications/rejected-before', record({ status: 'rejected', reviewedAt: ago(200) }), ago(200));
  db.put('verifications/approved-landlord', record({ role: 'landlord', reviewedAt: ago(90) }), ago(90));
}

test('a day reads no settled record, and still expires and deletes what is due', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  settled(db);
  profile(db, 'due');
  db.put('verifications/due', record({ expiresAt: ago(1), reviewedAt: ago(5) }), ago(5));
  // Decided long ago, outside the days looked at, with a file still there: its folder leads to it.
  decided(db, bucket, 'forgotten', { days: 300 });
  const read = recordReads(db);
  assert.deepEqual(await dailyUpkeep(db, bucket, NOW), { expired: 1, accounts: 1, files: 2, unsent: 0 });
  assert.deepEqual([...new Set(read)].sort(), ['due', 'forgotten']);
  assert.deepEqual(db.read('verifications/forgotten').documents, []);
  // The next day there is nothing left to read.
  read.length = 0;
  assert.deepEqual(await dailyUpkeep(db, bucket, NOW + DAY), { expired: 0, accounts: 0, files: 0, unsent: 0 });
  assert.deepEqual(read, []);
});

test('on the first of a month every decided record is looked at, so nothing stays listed', async () => {
  const db = fakeDb();
  const bucket = fakeBucket();
  settled(db);
  db.put('verifications/stale', record({ documents: [path('stale', 'gone.jpg')], reviewedAt: ago(300) }), ago(300));
  await removeOldDocuments(db, bucket, NOW);
  assert.deepEqual(db.read('verifications/stale').documents, [path('stale', 'gone.jpg')]);
  // 1 February 2027, early in Cairo.
  const read = recordReads(db);
  await removeOldDocuments(db, bucket, Date.UTC(2027, 1, 1, 1));
  assert.deepEqual(db.read('verifications/stale').documents, []);
  assert.equal(new Set(read).size, 4);
});
