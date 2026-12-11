'use strict';

// A landlord's typical reply time: how long students waited for an answer to a message or to a
// booking or visit request.
//
// replyTimes/{landlordId}/samples/recent ({ list: { id: { minutes, at } } }) holds the newest such
// waits in one document, so that counting one reads two documents however many there are. It is
// readable by no client. The waits:
//   - messages: from the first of a student's unanswered messages to the landlord's next one, at
//     most one for each conversation and day it was asked, so that one lively chat cannot outweigh
//     the rest;
//   - requests: from the request to the landlord's first answer (accept, reject or cancel).
// A sample is counted once, so a repeated or late event changes nothing. Messages and requests never
// answered make none, nor do those answered before this was deployed.
//
// replyTimes/{landlordId} ({ minutes, count }) is the median of the newest samples, which signed-in
// users read. It exists only with MIN_SAMPLES of them or more. Written only here.

const { createHash } = require('node:crypto');
const { cairoToday } = require('./booking');

// ReplyTime.minimumSamples in the apps.
const MIN_SAMPLES = 5;
// The newest samples kept and counted.
const MAX_SAMPLES = 50;
// A longer wait counts as this long.
const MAX_MINUTES = 30 * 24 * 60;
// How far back in a conversation the unanswered messages are looked for.
const THREAD_LOOKBACK = 50;
// The newest messages read first. They usually show that a message answers nothing (the one before
// it is the sender's own), or hold every message it answers. More than two, because the apps order
// messages by the sending device's clock, which may differ from the server's order.
const FIRST_LOOK = 5;
// The statuses by which an owner answers a request.
const ANSWERS = ['Accepted', 'Rejected', 'Cancelled'];

const validId = (v) => typeof v === 'string' && v !== '' && !v.includes('/');

const minutesBetween = (from, to) => Math.min(MAX_MINUTES, Math.max(1, Math.round((to - from) / 60000)));

/** The middle value, rounded to whole minutes. */
function median(values) {
  const sorted = [...values].sort((a, b) => a - b);
  const middle = sorted.length >> 1;
  return sorted.length % 2 ? sorted[middle] : Math.round((sorted[middle - 1] + sorted[middle]) / 2);
}

/**
 * Stores the sample `id` of a landlord unless there is one, and recomputes their figure, in one
 * transaction. Nothing is written for a deleted account. Returns whether the sample is new.
 */
async function addSample(db, landlordId, id, sample) {
  const summary = db.doc(`replyTimes/${landlordId}`);
  const recent = db.doc(`replyTimes/${landlordId}/samples/recent`);
  return db.runTransaction(async (tx) => {
    if ((await tx.get(db.doc(`deletedAccounts/${landlordId}`))).exists) return false;
    const stored = (await tx.get(recent)).get('list') ?? {};
    if (Object.hasOwn(stored, id)) return false;
    // One that is older than all those kept is not stored.
    const kept = [[id, sample], ...Object.entries(stored)]
      .sort(([, a], [, b]) => b.at - a.at)
      .slice(0, MAX_SAMPLES);
    tx.set(recent, { list: Object.fromEntries(kept) });
    if (kept.length >= MIN_SAMPLES) {
      tx.set(summary, { minutes: median(kept.map(([, s]) => s.minutes)), count: kept.length });
    } else {
      tx.delete(summary);
    }
    return true;
  });
}

// A role never changes, so each instance asks for an account's role once.
const ROLES_KEPT = 5000;
const roles = new WeakMap(); // db -> Map(uid -> role)

async function roleOf(db, uid) {
  let known = roles.get(db);
  if (!known) roles.set(db, (known = new Map()));
  if (known.has(uid)) return known.get(uid);
  const role = (await db.doc(`roles/${uid}`).get()).get('role');
  if (role) {
    if (known.size >= ROLES_KEPT) known.delete(known.keys().next().value);
    known.set(uid, role);
  }
  return role;
}

/**
 * The first of the unanswered messages from `asker` that the message `id` answers, among the newest
 * `size` messages of the conversation: { asked } (null when it answers none), with `open` true when
 * older messages that were not read may belong to the answer.
 */
async function askedBefore(db, threadId, id, asker, size) {
  const { docs } = await db.collection('messages')
    .where('threadId', '==', threadId)
    .orderBy('createdAt', 'desc')
    .limit(size)
    .get();
  const thread = docs
    .map((d) => ({ id: d.id, sender: d.get('senderId'), at: d.createTime.toMillis() }))
    .sort((a, b) => a.at - b.at);
  let i = thread.findIndex((m) => m.id === id);
  let asked = null;
  while (i > 0 && thread[i - 1].sender === asker) {
    i -= 1;
    asked = thread[i];
  }
  // Stopped at the oldest one read, with older ones left.
  return { asked, open: i <= 0 && docs.length >= size };
}

/**
 * Counts the new message `snap` if it is a landlord's answer to unanswered messages. Judged from the
 * conversation as stored, by the server's times of the messages.
 */
async function recordMessageReply(db, snap) {
  const { senderId, receiverId, threadId } = snap.data();
  if (![senderId, receiverId].every(validId) || typeof threadId !== 'string' || threadId === '') return false;
  // Only a landlord's answers count.
  if ((await roleOf(db, senderId)) !== 'landlord') return false;
  let found = await askedBefore(db, threadId, snap.id, receiverId, FIRST_LOOK);
  if (found.open) found = await askedBefore(db, threadId, snap.id, receiverId, THREAD_LOOKBACK);
  // Unanswered messages beyond the lookback count from the oldest one it reaches.
  const { asked } = found;
  if (!asked) return false;
  const answeredAt = snap.createTime.toMillis();
  // The conversation is hashed: a sample's id then names nobody.
  const key = createHash('sha256').update(`${threadId}|${cairoToday(asked.at)}`).digest('hex').slice(0, 32);
  return addSample(db, senderId, `m_${key}`, { minutes: minutesBetween(asked.at, answeredAt), at: answeredAt });
}

/**
 * Counts a change of a booking if it is its owner's answer to a pending request. `askedAtMs` is when
 * the request was made and `answeredAtMs` when it changed. Only a booking's first answer counts.
 */
async function recordBookingAnswer(db, { bookingId, before, after, askedAtMs, answeredAtMs }) {
  const { landlordId, status, updatedBy } = after;
  if (before.status !== 'Pending' || !ANSWERS.includes(status)) return false;
  if (!validId(landlordId) || updatedBy !== landlordId) return false;
  return addSample(db, landlordId, `b_${bookingId}`, {
    minutes: minutesBetween(askedAtMs, answeredAtMs),
    at: answeredAtMs,
  });
}

/** Removes a deleted account's figure and samples. */
async function removeReplyTimes(db, uid) {
  await db.recursiveDelete(db.doc(`replyTimes/${uid}`));
}

module.exports = {
  MIN_SAMPLES, MAX_SAMPLES, MAX_MINUTES, median, recordMessageReply, recordBookingAnswer, removeReplyTimes,
};
