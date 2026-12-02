'use strict';

// Creation order of documents, by their server createTime. Two documents created at the same
// instant are ordered by id, so of any two exactly one comes first.

// A createTime is a Firestore Timestamp ({ seconds, nanoseconds }) or plain milliseconds.
function stamp(time) {
  if (typeof time === 'number') return [Math.floor(time / 1000), (time % 1000) * 1e6];
  return [time.seconds, time.nanoseconds || 0];
}

function compare(a, b) {
  if (a[0] !== b[0]) return a[0] < b[0] ? -1 : 1;
  if (a[1] !== b[1]) return a[1] < b[1] ? -1 : 1;
  return 0;
}

/** Whether `a` was created before `b`; each is { id, createTime }. */
function precedes(a, b) {
  const order = compare(stamp(a.createTime), stamp(b.createTime));
  if (order !== 0) return order < 0;
  return String(a.id) < String(b.id);
}

/** Whether the time `a` is no later than the time `b`. */
function isNotAfter(a, b) {
  return compare(stamp(a), stamp(b)) <= 0;
}

module.exports = { precedes, isNotAfter };
