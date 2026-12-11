'use strict';

// Fixed-window rate limits per kind of write. Pure: the caller stores the state in
// rateLimits/{uid} and applies the transition inside a transaction (see index.js).

const MINUTE = 60 * 1000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;
const BLOCK_MS = HOUR;

// Kinds whose excess is refused without blocking the caller's other writes: a report, a welcome
// notice or a photo of a document must not stop the person from messaging or booking.
const NO_BLOCK = new Set(['report', 'profile', 'document', 'support']);

// Kinds still counted while a block from other writes runs: refusing an identity photo then would
// delete it while the account's submission goes on to name it.
const IGNORES_BLOCK = new Set(['document']);

const LIMITS = {
  message: [
    { name: 'minute', ms: MINUTE, max: 30 },
    { name: 'day', ms: DAY, max: 500 },
  ],
  booking: [{ name: 'hour', ms: HOUR, max: 10 }],
  bookingUpdate: [{ name: 'hour', ms: HOUR, max: 10 }], // a student's edits of open requests
  report: [{ name: 'day', ms: DAY, max: 10 }],
  review: [{ name: 'day', ms: DAY, max: 10 }],
  support: [
    { name: 'hour', ms: HOUR, max: 40 },
    { name: 'day', ms: DAY, max: 150 },
  ], // messages to support
  listing: [{ name: 'day', ms: DAY, max: 20 }],
  profile: [{ name: 'day', ms: DAY, max: 3 }], // welcome notices: a delete and re-create cannot repeat them
  upload: [
    { name: 'hour', ms: HOUR, max: 120 },
    { name: 'day', ms: DAY, max: 600 },
  ], // photos stored in property_photos/{uid}
  document: [
    { name: 'hour', ms: HOUR, max: 20 },
    { name: 'day', ms: DAY, max: 60 },
  ], // identity documents stored in verification_docs/{uid}: a submission holds up to four
};

function toMillis(v) {
  if (v == null) return 0;
  if (typeof v === 'number') return v;
  if (typeof v.toMillis === 'function') return v.toMillis();
  return 0;
}

/**
 * Decides one write of `kind` by the caller whose rateLimits state is `state` (plain object or
 * undefined; blockedUntil may be a number or a Timestamp-like with toMillis). `writtenAt` is when
 * the write was made, in ms, or null when unknown.
 *
 * Returns { allowed, blocked, next }:
 *  - blocked: the caller is inside a block that began before this write was made; nothing is
 *    counted (next === state). A write made before the block began (a slow or retried delivery)
 *    is judged on the counters alone, so the block never deletes what it should not.
 *  - allowed: counted; next holds the new counters.
 *  - refused (not allowed, not blocked): this write crossed a limit; next holds the counters. For
 *    a kind that blocks, blockedUntil = nowMs + BLOCK_MS unless a block is already running.
 */
function evaluate(state, kind, nowMs, writtenAt = null) {
  const windows = LIMITS[kind];
  if (!windows) throw new Error(`unknown rate kind: ${kind}`);
  const s = state || {};
  const blockedUntil = toMillis(s.blockedUntil);
  const running = blockedUntil > nowMs;
  const predatesBlock = writtenAt !== null && writtenAt < blockedUntil - BLOCK_MS;
  if (running && !predatesBlock && !IGNORES_BLOCK.has(kind)) {
    return { allowed: false, blocked: true, next: s };
  }
  const counters = { ...(s.counters || {}) };
  let exceeded = false;
  for (const w of windows) {
    const key = `${kind}_${w.name}`;
    const c = counters[key] || {};
    let start = typeof c.start === 'number' ? c.start : 0;
    let count = typeof c.count === 'number' ? c.count : 0;
    if (!start || nowMs - start >= w.ms) {
      start = nowMs;
      count = 0;
    }
    count += 1;
    counters[key] = { start, count };
    if (count > w.max) exceeded = true;
  }
  if (exceeded) {
    const next = { ...s, counters };
    if (!NO_BLOCK.has(kind) && !running) next.blockedUntil = nowMs + BLOCK_MS;
    return { allowed: false, blocked: false, next };
  }
  return { allowed: true, blocked: false, next: { ...s, counters } };
}

module.exports = { LIMITS, BLOCK_MS, NO_BLOCK, evaluate, toMillis };
