'use strict';

// Cloud Functions for UniStay: rate limits, booking checks, notifications and push.
// Pure logic lives in ./lib (unit-tested with node:test); this file wires it to Firestore triggers.

const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getAuth } = require('firebase-admin/auth');
const { getStorage } = require('firebase-admin/storage');
const { setGlobalOptions } = require('firebase-functions/v2');
const {
  onDocumentCreated, onDocumentUpdated, onDocumentDeleted, onDocumentWritten,
} = require('firebase-functions/v2/firestore');
const { onObjectFinalized } = require('firebase-functions/v2/storage');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const functionsV1 = require('firebase-functions/v1');
const logger = require('firebase-functions/logger');
const { enforceLimit, countWithinLimit } = require('./lib/enforce');
const { markDone, claimDone } = require('./lib/events');
const { notify, pushTo } = require('./lib/notify');
const { mapApiNotice } = require('./lib/api-notices');
const { messagePush } = require('./lib/messages');
const { cairoToday, cairoMinutes } = require('./lib/booking');
const { withoutReview } = require('./lib/review');
const { decideBooking, decideReschedule, decideListing, bookingNames } = require('./lib/outcomes');
const { decideAcceptance, releaseBed, releaseDeletedBed, releaseStay } = require('./lib/capacity');
const { unfeatureIfRewritten, uninspectIfRewritten } = require('./lib/listing');
const { markDuplicate } = require('./lib/listing-quality');
const billing = require('./lib/billing-calls');
const paymentCalls = require('./lib/payments-calls');
const payments = require('./lib/payments');
const { endPendingBookings, hasBlocked, withholdsStatusNotice } = require('./lib/blocks');
const { recordContact, recordMessageContact, followRename } = require('./lib/contacts');
const {
  refuseNewConversation, syncConversation, onlyReadChanged, syncUnread, followNameInConversations,
} = require('./lib/conversations');
const { eraseAccount, cancelListingBookings, removeReviewReports, removeListingRecords } = require('./lib/erase');
const studentCards = require('./lib/student-cards');
const daily = require('./lib/daily');
const { syncVisibility } = require('./lib/visibility');
const { dailyUpkeep } = require('./lib/verification');
const replyTimes = require('./lib/reply-times');
const { syncIdentity, samePhoneNumber } = require('./lib/identity');
const { enforceUpload } = require('./lib/upload');
const assistant = require('./lib/assistant');
const emailCode = require('./lib/email-code');
const { listingCache } = require('./lib/assistant-listings');
const route = require('./lib/route');
const household = require('./lib/household');
const { fridgeAlarm } = require('./lib/fridge-alarm');
const { choreBoard } = require('./lib/chores');
const { landlordEmail } = require('./lib/contact-email');

initializeApp();
// A ceiling on what a flood of events or calls can cost. Each instance serves many at once.
setGlobalOptions({ maxInstances: 5 });

const db = () => getFirestore();

// The limited create triggers are retried until they succeed, so that a failure cannot let a
// write escape its limit. Every step may therefore run again (see lib/events.js).
// An event without document data has nothing to judge, and retrying it would fail for days.
const limitedCreate = (document, handler) =>
  onDocumentCreated({ document, retry: true }, (event) => (event.data?.data() ? handler(event) : null));

const limit = (event, uid, kind, options = {}) =>
  enforceLimit(db(), {
    uid,
    kind,
    eventId: event.id,
    offender: event.data.ref,
    createTime: event.data.createTime,
    ...options,
  });

// Notices are retried for an hour and then given up; the limits and checks have no such cut-off.
const NOTICE_RETRY_MS = 60 * 60 * 1000;

function tooLateToNotify(event) {
  if (Date.now() - Date.parse(event.time) <= NOTICE_RETRY_MS) return false;
  logger.warn('notice given up: the event is too old', { eventId: event.id });
  return true;
}

// Retried triggers give up after a day for work that no longer matters by then: the figures. Limits,
// checks, records people read, deletions and anything safety rests on are retried as long as the
// platform retries.
const WORK_RETRY_MS = 24 * 60 * 60 * 1000;

function tooLateToCount(event) {
  if (!(Date.now() - Date.parse(event.time) > WORK_RETRY_MS)) return false;
  logger.warn('figure given up: the event is too old', { eventId: event.id });
  return true;
}

