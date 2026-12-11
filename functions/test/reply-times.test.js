'use strict';
// Landlords' typical reply times (lib/reply-times.js), against a small stand-in for Firestore whose
// transactions run one after another.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  MIN_SAMPLES, MAX_SAMPLES, MAX_MINUTES, median, recordMessageReply, recordBookingAnswer, removeReplyTimes,
} = require('../lib/reply-times');

const MINUTE = 60000;
const NOON = Date.UTC(2027, 2, 1, 10);

function fakeDb() {
  const docs = new Map(); // path -> { data, createdAt }
  const snapshot = (path) => {
    const doc = docs.get(path);
    return {
      id: path.split('/').pop(),
      ref: ref(path),
      exists: !!doc,
      createTime: doc && { toMillis: () => doc.createdAt },
      data: () => doc && { ...doc.data },
      get: (key) => doc && doc.data[key],
    };
  };
  const query = (collection, { filters = [], order, size = Infinity } = {}) => {
    const run = () => {
      const found = [...docs.keys()]
        .filter((p) => p.startsWith(`${collection}/`) && !p.slice(collection.length + 1).includes('/'))
        .filter((p) => filters.every(([key, value]) => docs.get(p).data[key] === value));
      if (order) found.sort((a, b) => (docs.get(b).data[order] - docs.get(a).data[order]));
      return { docs: found.slice(0, size).map(snapshot) };
    };
    const next = (change) => query(collection, { filters, order, size, ...change });
    return {
      where: (key, op, value) => next({ filters: [...filters, [key, value]] }),
      // Newest first is the only order asked for.
      orderBy: (key, direction) => {
        assert.equal(direction, 'desc');
        return next({ order: key });
      },
      limit: (n) => next({ size: n }),
      run,
      get: async () => run(),
    };
  };
  function ref(path) {
    return { path, get: async () => snapshot(path) };
  }
  let queue = Promise.resolve();
  return {
    doc: ref,
    collection: (name) => query(name),
    runTransaction(body) {
      const run = queue.then(async () => {
        const writes = [];
        const result = await body({
          get: async (target) => {
            assert.equal(writes.length, 0, 'a transaction reads before it writes');
            return target.run ? target.run() : snapshot(target.path);
          },
          set: (r, data) => writes.push(() => docs.set(r.path, { data: { ...data }, createdAt: 0 })),
          delete: (r) => writes.push(() => docs.delete(r.path)),
        });
        writes.forEach((apply) => apply());
        return result;
      });
      queue = run.catch(() => {});
      return run;
    },
    recursiveDelete: async (r) => {
      for (const path of [...docs.keys()]) {
        if (path === r.path || path.startsWith(`${r.path}/`)) docs.delete(path);
      }
    },
    put: (path, data, createdAt = 0) => docs.set(path, { data: { ...data }, createdAt }),
    read: (path) => docs.get(path) && { ...docs.get(path).data },
    paths: (prefix) => [...docs.keys()].filter((p) => p.startsWith(prefix)),
    snapshot,
  };
}

/** A database with landlord `l` and a way to send a message at a minute after NOON. */
function chat() {
  const db = fakeDb();
  db.put('roles/l', { role: 'landlord' });
  db.put('roles/s', { role: 'student' });
  let n = 0;
  const send = (from, minute, threadId = 'p__l__s') => {
    n += 1;
    const id = `m${n}`;
    const peer = threadId.split('__').slice(1).find((uid) => uid !== from);
    const at = NOON + minute * MINUTE;
    db.put(`messages/${id}`, { threadId, senderId: from, receiverId: peer, createdAt: at }, at);
    return db.snapshot(`messages/${id}`);
  };
  return { db, send };
}

const kept = (db, uid = 'l') => db.read(`replyTimes/${uid}/samples/recent`)?.list ?? {};
const samplesOf = (db, uid = 'l') => Object.values(kept(db, uid)).map((s) => s.minutes).sort((a, b) => a - b);

const answer = (db, id, minutes, over = {}) =>
  recordBookingAnswer(db, {
    bookingId: id,
    before: { status: 'Pending' },
    after: { status: 'Accepted', updatedBy: 'l', landlordId: 'l', studentId: 's', ...over },
    askedAtMs: NOON,
    answeredAtMs: NOON + minutes * MINUTE,
  });

test('the median is the middle value, or the mean of the middle two', () => {
  assert.equal(median([9, 1, 5]), 5);
  assert.equal(median([4, 1, 100, 7]), 6);
  assert.equal(median([3]), 3);
});

test('an answer counts from the first of the unanswered messages, once', async () => {
  const { db, send } = chat();
  send('s', 0);
  send('s', 20);
  const reply = send('l', 45);
  assert.equal(await recordMessageReply(db, reply), true);
  assert.deepEqual(samplesOf(db), [45]);
  // Delivered again.
  assert.equal(await recordMessageReply(db, reply), false);
  // A further message of the landlord answers nothing.
  assert.equal(await recordMessageReply(db, send('l', 50)), false);
  assert.deepEqual(samplesOf(db), [45]);
});

test('a conversation counts once for each day it was asked in', async () => {
  const { db, send } = chat();
  send('s', 0);
  await recordMessageReply(db, send('l', 30));
  send('s', 31);
  assert.equal(await recordMessageReply(db, send('l', 32)), false);
  send('s', 24 * 60);
  assert.equal(await recordMessageReply(db, send('l', 24 * 60 + 10)), true);
  assert.deepEqual(samplesOf(db), [10, 30]);
  // The ids do not name the student.
  assert.ok(Object.keys(kept(db)).every((id) => !id.includes('__')));
});

