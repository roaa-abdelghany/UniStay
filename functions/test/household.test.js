'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { MAX_OWN_ITEMS, myHome, setHomeStatus, updateFridge, emptyFridgesOf } = require('../lib/household');

const NOW = Date.parse('2026-12-01T12:00:00Z');

const stay = (studentId, extra = {}) => ({
  studentId, propertyId: 'p1', status: 'Accepted', kind: 'booking', bedTaken: true,
  date: '2026-10-01', durationMonths: 9, ...extra,
});

function setUp({ bookings = [stay('s1'), stay('s2')], docs = {} } = {}) {
  const all = {
    'properties/p1': { title: 'Sunrise' },
    'users/s1': { name: 'Sara Adel' },
    'users/s2': { name: 'Omar Hassan', phone: '0100' },
    ...docs,
  };
  const query = (rows) => ({
    where: (field, _, value) => query(rows.filter((r) => r[field] === value)),
    get: async () => ({ docs: rows.map((r) => ({ data: () => r })) }),
  });
  const doc = (path) => ({
    get: async () => ({ exists: path in all, data: () => all[path] }),
    set: async (value) => { all[path] = value; },
  });
  const fridges = {
    where: (_, __, uid) => ({
      get: async () => ({
        docs: Object.keys(all)
          .filter((p) => p.startsWith('fridges/') && all[p].ownerIds.includes(uid))
          .map((p) => ({ ref: doc(p) })),
      }),
    }),
  };
  const db = {
    collection: (name) => (name === 'fridges' ? fridges : query(bookings)),
    doc,
    runTransaction: (run) => run({ get: (ref) => ref.get(), set: (ref, value) => { ref.set(value); } }),
  };
  let ids = 0;
  const deps = { db, now: () => NOW + ids, newId: () => `i${++ids}` };
  return {
    all,
    db,
    home: (uid = 's1') => myHome(deps, { uid }),
    set: (status, uid = 's1') => setHomeStatus(deps, { uid, data: { status } }),
    change: (data, uid = 's1') => updateFridge(deps, { uid, data }),
    add: (name, shared = false, uid = 's1') => updateFridge(deps, { uid, data: { action: 'add', name, shared } }),
  };
}

const refused = (code) => (error) => error.code === code;

test('roommates see each other by first name and status, the caller first', async () => {
  const { home } = setUp({ docs: { 'homeStatus/s2': { propertyId: 'p1', status: 'cooking' } } });
  assert.deepEqual((await home()).home, {
    propertyId: 'p1',
    title: 'Sunrise',
    members: [
      { id: 's1', name: 'Sara', status: 'home', me: true },
      { id: 's2', name: 'Omar', status: 'cooking', me: false },
    ],
    fridge: [],
    alarm: null,
    chores: {
      tasks: [],
      scores: [{ id: 's1', points: 0 }, { id: 's2', points: 0 }],
      done: [],
    },
  });
});

test('only a current accepted move-in that holds a bed makes a home', async () => {
  for (const extra of [
    { kind: 'visit' },
    { status: 'Pending' },
    { bedTaken: false },
    { date: '2026-12-02' },
    { date: '2026-01-01', durationMonths: 3 },
    { date: 'soon' },
  ]) {
    const { home, set } = setUp({ bookings: [stay('s1', extra), stay('s2')] });
    assert.deepEqual(await home(), { home: null }, JSON.stringify(extra));
    await assert.rejects(set('away'), refused('permission-denied'));
  }
});

test('someone of another listing, or whose stay ended, is not a roommate', async () => {
  const { home } = setUp({
    bookings: [stay('s1'), stay('s2', { propertyId: 'p2' }), stay('s3', { date: '2025-01-01', durationMonths: 2 })],
  });
  assert.deepEqual((await home()).home.members.map((m) => m.id), ['s1']);
});

test('a block in either direction hides the other', async () => {
  for (const path of ['users/s1/blocked/s2', 'users/s2/blocked/s1']) {
    const { home } = setUp({ docs: { [path]: {} } });
    assert.deepEqual((await home()).home.members.map((m) => m.id), ['s1']);
  }
});

test('a status said at an earlier home is not shown', async () => {
  const { home } = setUp({ docs: { 'homeStatus/s2': { propertyId: 'p0', status: 'away' } } });
  assert.equal((await home()).home.members[1].status, 'home');
});

test('a member sets their own status', async () => {
  const { set, all } = setUp();
  await set('studying');
  assert.deepEqual(all['homeStatus/s1'], { propertyId: 'p1', status: 'studying', at: NOW });
});

test('an unknown status or no sign-in is refused', async () => {
  const { home, set } = setUp();
  await assert.rejects(set('flying'), refused('invalid-argument'));
  await assert.rejects(set('home', null), refused('unauthenticated'));
  await assert.rejects(home(null), refused('unauthenticated'));
});