// Chat: rate limit, then the refusal of a new conversation about a hidden listing
// (lib/conversations.js), then the contact a message to a listing's owner makes, then a push to the
// receiver (no inbox entry).
exports.onMessageCreated = limitedCreate('messages/{id}', async (event) => {
  const snap = event.data;
  if (!snap) return;
  const m = snap.data();
  const { allowed, done } = await limit(event, m.senderId, 'message');
  if (!allowed || done) return;
  // Before the contact is recorded: a student who has none is starting a conversation.
  const refusal = await refuseNewConversation(db(), {
    eventId: event.id,
    ref: snap.ref,
    createTime: snap.createTime,
    message: m,
  });
  if (refusal.refused) {
    if (!tooLateToNotify(event)) {
      await notify(db(), {
        uid: m.senderId,
        eventId: event.id,
        code: 'message_refused',
        args: { property: refusal.property },
      });
    }
    await markDone(db(), m.senderId, event.id);
    return;
  }
  // Before the push, so that a landlord who answers it may.
  await recordMessageContact(db(), m);
  // One attempt at the push, claimed in a transaction: two deliveries at once must not both push.
  if (!(await claimDone(db(), m.senderId, event.id))) return;
  try {
    await pushTo(db(), m.receiverId, (lang) => messagePush(lang, m.senderName, m.text), {
      kind: 'message',
      id: m.threadId,
    });
  } catch (err) {
    logger.error('push failed', { eventId: event.id, message: err && err.message });
  }
});

// A conversation's record follows its messages (lib/conversations.js): one sent, marked read,
// anonymised or removed. Retried until it succeeds; it follows the messages as they are, not the
// event.
exports.onMessageWritten = onDocumentWritten({ document: 'messages/{id}', retry: true }, async (event) => {
  if (!event.data) return;
  const { before, after } = event.data;
  // A read mark changes one unread count and nothing else.
  if (onlyReadChanged(before, after)) {
    await syncUnread(db(), after.get('threadId'), after.get('receiverId'));
    return;
  }
  const created = !before.exists && after.exists;
  const threads = new Set((created ? [after] : [before, after]).map((s) => s.get('threadId')));
  // A new message always has something to write, so it is not looked at twice.
  for (const threadId of threads) await syncConversation(db(), threadId, { look: !created });
  // A new message of a landlord may answer a student: it counts for their typical reply time
  // (lib/reply-times.js).
  if (created && !tooLateToCount(event)) await replyTimes.recordMessageReply(db(), after);
});

// The date and time of day in Cairo when a request was made, however late its event is handled.
function requestMoment(event) {
  const at = Date.parse(event.time);
  return { today: cairoToday(at), minutes: cairoMinutes(at) };
}

// What the UniStay API wants said (it has its own database, so none of the triggers above see its writes): one notice per
// document, through the same notify() as every other. The document is removed once handled; an unknown code is logged.
exports.relayApiNotice = onDocumentCreated({ document: 'apiNotices/{id}', retry: true }, async (event) => {
  if (!event.data) return;
  const n = event.data.data();
  const mapped = mapApiNotice(n);
  if (!mapped) {
    logger.warn('apiNotices: dropped a notice it cannot show', { id: event.params.id, code: n && n.code });
  } else {
    await notify(db(), { uid: n.uid, eventId: `api-${event.params.id}`, ...mapped });
  }
  await event.data.ref.delete();
});

// Bookings: rate limit, then the contact the request makes, then validation. Invalid requests are
// cancelled by the system.
exports.onBookingCreated = limitedCreate('bookings/{id}', async (event) => {
  const snap = event.data;
  if (!snap) return;
  const b = snap.data();
  const { allowed, done } = await limit(event, b.studentId, 'booking');
  if (!allowed || done) return;
  // Before the notices, so that a landlord who reads one may write to the student.
  await recordContact(db(), { landlordId: b.landlordId, studentId: b.studentId });

  const outcome = await decideBooking(db(), {
    eventId: event.id,
    ref: snap.ref,
    createTime: snap.createTime,
    booking: b,
    ...requestMoment(event),
  });
  if (outcome.result === 'valid' && !tooLateToCount(event)) {
    await daily.countRequest(db(), {
      propertyId: b.propertyId,
      uid: b.studentId,
      eventId: event.id,
      atMs: Date.parse(event.time),
    });
  }
  // Notices are written once per event and recipient, so a retry completes what is missing.
  if (outcome.result !== 'skipped' && !tooLateToNotify(event)) {
    await sendBookingNotices(event, snap.id, b, outcome);
  }
  await markDone(db(), b.studentId, event.id);
});

