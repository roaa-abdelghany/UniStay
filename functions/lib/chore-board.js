'use strict';

// The rules of a roommate home's task board, without any database (lib/chores.js writes it).
// A resident pins a task; one takes it and says when it is done; the others vote whether it really
// was. More than half of them saying yes confirms it and gives its points; once yes can no longer
// get there it goes back to the one who took it. After two days without a decision, more yes than
// no confirms it. A person earns no more than DAY_CAP points a day.
//
// choreBoards/{propertyId} = {tasks: [{id, name, effort, byId, status: 'open' | 'taken' |
// 'checking', whoId, doneAt, votes: {uid: true | false}, refused, at}], points: {uid: total},
// earned: {uid: {day, points}}, done: [{name, whoId, points, at}], ids}. `ids` are the accounts the
// board mentions, so that a deleted one can be found.

const { cairoToday } = require('./booking');

/** The points of each effort, from light to heavy. */
const POINTS = { 1: 5, 2: 10, 3: 15 };
const MAX_TASKS = 30;
const DAY_CAP = 40;
const CHECK_MS = 48 * 60 * 60 * 1000;
/** Finished tasks the board remembers. */
const DONE_KEPT = 5;

const emptyBoard = () => ({ tasks: [], points: {}, earned: {}, done: [], ids: [] });

/** `board` as stored, whatever of it is missing. */
const boardOf = (stored) => ({ ...emptyBoard(), ...stored });

/** The yes votes that confirm a task checked by `voters` people. */
const needed = (voters) => Math.floor(voters / 2) + 1;

function count(task, voters) {
  const cast = voters.filter((id) => id in task.votes).map((id) => task.votes[id]);
  return { yes: cast.filter(Boolean).length, no: cast.filter((v) => !v).length };
}

/**
 * The board as it stands at `now` among those who live there: what someone who left had taken is open
 * again, and checks that are decided are carried out. `events` say what was decided.
 */
function settle(stored, residents, now) {
  const board = boardOf(stored);
  const tasks = [];
  const events = [];
  let { points, earned, done } = board;
  for (const task of board.tasks) {
    if (task.status !== 'open' && !residents.includes(task.whoId)) {
      tasks.push({ ...task, status: 'open', whoId: '', doneAt: 0, votes: {}, refused: false });
      continue;
    }
    if (task.status !== 'checking') {
      tasks.push(task);
      continue;
    }
    const voters = residents.filter((id) => id !== task.whoId);
    const { yes, no } = count(task, voters);
    const need = needed(voters.length);
    const late = now >= task.doneAt + CHECK_MS;
    const passed = voters.length > 0 && (yes >= need || (late && yes > no));
    const failed = !passed && (late || (voters.length > 0 && no > voters.length - need));
    if (passed) {
      const at = Math.min(now, task.doneAt + CHECK_MS);
      const day = cairoToday(at);
      const today = earned[task.whoId]?.day === day ? earned[task.whoId].points : 0;
      const won = Math.max(0, Math.min(POINTS[task.effort], DAY_CAP - today));
      points = { ...points, [task.whoId]: (points[task.whoId] ?? 0) + won };
      earned = { ...earned, [task.whoId]: { day, points: today + won } };
      done = [{ name: task.name, whoId: task.whoId, points: won, at }, ...done].slice(0, DONE_KEPT);
      events.push({ type: 'done', task, points: won });
    } else if (failed) {
      tasks.push({ ...task, status: 'taken', doneAt: 0, votes: {}, refused: true });
      events.push({ type: 'refused', task });
    } else {
      tasks.push(task);
    }
  }
  return { board: { ...board, tasks, points, earned, done }, events };
}

/** `board` with the list of the accounts it mentions brought up to date. */
function withIds(board) {
  const ids = new Set([
    ...board.tasks.flatMap((t) => [t.byId, t.whoId, ...Object.keys(t.votes)]),
    ...Object.keys(board.points),
    ...board.done.map((d) => d.whoId),
  ]);
  ids.delete('');
  return { ...board, ids: [...ids] };
}

/**
 * The board as `uid` is shown it, among the residents they see (`visible`): tasks of and by those
 * only, the points of each of them, and what was lately finished. Votes are counted, never named.
 */
function boardView(board, residents, uid, visible) {
  const tasks = board.tasks
    .filter((t) => visible.includes(t.byId) && (!t.whoId || visible.includes(t.whoId)))
    .sort((a, b) => b.at - a.at)
    .map((t) => {
      const voters = residents.filter((id) => id !== t.whoId);
      return {
        id: t.id,
        name: t.name,
        effort: t.effort,
        points: POINTS[t.effort],
        status: t.status,
        whoId: t.whoId,
        byMe: t.byId === uid,
        mine: t.whoId === uid,
        myVote: uid in t.votes ? t.votes[uid] : null,
        ...count(t, voters),
        need: needed(voters.length),
        refused: t.refused === true,
      };
    });
  return {
    tasks,
    scores: visible.map((id) => ({ id, points: board.points[id] ?? 0 })).sort((a, b) => b.points - a.points),
    done: board.done.filter((d) => visible.includes(d.whoId)).map(({ name, whoId, points }) => ({ name, whoId, points })),
  };
}

/** `board` without a deleted account: what they pinned goes, and what they had taken is open again. */
function without(stored, uid) {
  const board = boardOf(stored);
  const { [uid]: _, ...points } = board.points;
  const { [uid]: __, ...earned } = board.earned;
  const tasks = board.tasks
    .filter((t) => t.byId !== uid)
    .map((t) => {
      if (t.whoId === uid) return { ...t, status: 'open', whoId: '', doneAt: 0, votes: {}, refused: false };
      const { [uid]: ___, ...votes } = t.votes;
      return { ...t, votes };
    });
  return withIds({ tasks, points, earned, done: board.done.filter((d) => d.whoId !== uid) });
}

module.exports = {
  POINTS, MAX_TASKS, DAY_CAP, CHECK_MS, boardOf, needed, settle, withIds, boardView, without,
};
