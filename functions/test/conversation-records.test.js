'use strict';
// Conversation records (lib/conversations.js) and their backfill, against a small stand-in for
// Firestore whose transactions run one after another, as Firestore serializes conflicting ones.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { FieldPath } = require('firebase-admin/firestore');
const {
  PREVIEW_LENGTH, syncConversation, onlyReadChanged, syncUnread, followNameInConversations,
  followListingInConversations,
} = require('../lib/conversations');
const { backfill } = require('../scripts/backfill-conversations');

const holds = (actual, op, value) => {
  if (op === 'array-contains') return Array.isArray(actual) && actual.includes(value);
  assert.equal(op, '==', `unsupported filter ${op}`);
  return actual === value;
};

function fakeDb(entries = {}) {
  const docs = new Map(Object.entries(entries));
  const ref = (path) => ({ path, get: async () => snapshot(path) });
  const snapshot = (path) => ({
    id: path.split('/').pop(),
    ref: ref(path),
    exists: docs.has(path),
    data: () => docs.has(path) && structuredClone(docs.get(path)),
    get: (key) => docs.get(path)?.[key],
  });
  const query = (name, { filters = [], order, size = Infinity, after = '' } = {}) => {
    const next = (change) => query(name, { filters, order, size, after, ...change });
    const run = () => {
      const found = [...docs.keys()]
        .filter((p) => p.startsWith(`${name}/`) && p > after)
        .filter((p) => filters.every(([key, op, value]) => holds(docs.get(p)[key], op, value)))
        .sort();
      if (order) {
        const [key, direction] = order;
        found.sort((a, b) => (docs.get(a)[key] - docs.get(b)[key]) * (direction === 'desc' ? -1 : 1));
      }
      return { docs: found.slice(0, size).map(snapshot) };
    };
    return {
      where: (key, op, value) => next({ filters: [...filters, [key, op, value]] }),
      // Ordering by id (a FieldPath) is the order the results come in anyway.
      orderBy: (key, direction) => next({ order: typeof key === 'string' ? [key, direction] : order }),
      limit: (n) => next({ size: n }),
      select: () => next({}),
      startAfter: (last) => next({ after: last.ref.path }),
      count: () => {
        const counted = () => ({ data: () => ({ count: run().docs.length }) });
        return { run: counted, get: async () => counted() };
      },
      run,
      get: async () => run(),
    };
  };
  let queue = Promise.resolve();
  const db = {
    /** Writes made by transactions, to tell a run that changed nothing. */
    writes: 0,
    transactions: 0,
    doc: ref,
    collection: (name) => query(name),
    runTransaction(body) {
      db.transactions += 1;
      const run = queue.then(async () => {
        const writes = [];
        const get = async (target) => {
          assert.equal(writes.length, 0, 'a transaction reads before it writes');
          return target.run ? target.run() : snapshot(target.path);
        };
        const result = await body({
          get,
          getAll: (...targets) => Promise.all(targets.map(get)),
          set: (r, data) => writes.push(() => docs.set(r.path, structuredClone(data))),
          update: (r, field, value) => writes.push(() => {
            assert.ok(docs.has(r.path), `${r.path} does not exist`);
            const next = structuredClone(docs.get(r.path));
            if (field instanceof FieldPath) {
              // One person's name or unread count.
              const [map, uid] = ['names', 'unread'].flatMap((m) => Object.keys(next[m] ?? {}).map((k) => [m, k]))
                .find(([m, k]) => new FieldPath(m, k).isEqual(field)) ?? [];
              assert.ok(uid, 'only a name or a count is written by field path');
              next[map][uid] = value;
            } else {
              Object.assign(next, field);
            }
            docs.set(r.path, next);
          }),
          delete: (r) => writes.push(() => docs.delete(r.path)),
        });
        db.writes += writes.length;
        writes.forEach((apply) => apply());
        return result;
      });
      queue = run.catch(() => {});
      return run;
    },
    put: (path, data) => docs.set(path, data),
    change: (path, data) => docs.set(path, { ...docs.get(path), ...data }),
    remove: (path) => docs.delete(path),
    read: (path) => docs.get(path) && structuredClone(docs.get(path)),
  };
  return db;
}

