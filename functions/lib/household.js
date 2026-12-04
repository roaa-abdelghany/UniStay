'use strict';

// The roommate home. Its members are the students living at one listing today: those with an
// accepted move-in that holds a bed (bedTaken, written by the server only) and whose stay has begun
// and not ended. Nothing about membership is stored, so a stay that ends leaves the home at once.
// What a member says they are doing is kept in homeStatus/{uid} with the listing it was said at,
// written here only; one document an account, which account deletion removes. Roommates see each other's first name and that status, and nothing across a block.
//
// The shared fridge is one document a listing, fridges/{propertyId} = {items: [{id, ownerId, name,
// shared, at}], ownerIds}, read and written here only, so that opening the home costs one read more.
// An item is its owner's: theirs to take out or share. A shared one any roommate may mark used up.
// Items of someone who no longer lives there are not shown, and the next change drops them.
//
// The fridge alarm and its game are lib/fridge-alarm.js, the task board lib/chores.js; `myHome`
// shows the case and the board they left.

const { randomBytes } = require('node:crypto');
const { HttpsError } = require('firebase-functions/v2/https');
const { hasBlocked } = require('./blocks');
const { cairoToday, isCalendarDate, stayEnd } = require('./booking');
const { settle, caseView, without } = require('./alarm-case');
const chores = require('./chore-board');

const STATUSES = ['home', 'studying', 'sleeping', 'cooking', 'cleaning', 'away'];
const MAX_MEMBERS = 12;
/** Fridge items one person may keep, and all of them together. */
const MAX_OWN_ITEMS = 20;
const MAX_ITEMS = 200;
/** The longest item name, in UTF-16 units: the app allows 40 characters, some of which take two. */
const MAX_ITEM_NAME = 80;

/** Whether `booking` means its student lives at the listing on `today` (yyyy-mm-dd). */
function livesThere(booking, today) {
  return (
    booking.status === 'Accepted' &&
    booking.kind === 'booking' &&
    booking.bedTaken === true &&
    isCalendarDate(booking.date) &&
    booking.date <= today &&
    today <= stayEnd(booking.date, booking.durationMonths)
  );
}

/** The listing the student lives at today (the latest move-in if there are two), or null. */
async function homeOf(db, uid, today) {
  const mine = await db.collection('bookings').where('studentId', '==', uid).where('status', '==', 'Accepted').get();
  const current = mine.docs
    .map((d) => d.data())
    .filter((b) => livesThere(b, today))
    .sort((a, b) => b.date.localeCompare(a.date));
  return current.length ? current[0].propertyId : null;
}

const firstName = (name) => (typeof name === 'string' ? name.trim().split(/\s+/)[0] : '').slice(0, 20);

/** The students living at the listing today. */
async function residentsOf(db, propertyId, today) {
  const bookings = await db.collection('bookings').where('propertyId', '==', propertyId).where('status', '==', 'Accepted').get();
  return [...new Set(bookings.docs.map((d) => d.data()).filter((b) => livesThere(b, today)).map((b) => b.studentId))];
}

/** The residents `uid` sees, themselves first: nobody across a block, and no more than the home holds. */
async function visibleTo(db, uid, residents) {
  const visible = await Promise.all(
    residents
      .filter((id) => id !== uid)
      .sort()
      .map(async (id) => {
        const blocked = (await hasBlocked(db, uid, id)) || (await hasBlocked(db, id, uid));
        return blocked ? null : id;
      }),
  );
  return [uid, ...visible.filter(Boolean)].slice(0, MAX_MEMBERS);
}

const fridgeRef = (db, propertyId) => db.doc(`fridges/${propertyId}`);
const caseRef = (db, propertyId) => db.doc(`fridgeCases/${propertyId}`);
const choresRef = (db, propertyId) => db.doc(`choreBoards/${propertyId}`);

/** The items of the people in `ids`, as `uid` is shown them: the newest first. */
function fridgeView(items, ids, uid) {
  return (Array.isArray(items) ? items : [])
    .filter((item) => ids.includes(item.ownerId))
    .sort((a, b) => b.at - a.at)
    .map((item) => ({
      id: item.id,
      name: item.name,
      shared: item.shared === true,
      ownerId: item.ownerId,
      mine: item.ownerId === uid,
    }));
}

