'use strict';

// Writes the stays of bookings accepted before the functions wrote them, and the contacts of the
// bookings and messages students sent before then. Without a stay a student cannot review or read
// the listing's phone number; without a contact its landlord cannot message the student. Run it
// once, after deploying the rules and the functions. Without --apply it only reports.
//
//   node scripts/backfill-stays.js --project <project-id> [--apply]
//
// It uses your application default credentials. Deleted accounts are skipped, as are accepted
// bookings whose listing is gone and messages about such listings (nothing says which side was the
// landlord). Safe to run again.

const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { dayNumber } = require('../lib/capacity');
const { contactRef, recordContact } = require('../lib/contacts');

// A document id used in a path: one non-empty segment.
const validId = (v) => typeof v === 'string' && v !== '' && !v.includes('/');

/** Reads `db.doc(path)` once however often it is asked for. */
function cached(db) {
  const seen = new Map();
  return (path) => {
    if (!seen.has(path)) seen.set(path, db.doc(path).get());
    return seen.get(path);
  };
}

/** The stays and contacts the stored bookings and messages call for. */
async function wanted(db, totals) {
  const read = cached(db);
  // A contact or stay is only for two people who both still have an account.
  const present = async (uid) =>
    !(await read(`deletedAccounts/${uid}`)).exists && (await read(`users/${uid}`)).exists;
  const stays = new Map();
  const contacts = new Map();

  const bookings = await db.collection('bookings').get();
  for (const doc of bookings.docs) {
    totals.bookings += 1;
    const { propertyId, studentId, landlordId, status, date } = doc.data() || {};
    if (!validId(propertyId) || !validId(studentId) || !validId(landlordId) || studentId === landlordId
        || !(await present(studentId)) || !(await present(landlordId))) {
      totals.skippedBookings += 1;
      continue;
    }
    contacts.set(`${landlordId}__${studentId}`, { landlordId, studentId });
    if (status !== 'Accepted') continue;
    const listing = await read(`properties/${propertyId}`);
    const day = dayNumber(date);
    if (!listing.exists || listing.get('landlordId') !== landlordId || day === null) {
      totals.skippedBookings += 1;
      continue;
    }
    // The earliest day counts, as when the functions write a stay.
    const id = `${propertyId}__${studentId}`;
    if (!stays.has(id) || day < stays.get(id).fromDay) {
      stays.set(id, { propertyId, studentId, landlordId, fromDay: day });
    }
  }

  const messages = await db.collection('messages').get();
  for (const doc of messages.docs) {
    totals.messages += 1;
    const { propertyId, senderId, receiverId } = doc.data() || {};
    if (!validId(propertyId) || !validId(senderId) || !validId(receiverId) || senderId === receiverId) continue;
    // Only a message to the listing's owner makes a contact: the sender is the student.
    const listing = await read(`properties/${propertyId}`);
    if (!listing.exists || listing.get('landlordId') !== receiverId) continue;
    if (!(await present(senderId)) || !(await present(receiverId))) continue;
    contacts.set(`${receiverId}__${senderId}`, { landlordId: receiverId, studentId: senderId });
  }
  return { stays, contacts };
}

/** Creates the stay, or moves it earlier. Returns 'missing', 'later' or 'present'. */
function writeStay(db, id, stay, apply) {
  const ref = db.doc(`stays/${id}`);
  return db.runTransaction(async (tx) => {
    const current = await tx.get(ref);
    if (!current.exists) {
      if (apply) tx.set(ref, stay);
      return 'missing';
    }
    if (current.get('fromDay') <= stay.fromDay) return 'present';
    if (apply) tx.update(ref, { fromDay: stay.fromDay });
    return 'later';
  });
}

async function backfill(db, apply) {
  const totals = {
    bookings: 0, skippedBookings: 0, messages: 0,
    // later: stored stays that start after an accepted booking does.
    stays: { missing: 0, later: 0, present: 0 },
    contacts: { missing: 0, present: 0 },
  };
  const { stays, contacts } = await wanted(db, totals);
  for (const [id, stay] of stays) totals.stays[await writeStay(db, id, stay, apply)] += 1;
  for (const pair of contacts.values()) {
    if ((await contactRef(db, pair.landlordId, pair.studentId).get()).exists) {
      totals.contacts.present += 1;
      continue;
    }
    totals.contacts.missing += 1;
    if (apply) await recordContact(db, pair);
  }
  return totals;
}

async function main(argv) {
  const at = argv.indexOf('--project');
  const projectId = at >= 0 ? argv[at + 1] : undefined;
  if (!projectId) throw new Error('usage: backfill-stays.js --project <project-id> [--apply]');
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
