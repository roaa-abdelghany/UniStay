'use strict';

// Demo data for every feature of the three apps, written to the LOCAL emulators only.
//
// Refuses to run unless FIRESTORE_EMULATOR_HOST and FIREBASE_AUTH_EMULATOR_HOST are set, so it
// can never write to the live project. Idempotent: fixed ids and uids, so running it again
// overwrites the demo records instead of duplicating them.
//
//   $env:FIRESTORE_EMULATOR_HOST="127.0.0.1:8080"; $env:FIREBASE_AUTH_EMULATOR_HOST="127.0.0.1:9099"
//   $env:FIREBASE_STORAGE_EMULATOR_HOST="127.0.0.1:9199"   (optional: verification documents)
//   node scripts/seed-demo.js

const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, Timestamp } = require('firebase-admin/firestore');
const { getStorage } = require('firebase-admin/storage');
const { createHash } = require('crypto');
const { render } = require('../lib/messages');
const { cardOf } = require('../lib/student-cards');
const { cairoToday } = require('../lib/booking');
const { approvalEnd } = require('../lib/verification');
const { syncIdentity } = require('../lib/identity');
const { keywordsFor } = require('../lib/text');
const { syncConversation } = require('../lib/conversations');
const { median } = require('../lib/reply-times');
const { requesterRef } = require('../lib/daily');
const { NOTICE_TTL_MS } = require('../lib/notify');

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  console.error('Refusing to run: set FIRESTORE_EMULATOR_HOST and FIREBASE_AUTH_EMULATOR_HOST (local emulators only).');
  process.exit(1);
}

// The demo project the emulators and the emulator builds use. Only a `demo-` id: such a project
// exists nowhere but in the emulators.
const PROJECT = process.env.GCLOUD_PROJECT || 'demo-unistay';
if (!PROJECT.startsWith('demo-')) {
  console.error(`Refusing to run: GCLOUD_PROJECT is "${PROJECT}". Unset it, or use a demo- project.`);
  process.exit(1);
}
initializeApp({ projectId: PROJECT });
const auth = getAuth();
const db = getFirestore();

const PASSWORD = 'password123';
const DAY = 86400000;
const now = Date.now();
const photo = (id) => `https://images.unsplash.com/photo-${id}?auto=format&fit=crop&w=800&q=80`;

// Dates as yyyy-MM-dd, offset from today (UTC).
function isoDay(offset) {
  const d = new Date();
  d.setUTCDate(d.getUTCDate() + offset);
  return d.toISOString().slice(0, 10);
}

// Campus positions from unistay_domain/lib/src/catalog.dart.
const CAMPUS = {
  'Cairo University, Giza': { lat: 30.0277, lng: 31.2101 },
  '6th of October University': { lat: 29.977, lng: 30.948 },
  'MSA University, October': { lat: 29.9567, lng: 30.9582 },
  'Ain Shams University': { lat: 30.077, lng: 31.285 },
};

function distanceKm(a, b) {
  const R = 6371;
  const toRad = (x) => (x * Math.PI) / 180;
  const dLat = toRad(b.lat - a.lat);
  const dLng = toRad(b.lng - a.lng);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(toRad(a.lat)) * Math.cos(toRad(b.lat)) * Math.sin(dLng / 2) ** 2;
  return Math.round(2 * R * Math.asin(Math.sqrt(h)) * 100) / 100;
}

const reviewerKey = (email) => createHash('sha256').update(email.toLowerCase()).digest('hex');

// A one-pixel picture standing in for a demo account's documents.
const PLACEHOLDER_PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  'base64',
);
// The picture with `text` after its end, which viewers ignore: files made from one text are the same
// file, and the others differ.
const documentPicture = (text) => Buffer.concat([PLACEHOLDER_PNG, Buffer.from(text)]);

// ---------------------------------------------------------------- accounts

const ACCOUNTS = {
  admin: { email: 'admin@example.test', name: 'Admin Demo', role: 'student', university: 'Cairo University, Giza', verified: true, password: PASSWORD },
  landlord: { email: 'landlord@example.test', name: 'Hassan Mansour', role: 'landlord', university: '6th of October University', phone: '+20 100 000 0001', verified: true, password: PASSWORD },
  landlord2: { email: 'landlord2@example.test', name: 'Nour Adel', role: 'landlord', university: 'Ain Shams University', phone: '+20 100 000 0002', verified: true, password: PASSWORD },
  // Approval withdrawn: this landlord's listing is hidden from students.
  landlord3: { email: 'landlord3@example.test', name: 'Tarek Samir', role: 'landlord', university: 'Cairo University, Giza', phone: '+20 100 000 0006', verified: true, password: PASSWORD },
  student: { email: 'student@cu.edu.eg', name: 'Youssef Ali', role: 'student', university: 'Cairo University, Giza', phone: '+20 100 000 0003', budget: 3500, verified: true, password: PASSWORD, language: 'en' },
  // The first student's phone number, written another way: both are warned about it.
  student2: { email: 'student2@o6u.edu.eg', name: 'Mariam Khaled', role: 'student', university: '6th of October University', phone: '0100 000 0003', budget: 4500, verified: true, password: PASSWORD, language: 'ar' },
  student3: { email: 'student3@gmail.com', name: 'Karim Fathy', role: 'student', university: 'MSA University, October', phone: '+20 100 000 0005', budget: 0, verified: false, password: PASSWORD, language: 'en' },
  // Approved until a 1 October, long enough ago that the documents are deleted.
  student4: { email: 'student4@asu.edu.eg', name: 'Salma Nabil', role: 'student', university: 'Ain Shams University', phone: '+20 100 000 0007', budget: 4000, verified: true, password: PASSWORD, language: 'en' },
  // The approval ran out on the last 1 October: new documents can be sent.
  student5: { email: 'student5@msa.edu.eg', name: 'Omar Hany', role: 'student', university: 'MSA University, October', phone: '+20 100 000 0008', budget: 3500, verified: true, password: PASSWORD, language: 'en' },
};