/**
 * The `myHome` callable. Resolves to `{home: null}` for someone who lives nowhere, otherwise
 * `{home: {propertyId, title, members: [{id, name, status, me}], fridge: [{id, name, shared,
 * ownerId, mine}], alarm, chores}}`, the caller first. `alarm` is null or what lib/alarm-case.js
 * shows, `chores` what lib/chore-board.js shows.
 */
async function myHome({ db, now = Date.now }, { uid }) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in to open your home.');
  const today = cairoToday(now());
  const propertyId = await homeOf(db, uid, today);
  if (!propertyId) return { home: null };
  const [listing, residents, fridge, alarm, board] = await Promise.all([
    db.doc(`properties/${propertyId}`).get(),
    residentsOf(db, propertyId, today),
    fridgeRef(db, propertyId).get(),
    caseRef(db, propertyId).get(),
    choresRef(db, propertyId).get(),
  ]);
  const ids = await visibleTo(db, uid, residents);
  const members = await Promise.all(
    ids.map(async (id) => {
      const [profile, state] = await Promise.all([
        db.doc(`users/${id}`).get(),
        db.doc(`homeStatus/${id}`).get(),
      ]);
      // What was said at an earlier home does not follow someone to this one.
      const status = state.data()?.propertyId === propertyId ? state.data().status : null;
      return profile.exists
        ? { id, name: firstName(profile.data().name), status: STATUSES.includes(status) ? status : 'home', me: id === uid }
        : null;
    }),
  );
  const shown = members.filter(Boolean);
  return {
    home: {
      propertyId,
      title: listing.data()?.title ?? '',
      members: shown,
      fridge: fridgeView(fridge.data()?.items, shown.map((m) => m.id), uid),
      alarm: caseView(settle(alarm.data(), residents, now()), uid, shown.map((m) => m.id), now()),
      chores: chores.boardView(chores.settle(board.data(), residents, now()).board, residents, uid,
        shown.map((m) => m.id)),
    },
  };
}

/** The `setHomeStatus` callable: `data` is `{status}`, for the caller in the home they live in. */
async function setHomeStatus({ db, now = Date.now }, { uid, data }) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in to open your home.');
  const status = data?.status;
  if (!STATUSES.includes(status)) throw new HttpsError('invalid-argument', 'Choose a status.');
  const propertyId = await homeOf(db, uid, cairoToday(now()));
  if (!propertyId) throw new HttpsError('permission-denied', 'The home opens once you have moved in.');
  await db.doc(`homeStatus/${uid}`).set({ propertyId, status, at: now() });
  return { status };
}

/** An item name as it is kept, or null when it is not one: one line, trimmed. */
function itemName(value) {
  if (typeof value !== 'string') return null;
  const name = value.replace(/[\s\p{Cc}]+/gu, ' ').trim();
  return name && name.length <= MAX_ITEM_NAME ? name : null;
}

/**
 * The `updateFridge` callable. `data` is `{action: 'add', name, shared}`, `{action: 'share', id,
 * shared}` or `{action: 'remove', id}`. Resolves to `{fridge}` as `myHome` shows it. Taking out
 * what is no longer there changes nothing, since a roommate may have been first.
 */
