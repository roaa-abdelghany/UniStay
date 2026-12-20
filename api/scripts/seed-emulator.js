// Puts a few old-style documents into the Firestore EMULATOR (never the real project) for rehearsing the copy.
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, Timestamp } = require('firebase-admin/firestore');

if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Run this against the emulator only (FIRESTORE_EMULATOR_HOST is not set).');
const db = getFirestore(initializeApp({ projectId: process.env.GCLOUD_PROJECT || 'demo-unistay' }));

(async () => {
  const now = Date.now();
  await Promise.all([
    db.doc('users/landlord1').set({ role: 'landlord', name: 'Omar Hassan', email: 'Omar@Example.test', phone: '+20 100 000 0001', language: 'ar', favorites: ['x'] }),
    db.doc('users/student1').set({ role: 'student', name: 'Sara Ali', email: 'sara@example.test', phone: '', university: 'Cairo University, Giza' }),
    db.doc('users/student2').set({ role: 'student', name: 'Mona', email: 'mona@example.test', suspended: true }),
    db.doc('users/boss').set({ role: 'student', name: 'Boss', email: 'boss@example.test' }),
    db.doc('admins/boss').set({ since: now }),
    db.doc('admins/ghost').set({ since: now }),
    db.doc('properties/p1').set({
      title: 'Sunny room', landlordId: 'landlord1', landlordName: 'Omar Hassan', address: '12 Tahrir St', area: 'Dokki', university: 'Cairo University, Giza',
      monthlyRent: 3000, type: 'Private Room', gender: 'Any', furnished: true, availableBeds: 2, availability: 'Few spaces left',
      photos: ['https://img.example.test/a.jpg'], amenities: ['WiFi'], featured: true, featuredUntil: now + 86400000, rating: 4.5, reviewCount: 2,
      createdAt: Timestamp.fromMillis(now - 5000), legacyScore: 7,
    }),
    db.doc('properties/p2').set({ title: 'Hidden one', landlordId: 'landlord1', monthlyRent: 2000, hidden: true, createdAt: now - 9000 }),
    db.doc('properties/p3').set({ title: 'No owner' }),
  ]);
  console.log('seeded');
})().catch((e) => { console.error(e); process.exit(1); });