async function ensureAccount(key, a) {
  let user;
  try {
    user = await auth.getUserByEmail(a.email);
    await auth.updateUser(user.uid, { password: a.password, emailVerified: a.verified, displayName: a.name });
  } catch (err) {
    if (err.code !== 'auth/user-not-found') throw err;
    user = await auth.createUser({ email: a.email, password: a.password, emailVerified: a.verified, displayName: a.name });
  }
  a.uid = user.uid;
  a.joinedAt = Date.parse(user.metadata.creationTime);
  return user.uid;
}

// ---------------------------------------------------------------- listings

const SAMPLE = [
  {
    id: 'demo-l01', owner: 'landlord', title: 'Sunrise Student Residence', address: 'Al-Hosary District, 6th of October', area: 'Al-Hosary',
    university: '6th of October University', rent: 3800, deposit: 3800, costs: 'Water & Wi-Fi included; electricity metered',
    type: 'Private Room', gender: 'Any', rooms: 3, beds: 2, availability: 'Available', featured: true,
    description: 'A comfortable, modern, and secure student residence just a 7-minute walk from 6th of October University main gate. Features high-speed fiber Wi-Fi, quiet study desks, air conditioning, and 24/7 building security.',
    rules: ['No smoking inside rooms', 'Quiet hours after 11:00 PM', 'Visitors allowed in lobby until 9:00 PM', 'Keep shared kitchen clean'],
    amenities: ['Wi-Fi', 'Air Conditioning', 'Washing Machine', 'Private Bathroom', 'Constant Electricity', 'Security', 'Furnished'],
    photos: [photo('1522708323590-d24dbb6b0267'), photo('1502672260266-1c1ef2d93688'), photo('1560448204-e02f11c3d0e2')],
    videoUrl: 'https://www.w3schools.com/html/mov_bbb.mp4', eastKm: 0.6, northKm: -0.4, ageDays: 2,
    services: [['Al-Hosary Bus Terminal', 'transport', '250m'], ['Seoudi Supermarket', 'supermarket', '180m'], ['El Ezaby Pharmacy', 'pharmacy', '120m']],
    // Marked inspected by the demo administrator (the activity log entry is below).
    inspected: { daysAgo: 1, note: 'Visited in person: the rooms, the entrance and the fire exit match the listing.' },
  },
  {
    id: 'demo-l02', owner: 'landlord', title: 'Victory Scholars Lodge', address: 'Central Axis, 2nd District, October', area: '2nd District',
    university: 'MSA University, October', rent: 4900, deposit: 4900, costs: 'All utilities included',
    type: 'Apartment', gender: 'Female', rooms: 2, beds: 1, availability: 'Few spaces left', featured: false,
    description: 'Female-only fully furnished 2-bedroom student apartment with sunlit balcony, modern appliances, automatic washing machine, and dedicated female building supervisor.',
    rules: ['Female students only', 'No pets allowed', 'Quiet study environment respected'],
    amenities: ['Wi-Fi', 'Air Conditioning', 'Washing Machine', 'Private Bathroom', 'Security', 'Furnished'],
    photos: [photo('1505693416388-ac5ce068fe85'), photo('1484154218962-a197022b5858')],
    videoUrl: null, eastKm: -0.8, northKm: 0.5, ageDays: 5,
    services: [['MSA Shuttle Stop', 'transport', '150m'], ['Carrefour Express', 'supermarket', '300m'], ['19011 Pharmacy', 'pharmacy', '220m']],
  },
  {
    id: 'demo-l03', owner: 'landlord', title: 'Bright Future Hostel', address: 'Dokki Street, Near Cairo Univ.', area: 'Dokki',
    university: 'Cairo University, Giza', rent: 2600, deposit: 2000, costs: 'EGP 250/mo shared electricity',
    type: 'Shared Room', gender: 'Male', rooms: 4, beds: 3, availability: 'Available', featured: false,
    description: 'Budget-friendly shared student rooms ideal for Cairo University students. Walking distance to Cairo University Metro Station, supermarkets, and printing centers.',
    rules: ['Male students only', 'No loud music after 10:30 PM', 'No smoking'],
    amenities: ['Wi-Fi', 'Washing Machine', 'Constant Electricity', 'Security', 'Furnished'],
    photos: [photo('1555854877-bab0e564b8d5'), photo('1595526114035-0d45ed16cfbf')],
    videoUrl: null, eastKm: 0.9, northKm: -0.3, ageDays: 1,
    services: [['Cairo Univ. Metro Station', 'transport', '350m'], ['Kheir Zaman Market', 'supermarket', '140m'], ['Misr Pharmacy', 'pharmacy', '90m']],
  },
  {
    id: 'demo-l04', owner: 'landlord', title: 'Peace Court Suites', address: 'Abbasiya Square, Cairo', area: 'Abbasiya',
    university: 'Ain Shams University', rent: 3200, deposit: 3200, costs: 'Wi-Fi included; gas & water split',
    type: 'Bed', gender: 'Any', rooms: 3, beds: 2, availability: 'Few spaces left', featured: false,
    description: 'Clean, airy single-bed spaces in a newly renovated student flat right near Ain Shams Faculties of Engineering and Medicine.',
    rules: ['Quiet hours 11 PM - 7 AM', 'No overnight guests'],
    amenities: ['Wi-Fi', 'Air Conditioning', 'Washing Machine', 'Constant Electricity', 'Furnished'],
    photos: [photo('1540518614846-7eded433c457'), photo('1513694203232-719a280e022f')],
    videoUrl: null, eastKm: -1.2, northKm: 0.6, ageDays: 7,
    services: [['Abbasiya Metro Station', 'transport', '280m'], ['BIM Supermarket', 'supermarket', '200m'], ['Roshdy Pharmacy', 'pharmacy', '160m']],
  },
  {
    id: 'demo-l05', owner: 'landlord', title: 'Campus View Studio', address: 'El-Khalifa El-Maamoun St, Heliopolis', area: 'Heliopolis',
    university: 'Ain Shams University', rent: 2900, deposit: 2900, costs: 'Solar backup power included',
    type: 'Apartment', gender: 'Any', rooms: 1, beds: 1, availability: 'Available', featured: false,
    description: 'Self-contained studio apartment a short walk from Ain Shams University. High-speed fiber, private bathroom, study desk, and 24/7 power backup.',
    rules: ['Maintain cleanliness', 'No subletting'],
    amenities: ['Wi-Fi', 'Air Conditioning', 'Private Bathroom', 'Constant Electricity', 'Security', 'Parking', 'Furnished'],
    photos: [photo('1536376072261-38c75010e6c9'), photo('1502672023488-70e25813eb80')],
    videoUrl: null, eastKm: 0.4, northKm: 0.3, ageDays: 0.5,
    services: [['Roxy Square Bus Stop', 'transport', '100m'], ['Metro Market Heliopolis', 'supermarket', '120m'], ['Roxy Pharmacy', 'pharmacy', '190m']],
  },
];