async function sendBookingNotices(event, bookingId, b, outcome) {
  if (outcome.result === 'invalid') {
    // Goes to the creator only; the listing may be what is missing.
    await notify(db(), {
      uid: b.studentId,
      eventId: event.id,
      code: 'booking_invalid',
      args: { property: b.propertyTitle || '', reason: outcome.reason },
      bookingId,
    });
    return;
  }

  // A block made before this ran ends the request: the blocked person is told nothing about it.
  const [landlordBlocked, studentBlocked] = await Promise.all([
    hasBlocked(db(), b.studentId, b.landlordId),
    hasBlocked(db(), b.landlordId, b.studentId),
  ]);
  const { property, student } = await bookingNames(db(), b);
  const args = { student, property, date: b.date || '', time: b.timeSlot || '' };
  const visit = b.kind === 'visit';
  if (!landlordBlocked) {
    await notify(db(), {
      uid: b.landlordId,
      eventId: event.id,
      code: visit ? 'new_visit_request' : 'new_booking_request',
      args,
      bookingId,
    });
  }
  if (!studentBlocked) {
    await notify(db(), {
      uid: b.studentId,
      eventId: event.id,
      code: visit ? 'visit_scheduled' : 'booking_sent',
      args: { property, date: b.date || '' },
      bookingId,
    });
  }
}

// Tells the student that the system closed their request, and why, unless a block withholds it.
// `status` is what the request became; `noticeId` names the notice, so that it is sent once.
async function tellStudentClosed({ noticeId, bookingId, before, status, reason, property }) {
  const { studentId, landlordId } = before;
  const withheld = await withholdsStatusNotice(db(), {
    recipient: studentId,
    actor: landlordId,
    before,
    after: { status },
  });
  if (withheld) return;
  await notify(db(), {
    uid: studentId,
    eventId: noticeId,
    code: 'booking_invalid',
    args: { property, reason },
    bookingId,
  });
}

// A student's reschedule that failed its check: the student is told why, and the landlord, who knew
// the request as it was, that it is cancelled.
async function sendRescheduleCancelled(event, before, after, reason) {
  const { studentId, landlordId } = after;
  const bookingId = event.params.id;
  const { property } = await bookingNames(db(), after);
  await notify(db(), {
    uid: studentId,
    eventId: event.id,
    code: 'booking_invalid',
    args: { property, reason },
    bookingId,
  });
  const withheld = await withholdsStatusNotice(db(), {
    recipient: landlordId,
    actor: studentId,
    before,
    after: { status: 'Cancelled' },
  });
  if (withheld) return;
  await notify(db(), {
    uid: landlordId,
    eventId: event.id,
    code: 'booking_status',
    args: { property, status: 'Cancelled', date: before.date || '', time: before.timeSlot || '' },
    bookingId,
  });
}

// A changed booking. Beds, visit slots and stays follow the change first, whoever made it; then a
// party's status, date or time change is told to the other party (the system's own changes are not).
// Retried until it succeeds, so that a failure cannot leave a bed held, a slot given twice or a stay
// that was never earned.
exports.onBookingUpdated = onDocumentUpdated({ document: 'bookings/{id}', retry: true }, async (event) => {
  if (!event.data) return;
  const before = event.data.before.data();
  const after = event.data.after.data();
  const ref = event.data.after.ref;
  // A booking that left Accepted gives its bed back, and a stay it had not reached (lib/capacity.js).
  if (after.status !== 'Accepted' && (before.bedTaken || after.bedTaken)) await releaseBed(db(), ref);
  if (before.status === 'Accepted' && after.status !== 'Accepted') await releaseStayOf(event, after);
  // An accept stands only if the bed or the visit slot is still free.
  const accepting = before.status !== 'Accepted' && after.status === 'Accepted';
  const outcome = accepting
    ? await decideAcceptance(db(), { eventId: event.id, ref, studentId: after.studentId })
    : null;
  // The owner's answer to a request counts for their typical reply time (lib/reply-times.js). Only
  // once capacity holds: a failure here must not delay it, nor lose it.
  if (!tooLateToCount(event)) {
    await replyTimes.recordBookingAnswer(db(), {
      bookingId: event.params.id,
      before,
      after,
      askedAtMs: event.data.after.createTime.toMillis(),
      answeredAtMs: Date.parse(event.time),
    });
  }
  if (accepting) {
    if (outcome.result === 'rejected') {
      if (tooLateToNotify(event)) return;
      const { property } = await bookingNames(db(), after);
      await tellStudentClosed({
        noticeId: event.id,
        bookingId: event.params.id,
        before,
        status: 'Rejected',
        reason: outcome.reason,
        property,
      });
      // The landlord, who accepted, is told too when it is the listing that is unavailable.
      if (outcome.reason === 'unavailable') {
        await notify(db(), {
          uid: after.landlordId,
          eventId: event.id,
          code: 'booking_invalid',
          args: { property, reason: outcome.reason },
          bookingId: event.params.id,
        });
      }
      return;
    }
    if (outcome.result === 'accepted' && !tooLateToCount(event)) {
      await daily.countAcceptance(db(), {
        propertyId: after.propertyId,
        bookingId: event.params.id,
        uid: after.studentId,
        atMs: Date.parse(event.time),
      });
    }
  }
  if (after.updatedBy === 'system') return;
  const changed =
    before.status !== after.status || before.date !== after.date || before.timeSlot !== after.timeSlot;
  if (!changed) return;
  let other = null;
  if (after.updatedBy === after.studentId) other = after.landlordId;
  else if (after.updatedBy === after.landlordId) other = after.studentId;
  if (!other) return;
  // A student's reschedule is checked like a new request.
  if (after.updatedBy === after.studentId && after.status === 'Pending') {
    const outcome = await decideReschedule(db(), {
      eventId: event.id,
      ref,
      booking: after,
      ...requestMoment(event),
    });
    if (outcome.result === 'invalid') {
      if (!tooLateToNotify(event)) await sendRescheduleCancelled(event, before, after, outcome.reason);
      return;
    }
  }
  // A student can edit an open request again and again, so those notices are limited. A cancel
  // (once per booking) and the landlord's answers are not.
  if (after.updatedBy === after.studentId && after.status !== 'Cancelled') {
    const ok = await countWithinLimit(db(), {
      uid: after.studentId,
      kind: 'bookingUpdate',
      eventId: event.id,
      writtenAt: Date.parse(event.time),
    });
    if (!ok) return;
  }
  if (tooLateToNotify(event)) return;
  // No notice from someone the recipient has blocked, nor to someone whose request the block ended.
  if (await withholdsStatusNotice(db(), { recipient: other, actor: after.updatedBy, before, after })) return;
  const { property } = await bookingNames(db(), after);
  await notify(db(), {
    uid: other,
    eventId: event.id,
    code: 'booking_status',
    args: {
      property,
      status: after.status || '',
      date: after.date || '',
      time: after.timeSlot || '',
    },
    bookingId: event.params.id,
  });
});