const THREAD = 'p__l__s';
const RECORD = `conversations/${THREAD}`;
const message = (from, createdAt, over = {}) => {
  const names = { s: 'Sam', l: 'Lina' };
  const to = from === 's' ? 'l' : 's';
  return {
    threadId: THREAD, propertyId: 'p', propertyTitle: 'Garden Rooms', senderId: from, senderName: names[from],
    receiverId: to, receiverName: names[to], participants: [from, to], text: `message ${createdAt}`, createdAt,
    read: false, ...over,
  };
};
const world = (over = {}) =>
  fakeDb({
    'users/s': { name: 'Sam' },
    'users/l': { name: 'Lina' },
    'properties/p': { title: 'Garden Rooms', landlordId: 'l' },
    'messages/m1': message('s', 100, { read: true }),
    'messages/m2': message('l', 200),
    'messages/m3': message('s', 300),
    ...over,
  });
const sync = (db, threadId = THREAD, options) => syncConversation(db, threadId, options);

test('the record holds the two people, the listing, the newest message and what each has not read', async () => {
  const db = world();
  assert.equal(await sync(db), 'created');
  assert.deepEqual(db.read(RECORD), {
    participants: ['l', 's'],
    names: { l: 'Lina', s: 'Sam' },
    propertyId: 'p',
    propertyTitle: 'Garden Rooms',
    listingRemoved: false,
    lastText: 'message 300',
    lastSenderId: 's',
    updatedAt: 300,
    unread: { l: 1, s: 1 },
  });
});

test('another conversation about the same listing is not counted in', async () => {
  const db = world({ 'messages/x': message('s', 900, { threadId: 'p__l__t', senderId: 't', senderName: 'Tala' }) });
  await sync(db);
  assert.equal(db.read(RECORD).updatedAt, 300);
  assert.deepEqual(db.read(RECORD).unread, { l: 1, s: 1 });
});

test('a repeat writes nothing, and a late run cannot bring back anything older', async () => {
  const db = world();
  await sync(db);
  const writes = db.writes;
  assert.equal(await sync(db), 'unchanged');
  assert.equal(db.writes, writes);
  db.put('messages/m4', message('l', 400));
  // The runs for the older messages come after the newer one is stored: all see it.
  const results = await Promise.all([sync(db), sync(db), sync(db)]);
  assert.deepEqual(results, ['updated', 'unchanged', 'unchanged']);
  assert.equal(db.read(RECORD).lastText, 'message 400');
});

test("messages marked read lower that person's count only", async () => {
  const db = world();
  await sync(db);
  db.change('messages/m2', { read: true });
  assert.equal(await sync(db), 'updated');
  assert.deepEqual(db.read(RECORD).unread, { l: 1, s: 0 });
});

test('a removed message leaves the newest one that remains; none left removes the record', async () => {
  const db = world();
  await sync(db);
  db.remove('messages/m3');
  await sync(db);
  const record = db.read(RECORD);
  assert.deepEqual([record.lastText, record.lastSenderId, record.updatedAt], ['message 200', 'l', 200]);
  assert.deepEqual(record.unread, { l: 0, s: 1 });
  db.remove('messages/m1');
  db.remove('messages/m2');
  assert.equal(await sync(db), 'removed');
  assert.equal(db.read(RECORD), undefined);
  assert.equal(await sync(db), 'none');
});

test("names are the profiles' as they are now; a deleted account has none", async () => {
  const db = world({ 'users/s': { name: 'Samira' }, 'deletedAccounts/l': { deletedAt: 1 } });
  await sync(db);
  assert.deepEqual(db.read(RECORD).names, { l: '', s: 'Samira' });
});

test('without a profile to read, the name the message was sent with stands', async () => {
  const db = world();
  db.remove('users/s');
  db.remove('users/l');
  await sync(db);
  assert.deepEqual(db.read(RECORD).names, { l: 'Lina', s: 'Sam' });
});

test('a listing that is gone is marked, and keeps its title', async () => {
  const db = world();
  db.remove('properties/p');
  await sync(db);
  assert.equal(db.read(RECORD).listingRemoved, true);
  assert.equal(db.read(RECORD).propertyTitle, 'Garden Rooms');
});