// Extra listings so search and the admin/landlord lists have more than one page (20).
// Covers every type, gender preference, availability status and university in the catalog.
const TYPES = ['Apartment', 'Private Room', 'Shared Room', 'Bed'];
const GENDERS = ['Any', 'Male', 'Female'];
const AVAIL = ['Available', 'Few spaces left', 'Fully Booked'];
const UNIS = Object.keys(CAMPUS);
const AREAS = ['Nasr City', 'Heliopolis', 'Mohandessin', 'Dokki', 'Maadi', 'Sheikh Zayed', 'Giza Square', 'New Cairo'];
const EXTRA_COUNT = 21;
const EXTRA = Array.from({ length: EXTRA_COUNT }, (_, i) => {
  const n = i + 6;
  const uni = UNIS[i % UNIS.length];
  const area = AREAS[i % AREAS.length];
  const type = TYPES[i % TYPES.length];
  const rent = 2000 + ((i * 230) % 3200);
  return {
    id: `demo-l${String(n).padStart(2, '0')}`,
    owner: i < 6 ? 'landlord' : 'landlord2',
    title: `Demo Residence ${n} - ${area}`,
    address: `${area} street ${n}, near ${uni.split(',')[0]}`,
    area,
    university: uni,
    rent,
    deposit: rent,
    costs: i % 2 === 0 ? 'Wi-Fi included' : 'Utilities split with flatmates',
    type,
    gender: GENDERS[i % GENDERS.length],
    rooms: 1 + (i % 4),
    beds: 1 + (i % 3),
    availability: i % 7 === 6 ? 'Fully Booked' : AVAIL[i % 2],
    availableFrom: i % 5 === 3 ? '2027-02-01' : null,
    featured: false,
    description: `Demo listing ${n}: a ${type.toLowerCase()} in ${area}, close to ${uni.split(',')[0]}. Generated for testing search, filters and pagination.`,
    rules: ['Quiet hours after 11:00 PM'],
    amenities: ['Wi-Fi', i % 2 === 0 ? 'Air Conditioning' : 'Security'],
    photos: [photo('1502672260266-1c1ef2d93688')],
    videoUrl: null,
    eastKm: ((i % 5) - 2) * 0.4,
    northKm: ((i % 3) - 1) * 0.5,
    ageDays: 10 + i,
    services: [['Campus Mart', 'supermarket', '200m'], ['Local Pharmacy', 'pharmacy', '150m']],
  };
});

// Hidden from students, because its landlord's approval was withdrawn (the functions keep `hidden`).
// The first demo student saved it and has an accepted visit there from before.
const HIDDEN = {
  id: 'demo-l27', owner: 'landlord3', title: 'Garden Gate Rooms', address: 'Tharwat Street, Near Cairo Univ.', area: 'Dokki',
  university: 'Cairo University, Giza', rent: 2800, deposit: 2800, costs: 'Utilities per agreement',
  type: 'Private Room', gender: 'Any', rooms: 2, beds: 2, availability: 'Available', featured: false,
  description: 'Two private rooms in a ground-floor flat with a small garden.',
  rules: ['No smoking'],
  amenities: ['Wi-Fi', 'Furnished'],
  photos: [photo('1560448204-e02f11c3d0e2')],
  videoUrl: null, eastKm: 0.5, northKm: 0.4, ageDays: 8,
  services: [['Cairo Univ. Metro Station', 'transport', '500m']],
  hidden: true,
};

// Listed for one university and a few minutes' walk from another's campus: it is found by "10
// minutes walk from MSA" and leads that campus's "nearest" list.
const BETWEEN = {
  id: 'demo-l28', owner: 'landlord', title: 'Gateway Student Flat', address: 'Wahat Road, 6th of October', area: '2nd District',
  university: '6th of October University', rent: 3300, deposit: 3300, costs: 'Utilities per agreement',
  type: 'Apartment', gender: 'Any', rooms: 2, beds: 2, availability: 'Available', featured: false,
  description: 'A two-room student flat a few minutes from the MSA University gate, on the bus route to 6th of October University.',
  rules: ['Quiet hours after 11:00 PM'],
  amenities: ['Wi-Fi', 'Air Conditioning', 'Furnished'],
  photos: [photo('1502672260266-1c1ef2d93688')],
  videoUrl: null, eastKm: 1.1, northKm: -2.0, ageDays: 3,
  services: [['MSA Shuttle Stop', 'transport', '200m']],
};

const ALL_LISTINGS = [...SAMPLE, ...EXTRA, HIDDEN, BETWEEN];

// ---------------------------------------------------------------- seed