// A deleted booking (an administrator's removal) gives back the bed it held, and a stay it had not
// reached.
exports.onBookingDeleted = onDocumentDeleted({ document: 'bookings/{id}', retry: true }, async (event) => {
  const booking = event.data?.data();
  if (!booking) return;
  await releaseDeletedBed(db(), { eventId: event.id, booking });
  if (booking.status === 'Accepted') await releaseStayOf(event, booking);
});

// The day that counts is the one the booking changed on, however late its event is handled.
function releaseStayOf(event, { propertyId, studentId }) {
  return releaseStay(db(), { propertyId, studentId, today: requestMoment(event).today });
}

// A block ends the requests still pending between the two, without a notice (see lib/blocks.js).
exports.onBlockCreated = onDocumentCreated(
  { document: 'users/{uid}/blocked/{other}', retry: true },
  async (event) => {
    if (!event.data) return;
    await endPendingBookings(db(), {
      blocker: event.params.uid,
      blocked: event.params.other,
      blockedAt: event.data.createTime,
    });
  },
);

// Welcome message for a new profile. Metered, so deleting and re-creating a profile cannot repeat it.
exports.onProfileCreated = onDocumentCreated('users/{uid}', async (event) => {
  const u = event.data?.data();
  if (!u) return;
  const welcome = await countWithinLimit(db(), { uid: event.params.uid, kind: 'profile', eventId: event.id });
  if (!welcome) return;
  await notify(db(), {
    uid: event.params.uid,
    eventId: event.id,
    code: 'welcome',
    args: { name: u.name || '', role: u.role || '' },
  });
});

// What a landlord may see of a student, studentCards/{uid}, follows the profile and the
// verification record (lib/student-cards.js).
const syncStudentCard = (uid) =>
  studentCards.syncStudentCard(db(), uid, { joinedAt: studentCards.accountCreatedAt(getAuth()) });

// Whether a write left all of `fields` as they were. A new or removed document did not.
const unchanged = ({ before, after }, fields) =>
  before.exists && after.exists && fields.every((f) => before.get(f) === after.get(f));

