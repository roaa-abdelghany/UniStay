'use strict';

// The `choreBoard` callable: pinning, taking, finishing and checking the tasks of a roommate home
// (lib/chore-board.js holds the rules). The board is read and written here and by `myHome` only.

const { randomBytes } = require('node:crypto');
const { HttpsError } = require('firebase-functions/v2/https');
const { cairoToday } = require('./booking');
const { POINTS, MAX_TASKS, settle, withIds, boardView } = require('./chore-board');
const { homeOf, residentsOf, visibleTo, itemName, choresRef } = require('./household');

const ACTIONS = ['add', 'take', 'drop', 'done', 'vote', 'remove'];

/**
 * `data` is `{action: 'add', name, effort}`, `{action: 'take' | 'drop' | 'done' | 'remove', id}` or
 * `{action: 'vote', id, ok}`. Resolves to `{chores}` as `myHome` shows it. A vote is final.
 * `tell({ uid, eventId, code, args })` notifies one resident; no notice names anyone.
 */
async function choreBoard(
  { db, now = Date.now, newId = () => randomBytes(9).toString('base64url'), tell = async () => {} },
  { uid, data },
) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in to open your home.');
  const action = data?.action;
  if (!ACTIONS.includes(action)) throw new HttpsError('invalid-argument', 'Choose what to do.');
  const name = action === 'add' ? itemName(data.name) : null;
  if (action === 'add' && (!name || !Object.hasOwn(POINTS, data.effort) || typeof data.effort !== 'number')) {
    throw new HttpsError('invalid-argument', 'Name the task in up to 40 characters and say how hard it is.');
  }
  if (action !== 'add' && typeof data.id !== 'string') throw new HttpsError('invalid-argument', 'Choose a task.');
  if (action === 'vote' && typeof data.ok !== 'boolean') throw new HttpsError('invalid-argument', 'Say yes or no.');
  const propertyId = await homeOf(db, uid, cairoToday(now()));
  if (!propertyId) throw new HttpsError('permission-denied', 'The home opens once you have moved in.');
  const [profile, suspension, residents] = await Promise.all([
    db.doc(`users/${uid}`).get(),
    db.doc(`suspensions/${uid}`).get(),
    residentsOf(db, propertyId, cairoToday(now())),
  ]);
  if (!profile.exists) throw new HttpsError('permission-denied', 'This account has no profile.');
  // What these put in front of others. Giving a task up or taking one off the board stays possible.
  if (suspension.exists && action !== 'drop' && action !== 'remove') {
    throw new HttpsError('permission-denied', 'Your account is suspended.');
  }
  const visible = await visibleTo(db, uid, residents);
  const ref = choresRef(db, propertyId);
  const { board, events, claimed } = await db.runTransaction(async (tx) => {
    const stored = (await tx.get(ref)).data();
    const at = now();
    const before = settle(stored, residents, at);
    const events = [...before.events];
    let board = before.board;
    let claimed = null;
    if (action === 'add') {
      if (board.tasks.length >= MAX_TASKS) throw new HttpsError('resource-exhausted', 'The board is full.');
      board = {
        ...board,
        tasks: [...board.tasks, {
          id: newId(), name, effort: data.effort, byId: uid, status: 'open', whoId: '', doneAt: 0, votes: {},
          refused: false, at,
        }],
      };
    } else {
      const task = board.tasks.find((t) => t.id === data.id
        && visible.includes(t.byId) && (!t.whoId || visible.includes(t.whoId)));
      if (!task) throw new HttpsError('not-found', 'That task is no longer on the board.');
      const refuse = () => {
        throw new HttpsError('failed-precondition', 'The task has changed. Look at the board again.');
      };
      let next = task;
      if (action === 'take') {
        if (task.status !== 'open') refuse();
        next = { ...task, status: 'taken', whoId: uid };
      } else if (action === 'drop') {
        if (task.status !== 'taken' || task.whoId !== uid) refuse();
        next = { ...task, status: 'open', whoId: '', refused: false };
      } else if (action === 'done') {
        if (task.status !== 'taken' || task.whoId !== uid) refuse();
        if (visible.length < 2) throw new HttpsError('failed-precondition', 'There is nobody at home to check it.');
        next = { ...task, status: 'checking', doneAt: at, votes: {}, refused: false };
        claimed = next;
      } else if (action === 'remove') {
        if (task.status !== 'open' || task.byId !== uid) refuse();
        next = null;
      } else {
        if (task.whoId === uid) throw new HttpsError('permission-denied', 'Others check what you did.');
        // A second vote, or one after the check was decided, changes nothing.
        if (task.status === 'checking' && !(uid in task.votes)) {
          next = { ...task, votes: { ...task.votes, [uid]: data.ok } };
        }
      }
      const tasks = board.tasks.flatMap((t) => (t !== task ? [t] : next ? [next] : []));
      const after = settle({ ...board, tasks }, residents, at);
      board = after.board;
      events.push(...after.events);
    }
    board = withIds(board);
    tx.set(ref, board);
    return { board, events, claimed };
  });
  const notices = [];
  if (claimed) {
    for (const id of visible.filter((id) => id !== uid)) {
      notices.push({ uid: id, eventId: `chore_check-${claimed.id}-${claimed.doneAt}`, code: 'chore_check', args: { task: claimed.name } });
    }
  }
  for (const { type, task, points } of events) {
    if (task.whoId === uid) continue;
    const code = type === 'done' ? 'chore_done' : 'chore_refused';
    const args = type === 'done' ? { task: task.name, points } : { task: task.name };
    notices.push({ uid: task.whoId, eventId: `${code}-${task.id}-${task.doneAt}`, code, args });
  }
  // The board stands whether or not each notice gets through.
  await Promise.allSettled(notices.map(tell));
  return { chores: boardView(board, residents, uid, visible) };
}

module.exports = { choreBoard };