test('a message of a student, or one that starts a conversation, counts nothing', async () => {
  const { db, send } = chat();
  assert.equal(await recordMessageReply(db, send('l', 0)), false);
  assert.equal(await recordMessageReply(db, send('s', 5)), false);
  assert.deepEqual(db.paths('replyTimes/'), []);
});

test('only an owner’s first answer to a pending request counts', async () => {
  const db = fakeDb();
  assert.equal(await answer(db, 'by-student', 5, { status: 'Cancelled', updatedBy: 's' }), false);
  assert.equal(await answer(db, 'by-system', 5, { status: 'Rejected', updatedBy: 'system' }), false);
  assert.equal(await answer(db, 'rescheduled', 5, { status: 'Pending' }), false);
  assert.equal(await recordBookingAnswer(db, {
    bookingId: 'cancel-later',
    before: { status: 'Accepted' },
    after: { status: 'Cancelled', updatedBy: 'l', landlordId: 'l' },
    askedAtMs: NOON,
    answeredAtMs: NOON + MINUTE,
  }), false);
  for (const [i, status] of ['Accepted', 'Rejected', 'Cancelled'].entries()) {
    assert.equal(await answer(db, `b${i}`, 60 * (i + 1), { status }), true);
  }
  assert.equal(await answer(db, 'b0', 999), false);
  assert.deepEqual(samplesOf(db), [60, 120, 180]);
});

test('the figure is written only with enough answers, from the newest of them', async () => {
  const db = fakeDb();
  for (let i = 1; i < MIN_SAMPLES; i++) await answer(db, `b${i}`, i);
  assert.equal(db.read('replyTimes/l'), undefined);
  await answer(db, `b${MIN_SAMPLES}`, MIN_SAMPLES);
  assert.deepEqual(db.read('replyTimes/l'), { minutes: 3, count: MIN_SAMPLES });

  for (let i = MIN_SAMPLES + 1; i <= MAX_SAMPLES + 10; i++) await answer(db, `b${i}`, i);
  assert.equal(samplesOf(db).length, MAX_SAMPLES);
  assert.equal(samplesOf(db)[0], 11);
  assert.deepEqual(db.read('replyTimes/l'), { minutes: 36, count: MAX_SAMPLES });
  // One older than all that are kept is not stored.
  await answer(db, 'late', 1);
  assert.equal(kept(db).b_late, undefined);
});

/** Counts the documents the database is asked for: one for each read, one for each query result. */
function counting(db) {
  const reads = { documents: 0 };
  const { doc, collection, runTransaction } = db;
  const counted = (target) => {
    if (target.run) {
      const query = {
        ...target,
        run: () => {
          const result = target.run();
          reads.documents += result.docs.length;
          return result;
        },
        get: async () => query.run(),
      };
      for (const step of ['where', 'orderBy', 'limit']) query[step] = (...a) => counted(target[step](...a));
      return query;
    }
    return { ...target, get: async () => ((reads.documents += 1), target.get()) };
  };
  db.doc = (path) => counted(doc(path));
  db.collection = (name) => counted(collection(name));
  db.runTransaction = (body) => runTransaction((tx) => body({
    ...tx,
    get: (target) => {
      // A reference's read is counted here; a query counts its results itself.
      if (!target.run) reads.documents += 1;
      return tx.get(target);
    },
  }));
  return reads;
}

test('a message that answers nothing reads a few messages, not the conversation', async () => {
  const { db, send } = chat();
  for (let i = 0; i < 40; i++) send(i % 2 ? 'l' : 's', i);
  send('l', 40);
  const again = send('l', 41);
  const reads = counting(db);
  assert.equal(await recordMessageReply(db, again), false);
  // The role, then the newest five.
  assert.equal(reads.documents, 6);
  // The role is not asked for again.
  await recordMessageReply(db, send('l', 42));
  assert.equal(reads.documents, 11);
});

test('many unanswered messages are looked for further back, up to the lookback', async () => {
  const { db, send } = chat();
  send('l', 0);
  for (let i = 1; i <= 12; i++) send('s', i);
  assert.equal(await recordMessageReply(db, send('l', 20)), true);
  assert.deepEqual(samplesOf(db), [19]);
});

test('counting a wait reads two documents however many are kept', async () => {
  const db = fakeDb();
  for (let i = 1; i <= MAX_SAMPLES; i++) await answer(db, `b${i}`, i);
  const reads = counting(db);
  await answer(db, 'one-more', 7);
  assert.equal(reads.documents, 2);
});

test('a wait is at least a minute and at most thirty days', async () => {
  const db = fakeDb();
  await answer(db, 'now', 0);
  await answer(db, 'ages', MAX_MINUTES * 3);
  assert.deepEqual(samplesOf(db), [1, MAX_MINUTES]);
});

test('nothing is written for a deleted account, and removal takes everything', async () => {
  const db = fakeDb();
  for (let i = 1; i <= MIN_SAMPLES; i++) await answer(db, `b${i}`, i);
  await removeReplyTimes(db, 'l');
  assert.deepEqual(db.paths('replyTimes/'), []);
  db.put('deletedAccounts/l', { deletedAt: 1 });
  assert.equal(await answer(db, 'late', 5), false);
  assert.deepEqual(db.paths('replyTimes/'), []);
});