// A written profile, followed in what depends on it, each only when what it depends on changed (a
// saved favorite or a viewed listing changes none of it):
//   - a new name is copied to the person's contacts and listings (lib/contacts.js), which messages
//     take it from, and to their conversations (lib/conversations.js);
//   - the student card follows the profile: it must not keep what is no longer so;
//   - a changed phone number moves the account's phone fingerprint, if it has a verification record,
//     and the warnings with it (lib/identity.js). The same number written another way changes none.
// Retried until all succeed; each follows the records as they are, not the event, and one that fails
// does not stop the others.
exports.onProfileWritten = onDocumentWritten({ document: 'users/{uid}', retry: true }, async (event) => {
  if (!event.data) return;
  const { before, after } = event.data;
  const { uid } = event.params;
  const steps = [];
  if (before.exists && after.exists && before.get('name') !== after.get('name')) {
    steps.push((async () => {
      await followRename(db(), uid);
      await followNameInConversations(db(), uid);
    })());
  }
  if (!unchanged(event.data, studentCards.PROFILE_FIELDS)) steps.push(syncStudentCard(uid));
  if (!samePhoneNumber(event.data)) steps.push(followIdentity(getStorage().bucket(), uid));
  const failed = (await Promise.allSettled(steps)).find((step) => step.status === 'rejected');
  if (failed) throw failed.reason;
});

exports.onVerificationWritten = onDocumentWritten(
  { document: 'verifications/{uid}', retry: true },
  async (event) => {
    // The end of an approval decides the badge on the listings too (lib/visibility.js).
    if (!event.data || unchanged(event.data, ['status', 'expiresAt'])) return;
    await syncStudentCard(event.params.uid);
    await syncVisibility(db(), event.params.uid);
    // A submission's phone number and files are fingerprinted (lib/identity.js).
    await followIdentity(getStorage().bucket(), event.params.uid);
  },
);


// Brings an account's fingerprints and warnings in line. One run works out a limited number of
// accounts' warnings: while more wait, it throws, so that the retried trigger goes on with them.
async function followIdentity(bucket, uid) {
  const { pending } = await syncIdentity(db(), bucket, uid);
  if (pending) throw new Error('identity warnings: more accounts to refresh');
}

// A suspension made or lifted hides or shows the account's listings (lib/visibility.js). Retried
// until it succeeds; it follows the records as they are, not the event.
exports.onSuspensionWritten = onDocumentWritten(
  { document: 'suspensions/{uid}', retry: true },
  async (event) => {
    await syncVisibility(db(), event.params.uid);
  },
);

// Once a day: approvals whose end has come are marked expired, and identity documents are deleted
// some time after the decision on them, or after an upload nobody sent (lib/verification.js). Safe to run again, so a failed run is
// retried. One at a time.
exports.dailyVerificationUpkeep = onSchedule(
  {
    schedule: 'every day 03:00',
    timeZone: 'Africa/Cairo',
    timeoutSeconds: 540,
    memory: '512MiB',
    retryCount: 3,
    maxInstances: 1,
  },
  async () => {
    const bucket = getStorage().bucket();
    // A document is fingerprinted before it is deleted, if it was not already (lib/identity.js).
    await dailyUpkeep(db(), bucket, Date.now(), (uid) => syncIdentity(db(), bucket, uid));
    // Ended email codes and send limits that no longer count (lib/email-code.js).
    await emailCode.sweepEmailCodes(db(), Date.now());
  },
);

// Listings: rate limit, then the per-landlord cap. The extra listing is removed and the landlord told.
// A new listing of a suspended, revoked or expired landlord is hidden, whatever the limits make of
// it.
exports.onListingCreated = limitedCreate('properties/{id}', async (event) => {
  const snap = event.data;
  if (!snap) return;
  const p = snap.data();
  const uid = p.landlordId;
  const { allowed, done } = await limit(event, uid, 'listing');
  // After the limit, so that a failure here cannot let a listing escape it. A listing the limit
  // removed is not written back (lib/visibility.js).
  await syncVisibility(db(), uid);
  if (!allowed || done) return;
  const outcome = await decideListing(db(), {
    uid,
    eventId: event.id,
    ref: snap.ref,
    createTime: snap.createTime,
  });
  if (outcome.result !== 'skipped' && !tooLateToNotify(event)) {
    const code = outcome.result === 'limit' ? 'listing_limit' : 'listing_published';
    await notify(db(), { uid, eventId: event.id, code, args: { property: p.title || '' } });
  }
  // A listing that repeats an older one is marked (lib/listing-quality.js); a failure here never undoes the listing.
  if (outcome.result !== 'skipped' && outcome.result !== 'limit') {
    await markDuplicate(db(), snap.ref, p).catch((e) => logger.warn('duplicate check failed', { error: String(e) }));
  }
  // A listing over what the landlord's plan allows is paused at once (lib/billing-calls.js); never deleted.
  if (outcome.result !== 'skipped' && outcome.result !== 'limit') {
    await billing.reconcileSlots(db(), uid, { immediate: true, tell: tellBilling })
      .catch((e) => logger.warn('slot check failed', { error: String(e) }));
  }
  await markDone(db(), uid, event.id);
});

