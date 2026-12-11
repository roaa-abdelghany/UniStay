'use strict';

// Account deletion: what becomes of a deleted person's records. Pure parts only; index.js and
// lib/erase.js do the writes. Inbox and profile records are removed; shared records keep their
// content and lose the person's name and contact details.

const { ACTIVE } = require('./booking');

// A batched write takes at most 500 operations; 450 leaves room for the ones added per step.
const BATCH = 450;

/** Splits `items` into groups of at most `size`. */
function chunk(items, size = BATCH) {
  const out = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}

/** What a booking keeps of a deleted person: the fields to change, or null when there is nothing. */
function bookingPatch(booking, uid) {
  const patch = {};
  if (booking.studentId === uid) {
    // Only what is still there: a repeat run then writes nothing.
    if (booking.studentName) patch.studentName = '';
    if (booking.studentPhone) patch.studentPhone = '';
    if (booking.notes) patch.notes = '';
  }
  // An open request cannot go on without the person. The change is the system's, so the booking
  // trigger sends no notice: lib/erase.js tells the other party itself.
  if (ACTIVE.includes(booking.status)) {
    patch.status = 'Cancelled';
    patch.updatedBy = 'system';
  }
  return Object.keys(patch).length > 0 ? patch : null;
}

/**
 * What a chat message keeps of a deleted person: the name on their side, or null when that name is
 * already blank (a retry then writes nothing).
 */
function messagePatch(message, uid) {
  if (message.senderId === uid) return message.senderName === '' ? null : { senderName: '' };
  if (message.receiverId === uid) return message.receiverName === '' ? null : { receiverName: '' };
  return null;
}

/** A review keeps its rating, text and categories; the author becomes a deleted user. */
const REVIEW_PATCH = Object.freeze({ userName: '', userAvatarUrl: null });

/** The review's patch, or null when its author is already shown as deleted. */
function reviewPatch(review) {
  return review.userName === '' && review.userAvatarUrl === null ? null : { ...REVIEW_PATCH };
}

module.exports = { BATCH, chunk, bookingPatch, messagePatch, REVIEW_PATCH, reviewPatch };