test('the preview is cut between characters', async () => {
  const db = world({ 'messages/m9': message('s', 900, { text: '\u{1F600}'.repeat(PREVIEW_LENGTH + 5) }) });
  await sync(db);
  assert.equal(db.read(RECORD).lastText, '\u{1F600}'.repeat(PREVIEW_LENGTH));
});

test('what cannot be a conversation makes no record', async () => {
  const db = world({ 'messages/odd': { threadId: 'odd', senderId: 's', receiverId: 's', createdAt: 1 } });
  for (const id of [undefined, '', 'a/b', '.', '..', '__x__', 'odd']) {
    assert.equal(await syncConversation(db, id), 'skipped', String(id));
  }
});

test('a dry run says what it would do and writes nothing', async () => {
  const db = world();
  assert.equal(await sync(db, THREAD, { apply: false }), 'created');
  assert.equal(db.read(RECORD), undefined);
  assert.equal(db.writes, 0);
});

test("a rename and a deletion reach the records, that person's name only", async () => {
  const db = world();
  await sync(db);
  db.change('users/s', { name: 'Samira' });
  await followNameInConversations(db, 's');
  assert.deepEqual(db.read(RECORD).names, { l: 'Lina', s: 'Samira' });
  const writes = db.writes;
  await followNameInConversations(db, 's');
  assert.equal(db.writes, writes);
  db.put('deletedAccounts/l', { deletedAt: 1 });
  await followNameInConversations(db, 'l');
  assert.deepEqual(db.read(RECORD).names, { l: '', s: 'Samira' });
});

test('a rename of a profile that cannot be read changes nothing', async () => {
  const db = world();
  await sync(db);
  db.remove('users/s');
  await followNameInConversations(db, 's');
  assert.equal(db.read(RECORD).names.s, 'Sam');
});

test('a removed listing marks its conversations; a late run on a stored listing does not', async () => {
  const db = world();
  await sync(db);
  await followListingInConversations(db, 'p');
  assert.equal(db.read(RECORD).listingRemoved, false);
  db.remove('properties/p');
  await followListingInConversations(db, 'p');
  assert.equal(db.read(RECORD).listingRemoved, true);
});

test('the backfill reports first, then writes, and is safe to run again', async () => {
  const db = world({
    'messages/n1': message('l', 50, { threadId: 'p__l__s2', receiverId: 's2', receiverName: 'Sara' }),
    // Its messages are gone.
    'conversations/p__l__old': { participants: ['l', 'old'], names: {} },
    'messages/bad': { text: 'no thread' },
  });
  const report = await backfill(db, false);
  assert.deepEqual(report, {
    messages: 5, conversations: 4, created: 2, updated: 0, removed: 1, unchanged: 0, none: 0, skipped: 1,
  });
  assert.equal(db.read(RECORD), undefined);
  assert.notEqual(db.read('conversations/p__l__old'), undefined);

  assert.deepEqual(await backfill(db, true), report);
  assert.equal(db.read(RECORD).lastText, 'message 300');
  assert.equal(db.read('conversations/p__l__s2').unread.s2, 1);
  assert.equal(db.read('conversations/p__l__old'), undefined);

  const again = await backfill(db, true);
  assert.deepEqual([again.created, again.updated, again.removed, again.unchanged], [0, 0, 0, 2]);
});

/** Counts what is asked of the database: one for each document read, query or count. */
function counting(db) {
  const asked = [];
  const { doc, collection, runTransaction } = db;
  // A transaction reads a document without asking it; its queries count themselves.
  db.runTransaction = (body) => runTransaction((tx) => body({
    ...tx,
    get: (target) => {
      if (!target.run) asked.push(target.path.split('/')[0]);
      return tx.get(target);
    },
  }));
  const counted = (target, name) => {
    const wrapped = { ...target };
    if (target.get) wrapped.get = async () => (asked.push(name), target.get());
    if (target.run) wrapped.run = () => (asked.push(name), target.run());
    for (const step of ['where', 'orderBy', 'limit']) {
      if (target[step]) wrapped[step] = (...a) => counted(target[step](...a), name);
    }
    if (target.count) wrapped.count = () => counted(target.count(), `${name} count`);
    return wrapped;
  };
  db.doc = (path) => counted(doc(path), path.split('/')[0]);
  db.collection = (name) => counted(collection(name), name);
  return asked;
}

