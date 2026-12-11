'use strict';

// Sets each listing's `requestsCount` to the number of students who have asked about it, from the
// bookings stored for it, so that listings with requests made before the functions counted them are
// not ranked as if nobody had asked. A student counts once, however many requests they made;
// requests the system cancelled (invalid ones among them) and those that do not name a student and
// the listing's owner do not count. Run it once, after deploying the functions. Without --apply it
// only reports.
//
//   node scripts/backfill-request-counts.js --project <project-id> [--apply]
//
// It uses your application default credentials. It writes `requestsCount`, which is never lowered,
// and the record of each student counted (listingRequesters, lib/daily.js), so that a later request
// of theirs is not counted again. Safe to run again.

const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { requesterRef } = require('../lib/daily');

const PAGE = 300;
const STUDENTS_PER_TRANSACTION = 200;

const isId = (id) => typeof id === 'string' && id !== '' && !id.includes('/');

/** The students whose requests for a listing (a snapshot) count, from its bookings. */
function studentsOf(listing, bookings) {
  const owner = listing.get('landlordId');
  const students = new Set();
  for (const booking of bookings) {
    const studentId = booking.get('studentId');
    if (!isId(studentId) || studentId === owner || booking.get('landlordId') !== owner) continue;
    if (booking.get('status') === 'Cancelled' && booking.get('updatedBy') === 'system') continue;
    students.add(studentId);
  }
  return [...students];
}

/**
 * Records the students counted for one listing and raises its count to their number: those recorded
 * already (by the functions, since they were deployed) and those whose accounts have since been
 * deleted, who are counted and not recorded.
 */
async function recount(db, ref, apply) {
  const listing = await ref.get();
  if (!listing.exists) return 'gone';
  const bookings = await db.collection('bookings').where('propertyId', '==', ref.id)
    .select('studentId', 'landlordId', 'status', 'updatedBy').get();
  const students = studentsOf(listing, bookings.docs);
  let unrecorded = 0; // students to be counted who have no record
  let deleted = 0;
  for (let at = 0; at < students.length; at += STUDENTS_PER_TRANSACTION) {
    const group = students.slice(at, at + STUDENTS_PER_TRANSACTION);
    const found = await db.runTransaction(async (tx) => {
      const snaps = await tx.getAll(
        ...group.map((uid) => requesterRef(db, ref.id, uid)),
        ...group.map((uid) => db.doc(`deletedAccounts/${uid}`)),
      );
      const count = { unrecorded: 0, deleted: 0 };
      group.forEach((uid, i) => {
        if (snaps[i].exists) return;
        if (snaps[group.length + i].exists) {
          count.deleted += 1;
          return;
        }
        count.unrecorded += 1;
        if (apply) tx.set(requesterRef(db, ref.id, uid), { propertyId: ref.id, studentId: uid });
      });
      return count;
    });
    unrecorded += found.unrecorded;
    deleted += found.deleted;
  }
  return db.runTransaction(async (tx) => {
    const current = await tx.get(ref);
    if (!current.exists) return 'gone';
    // Counted here, so that a request counted while this ran is included.
    const records = await tx.get(db.collection('listingRequesters').where('propertyId', '==', ref.id).count());
    const total = records.data().count + deleted + (apply ? 0 : unrecorded);
    if (total <= (Number(current.get('requestsCount')) || 0)) return 'current';
    if (apply) tx.update(ref, { requestsCount: total });
    return 'stale';
  });
}

async function backfill(db, apply, pageSize = PAGE) {
  // stale: listings with fewer counted than the students who asked (written when applying).
  const totals = { listings: 0, stale: 0, current: 0, gone: 0 };
  const query = db.collection('properties').orderBy('__name__').limit(pageSize);
  let last = null;
  for (;;) {
    const page = await (last ? query.startAfter(last) : query).get();
    for (const doc of page.docs) {
      totals.listings += 1;
      totals[await recount(db, doc.ref, apply)] += 1;
    }
    if (page.docs.length < pageSize) return totals;
    last = page.docs[page.docs.length - 1];
  }
}

async function main(argv) {
  const at = argv.indexOf('--project');
  const projectId = at >= 0 ? argv[at + 1] : undefined;
  if (!projectId) throw new Error('usage: backfill-request-counts.js --project <project-id> [--apply]');
  const apply = argv.includes('--apply');
  initializeApp({ projectId });
  const totals = await backfill(getFirestore(), apply);
  console.log(apply ? 'Applied.' : 'Dry run: nothing written.', totals);
}

if (require.main === module) {
  main(process.argv.slice(2)).catch((err) => {
    console.error(err.message);
    process.exit(1);
  });
}

module.exports = { backfill };
