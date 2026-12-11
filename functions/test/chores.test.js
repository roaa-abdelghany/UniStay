'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { MAX_TASKS, DAY_CAP, CHECK_MS } = require('../lib/chore-board');
const { choreBoard } = require('../lib/chores');
const { myHome, forgetInChores } = require('../lib/household');

const NOW = Date.parse('2026-12-01T09:00:00Z');

const stay = (studentId) => ({
  studentId, propertyId: 'p1', status: 'Accepted', kind: 'booking', bedTaken: true,
  date: '2026-10-01', durationMonths: 9,
});

function setUp({ who = ['s1', 's2', 's3'], docs = {} } = {}) {
  const bookings = who.map(stay);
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
  });
  const boards = {
    where: (_, __, uid) => ({
      get: async () => ({
        docs: Object.keys(all)
          .filter((p) => p.startsWith('choreBoards/') && all[p].ids.includes(uid))
          .map((p) => ({ ref: doc(p) })),
      }),
    }),
  };
  const db = {
    collection: (name) => (name === 'choreBoards' ? boards : query(bookings)),
    doc,
    runTransaction: (run) => run({ get: (ref) => ref.get(), set: (ref, value) => { ref.set(value); } }),
  };
  const clock = { at: NOW };
  const told = [];
  let ids = 0;
  const deps = { db, now: () => clock.at, newId: () => `t${++ids}`, tell: async (n) => { told.push(n); } };
  const act = (uid, data) => choreBoard(deps, { uid, data });
  const on = (action) => (uid, id = 't1', more = {}) => act(uid, { action, id, ...more });
  return {
    all, db, clock, told, bookings, act,
    add: (uid = 's1', name = 'Dishes', effort = 2) => act(uid, { action: 'add', name, effort }),
    take: on('take'),
    drop: on('drop'),
    done: on('done'),
    remove: on('remove'),
    vote: (uid, ok, id = 't1') => act(uid, { action: 'vote', id, ok }),
    seen: async (uid) => (await myHome(deps, { uid })).home.chores,
  };
}

const refused = (code) => (error) => error.code === code;
const points = (board, id) => board.scores.find((s) => s.id === id).points;

test('a pinned task is shown to the roommates, open', async () => {
  const { add, seen } = setUp();
  await add('s1', '  Wash \n dishes ', 3);
  assert.deepEqual((await seen('s2')).tasks, [{
    id: 't1', name: 'Wash dishes', effort: 3, points: 15, status: 'open', whoId: '', byMe: false, mine: false,
    myVote: null, yes: 0, no: 0, need: 2, refused: false,
  }]);
});

test('taken, done and confirmed by the others, a task gives its points', async () => {
  const { add, take, done, vote, seen, told } = setUp();
  await add();
  await take('s2');
  await done('s2');
  assert.deepEqual(told.map((n) => [n.uid, n.code]), [['s1', 'chore_check'], ['s3', 'chore_check']]);
  assert.deepEqual(told[0].args, { task: 'Dishes' });
  await vote('s1', true);
  let board = await seen('s3');
  assert.deepEqual([board.tasks[0].status, board.tasks[0].yes, board.tasks[0].need], ['checking', 1, 2]);
  await vote('s3', true);
  board = await seen('s2');
  assert.deepEqual(board.tasks, []);
  assert.equal(points(board, 's2'), 10);
  assert.deepEqual(board.done, [{ name: 'Dishes', whoId: 's2', points: 10 }]);
  assert.deepEqual(told.at(-1), { uid: 's2', eventId: `chore_done-t1-${NOW}`, code: 'chore_done', args: { task: 'Dishes', points: 10 } });
});

test('refused by enough, it goes back to the one who took it', async () => {
  const { add, take, done, vote, seen, told } = setUp();
  await add();
  await take('s2');
  await done('s2');
  await vote('s1', false);
  await vote('s3', false);
  const [task] = (await seen('s2')).tasks;
  assert.deepEqual([task.status, task.whoId, task.refused], ['taken', 's2', true]);
  assert.equal(points(await seen('s2'), 's2'), 0);
  assert.equal(told.at(-1).code, 'chore_refused');
});

test('with one other at home, their word decides', async () => {
  const { add, take, done, vote, seen } = setUp({ who: ['s1', 's2'] });
  await add();
  await take('s2');
  await done('s2');
  await vote('s1', true);
  assert.equal(points(await seen('s1'), 's2'), 10);
});

