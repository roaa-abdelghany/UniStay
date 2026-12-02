'use strict';

// Contacts: contacts/{landlordId}__{studentId}, written only here. One exists once a student has
// sent that landlord a message or a booking, and the rules let a listing's owner message a student
// only then. It carries both profile names as they are now, which the rules require of a message to
// either of them and which neither side can read from the other's profile.

const { writeAll } = require('./erase');

/** Whether `v` is usable as one segment of a document path. */
const validId = (v) => typeof v === 'string' && v !== '' && !v.includes('/');

const contactRef = (db, landlordId, studentId) => db.doc(`contacts/${landlordId}__${studentId}`);

/**
 * Records that the student made contact with the landlord, or brings the names of an existing
 * record up to date. An account that has been deleted gets no contact, however late its event is
 * handled. Safe to repeat. Returns whether the contact was created.
 */
async function recordContact(db, { landlordId, studentId }) {
  if (!validId(landlordId) || !validId(studentId) || landlordId === studentId) return false;
  const ref = contactRef(db, landlordId, studentId);
  return db.runTransaction(async (tx) => {
    for (const uid of [landlordId, studentId]) {
      if ((await tx.get(db.doc(`deletedAccounts/${uid}`))).exists) return false;
    }
    const contact = await tx.get(ref);
    const landlordName = (await tx.get(db.doc(`users/${landlordId}`))).get('name') || '';
    const studentName = (await tx.get(db.doc(`users/${studentId}`))).get('name') || '';
    if (!contact.exists) {
      tx.set(ref, { landlordId, studentId, landlordName, studentName, createdAt: Date.now() });
      return true;
    }
    if (contact.get('landlordName') !== landlordName || contact.get('studentName') !== studentName) {
      tx.update(ref, { landlordName, studentName });
    }
    return false;
  });
}

/**
 * Records the contact a new chat message makes: one written to the owner of the listing it is
 * about. The owner's own messages make none.
 */
async function recordMessageContact(db, { propertyId, senderId, receiverId }) {
  if (!validId(propertyId)) return false;
  const listing = await db.doc(`properties/${propertyId}`).get();
  if (!listing.exists || listing.get('landlordId') !== receiverId) return false;
  return recordContact(db, { landlordId: receiverId, studentId: senderId });
}

/**
 * Brings the copies of a person's name up to date after they changed it: on their contacts and, for
 * a landlord, on their listings, since a student's first message takes the name from the listing.
 * A suspended account's listings are left alone, as the rules would leave them. Reads the name as
 * it is now, so late or repeated events cannot restore an older one.
 */
async function followRename(db, uid) {
  const name = (await db.doc(`users/${uid}`).get()).get('name');
  if (typeof name !== 'string' || name === '') return;
  const copies = [['contacts', 'landlordId', 'landlordName'], ['contacts', 'studentId', 'studentName']];
  if (!(await db.doc(`suspensions/${uid}`).get()).exists) copies.push(['properties', 'landlordId', 'landlordName']);
  for (const [collection, owner, field] of copies) {
    const { docs } = await db.collection(collection).where(owner, '==', uid).get();
    const stale = docs.filter((d) => d.get(field) !== name);
    await writeAll(db, stale.map((d) => ({ ref: d.ref, patch: { [field]: name } })));
  }
}

module.exports = { contactRef, recordContact, recordMessageContact, followRename };
