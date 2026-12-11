'use strict';

// Conversations.
//
// A new one cannot start about a listing that is hidden from students (lib/visibility.js). The rules
// cannot say so (a message create has no document lookup to spare), so the server takes such a
// message back.
//
// Each one that has messages also has a record, conversations/{threadId}, written only here: what the
// apps' conversation list reads. It is made from the messages, profiles and listing as they are, not
// from an event, so a repeated or late run cannot bring back anything older.

const { isDeepStrictEqual } = require('node:util');
const { FieldPath } = require('firebase-admin/firestore');
const { chunk } = require('./account');
const { markerRef, isSameWrite } = require('./events');

/** Whether `v` is usable as one segment of a document path. */
const validId = (v) => typeof v === 'string' && v !== '' && !v.includes('/');

/**
 * Judges the new message `ref` (created at `createTime`) of event `eventId`: one written to the
 * owner of a hidden listing, by a student who has made no contact with that owner before (no
 * contacts record, so this must run before the message's own contact is recorded), is deleted.
 * Existing conversations go on.
 *
 * Judged from the documents as they are now, and decided once: the answer is kept with the event, in
 * the same transaction as the delete, so a repeat gives it again, whatever has changed since.
 * Returns { refused, property }, `property` being the listing's title.
 */
async function refuseNewConversation(db, { eventId, ref, createTime, message }) {
  const { propertyId, senderId, receiverId } = message;
  if (![propertyId, senderId, receiverId].every(validId)) return { refused: false };
  const marker = markerRef(db, senderId, eventId);
  return db.runTransaction(async (tx) => {
    const decided = (await tx.get(marker)).get('refused');
    if (decided !== undefined) return { refused: true, property: decided };
    const listing = await tx.get(db.doc(`properties/${propertyId}`));
    // The owner's own messages, and messages about another's listing, are not this check's.
    if (!listing.exists || listing.get('hidden') !== true || listing.get('landlordId') !== receiverId) {
      return { refused: false };
    }
    if ((await tx.get(db.doc(`contacts/${receiverId}__${senderId}`))).exists) return { refused: false };
    const stored = await tx.get(ref);
    const property = listing.get('title') || '';
    if (isSameWrite(stored, createTime)) tx.delete(ref);
    tx.set(marker, { refused: property }, { merge: true });
    return { refused: true, property };
  });
}

// The list shows one line of the newest message.
const PREVIEW_LENGTH = 200;

// A thread id the apps make is a document id too. Firestore reserves a few forms, which a message
// stored before the rules checked thread ids could have.
const recordId = (v) => validId(v) && v !== '.' && v !== '..' && !/^__.*__$/.test(v);

const conversationRef = (db, threadId) => db.doc(`conversations/${threadId}`);

const string = (v) => (typeof v === 'string' ? v : '');

/** A message's time in milliseconds. */
const millis = (v) => (typeof v === 'number' ? v : (v?.toMillis?.() ?? 0));

/** The name `uid` has now: '' for a deleted account, null when there is no profile to take it from. */
async function nameNow(tx, db, uid) {
  if ((await tx.get(db.doc(`deletedAccounts/${uid}`))).exists) return '';
  const name = (await tx.get(db.doc(`users/${uid}`))).get('name');
  return typeof name === 'string' && name !== '' ? name : null;
}

/**
 * What the record of the conversation `threadId` is to be, read through `read` (a transaction, or
 * plain reads), the stored record first. Returns { result, next }: `result` as syncConversation
 * returns it, `next` the record to write (null to remove it, undefined to write nothing).
 */
async function wantedRecord(db, threadId, read) {
  const thread = db.collection('messages').where('threadId', '==', threadId);
  const stored = await read.get(conversationRef(db, threadId));
  const [newest] = (await read.get(thread.orderBy('createdAt', 'desc').limit(1))).docs;
  if (!newest) return stored.exists ? { result: 'removed', next: null } : { result: 'none' };
  const m = newest.data();
  const { senderId, receiverId, propertyId } = m;
  if (!validId(senderId) || !validId(receiverId) || senderId === receiverId) return { result: 'skipped' };
  const participants = [senderId, receiverId].sort();
  const names = {};
  const unread = {};
  for (const uid of participants) {
    // Without a profile to take it from, the name the message was sent with stands.
    const sent = string(uid === senderId ? m.senderName : m.receiverName);
    names[uid] = (await nameNow(read, db, uid)) ?? sent;
    const waiting = thread.where('receiverId', '==', uid).where('read', '==', false);
    unread[uid] = (await read.get(waiting.count())).data().count;
  }
  const listing = validId(propertyId) ? await read.get(db.doc(`properties/${propertyId}`)) : null;
  const next = {
    participants,
    names,
    propertyId: string(propertyId),
    propertyTitle: string(m.propertyTitle),
    listingRemoved: !listing?.exists,
    // Cut by code points: a UTF-16 cut can split an emoji and leave an invalid character.
    lastText: Array.from(string(m.text)).slice(0, PREVIEW_LENGTH).join(''),
    lastSenderId: senderId,
    updatedAt: millis(m.createdAt),
    unread,
  };
  if (stored.exists && isDeepStrictEqual(stored.data(), next)) return { result: 'unchanged' };
  return { result: stored.exists ? 'updated' : 'created', next };
}

