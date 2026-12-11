'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { OPEN_MS, SHOW_MS, COOLDOWN_MS } = require('../lib/alarm-case');
const { fridgeAlarm } = require('../lib/fridge-alarm');
const { myHome, forgetInCases } = require('../lib/household');

const NOW = Date.parse('2026-12-01T12:00:00Z');

const stay = (studentId, extra = {}) => ({
  studentId, propertyId: 'p1', status: 'Accepted', kind: 'booking', bedTaken: true,
  date: '2026-10-01', durationMonths: 9, ...extra,
});

function setUp({ who = ['s1', 's2', 's3', 's4'], docs = {} } = {}) {
  const bookings = who.map((id) => stay(id));
  const all = {
    'properties/p1': { title: 'Sunrise' },
    'users/s1': { name: 'Sara Adel' },
    'users/s2': { name: 'Omar Hassan' },
    'users/s3': { name: 'Mona Ali' },
    'users/s4': { name: 'Hany Nabil' },
    ...docs,
  };
  const query = (rows) => ({
    where: (field, _, value) => query(rows.filter((r) => r[field] === value)),
    get: async () => ({ docs: rows.map((r) => ({ data: () => r })) }),
  });
  const doc = (path) => ({
    get: async () => ({ exists: path in all, data: () => all[path] }),
    set: async (value) => { all[path] = value; },
    delete: async () => { delete all[path]; },
  });
  const cases = {
    where: (_, __, uid) => ({
      get: async () => ({
        docs: Object.keys(all)
          .filter((p) => p.startsWith('fridgeCases/') && all[p].players.includes(uid))
          .map((p) => ({ ref: doc(p) })),
      }),
    }),
  };
  const db = {
    collection: (name) => (name === 'fridgeCases' ? cases : query(bookings)),
    doc,
    runTransaction: (run) => run({
      get: (ref) => ref.get(),
      set: (ref, value) => { ref.set(value); },
      delete: (ref) => { ref.delete(); },
    }),
  };
  const clock = { at: NOW };
  const told = [];
  let ids = 0;
  const deps = { db, now: () => clock.at, newId: () => `c${++ids}`, tell: async (n) => { told.push(n); } };
  const act = (uid, data) => fridgeAlarm(deps, { uid, data });
  return {
    all, db, clock, told, bookings,
    raise: (uid = 's1', item = 'Milk') => act(uid, { action: 'raise', item }),
    vote: (uid, suspectId, caseId = 'c1') => act(uid, { action: 'vote', caseId, suspectId }),
    confess: (uid, caseId = 'c1') => act(uid, { action: 'confess', caseId }),
    cancel: (uid, caseId = 'c1') => act(uid, { action: 'cancel', caseId }),
    act,
    seen: async (uid) => (await myHome(deps, { uid })).home.alarm,
  };
}

const refused = (code) => (error) => error.code === code;

test('an alarm tells every other player and shows them the case', async () => {
  const { raise, seen, told } = setUp();
  const { alarm } = await raise('s1', '  Milk ');
  assert.deepEqual(alarm, {
    id: 'c1', item: 'Milk', reporterId: 's1', mine: true, open: true, outcome: '', culpritId: '', count: 0, voted: 0,
    players: ['s1', 's2', 's3', 's4'], answered: [], iAnswered: false,
  });
  assert.deepEqual(told.map((n) => n.uid), ['s2', 's3', 's4']);
  assert.deepEqual(told[0], { uid: 's2', eventId: 'fridge_alarm-c1', code: 'fridge_alarm', args: { name: 'Sara', item: 'Milk' } });
  assert.equal((await seen('s2')).mine, false);
});

test('votes stay secret, and the one named by most is the suspect once all have answered', async () => {
  const { raise, vote, seen, told, all } = setUp();
  await raise();
  await vote('s2', 's3');
  const open = await seen('s3');
  assert.deepEqual(open.answered, ['s2']);
  assert.equal(open.open, true);
  assert.equal(JSON.stringify(open).includes('votes'), false);
  await vote('s1', 's3');
  await vote('s3', 's2');
  await vote('s4', '');
  const done = await seen('s4');
  assert.deepEqual([done.open, done.outcome, done.culpritId, done.count, done.voted], [false, 'suspect', 's3', 2, 4]);
  assert.deepEqual(all['fridgeCases/p1'].votes, {});
  assert.deepEqual(told.filter((n) => n.code === 'fridge_verdict').map((n) => n.uid), ['s1', 's2', 's3']);
});

test('a tie, or a single word, names nobody', async () => {
  for (const votes of [
    { s1: 's2', s2: 's3', s3: 's2', s4: 's3' },
    { s1: 's2', s2: '', s3: '', s4: '' },
  ]) {
    const { raise, vote, seen } = setUp();
    await raise();
    for (const [uid, suspect] of Object.entries(votes)) await vote(uid, suspect);
    const done = await seen('s1');
    assert.deepEqual([done.outcome, done.culpritId], ['unsolved', ''], JSON.stringify(votes));
  }
});