// A listing whose owner changes what it is (title or place) loses its featured and inspection
// marks, so an administrator's decision cannot be passed on to something else (lib/listing.js).
exports.onListingUpdated = onDocumentUpdated({ document: 'properties/{id}', retry: true }, async (event) => {
  if (!event.data) return;
  const change = {
    eventId: event.id,
    ref: event.data.after.ref,
    before: event.data.before.data(),
    after: event.data.after.data(),
  };
  await unfeatureIfRewritten(db(), change);
  await uninspectIfRewritten(db(), change);
});

// A listing's daily figures (lib/daily.js) of views and saves, from the marker a student's app
// creates with the listing's counter step; requests and accepts are counted with the booking
// triggers above. Retried until counted. A removed marker takes nothing back.
const countMarker = (document, count) =>
  onDocumentCreated({ document, retry: true }, (event) =>
    tooLateToCount(event)
      ? null
      : count(db(), {
          propertyId: event.params.id,
          uid: event.params.uid,
          eventId: event.id,
          atMs: Date.parse(event.time),
        }),
  );

exports.onListingViewed = countMarker('properties/{id}/viewedBy/{uid}', daily.countView);
exports.onListingSaved = countMarker('properties/{id}/favoritedBy/{uid}', daily.countSave);

// Listing reports: rate limit only.
exports.onReportCreated = limitedCreate('reports/{id}', async (event) => {
  const snap = event.data;
  if (!snap) return;
  await limit(event, snap.data().reporterId, 'report');
});

// Chat message reports: rate limit only, like listing reports.
exports.onMessageReportCreated = limitedCreate('messageReports/{id}', async (event) => {
  const snap = event.data;
  if (!snap) return;
  await limit(event, snap.data().reporterId, 'report');
});

// Review reports: rate limit only, like listing reports.
exports.onReviewReportCreated = limitedCreate('reviewReports/{id}', async (event) => {
  const snap = event.data;
  if (!snap) return;
  await limit(event, snap.data().reporterId, 'report');
});

// Reports on booking and visit requests: rate limit only, like listing reports.
exports.onBookingReportCreated = limitedCreate('bookingReports/{id}', async (event) => {
  const snap = event.data;
  if (!snap) return;
  await limit(event, snap.data().reporterId, 'report');
});

// A review that is gone (removed by an admin, the rate limit or with its listing) takes the reports
// on it (lib/erase.js).
exports.onReviewDeleted = onDocumentDeleted({ document: 'reviews/{id}', retry: true }, async (event) => {
  await removeReviewReports(db(), event.params.id);
});

// A listing that is gone cancels its open bookings, telling their students, and takes its reviews,
// subcollections (its private phone number among them) and favorites with it.
exports.onListingDeleted = onDocumentDeleted({ document: 'properties/{id}', retry: true }, async (event) => {
  const property = event.data?.data()?.title || '';
  await cancelListingBookings(db(), event.params.id, async (bookingId, booking) => {
    if (tooLateToNotify(event)) return;
    await tellStudentClosed({
      // A student may have both a visit and a move-in here: one notice for each.
      noticeId: `${event.id}_${bookingId}`,
      bookingId,
      before: booking,
      status: 'Cancelled',
      reason: 'removed',
      property,
    });
  });
  await removeListingRecords(db(), event.params.id);
});

// Tells the other party of a request that it is cancelled because an account was deleted, unless a
// block withholds it. The notice names the listing, never the person who left.
async function tellCounterpartCancelled({ noticeId, bookingId, recipient, actor, booking }) {
  const after = { status: 'Cancelled' };
  if (await withholdsStatusNotice(db(), { recipient, actor, before: booking, after })) return;
  const { property } = await bookingNames(db(), booking);
  await notify(db(), {
    uid: recipient,
    eventId: noticeId,
    code: 'booking_status',
    args: { property, status: 'Cancelled', date: booking.date || '', time: booking.timeSlot || '' },
    bookingId,
  });
}

// Account deleted in Auth, which is all a person's app does to delete an account: anonymise the
// person's records and remove their profile (see lib/erase.js). Keeps roles/{uid}, rateLimits/{uid}
// and review markers. A large account takes a long time, so the function gets the longest run and
// more memory, and a failed run is retried.
exports.onAccountDeleted = functionsV1
  .runWith({ failurePolicy: true, timeoutSeconds: 540, memory: '1GB' })
  .auth.user()
  .onDelete((user) => eraseAccount(db(), getStorage().bucket(), user.uid, tellCounterpartCancelled));