test('a new message is read once, in the transaction that writes the record', async () => {
  const db = world();
  await sync(db);
  db.put('messages/m4', message('l', 400));
  const { transactions } = db;
  const asked = counting(db);
  assert.equal(await sync(db, THREAD, { look: false }), 'updated');
  // The record, the newest message, each person's deletion mark, name and count, and the listing.
  assert.equal(asked.length, 9);
  assert.equal(db.transactions, transactions + 1);
  // Delivered again: nothing is written.
  const writes = db.writes;
  assert.equal(await sync(db, THREAD, { look: false }), 'unchanged');
  assert.equal(db.writes, writes);
});

test('only a change of the read mark counts as one', () => {
  const snap = (data) => ({ exists: data !== null, data: () => data });
  const sent = message('s', 1);
  assert.equal(onlyReadChanged(snap(sent), snap({ ...sent, read: true })), true);
  assert.equal(onlyReadChanged(snap(sent), snap({ ...sent, read: true, text: '' })), false);
  assert.equal(onlyReadChanged(snap(null), snap(sent)), false);
  assert.equal(onlyReadChanged(snap(sent), snap(null)), false);
});

test('a read mark updates that person\'s count alone, from the record and one count', async () => {
  const db = world();
  await sync(db);
  db.change('messages/m2', { read: true });
  // Something else that is not this run's to write.
  db.change(RECORD, { lastText: 'kept' });
  const asked = counting(db);
  assert.equal(await syncUnread(db, THREAD, 's'), 'updated');
  assert.deepEqual(db.read(RECORD).unread, { l: 1, s: 0 });
  assert.equal(db.read(RECORD).lastText, 'kept');
  // A look and the transaction that writes: the record and a count each.
  assert.equal(asked.length, 4);
  // The runs of further marks, or repeats, read two and write nothing.
  asked.length = 0;
  const { transactions, writes } = db;
  assert.equal(await syncUnread(db, THREAD, 's'), 'unchanged');
  assert.equal(asked.length, 2);
  assert.deepEqual([db.transactions, db.writes], [transactions, writes]);
});

test('read marks handled at once and late end with the count as it is', async () => {
  const db = world({ 'messages/m4': message('l', 400) });
  await sync(db);
  db.change('messages/m2', { read: true });
  const first = syncUnread(db, THREAD, 's');
  db.change('messages/m4', { read: true });
  await Promise.all([first, syncUnread(db, THREAD, 's'), syncUnread(db, THREAD, 's')]);
  assert.equal(db.read(RECORD).unread.s, 0);
});

test('a read mark of a conversation without a record makes the whole record', async () => {
  const db = world();
  assert.equal(await syncUnread(db, THREAD, 's'), 'created');
  assert.equal(db.read(RECORD).lastText, 'message 300');
});

test('a run with nothing to write opens no transaction', async () => {
  const db = world();
  await sync(db);
  const { transactions } = db;
  // Many messages marked read at once raise a run each; the record is as wanted after the first.
  db.change('messages/m2', { read: true });
  assert.equal(await sync(db), 'updated');
  for (let i = 0; i < 20; i++) assert.equal(await sync(db), 'unchanged');
  assert.equal(db.transactions, transactions + 1);
  assert.equal(await sync(db, 'p__l__nobody'), 'none');
  assert.equal(db.transactions, transactions + 1);
});

test('runs made at once, while messages change between their reads, end with the newest state', async () => {
  const db = world();
  await sync(db);
  db.change('messages/m2', { read: true });
  const runs = [sync(db), sync(db)];
  // Changed while those runs are looking: each change raises a run of its own.
  await Promise.resolve();
  db.change('messages/m1', { read: false });
  db.put('messages/m4', message('l', 400));
  runs.push(sync(db));
  db.change('messages/m3', { read: true });
  runs.push(sync(db));
  await Promise.all(runs);
  const record = db.read(RECORD);
  assert.deepEqual([record.lastText, record.unread], ['message 400', { l: 1, s: 1 }]);
  assert.equal(await sync(db), 'unchanged');
});
