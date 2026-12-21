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
  await Promise.all([
    db.doc('users/student1').set({ favorites: ['p1'] }, { merge: true }),
    db.doc('users/student1/blocked/student2').set({ name: 'Mona', createdAt: now }),
    db.doc('bookings/b1').set({ propertyId: 'p1', studentId: 'student1', landlordId: 'landlord1', propertyTitle: 'Sunny room', kind: 'booking', date: '2026-01-10', timeSlot: 'Move-in', status: 'Accepted', bedTaken: true, createdAt: Timestamp.fromMillis(now - 4000) }),
    db.doc('stays/p1__student1').set({ propertyId: 'p1', studentId: 'student1', landlordId: 'landlord1', fromDay: 20260110 }),
    db.doc('reviews/p1__student1').set({ propertyId: 'p1', userId: 'student1', userName: 'Sara Ali', rating: 5, comment: 'Good', createdAt: now, categories: { security: 5, cleanliness: 5, electricity: 5, water: 5, landlord: 5, value: 5 } }),
    db.doc('messages/m1').set({ propertyId: 'p1', propertyTitle: 'Sunny room', senderId: 'student1', receiverId: 'landlord1', text: 'Is it free?', createdAt: now - 3000, read: true }),
    db.doc('messages/m2').set({ propertyId: 'p1', propertyTitle: 'Sunny room', senderId: 'landlord1', receiverId: 'student1', text: 'Yes', createdAt: now - 2000, read: false }),
    db.doc('supportTickets/t1').set({ userId: 'student1', userName: 'Sara Ali', role: 'student', subject: 'Help', category: 'account', status: 'answered', createdAt: now - 1000, updatedAt: now, lastMessage: 'Done', fromSupport: true, unread: true }),
    db.doc('supportTickets/t1/messages/a').set({ senderId: 'student1', fromSupport: false, text: 'Help me', createdAt: now - 1000 }),
    db.doc('supportTickets/t1/messages/b').set({ senderId: 'boss', fromSupport: true, text: 'Done', createdAt: now }),
  ]);
  await Promise.all([
    db.doc('billingCatalog/config').set({ items: [], offers: [], freeTier: { enabled: false, listings: 0 }, payment: { onlineEnabled: false } }),
    db.doc('counters/orders').set({ n: 3 }),
    db.doc('orders/o1').set({ landlordId: 'landlord1', status: 'paid', receiptNo: 'UNI-2026-000004', finalPrice: 100, createdAt: now }),
    db.doc('landlordBilling/landlord1').set({ planId: 'pro', planEndsAt: now + 86400000 }),
    db.doc('promotions/o1').set({ propertyId: 'p1', landlordId: 'landlord1', status: 'active', endsAt: now + 86400000 }),
    db.doc('payments/paymob-1').set({ orderId: 'o1', success: true, receivedAt: now, amountCents: 10000 }),
  ]);
  console.log('seeded');
})().catch((e) => { console.error(e); process.exit(1); });