/** Reads outside a transaction, in its shape. */
const plainRead = { get: (target) => target.get() };

/**
 * Brings the record of one conversation in step with its messages: its two participants and their
 * names, the listing, the newest message, and how many messages each has not read. A conversation
 * with no message left has no record. The rules tie a thread id to its listing and two participants,
 * so the newest message speaks for all of them.
 *
 * Safe to repeat and to race: the record is read first, so that two runs for one conversation take
 * turns, and everything else is read after it. With `apply` false nothing is written. Returns
 * 'created', 'updated', 'removed', 'unchanged', 'none' (no message and no record) or 'skipped' (not
 * a conversation that can be recorded).
 *
 * With `look` it first looks without a transaction, and stops there when there is nothing to write:
 * many messages removed or anonymised at once raise a run each for the one record, which would
 * otherwise contend for it. That is enough: a record that equals what was read after it needs no
 * write, and any later change of a message raises a run of its own. What the look finds to do is
 * read again in the transaction. A new message always has something to write, so its run goes
 * straight to the transaction and reads everything once.
 */
async function syncConversation(db, threadId, { apply = true, look = true } = {}) {
  if (!recordId(threadId)) return 'skipped';
  if (look) {
    const seen = await wantedRecord(db, threadId, plainRead);
    if (seen.next === undefined) return seen.result;
  }
  return db.runTransaction(async (tx) => {
    const { result, next } = await wantedRecord(db, threadId, tx);
    if (apply && next !== undefined) {
      if (next === null) tx.delete(conversationRef(db, threadId));
      else tx.set(conversationRef(db, threadId), next);
    }
    return result;
  });
}

/** Whether a message's change left everything but its read mark as it was. */
function onlyReadChanged(before, after) {
  if (!before.exists || !after.exists) return false;
  const rest = ({ read, ...others }) => others;
  return isDeepStrictEqual(rest(before.data()), rest(after.data()));
}

/**
 * Brings one person's unread count in a conversation's record up to date after messages to them were
 * marked read: the record and one count, however long the conversation is. Safe to repeat and to
 * race, as syncConversation is, which takes over when there is no record to correct.
 */
async function syncUnread(db, threadId, uid) {
  if (!recordId(threadId)) return 'skipped';
  const ref = conversationRef(db, threadId);
  const waiting = db.collection('messages').where('threadId', '==', threadId)
    .where('receiverId', '==', uid).where('read', '==', false);
  // The record first, so that this run and any other for the conversation take turns.
  const wanted = async (read) => {
    const record = await read.get(ref);
    if (!record.exists || !record.get('participants')?.includes(uid)) return { missing: true };
    const { count } = (await read.get(waiting.count())).data();
    return { count, same: record.get('unread')?.[uid] === count };
  };
  let seen = await wanted(plainRead);
  if (!seen.missing && !seen.same) {
    seen = await db.runTransaction(async (tx) => {
      const now = await wanted(tx);
      // A field path, so that only this person's count is written.
      if (!now.missing && !now.same) tx.update(ref, new FieldPath('unread', uid), now.count);
      return now;
    });
  }
  if (seen.missing) return syncConversation(db, threadId);
  return seen.same ? 'unchanged' : 'updated';
}

/**
 * Brings `uid`'s name on their conversations up to date after they changed it, or blanks it once the
 * account is deleted. The name is read as it is now, in the transaction that writes it, so late or
 * repeated runs cannot restore an older one.
 */
async function followNameInConversations(db, uid) {
  const { docs } = await db.collection('conversations')
    .where('participants', 'array-contains', uid).select('names').get();
  for (const group of chunk(docs)) {
    await db.runTransaction(async (tx) => {
      const name = await nameNow(tx, db, uid);
      if (name === null) return;
      const records = await tx.getAll(...group.map((d) => d.ref));
      for (const record of records) {
        if (!record.exists || record.get('names')?.[uid] === name) continue;
        // A field path, so that only this person's name is written.
        tx.update(record.ref, new FieldPath('names', uid), name);
      }
    });
  }
}

/** Marks the conversations about a listing as being about a removed one, or not, as it is now. */
async function followListingInConversations(db, propertyId) {
  const { docs } = await db.collection('conversations')
    .where('propertyId', '==', propertyId).select('listingRemoved').get();
  for (const group of chunk(docs)) {
    await db.runTransaction(async (tx) => {
      const removed = !(await tx.get(db.doc(`properties/${propertyId}`))).exists;
      const records = await tx.getAll(...group.map((d) => d.ref));
      for (const record of records) {
        if (record.exists && record.get('listingRemoved') !== removed) {
          tx.update(record.ref, { listingRemoved: removed });
        }
      }
    });
  }
}

module.exports = {
  PREVIEW_LENGTH,
  refuseNewConversation,
  conversationRef,
  syncConversation,
  onlyReadChanged,
  syncUnread,
  followNameInConversations,
  followListingInConversations,
};