// A new file in a landlord's photo folder or an account's folder of identity documents: over the
// upload rate, or the folder over its limits, it is deleted (lib/upload.js). A verification document
// that stays is fingerprinted if the account's record already names it (lib/identity.js): a record
// may be sent before its files.
exports.onPhotoUploaded = onObjectFinalized({ retry: true }, async (event) => {
  const { bucket: bucketName, name, generation, timeCreated } = event.data;
  const bucket = getStorage().bucket(bucketName);
  const outcome = await enforceUpload(db(), bucket, { eventId: event.id, name, generation, timeCreated });
  if (outcome?.document && outcome.kept) await followIdentity(bucket, outcome.uid);
});

// Reviews: rate limit. A refused review is removed, with its effect on the listing and its
// author's review marker, in the same transaction.
exports.onReviewCreated = limitedCreate('reviews/{id}', async (event) => {
  const snap = event.data;
  if (!snap) return;
  const r = snap.data();
  const listingRef = db().doc(`properties/${r.propertyId}`);
  await limit(event, r.userId, 'review', {
    extraReads: [listingRef, listingRef.collection('reviewers').where('uid', '==', r.userId)],
    onRefused: (tx, [listingSnap, markers]) => {
      // Without its marker gone, the author could never review this listing again.
      markers.docs.forEach((marker) => tx.delete(marker.ref));
      if (!listingSnap.exists) return;
      const p = listingSnap.data();
      tx.update(listingRef, withoutReview(p.rating, p.reviewCount, r.rating));
    },
  });
});

// The in-app assistant (lib/assistant.js): rule-based, no outside service. It is given only the
// typed message, the app language and the caller's university (to measure "nearest" from), reads
// only public listing fields, and stores nothing about the conversation - just a per-account message
// count for the limit.
const assistantListings = listingCache(() => db());

// Whether the callables take calls only from the apps (App Check). Off unless the functions' .env
// file says ENFORCE_APP_CHECK=true (docs/RELEASE.md).
const enforceAppCheck = process.env.ENFORCE_APP_CHECK === 'true';

// Landlord billing (lib/billing.js, lib/billing-calls.js): the callables are the only way an order, a plan or
// a boost is written. Every one checks who is calling; the apps never send a price.
const tellBilling = (notice) => notify(db(), notice);
const billingDeps = () => ({
  db: db(),
  tell: tellBilling,
  fileExists: async (path) => (await getStorage().bucket().file(path).exists())[0],
});
const billingCall = (name, handler) => {
  exports[name] = onCall({ maxInstances: 5, enforceAppCheck }, (request) =>
    handler(billingDeps(), { uid: request.auth?.uid, data: request.data }));
};
['createOrder', 'attachReceipt', 'cancelOrder', 'reviewOrder', 'grantEntitlement', 'setCatalog']
  .forEach((name) => billingCall(name, billing[name]));

// Online payment (lib/payments-calls.js). Paymob's settings are secrets in production; in the emulator they come
// from the environment so the tests can point at a fake gateway. Nothing here is on until an administrator
// switches "pay online" on in the pricing screen AND the secrets exist.
const paymobSecrets = ['PAYMOB_API_KEY', 'PAYMOB_HMAC_SECRET', 'PAYMOB_INTEGRATION_ID', 'PAYMOB_IFRAME_ID']
  .map((name) => defineSecret(name));
const providerFor = (name) => payments.providerFor(name, { env: process.env });
const paymentDeps = () => ({ ...billingDeps(), providerFor });
const paymentCall = (name) => {
  exports[name] = onCall({ maxInstances: 5, enforceAppCheck, secrets: paymobSecrets }, (request) =>
    paymentCalls[name](paymentDeps(), { uid: request.auth?.uid, data: request.data }));
};
['startOnlinePayment', 'refundOrder', 'paymentReport'].forEach(paymentCall);

// Paymob calls this when a payment is processed. It trusts nothing in the request until the signature checks.
exports.paymobCallback = onRequest({ maxInstances: 5, secrets: paymobSecrets }, async (req, res) => {
  if (req.method !== 'POST') return res.status(405).send('POST only');
  const provider = providerFor('paymob');
  if (!provider) return res.status(503).send('not set up');
  try {
    const result = await paymentCalls.handleWebhook(
      { db: db(), tell: tellBilling, provider },
      { hmac: String(req.query.hmac || ''), body: req.body },
    );
    return res.status(result.status).send(result.body);
  } catch (e) {
    logger.error('paymob callback failed', e);
    return res.status(500).send('try again');
  }
});

// Ends boosts, warns of plans about to end, pauses listings over the allowance after their notice and removes
// old receipt pictures. Safe to run again.
exports.dailyBillingUpkeep = onSchedule(
  { schedule: 'every day 04:00', timeZone: 'Africa/Cairo', timeoutSeconds: 540, memory: '512MiB', retryCount: 3, maxInstances: 1 },
  async () => {
    const bucket = getStorage().bucket();
    const result = await billing.dailyBillingUpkeep({
      db: db(), tell: tellBilling, deleteFile: (path) => bucket.file(path).delete({ ignoreNotFound: true }),
    });
    logger.info('billing upkeep', result);
  },
);