test('what one roommate puts in the fridge the others see, the newest first', async () => {
  const { add, home } = setUp();
  assert.deepEqual(await add('  Orange \n  juice ', true), {
    fridge: [{ id: 'i1', name: 'Orange juice', shared: true, ownerId: 's1', mine: true }],
  });
  await add('Cheese', false, 's2');
  assert.deepEqual((await home()).home.fridge, [
    { id: 'i2', name: 'Cheese', shared: false, ownerId: 's2', mine: false },
    { id: 'i1', name: 'Orange juice', shared: true, ownerId: 's1', mine: true },
  ]);
});

test('an item is its owner’s; a shared one anyone may mark used up', async () => {
  const { add, change, all } = setUp();
  await add('Milk', true);
  await add('Cake');
  await assert.rejects(change({ action: 'remove', id: 'i2' }, 's2'), refused('permission-denied'));
  await assert.rejects(change({ action: 'share', id: 'i2', shared: true }, 's2'), refused('permission-denied'));
  await assert.rejects(change({ action: 'share', id: 'i1', shared: false }, 's2'), refused('permission-denied'));
  assert.deepEqual((await change({ action: 'remove', id: 'i1' }, 's2')).fridge.map((i) => i.id), ['i2']);
  assert.equal((await change({ action: 'share', id: 'i2', shared: true })).fridge[0].shared, true);
  await change({ action: 'remove', id: 'i2' });
  assert.deepEqual(all['fridges/p1'], { items: [], ownerIds: [] });
});

test('taking out what is gone changes nothing; sharing it says so', async () => {
  const { add, change } = setUp();
  await add('Milk');
  assert.equal((await change({ action: 'remove', id: 'nothing' })).fridge.length, 1);
  await assert.rejects(change({ action: 'share', id: 'nothing', shared: true }), refused('not-found'));
});

test('items of someone who left are not shown, and the next change drops them', async () => {
  const left = { items: [{ id: 'old', ownerId: 's3', name: 'Soup', shared: true, at: 1 }], ownerIds: ['s3'] };
  const { add, home, all } = setUp({ docs: { 'fridges/p1': left } });
  assert.deepEqual((await home()).home.fridge, []);
  await add('Milk');
  assert.deepEqual(all['fridges/p1'].ownerIds, ['s1']);
});

test('across a block nothing is seen or touched, and nothing is lost', async () => {
  const theirs = { items: [{ id: 'b', ownerId: 's2', name: 'Jam', shared: true, at: 1 }], ownerIds: ['s2'] };
  const { add, change, all } = setUp({ docs: { 'fridges/p1': theirs, 'users/s2/blocked/s1': {} } });
  assert.deepEqual((await add('Milk')).fridge.map((i) => i.name), ['Milk']);
  assert.equal((await change({ action: 'remove', id: 'b' })).fridge.length, 1);
  assert.deepEqual(all['fridges/p1'].items.map((i) => i.name), ['Jam', 'Milk']);
});

test('a person keeps a limited number of items', async () => {
  const { add } = setUp();
  for (let i = 0; i < MAX_OWN_ITEMS; i++) await add(`Item ${i}`);
  await assert.rejects(add('One more'), refused('resource-exhausted'));
  await add('Mine', false, 's2');
});

test('the fridge refuses what it does not understand, and those who do not live there', async () => {
  const { add, change } = setUp({ bookings: [stay('s1'), stay('s2', { status: 'Pending' })] });
  for (const data of [
    {},
    { action: 'empty' },
    { action: 'add', name: '   ', shared: true },
    { action: 'add', name: 'a'.repeat(81), shared: true },
    { action: 'add', name: 7, shared: true },
    { action: 'add', name: 'Milk', shared: 'yes' },
    { action: 'share', id: 'i1' },
    { action: 'remove' },
  ]) {
    await assert.rejects(change(data), refused('invalid-argument'), JSON.stringify(data));
  }
  await assert.rejects(add('Milk', true, 's2'), refused('permission-denied'));
  await assert.rejects(add('Milk', true, null), refused('unauthenticated'));
});

test('a suspended account may only take things out', async () => {
  const mine = { items: [{ id: 'm', ownerId: 's1', name: 'Jam', shared: false, at: 1 }], ownerIds: ['s1'] };
  const { add, change } = setUp({ docs: { 'fridges/p1': mine, 'suspensions/s1': {} } });
  await assert.rejects(add('Milk'), refused('permission-denied'));
  await assert.rejects(change({ action: 'share', id: 'm', shared: true }), refused('permission-denied'));
  assert.deepEqual((await change({ action: 'remove', id: 'm' })).fridge, []);
});

test('a deleted account takes its items out of the fridges', async () => {
  const { add, db, all } = setUp();
  await add('Milk', true);
  await add('Jam', false, 's2');
  await emptyFridgesOf(db, 's1');
  assert.deepEqual(all['fridges/p1'].items.map((i) => i.name), ['Jam']);
  assert.deepEqual(all['fridges/p1'].ownerIds, ['s2']);
});