async function main() {
  // Accounts first: their uids are used everywhere below.
  for (const [key, a] of Object.entries(ACCOUNTS)) await ensureAccount(key, a);
  const U = Object.fromEntries(Object.entries(ACCOUNTS).map(([k, a]) => [k, a.uid]));
  const batch = [];
  const put = (ref, data) => batch.push([ref, data]);

  // Profiles, roles, admin grant, blocked users.
  for (const [key, a] of Object.entries(ACCOUNTS)) {
    const isStudent = a.role === 'student';
    const recent = key === 'student' ? ['Dokki', 'shared room Cairo', 'Apartment'] : key === 'student2' ? ['Sheikh Zayed'] : [];
    put(db.doc(`users/${U[key]}`), {
      name: a.name,
      email: a.email,
      phone: a.phone || '',
      role: a.role,
      university: a.university,
      // 0: a student who skipped the budget at sign-up.
      budget: a.budget ?? 3000,
      preferredGender: 'Any',
      preferredType: isStudent && key === 'student' ? 'Private Room' : 'Any',
      avatarUrl: null,
      favorites: key === 'student' ? ['demo-l01', 'demo-l02', 'demo-l05', 'demo-l27'] : key === 'student2' ? ['demo-l01'] : [],
      recentSearches: recent,
      recentlyViewed: key === 'student' ? ['demo-l01', 'demo-l03', 'demo-l04'] : [],
      pushEnabled: true,
      language: a.language || 'en',
    });
    put(db.doc(`roles/${U[key]}`), { role: a.role });
  }
  put(db.doc(`admins/${U.admin}`), {});
  put(db.doc(`users/${U.student}/blocked/${U.student3}`), { name: ACCOUNTS.student3.name, createdAt: now - 3 * DAY });

  // Listings, their registry entries, and the per-listing markers.
  const propById = {};
  for (const l of ALL_LISTINGS) {
    const campus = CAMPUS[l.university];
    const lat = campus.lat + l.northKm / 111;
    const lng = campus.lng + l.eastKm / (111 * Math.cos((campus.lat * Math.PI) / 180));
    const ownerUid = U[l.owner];
    const data = {
      title: l.title,
      address: l.address,
      area: l.area,
      university: l.university,
      distanceKm: distanceKm(campus, { lat, lng }),
      monthlyRent: l.rent,
      deposit: l.deposit,
      additionalCosts: l.costs,
      type: l.type,
      gender: l.gender,
      furnished: l.amenities.includes('Furnished'),
      rooms: l.rooms,
      availableBeds: l.beds,
      availability: l.availability,
      // Demo: fully booked listings are free again from a later day; some others from the start of next term.
      availableFrom: l.availability === 'Fully Booked' ? '2027-09-15' : l.availableFrom ?? null,
      featured: l.featured,
      rating: 0, // set below from the reviews
      reviewCount: 0,
      views: 0, // set below from the views
      favoritesCount: 0, // set below from the favourites
      description: l.description,
      rules: l.rules,
      amenities: l.amenities,
      photos: l.photos,
      videoUrl: l.videoUrl,
      lat,
      lng,
      keywords: keywordsFor([l.title, l.area, l.address, l.university, l.type]),
      landlordId: ownerUid,
      landlordName: ACCOUNTS[l.owner].name,
      // The number itself is in private/contact: every signed-in user reads the listing.
      landlordPhone: '',
      landlordAvatarUrl: null,
      nearbyServices: l.services.map(([name, type, distance]) => ({ name, type, distance })),
      createdAt: now - l.ageDays * DAY,
      ...(l.inspected
        ? {
            inspection: {
              date: isoDay(-l.inspected.daysAgo),
              note: l.inspected.note,
              at: now - l.inspected.daysAgo * DAY,
            },
          }
        : {}),
      ...(l.hidden ? { hidden: true } : {}),
      // The "Verified landlord" badge, as the functions keep it: only `landlord` is approved.
      ...(l.owner === 'landlord' ? { landlordVerified: true } : {}),
    };
    propById[l.id] = { ...l, data };
    put(db.doc(`properties/${l.id}`), data);
    put(db.doc(`propertyIds/${l.id}`), { landlordId: ownerUid });
    put(db.doc(`properties/${l.id}/private/contact`), { phone: ACCOUNTS[l.owner].phone });
  }

  // Views and favourites: markers, plus counters on the listing.
  const viewers = { 'demo-l01': ['student', 'student2'], 'demo-l02': ['student'], 'demo-l03': ['student', 'student3'], 'demo-l04': ['student'], 'demo-l05': ['student2'] };
  const favourers = { 'demo-l01': ['student', 'student2'], 'demo-l02': ['student'], 'demo-l05': ['student'], 'demo-l27': ['student'] };
  for (const [pid, keys] of Object.entries(viewers)) {
    for (const k of keys) put(db.doc(`properties/${pid}/viewedBy/${U[k]}`), { viewedAt: now - DAY });
    propById[pid].data.views = keys.length * 4 + 3;
  }
  for (const [pid, keys] of Object.entries(favourers)) {
    for (const k of keys) put(db.doc(`properties/${pid}/favoritedBy/${U[k]}`), { favoritedAt: now - DAY });
    propById[pid].data.favoritesCount = keys.length;
  }

  // Stays: who has been, or is expected, at which listing, from the earliest such day. The functions
  // write them on an accept; the accepted bookings and reviews seeded here need them too.
  const stays = {};
  const stayFrom = (pid, key, offset) => {
    const id = `${pid}__${U[key]}`;
    const fromDay = Number(isoDay(offset).replaceAll('-', ''));
    if (stays[id] && stays[id].fromDay <= fromDay) return;
    stays[id] = { propertyId: pid, studentId: U[key], landlordId: U[propById[pid].owner], fromDay };
  };

  // Contacts: which students have sent a landlord a message or a booking, so that the landlord may
  // write to them. The functions write them; the bookings and messages seeded here need them too.
  const contacts = {};
  const contactWith = (pid, key) => {
    const owner = propById[pid].owner;
    contacts[`${U[owner]}__${U[key]}`] = {
      landlordId: U[owner],
      studentId: U[key],
      landlordName: ACCOUNTS[owner].name,
      studentName: ACCOUNTS[key].name,
      createdAt: now - 7 * DAY,
    };
  };

  // Reviews (one per student per listing) with reviewer markers. A rating updates the listing.
  const REVIEWS = [
    { pid: 'demo-l01', key: 'student', rating: 5, comment: 'Quiet, clean, and the Wi-Fi is fast. The landlord answers quickly.', cats: [5, 5, 4, 4, 5, 4] },
    { pid: 'demo-l01', key: 'student2', rating: 4, comment: 'Good location, a bit noisy on weekends.', cats: [4, 4, 4, 4, 4, 4] },
    { pid: 'demo-l02', key: 'student', rating: 3, comment: 'Nice apartment, but water pressure is low upstairs.', cats: [4, 3, 4, 3, 4, 3] },
  ];
  const reviewStats = {};
  for (const r of REVIEWS) {
    const cats = ['security', 'cleanliness', 'electricity', 'water', 'landlord', 'value'];
    const categories = Object.fromEntries(cats.map((c, i) => [c, r.cats[i]]));
    const id = `${r.pid}__${U[r.key]}`;
    put(db.doc(`reviews/${id}`), {
      propertyId: r.pid,
      userId: U[r.key],
      userName: ACCOUNTS[r.key].name,
      userAvatarUrl: null,
      rating: r.rating,
      categories,
      comment: r.comment,
      createdAt: now - 4 * DAY,
      verifiedStudent: ACCOUNTS[r.key].verified,
    });
    put(db.doc(`properties/${r.pid}/reviewers/${reviewerKey(ACCOUNTS[r.key].email)}`), { uid: U[r.key] });
    stayFrom(r.pid, r.key, -10); // visited before writing
    const s = reviewStats[r.pid] || { sum: 0, n: 0 };
    s.sum += r.rating;
    s.n += 1;
    reviewStats[r.pid] = s;
  }
  for (const [pid, s] of Object.entries(reviewStats)) {
    propById[pid].data.rating = Math.round((s.sum / s.n) * 10) / 10;
    propById[pid].data.reviewCount = s.n;
  }

  // Bookings and visits in every status, upcoming and past. Move-in requests use the booking kind.
  const sp = (key) => ACCOUNTS[key];
  const requested = []; // for the daily figures below
  const booking = (id, pid, key, kind, offset, status, extra = {}) => {
    const l = propById[pid];
    if (status === 'Accepted') stayFrom(pid, key, offset);
    contactWith(pid, key);
    requested.push({ pid, studentId: U[key], daysAgo: Math.abs(offset), accepted: status === 'Accepted' });
    put(db.doc(`bookings/${id}`), {
      propertyId: pid,
      propertyTitle: l.title,
      propertyPhoto: l.photos[0],
      propertyRent: l.rent,
      studentId: U[key],
      studentName: sp(key).name,
      studentPhone: sp(key).phone,
      landlordId: U[l.owner],
      kind,
      date: isoDay(offset),
      timeSlot: kind === 'visit' ? extra.timeSlot || '10:00 AM' : 'Move-in',
      durationMonths: kind === 'booking' ? extra.durationMonths || 9 : null,
      roomOption: l.type,
      notes: extra.notes || '',
      status,
      createdAt: now - Math.abs(offset) * DAY,
      studentVerified: sp(key).verified,
      updatedBy: status === 'Pending' ? '' : U[l.owner],
      // An accepted move-in holds one of the listing's beds (the listing counts the free ones).
      ...(kind === 'booking' && status === 'Accepted' ? { bedTaken: true } : {}),
    });
  };
  booking('demo-b01', 'demo-l01', 'student', 'visit', 3, 'Pending', { timeSlot: '10:00 AM', notes: 'Coming after lectures.' });
  booking('demo-b02', 'demo-l01', 'student', 'visit', 5, 'Accepted', { timeSlot: '03:00 PM' });
  booking('demo-b03', 'demo-l02', 'student', 'visit', 2, 'Rejected', { timeSlot: '01:00 PM' });
  booking('demo-b04', 'demo-l03', 'student', 'visit', 7, 'Cancelled', { timeSlot: '05:00 PM' });
  booking('demo-b05', 'demo-l01', 'student', 'visit', -6, 'Accepted', { timeSlot: '11:00 AM' }); // past: review eligible
  booking('demo-b06', 'demo-l04', 'student', 'booking', 30, 'Pending', { durationMonths: 9, notes: 'Looking for a full academic year.' });
  booking('demo-b07', 'demo-l13', 'student2', 'booking', 45, 'Accepted', { durationMonths: 4 });
  booking('demo-b08', 'demo-l01', 'student2', 'visit', 4, 'Pending', { timeSlot: '07:00 PM' });
  booking('demo-b09', 'demo-l05', 'student2', 'visit', -2, 'Rejected', { timeSlot: '03:00 PM' });
  booking('demo-b10', 'demo-l15', 'student', 'visit', 6, 'Pending', { timeSlot: '10:00 AM' });
  booking('demo-b11', 'demo-l27', 'student', 'visit', 9, 'Accepted', { timeSlot: '01:00 PM' }); // stays, though hidden
  // Two students who have moved in at the same listing: My Room shows them to each other.
  booking('demo-b12', 'demo-l03', 'student4', 'booking', -20, 'Accepted', { durationMonths: 9 });
  booking('demo-b13', 'demo-l03', 'student5', 'booking', -15, 'Accepted', { durationMonths: 9 });

  // Their shared fridge (lib/household.js): for everyone, and one's own.
  const fridge = [
    ['demo-f01', 'student4', 'Milk', true, 3],
    ['demo-f02', 'student5', 'Eggs', true, 2],
    ['demo-f03', 'student5', 'Cheese', false, 1],
    ['demo-f04', 'student4', 'Mango juice', false, 0],
  ].map(([id, key, name, shared, hoursAgo]) => (
    { id, ownerId: U[key], name, shared, at: now - hoursAgo * 3600000 }));
  put(db.doc('fridges/demo-l03'), { items: fridge, ownerIds: [U.student4, U.student5] });

  // Their task board (lib/chore-board.js): one waiting, one taken and one to be checked.
  const task = (id, name, effort, by, hoursAgo, extra = {}) => ({
    id, name, effort, byId: U[by], status: 'open', whoId: '', doneAt: 0, votes: {}, refused: false,
    at: now - hoursAgo * 3600000, ...extra,
  });
  put(db.doc('choreBoards/demo-l03'), {
    tasks: [
      task('demo-t01', 'Take out the trash', 1, 'student4', 5),
      task('demo-t02', 'Clean the bathroom', 3, 'student5', 4, { status: 'taken', whoId: U.student4 }),
      task('demo-t03', 'Wash the dishes', 2, 'student4', 3, { status: 'checking', whoId: U.student5, doneAt: now - 3600000 }),
    ],
    points: { [U.student4]: 25, [U.student5]: 15 },
    earned: {},
    done: [{ name: 'Buy water', whoId: U.student4, points: 10, at: now - 86400000 }],
    ids: [U.student4, U.student5],
  });

  for (const [id, stay] of Object.entries(stays)) put(db.doc(`stays/${id}`), stay);

  // Daily figures of the demo landlord's listings for the last 30 days in Cairo (in use, the
  // functions count them). Views and saves are made up, the same on every run, and are added to the
  // listing's lifetime counts; requests and accepted ones follow the bookings above.
  const FIGURE_DAYS = 30;
  const today = Date.parse(cairoToday(now)); // midnight UTC of that date
  const own = ALL_LISTINGS.filter((l) => l.owner === 'landlord');
  for (const [i, l] of own.entries()) {
    const busy = i === 0 ? 8 : i < 5 ? 4 : 1;
    const here = requested.filter((r) => r.pid === l.id);
    for (let back = 0; back < FIGURE_DAYS; back++) {
      const views = busy + ((back * 7 + i * 3) % 5) + (back % 7 < 2 ? 3 : 0);
      const saves = Math.floor((views + ((back + i) % 4)) / 7);
      // An older request is shown on the first day; an accept follows its request by a day.
      const on = (r) => Math.min(r.daysAgo, FIGURE_DAYS - 1);
      const day = new Date(today - back * DAY).toISOString().slice(0, 10).replaceAll('-', '');
      put(db.doc(`properties/${l.id}/dailyStats/${day}`), {
        landlordId: U[l.owner],
        views,
        saves,
        requests: here.filter((r) => on(r) === back).length,
        accepted: here.filter((r) => r.accepted && Math.max(0, on(r) - 1) === back).length,
      });
      propById[l.id].data.views += views;
      propById[l.id].data.favoritesCount += saves;
    }
  }

  // Chat threads (receiver gets the message; sender is the other participant).
  const threads = new Set();
  // A listing that has since been removed: its conversation stays, and says so.
  const REMOVED = { 'demo-removed': { title: 'Palm Court Studio' } };
  const msg = (id, pid, a, b, from, to, text, minsAgo, read) => {
    const l = propById[pid] || REMOVED[pid];
    // A message to the listing's owner makes a contact; the owner's replies need one.
    if (to === l.owner) contactWith(pid, from);
    const threadId = `${pid}__${[U[a], U[b]].sort()[0]}__${[U[a], U[b]].sort()[1]}`;
    threads.add(threadId);
    put(db.doc(`messages/${id}`), {
      threadId,
      propertyId: pid,
      propertyTitle: l.title,
      senderId: U[from],
      senderName: sp(from).name,
      receiverId: U[to],
      receiverName: sp(to).name,
      participants: [U[from], U[to]],
      text,
      createdAt: now - minsAgo * 60000,
      read,
    });
  };
  msg('demo-m01', 'demo-l01', 'student', 'landlord', 'student', 'landlord', 'Hi, is the room still available for September?', 240, true);
  msg('demo-m02', 'demo-l01', 'student', 'landlord', 'landlord', 'student', 'Yes, we have two spaces left. Would you like to visit?', 230, true);
  msg('demo-m03', 'demo-l01', 'student', 'landlord', 'student', 'landlord', 'Great, I requested a visit for Thursday at 10 AM.', 60, false);
  msg('demo-m04', 'demo-l01', 'student', 'landlord', 'landlord', 'student', 'Please pay the full deposit in cash on arrival.', 20, false);
  msg('demo-m05', 'demo-l02', 'student2', 'landlord', 'student2', 'landlord', 'Do you allow a guest for the weekend?', 300, true);
  msg('demo-m06', 'demo-l02', 'student2', 'landlord', 'landlord', 'student2', 'Guests are not allowed in the apartment, sorry.', 280, true);
  msg('demo-m07', 'demo-l13', 'student2', 'landlord2', 'student2', 'landlord2', 'Is the 4-month move-in still open?', 500, true);
  msg('demo-m08', 'demo-removed', 'student2', 'landlord2', 'student2', 'landlord2', 'Is the studio still to let?', 4000, true);
  msg('demo-m09', 'demo-removed', 'student2', 'landlord2', 'landlord2', 'student2', 'No, I am taking it off the app.', 3900, true);

  for (const [id, contact] of Object.entries(contacts)) put(db.doc(`contacts/${id}`), contact);

  // Reports: a listing report (open) and a resolved one, and a message report (open).
  const reportReasons = ['Misleading photos or details', 'Incorrect price or availability'];
  put(db.doc(`reports/demo-l05__${U.student}`), {
    propertyId: 'demo-l05',
    propertyTitle: propById['demo-l05'].title,
    landlordId: U.landlord,
    reporterId: U.student,
    reason: reportReasons[0],
    status: 'open',
    createdAt: now - DAY,
  });
  put(db.doc(`reports/demo-l03__${U.student2}`), {
    propertyId: 'demo-l03',
    propertyTitle: propById['demo-l03'].title,
    landlordId: U.landlord,
    reporterId: U.student2,
    reason: reportReasons[1],
    status: 'resolved',
    createdAt: now - 5 * DAY,
  });
  put(db.doc(`messageReports/demo-m04__${U.student}`), {
    messageId: 'demo-m04',
    reporterId: U.student,
    senderId: U.landlord,
    text: 'Please pay the full deposit in cash on arrival.',
    reason: 'Spam or scam',
    status: 'open',
    createdAt: now - 10 * 60000,
  });
  // Review reports: the owner's report on a review of their listing (open), and a dismissed one.
  const reviewReport = (review, reporter, reason, status, createdAt) => {
    const reviewId = `${review.pid}__${U[review.key]}`;
    put(db.doc(`reviewReports/${reviewId}__${U[reporter]}`), {
      reviewId,
      propertyId: review.pid,
      authorId: U[review.key],
      reporterId: U[reporter],
      text: review.comment,
      reason,
      status,
      createdAt,
    });
  };
  reviewReport(REVIEWS[1], propById[REVIEWS[1].pid].owner, 'False or misleading review', 'open', now - 30 * 60000);
  reviewReport(REVIEWS[0], 'student2', 'Spam or scam', 'resolved', now - 2 * DAY);

  // Reports on requests, by either party: the landlord's (open) and a student's (dismissed).
  const bookingReport = (id, reporter, reason, status, createdAt) => {
    const [, stored] = batch.find(([ref]) => ref.path === `bookings/${id}`);
    const { propertyId, propertyTitle, studentId, landlordId, notes } = stored;
    put(db.doc(`bookingReports/${id}__${U[reporter]}`), {
      bookingId: id,
      propertyId,
      propertyTitle,
      studentId,
      landlordId,
      reporterId: U[reporter],
      text: notes,
      reason,
      status,
      createdAt,
    });
  };
  bookingReport('demo-b05', 'landlord', 'Did not show up', 'open', now - 2 * 3600000);
  bookingReport('demo-b09', 'student2', 'Abusive or offensive behaviour', 'dismissed', now - DAY);

  // The demo landlord's typical reply time and the waits behind it, as the functions keep them
  // (lib/reply-times.js). Shown on their listings and in their analytics.
  const waits = [25, 70, 150, 180, 220, 400];
  put(db.doc(`replyTimes/${U.landlord}/samples/recent`), {
    list: Object.fromEntries(waits.map((minutes, i) => [`demo-r${i}`, { minutes, at: now - (i + 1) * DAY }])),
  });
  put(db.doc(`replyTimes/${U.landlord}`), { minutes: median(waits), count: waits.length });

  // Notifications in each user's inbox, rendered with the same text the Functions use.
  const notif = (uid, id, code, args, type, read, minsAgo, bookingId) => {
    const { title, body } = render(code, args, 'en');
    put(db.doc(`users/${uid}/notifications/${id}`), {
      title,
      body,
      type,
      read,
      createdAt: now - minsAgo * 60000,
      expireAt: Timestamp.fromMillis(now - minsAgo * 60000 + NOTICE_TTL_MS),
      code,
      args,
      ...(bookingId ? { bookingId } : {}),
    });
  };
  notif(U.student, 'demo-n01', 'welcome', { name: 'Youssef', role: 'student' }, 'match', true, 60 * 24 * 10);
  notif(U.student, 'demo-n02', 'booking_status', { property: 'Sunrise Student Residence', date: isoDay(5), time: '03:00 PM', status: 'Accepted' }, 'booking', false, 120, 'demo-b02');
  notif(U.student, 'demo-n03', 'booking_invalid', { property: 'Victory Scholars Lodge', reason: 'full' }, 'booking', false, 300, 'demo-b03');
  notif(U.student, 'demo-n04', 'visit_scheduled', { property: 'Sunrise Student Residence', date: isoDay(3) }, 'visit', true, 60 * 24, 'demo-b01');
  // A new conversation about the hidden listing, which the server takes back.
  notif(U.student2, 'demo-n12', 'message_refused', { property: HIDDEN.title }, 'message', false, 30);
  notif(U.landlord, 'demo-n05', 'welcome', { name: 'Hassan', role: 'landlord' }, 'match', true, 60 * 24 * 30);
  notif(U.landlord, 'demo-n06', 'new_visit_request', { student: 'Youssef Ali', property: 'Sunrise Student Residence', date: isoDay(3), time: '10:00 AM' }, 'visit', false, 45, 'demo-b01');
  notif(U.landlord, 'demo-n07', 'new_booking_request', { student: 'Youssef Ali', property: 'Peace Court Suites', date: isoDay(30) }, 'booking', false, 90, 'demo-b06');
  notif(U.landlord, 'demo-n08', 'listing_published', { property: 'Bright Future Hostel' }, 'availability', true, 60 * 24 * 20);
  notif(U.landlord2, 'demo-n09', 'new_booking_request', { student: 'Mariam Khaled', property: 'Demo Residence 18 - Heliopolis', date: isoDay(45) }, 'booking', false, 600, 'demo-b07');
  notif(U.student2, 'demo-n10', 'booking_sent', { property: 'Sunrise Student Residence', date: isoDay(4) }, 'booking', true, 200, 'demo-b08');
  // The last 1 October that has passed.
  let year = new Date(now).getUTCFullYear();
  while (Date.UTC(year, 8, 30, 21) >= now) year -= 1;
  const lastEnd = Date.UTC(year, 8, 30, 21);
  notif(U.student5, 'demo-n11', 'verification_expired', {}, 'match', false, Math.round((now - lastEnd) / 60000));

  // Admin dashboard: a queue to decide, past decisions, and a short activity log.
  const documentPaths = [];
  const verificationStatus = {};
  // With no kinds, the documents are the ones the daily job has already deleted.
  const verification = (key, status, kinds, daysAgo, note = '', over = {}) => {
    verificationStatus[key] = status;
    // Paths as the apps write them: the kind starts the file's name.
    const documents = kinds.map((kind, i) => `verification_docs/${U[key]}/${kind}-demo-${i}.png`);
    documentPaths.push(...documents);
    put(db.doc(`verifications/${U[key]}`), {
      role: ACCOUNTS[key].role,
      status,
      fullName: ACCOUNTS[key].name,
      documents,
      note,
      submittedAt: now - daysAgo * DAY,
      reviewedAt: status === 'pending' ? 0 : now - (daysAgo - 1) * DAY,
      reviewedBy: status === 'pending' ? '' : U.admin,
      ...over,
    });
  };
  verification('landlord', 'approved', ['national-id', 'right-to-rent'], 20);
  verification('landlord2', 'pending', ['national-id', 'right-to-rent'], 2);
  verification('student', 'pending', ['enrolment'], 1);
  verification('student2', 'resubmit', ['student-id'], 6, 'The photo of the student ID is blurred.');
  verification('landlord3', 'revoked', ['national-id', 'right-to-rent'], 12, 'The right-to-rent document is out of date.');
  // The pending landlord2 sent the very file that landlord3 sent as their right to rent.
  const reused = {
    [`verification_docs/${U.landlord2}/right-to-rent-demo-1.png`]:
      `verification_docs/${U.landlord3}/right-to-rent-demo-1.png`,
  };
  // A student's approval ends; a landlord's (above) does not.
  verification('student4', 'approved', [], 45, '', { expiresAt: approvalEnd('student', now - 44 * DAY) });
  const longAgo = Math.ceil((now - lastEnd) / DAY) + 120;
  verification('student5', 'expired', [], longAgo, '', { reviewedBy: 'system', expiresAt: lastEnd });
  // Student cards: what a landlord the student has contacted sees of them. The functions write them.
  for (const [key, a] of Object.entries(ACCOUNTS)) {
    if (a.role !== 'student') continue;
    put(db.doc(`studentCards/${a.uid}`), cardOf(a, { status: verificationStatus[key] }, a.joinedAt));
  }

  // Off, as on a new project: an administrator turns it on from the Verifications page.
  put(db.doc('config/verification'), { enforced: false });
  const logged = (id, action, key, daysAgo) =>
    put(db.doc(`adminLog/${id}`), {
      adminId: U.admin,
      action,
      targetId: U[key],
      summary: ACCOUNTS[key].name,
      createdAt: now - daysAgo * DAY,
    });
  logged('demo-a01', 'verification_approved', 'landlord', 19);
  logged('demo-a02', 'verification_resubmit', 'student2', 5);
  logged('demo-a03', 'verification_revoked', 'landlord3', 11);
  for (const { id, data } of Object.values(propById).filter((l) => l.data.inspection)) {
    put(db.doc(`adminLog/demo-inspected-${id}`), {
      adminId: U.admin,
      action: 'listing_inspected',
      targetId: id,
      summary: `${data.title} · ${data.inspection.date} · ${data.inspection.note}`,
      createdAt: data.inspection.at,
    });
  }

  for (const { pid, studentId } of requested) {
    put(requesterRef(db, pid, studentId), { propertyId: pid, studentId });
  }

  // Commit everything in chunks (Firestore batches hold up to 500 writes).
  for (let i = 0; i < batch.length; i += 400) {
    const chunk = db.batch();
    for (const [ref, data] of batch.slice(i, i + 400)) chunk.set(ref, data);
    await chunk.commit();
  }

  // The conversation records behind the apps' conversation list, as the functions write them.
  for (const threadId of threads) await syncConversation(db, threadId);

  // Write the derived counters (views and favourites) computed above.
  const counters = db.batch();
  for (const l of ALL_LISTINGS) {
    const d = propById[l.id].data;
    counters.update(db.doc(`properties/${l.id}`), {
      views: d.views,
      favoritesCount: d.favoritesCount,
      // Each student once, with the record of who was counted (lib/daily.js).
      requestsCount: new Set(requested.filter((r) => r.pid === l.id).map((r) => r.studentId)).size,
      rating: d.rating,
      reviewCount: d.reviewCount,
    });
  }
  await counters.commit();

  // Placeholder images behind the verification records, only ever in the Storage emulator.
  let documents = null; // the bucket, once it holds them
  if (process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
    // The emulators' default bucket, which the emulator builds and functions use.
    const bucket = getStorage().bucket(`${PROJECT}.appspot.com`);
    try {
      for (const path of documentPaths) {
        await bucket.file(path)
          .save(documentPicture(reused[path] ?? path), { contentType: 'image/png', resumable: false });
      }
      documents = bucket;
    } catch (err) {
      // Everything else is already written; only opening a demo document in the dashboard fails.
      console.warn(`Storage emulator refused the placeholder documents (${err.message}). Restart it and run again.`);
    }
  } else {
    console.log('FIREBASE_STORAGE_EMULATOR_HOST is not set: no verification documents were uploaded.');
  }

  // The phone and document fingerprints and the warnings made from them, as the functions write them:
  // student and student2 share a phone, landlord2 and landlord3 a document (not without the files).
  for (const key of Object.keys(verificationStatus)) await syncIdentity(db, documents, U[key]);

  console.log(`Seeded ${ALL_LISTINGS.length} listings, ${batch.length} documents in total, into project ${PROJECT} (emulators).`);
  console.log('Accounts (password "password123" for all):');
  for (const [key, a] of Object.entries(ACCOUNTS)) {
    console.log(`  ${a.role.padEnd(8)} ${a.email.padEnd(26)} ${a.verified ? 'verified' : 'NOT verified'}`);
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
