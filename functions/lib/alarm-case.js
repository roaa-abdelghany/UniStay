'use strict';

// The rules of the fridge alarm's game, without any database (lib/fridge-alarm.js writes it).
// A resident says something of theirs was taken. Each player secretly names a suspect or says they
// do not know, and any but the reporter may say "it was me", which ends it. Once everyone still
// living there has answered, or after a day, the one named by most players, and by at least two, is
// shown as the suspect; otherwise nobody is. The app cannot know who took anything.
//
// fridgeCases/{propertyId} holds the last case of a listing: {caseId, reporterId, item, players,
// votes: {uid: suspect uid, or ''}, status: 'open' | 'closed', outcome: '' | 'confessed' |
// 'suspect' | 'unsolved' | 'cancelled', culpritId, count, voted, openedAt, closedAt,
// raisedAt: {uid: when they last raised one}}. The votes are dropped when it closes.

/** How long a case stays open, how long its result is shown, and the wait between two of one's own. */
const OPEN_MS = 24 * 60 * 60 * 1000;
const SHOW_MS = 24 * 60 * 60 * 1000;
const COOLDOWN_MS = 60 * 60 * 1000;
/** One player's word does not name anyone. */
const MIN_VOTES = 2;

/** `record` closed with `outcome`. */
function close(record, outcome, at, { culpritId = '', count = 0 } = {}) {
  return {
    ...record,
    status: 'closed',
    outcome,
    culpritId,
    count,
    voted: Object.keys(record.votes).length,
    votes: {},
    closedAt: at,
  };
}

/** The case as it stands at `now`, with the votes of those who no longer live there dropped. */
function settle(record, residents, now) {
  if (!record || record.status !== 'open') return record;
  const players = record.players.filter((id) => residents.includes(id));
  const votes = Object.fromEntries(Object.entries(record.votes).filter(([id]) => players.includes(id)));
  const everyone = players.every((id) => id in votes);
  const ends = record.openedAt + OPEN_MS;
  if (!everyone && now < ends) return record;
  const tally = new Map();
  for (const suspect of Object.values(votes)) {
    if (suspect && players.includes(suspect)) tally.set(suspect, (tally.get(suspect) ?? 0) + 1);
  }
  const [first, second] = [...tally].sort((a, b) => b[1] - a[1]);
  const named = first && first[1] >= MIN_VOTES && first[1] > (second?.[1] ?? 0);
  return close({ ...record, votes }, named ? 'suspect' : 'unsolved', Math.min(now, ends),
    named ? { culpritId: first[0], count: first[1] } : {});
}

/**
 * The case as `uid` is shown it, or null: for those who are not its players, once its result is old
 * or it was called off, and across a block with the reporter. `visible` are the residents `uid` sees.
 * Who has answered is told, never what.
 */
function caseView(record, uid, visible, now) {
  if (!record || !record.players.includes(uid) || !visible.includes(record.reporterId)) return null;
  const open = record.status === 'open';
  if (!open && (record.outcome === 'cancelled' || now >= record.closedAt + SHOW_MS)) return null;
  const players = record.players.filter((id) => visible.includes(id));
  return {
    id: record.caseId,
    item: record.item,
    reporterId: record.reporterId,
    mine: record.reporterId === uid,
    open,
    outcome: record.outcome,
    culpritId: visible.includes(record.culpritId) ? record.culpritId : '',
    count: record.count,
    voted: record.voted,
    players,
    answered: open ? players.filter((id) => id in record.votes) : [],
    iAnswered: uid in record.votes,
  };
}

/** `record` without a deleted account, or null when nothing of the case may stay: it was theirs. */
function without(record, uid) {
  if (record.reporterId === uid) return null;
  const votes = Object.fromEntries(
    Object.entries(record.votes)
      .filter(([id]) => id !== uid)
      .map(([id, suspect]) => [id, suspect === uid ? '' : suspect]),
  );
  const { [uid]: _, ...raisedAt } = record.raisedAt ?? {};
  const accused = record.culpritId === uid;
  return {
    ...record,
    players: record.players.filter((id) => id !== uid),
    votes,
    raisedAt,
    culpritId: accused ? '' : record.culpritId,
    count: accused ? 0 : record.count,
    outcome: accused ? 'unsolved' : record.outcome,
  };
}

module.exports = { OPEN_MS, SHOW_MS, COOLDOWN_MS, MIN_VOTES, close, settle, caseView, without };