async function updateFridge({ db, now = Date.now, newId = () => randomBytes(9).toString('base64url') }, { uid, data }) {
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in to open your home.');
  const action = data?.action;
  if (!['add', 'share', 'remove'].includes(action)) throw new HttpsError('invalid-argument', 'Choose what to do.');
  const name = action === 'add' ? itemName(data.name) : null;
  if (action === 'add' && !name) throw new HttpsError('invalid-argument', 'Name the item in up to 40 characters.');
  if (action !== 'remove' && typeof data.shared !== 'boolean') {
    throw new HttpsError('invalid-argument', 'Say whether the item is for everyone.');
  }
  if (action !== 'add' && typeof data.id !== 'string') throw new HttpsError('invalid-argument', 'Choose an item.');
  const propertyId = await homeOf(db, uid, cairoToday(now()));
  if (!propertyId) throw new HttpsError('permission-denied', 'The home opens once you have moved in.');
  const [profile, suspension, residents] = await Promise.all([
    db.doc(`users/${uid}`).get(),
    db.doc(`suspensions/${uid}`).get(),
    residentsOf(db, propertyId, cairoToday(now())),
  ]);
  if (!profile.exists) throw new HttpsError('permission-denied', 'This account has no profile.');
  // What is written here is read by others. Taking things out stays possible.
  if (suspension.exists && action !== 'remove') throw new HttpsError('permission-denied', 'Your account is suspended.');
  const ids = await visibleTo(db, uid, residents);
  const ref = fridgeRef(db, propertyId);
  const items = await db.runTransaction(async (tx) => {
    const stored = (await tx.get(ref)).data()?.items;
    const kept = (Array.isArray(stored) ? stored : []).filter((item) => residents.includes(item.ownerId));
    if (action === 'add') {
      if (kept.filter((item) => item.ownerId === uid).length >= MAX_OWN_ITEMS || kept.length >= MAX_ITEMS) {
        throw new HttpsError('resource-exhausted', 'The fridge is full. Take something out first.');
      }
      kept.push({ id: newId(), ownerId: uid, name, shared: data.shared, at: now() });
    } else {
      const at = kept.findIndex((item) => item.id === data.id && ids.includes(item.ownerId));
      if (at < 0) {
        if (action === 'share') throw new HttpsError('not-found', 'That item is no longer in the fridge.');
      } else {
        const mine = kept[at].ownerId === uid;
        if (!mine && !(action === 'remove' && kept[at].shared === true)) {
          throw new HttpsError('permission-denied', 'Only its owner can do that.');
        }
        if (action === 'remove') kept.splice(at, 1);
        else kept[at] = { ...kept[at], shared: data.shared };
      }
    }
    tx.set(ref, { items: kept, ownerIds: [...new Set(kept.map((item) => item.ownerId))] });
    return kept;
  });
  return { fridge: fridgeView(items, ids, uid) };
}

/**
 * Takes a deleted account out of the fridge alarms (lib/erase.js): a case they raised goes, with the
 * notices about it, which name them; from others they are removed as a player and as a suspect.
 */
async function forgetInCases(db, uid) {
  const cases = await db.collection('fridgeCases').where('players', 'array-contains', uid).get();
  for (const found of cases.docs) {
    const gone = await db.runTransaction(async (tx) => {
      const record = (await tx.get(found.ref)).data();
      if (!record) return null;
      const kept = without(record, uid);
      if (kept) tx.set(found.ref, kept);
      else tx.delete(found.ref);
      return kept ? null : record;
    });
    if (!gone) continue;
    for (const player of gone.players.filter((id) => id !== uid)) {
      for (const code of ['fridge_alarm', 'fridge_verdict']) {
        await db.doc(`users/${player}/notifications/${code}-${gone.caseId}`).delete();
      }
    }
  }
}

/** Takes a deleted account off every task board (lib/erase.js). */
async function forgetInChores(db, uid) {
  const boards = await db.collection('choreBoards').where('ids', 'array-contains', uid).get();
  for (const found of boards.docs) {
    await db.runTransaction(async (tx) => {
      const board = (await tx.get(found.ref)).data();
      if (board) tx.set(found.ref, chores.without(board, uid));
    });
  }
}

/** Takes a deleted account's items out of every fridge (lib/erase.js). */
async function emptyFridgesOf(db, uid) {
  const fridges = await db.collection('fridges').where('ownerIds', 'array-contains', uid).get();
  for (const found of fridges.docs) {
    await db.runTransaction(async (tx) => {
      const items = ((await tx.get(found.ref)).data()?.items ?? []).filter((item) => item.ownerId !== uid);
      tx.set(found.ref, { items, ownerIds: [...new Set(items.map((item) => item.ownerId))] });
    });
  }
}

module.exports = {
  STATUSES, MAX_OWN_ITEMS, livesThere, myHome, setHomeStatus, updateFridge, emptyFridgesOf, forgetInCases,
  homeOf, residentsOf, visibleTo, itemName, firstName, caseRef, choresRef, forgetInChores,
};