test('after two days more yes than no confirms it', async () => {
  for (const [votes, expected] of [[[true], 10], [[], 0]]) {
    const { add, take, done, vote, seen, clock } = setUp({ who: ['s1', 's2', 's3', 's4'] });
    await add();
    await take('s2');
    await done('s2');
    for (const ok of votes) await vote('s1', ok);
    clock.at += CHECK_MS;
    assert.equal(points(await seen('s1'), 's2'), expected, `${votes}`);
  }
});

test('a vote is final, and nobody checks their own work', async () => {
  const { add, take, done, vote, all } = setUp();
  await add();
  await take('s2');
  await done('s2');
  await assert.rejects(vote('s2', true), refused('permission-denied'));
  await vote('s1', true);
  await vote('s1', false);
  assert.deepEqual(all['choreBoards/p1'].tasks[0].votes, { s1: true });
});

test('only the one who may does each step', async () => {
  const { add, take, drop, done, remove } = setUp();
  await add();
  await assert.rejects(remove('s2'), refused('failed-precondition'));
  await assert.rejects(done('s2'), refused('failed-precondition'));
  await take('s2');
  await assert.rejects(take('s3'), refused('failed-precondition'));
  await assert.rejects(drop('s3'), refused('failed-precondition'));
  await assert.rejects(done('s3'), refused('failed-precondition'));
  await assert.rejects(remove('s1'), refused('failed-precondition'));
  await drop('s2');
  assert.deepEqual((await remove('s1')).chores.tasks, []);
  await assert.rejects(take('s2'), refused('not-found'));
});

test('a person earns only so much a day', async () => {
  const { add, take, done, vote, seen, clock } = setUp({ who: ['s1', 's2'] });
  const finish = async (n) => {
    await add('s1', `Task ${n}`, 3);
    await take('s2', `t${n}`);
    await done('s2', `t${n}`);
    await vote('s1', true, `t${n}`);
  };
  for (let n = 1; n <= 4; n++) await finish(n);
  assert.equal(points(await seen('s1'), 's2'), DAY_CAP);
  clock.at += 24 * 60 * 60 * 1000;
  await finish(5);
  assert.equal(points(await seen('s1'), 's2'), DAY_CAP + 15);
});

test('what someone who moved out had taken is open again', async () => {
  const { add, take, seen, bookings } = setUp();
  await add();
  await take('s3');
  bookings.find((b) => b.studentId === 's3').status = 'Cancelled';
  const [task] = (await seen('s1')).tasks;
  assert.deepEqual([task.status, task.whoId], ['open', '']);
});

test('across a block neither sees the other on the board', async () => {
  const { add, take, seen } = setUp({ docs: { 'users/s2/blocked/s1': {} } });
  await add('s1');
  assert.deepEqual((await seen('s2')).tasks, []);
  assert.deepEqual((await seen('s2')).scores.map((s) => s.id).includes('s1'), false);
  await assert.rejects(take('s2'), refused('not-found'));
});

test('the board refuses what it does not understand, strangers and the suspended', async () => {
  const { act, add } = setUp({ docs: { 'suspensions/s2': {} } });
  for (const data of [
    {}, { action: 'sing' }, { action: 'add', name: ' ', effort: 1 }, { action: 'add', name: 'Dishes' },
    { action: 'add', name: 'Dishes', effort: 4 }, { action: 'add', name: 'Dishes', effort: '1' },
    { action: 'take' }, { action: 'vote', id: 't1' },
  ]) {
    await assert.rejects(act('s1', data), refused('invalid-argument'), JSON.stringify(data));
  }
  await assert.rejects(add(null), refused('unauthenticated'));
  await assert.rejects(add('s9'), refused('permission-denied'));
  await assert.rejects(add('s2'), refused('permission-denied'));
});

test('the board holds a limited number of tasks', async () => {
  const { add } = setUp();
  for (let n = 0; n < MAX_TASKS; n++) await add('s1', `Task ${n}`);
  await assert.rejects(add('s1', 'One more'), refused('resource-exhausted'));
});

test('a deleted account takes its tasks, votes and points off the board', async () => {
  const { add, take, done, vote, db, all } = setUp();
  await add('s1', 'Dishes');
  await add('s2', 'Trash');
  await take('s2', 't1');
  await done('s2', 't1');
  await vote('s1', true, 't1');
  await take('s1', 't2');
  await forgetInChores(db, 's1');
  const board = all['choreBoards/p1'];
  assert.deepEqual(board.tasks.map((t) => [t.name, t.status, t.votes]), [['Trash', 'open', {}]]);
  assert.equal(board.ids.includes('s1'), false);
});