test('a vote is final', async () => {
  const { raise, vote, all } = setUp();
  await raise();
  await vote('s2', 's3');
  await vote('s2', 's4');
  assert.deepEqual(all['fridgeCases/p1'].votes, { s2: 's3' });
});

test('nobody names themselves, the reporter or a stranger', async () => {
  const { raise, vote } = setUp();
  await raise();
  for (const suspect of ['s2', 's1', 's9']) await assert.rejects(vote('s2', suspect), refused('invalid-argument'), suspect);
});

test('a confession ends the case at once; the reporter cannot confess', async () => {
  const { raise, confess, vote, seen } = setUp();
  await raise();
  await assert.rejects(confess('s1'), refused('permission-denied'));
  const { alarm } = await confess('s3');
  assert.deepEqual([alarm.open, alarm.outcome, alarm.culpritId], [false, 'confessed', 's3']);
  // Acting on a closed case changes nothing.
  assert.equal((await vote('s2', 's4')).alarm.culpritId, 's3');
  assert.equal((await seen('s2')).voted, 0);
});

test('only the reporter calls it off, and then it is gone', async () => {
  const { raise, cancel, seen, told } = setUp();
  await raise();
  await assert.rejects(cancel('s2'), refused('permission-denied'));
  assert.equal((await cancel('s1')).alarm, null);
  assert.equal(await seen('s2'), null);
  assert.equal(told.some((n) => n.code === 'fridge_verdict'), false);
});

test('one alarm at a time, and a wait between two of one person', async () => {
  const { raise, confess, clock } = setUp();
  await raise();
  await assert.rejects(raise('s2'), refused('already-exists'));
  await confess('s2');
  await assert.rejects(raise('s1'), refused('resource-exhausted'));
  assert.equal((await raise('s3', 'Eggs')).alarm.item, 'Eggs');
  await confess('s2', 'c2');
  clock.at += COOLDOWN_MS;
  assert.equal((await raise('s1')).alarm.open, true);
});

test('after a day the case closes on what was voted, and its result goes a day later', async () => {
  const { raise, vote, seen, clock } = setUp();
  await raise();
  await vote('s2', 's4');
  await vote('s3', 's4');
  clock.at += OPEN_MS;
  const done = await seen('s1');
  assert.deepEqual([done.outcome, done.culpritId, done.count, done.voted], ['suspect', 's4', 2, 2]);
  clock.at += SHOW_MS;
  assert.equal(await seen('s1'), null);
});

test('someone who moved out is not waited for', async () => {
  const { raise, vote, seen, bookings } = setUp();
  await raise();
  for (const uid of ['s1', 's2', 's3']) await vote(uid, '');
  assert.equal((await seen('s1')).open, true);
  bookings.find((b) => b.studentId === 's4').status = 'Cancelled';
  assert.equal((await seen('s1')).open, false);
});

test('across a block with the reporter there is no alarm', async () => {
  const { raise, seen, told, vote } = setUp({ docs: { 'users/s2/blocked/s1': {} } });
  assert.deepEqual((await raise()).alarm.players, ['s1', 's3', 's4']);
  assert.equal(await seen('s2'), null);
  assert.deepEqual(told.map((n) => n.uid), ['s3', 's4']);
  await assert.rejects(vote('s2', 's3'), refused('not-found'));
});

test('the alarm refuses what it does not understand, strangers, the suspended and an empty home', async () => {
  const { act, raise } = setUp({ docs: { 'suspensions/s2': {} } });
  for (const data of [{}, { action: 'shout' }, { action: 'raise', item: ' ' }, { action: 'vote', caseId: 'c1' }, { action: 'confess' }]) {
    await assert.rejects(act('s1', data), refused('invalid-argument'), JSON.stringify(data));
  }
  await assert.rejects(raise(null), refused('unauthenticated'));
  await assert.rejects(raise('s9'), refused('permission-denied'));
  await assert.rejects(raise('s2'), refused('permission-denied'));
  await assert.rejects(setUp({ who: ['s1'] }).raise(), refused('failed-precondition'));
  await assert.rejects(act('s1', { action: 'vote', caseId: 'none', suspectId: '' }), refused('not-found'));
});

test('a deleted account takes its own case and the notices about it', async () => {
  const { raise, db, all } = setUp();
  await raise();
  all['users/s2/notifications/fridge_alarm-c1'] = {};
  await forgetInCases(db, 's1');
  assert.equal('fridgeCases/p1' in all, false);
  assert.equal('users/s2/notifications/fridge_alarm-c1' in all, false);
});

test('a deleted account leaves the case of another, as a player and as a suspect', async () => {
  const { raise, vote, db, all } = setUp();
  await raise();
  await vote('s2', 's3');
  await vote('s3', 's2');
  await forgetInCases(db, 's3');
  assert.deepEqual(all['fridgeCases/p1'].players, ['s1', 's2', 's4']);
  assert.deepEqual(all['fridgeCases/p1'].votes, { s2: '' });
});