exports.assistantChat = onCall({ maxInstances: 2, enforceAppCheck }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in to use the assistant.');
  const message = typeof request.data?.message === 'string' ? request.data.message.trim() : '';
  if (!message || message.length > assistant.MAX_MESSAGE) {
    throw new HttpsError('invalid-argument', `Write a message of up to ${assistant.MAX_MESSAGE} characters.`);
  }

  const usageRef = db().doc(`assistantUsage/${uid}`);
  const refused = await db().runTransaction(async (tx) => {
    const usage = (await tx.get(usageRef)).data();
    const now = Date.now();
    const next = assistant.countMessage(usage, now);
    if (next) tx.set(usageRef, next);
    return next ? null : { daily: assistant.dayUsedUp(usage, now) };
  });
  if (refused?.daily) {
    throw new HttpsError('resource-exhausted', 'No more messages today. Try again tomorrow.', refused);
  }
  if (refused) throw new HttpsError('resource-exhausted', 'Too many messages. Try again in a few minutes.');

  const [listings, profile] = await Promise.all([assistantListings(), db().doc(`users/${uid}`).get()]);
  return assistant.reply(message, request.data?.language, listings, profile.get('university'));
});

// The six-digit code that verifies an email address (lib/email-code.js). Both calls act on the
// signed-in account only, and on the address Firebase Auth holds for it.
//
// The Gmail app password is a secret of the sending function alone. A demo project exists only on
// this computer and has no secrets: none is asked for, so that its emulator runs without one.
const mailSecrets = emailCode.isDemoProject(process.env) ? [] : [defineSecret('GMAIL_APP_PASSWORD')];
const emailCodeDeps = () => ({
  db: db(),
  auth: getAuth(),
  env: process.env,
  logger,
  // Loaded only when an email is to be sent, to keep the other functions' start small.
  loadMailer: () => require('./lib/mailer').createMailer(process.env),
});

exports.sendEmailCode = onCall({ maxInstances: 5, secrets: mailSecrets, enforceAppCheck }, (request) =>
  emailCode.sendCode(emailCodeDeps(), { uid: request.auth?.uid, data: request.data }));

exports.confirmEmailCode = onCall({ maxInstances: 5, enforceAppCheck }, (request) =>
  emailCode.confirmCode(emailCodeDeps(), { uid: request.auth?.uid, data: request.data }));

// The walking route from a campus to a listing (lib/route.js). One instance, which spaces its
// requests to the routing service.
const routeTurn = route.createTurns();

exports.walkingRoute = onCall({ maxInstances: 1, enforceAppCheck }, (request) =>
  route.walkingRoute({ db: db(), env: process.env, turn: routeTurn }, { uid: request.auth?.uid, data: request.data }));

// A landlord's email address, for a student who may reach them directly (lib/contact-email.js).
exports.landlordEmail = onCall({ maxInstances: 5, enforceAppCheck }, (request) =>
  landlordEmail({ db: db(), auth: getAuth() }, { uid: request.auth?.uid, data: request.data }));

// The roommate home of the students living at one listing (lib/household.js).
exports.myHome = onCall({ maxInstances: 5, enforceAppCheck }, (request) =>
  household.myHome({ db: db() }, { uid: request.auth?.uid }));
exports.setHomeStatus = onCall({ maxInstances: 5, enforceAppCheck }, (request) =>
  household.setHomeStatus({ db: db() }, { uid: request.auth?.uid, data: request.data }));
exports.updateFridge = onCall({ maxInstances: 5, enforceAppCheck }, (request) =>
  household.updateFridge({ db: db() }, { uid: request.auth?.uid, data: request.data }));
exports.fridgeAlarm = onCall({ maxInstances: 5, enforceAppCheck }, (request) =>
  fridgeAlarm({ db: db(), tell: (notice) => notify(db(), notice) }, { uid: request.auth?.uid, data: request.data }));
exports.choreBoard = onCall({ maxInstances: 5, enforceAppCheck }, (request) =>
  choreBoard({ db: db(), tell: (notice) => notify(db(), notice) }, { uid: request.auth?.uid, data: request.data }));

// Messages to support: rate limit. One over it is removed; the account's other writes stay open.
exports.onSupportMessageCreated = limitedCreate('supportTickets/{ticket}/messages/{id}', async (event) => {
  const message = event.data.data();
  if (message.fromSupport) return;
  await limit(event, message.senderId, 'support');
});

