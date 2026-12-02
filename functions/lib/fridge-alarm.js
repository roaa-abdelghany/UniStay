'use strict';

// The `fridgeAlarm` callable: raising the alarm of a roommate home and playing its game
// (lib/alarm-case.js holds the rules). The record is read and written here and by `myHome` only.

const { randomBytes } = require('node:crypto');
const { HttpsError } = require('firebase-functions/v2/https');
const { cairoToday } = require('./booking');
const { COOLDOWN_MS, close, settle, caseView } = require('./alarm-case');
const { homeOf, residentsOf, visibleTo, itemName, firstName, caseRef } = require('./household');

const ACTIONS = ['raise', 'vote', 'confess', 'cancel'];

/**
 * `data` is `{action: 'raise', item}`, `{action: 'vote', caseId, suspectId}` (an empty suspect for
 * "I do not know"), `{action: 'confess', caseId}` or `{action: 'cancel', caseId}`. Resolves to
 * `{alarm}` as `myHome` shows it. A vote is final, and acting on a case that has just closed
 * changes nothing. `tell({ uid, eventId, code, args })` notifies one player.
 */
async function fridgeAlarm(
  { db, now = Date.now, newId = () => randomBytes(9).toString('base64url'), tell = async () => {} },
  { uid, data },
) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in to open your home.');
  const action = data?.action;
  if (!ACTIONS.includes(action)) throw new HttpsError('invalid-argument', 'Choose what to do.');
  const item = action === 'raise' ? itemName(data.item) : null;
  if (action === 'raise' && !item) throw new HttpsError('invalid-argument', 'Say what is missing in up to 40 characters.');
  if (action !== 'raise' && typeof data.caseId !== 'string') throw new HttpsError('invalid-argument', 'Choose a case.');
  if (action === 'vote' && typeof data.suspectId !== 'string') {
    throw new HttpsError('invalid-argument', 'Choose a suspect.');
  }
  const propertyId = await homeOf(db, uid, cairoToday(now()));
  if (!propertyId) throw new HttpsError('permission-denied', 'The home opens once you have moved in.');
  const [profile, suspension, residents] = await Promise.all([
    db.doc(`users/${uid}`).get(),
    db.doc(`suspensions/${uid}`).get(),
    residentsOf(db, propertyId, cairoToday(now())),
  ]);
  if (!profile.exists) throw new HttpsError('permission-denied', 'This account has no profile.');
  // These two put something in front of others.
  if (suspension.exists && (action === 'raise' || action === 'vote')) {
    throw new HttpsError('permission-denied', 'Your account is suspended.');
  }
  const visible = await visibleTo(db, uid, residents);
  const ref = caseRef(db, propertyId);
  const { record, raised, closedNow } = await db.runTransaction(async (tx) => {
    const stored = (await tx.get(ref)).data();
    const at = now();
    let record = settle(stored, residents, at);
    let raised = false;
    if (action === 'raise') {
      if (record?.status === 'open') throw new HttpsError('already-exists', 'An alarm is already on.');
      const last = record?.raisedAt?.[uid];
      if (last && at - last < COOLDOWN_MS) {
        throw new HttpsError('resource-exhausted', 'You raised an alarm a short while ago.');
      }
      if (visible.length < 2) throw new HttpsError('failed-precondition', 'There is nobody else at home.');
      record = {
        caseId: newId(),
        reporterId: uid,
        item,
        players: visible,
        votes: {},
        status: 'open',
        outcome: '',
        culpritId: '',
        count: 0,
        voted: 0,
        openedAt: at,
        closedAt: 0,
        raisedAt: {
          ...Object.fromEntries(Object.entries(record?.raisedAt ?? {}).filter(([id]) => residents.includes(id))),
          [uid]: at,
        },
      };
      raised = true;
    } else {
      if (!record || record.caseId !== data.caseId || !record.players.includes(uid) || !visible.includes(record.reporterId)) {
        throw new HttpsError('not-found', 'That case is over.');
      }
      const mine = record.reporterId === uid;
      if (action === 'cancel' && !mine) throw new HttpsError('permission-denied', 'Only the one who raised it can do that.');
      if (action === 'confess' && mine) throw new HttpsError('permission-denied', 'It is your own alarm.');
      if (record.status === 'open') {
        if (action === 'cancel') record = close(record, 'cancelled', at);
        else if (action === 'confess') record = close(record, 'confessed', at, { culpritId: uid });
        else if (!(uid in record.votes)) {
          const suspect = data.suspectId;
          const allowed = suspect === '' || (suspect !== uid && suspect !== record.reporterId
            && record.players.includes(suspect) && visible.includes(suspect));
          if (!allowed) throw new HttpsError('invalid-argument', 'Choose a suspect.');
          record = settle({ ...record, votes: { ...record.votes, [uid]: suspect } }, residents, at);
        }
      }
    }
    if (record !== stored) tx.set(ref, record);
    const wasOpen = stored?.status === 'open' || raised;
    return { record, raised, closedNow: wasOpen && record.status === 'closed' && record.outcome !== 'cancelled' };
  });
  if (raised || closedNow) {
    const code = raised ? 'fridge_alarm' : 'fridge_verdict';
    const args = raised ? { name: firstName(profile.data().name), item: record.item } : { item: record.item };
    // The alarm stands whether or not each notice gets through.
    await Promise.allSettled(
      record.players
        .filter((id) => id !== uid && residents.includes(id))
        .map((id) => tell({ uid: id, eventId: `${code}-${record.caseId}`, code, args })),
    );
  }
  return { alarm: caseView(record, uid, visible, now()) };
}

module.exports = { fridgeAlarm };
