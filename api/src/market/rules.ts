import { HttpsError } from '../common/errors';

// Bookings, visits and reviews as pure rules. They follow firestore.rules (bookings, reviews) and the
// functions' capacity rules (lib/capacity.js): the same time slots, the same statuses, the same limits.

export const TIME_SLOTS = ['10:00 AM', '11:00 AM', '01:00 PM', '03:00 PM', '05:00 PM', '07:00 PM', 'Move-in'];
export const KINDS = ['visit', 'booking'] as const;
export const STATUSES = ['Pending', 'Accepted', 'Rejected', 'Cancelled'] as const;
export const MAX_ACTIVE_PER_STUDENT = 10;
export const REVIEW_CATEGORIES = ['security', 'cleanliness', 'electricity', 'water', 'landlord', 'value'] as const;

/** The student mail domains of the listed universities: the same list as firestore.rules and the apps' catalog. */
export const UNIVERSITY_DOMAINS = ["acu.edu.eg", "alexu.edu.eg", "aou.edu.eg", "asu.edu.eg", "aswu.edu.eg", "aucegypt.edu", "aun.edu.eg", "azhar.edu.eg", "bsu.edu.eg", "bu.edu.eg", "buc.edu.eg", "bue.edu.eg", "cu.edu.eg", "deltauniv.edu.eg", "dmu.edu.eg", "du.edu.eg", "eelu.edu.eg", "ejust.edu.eg", "eru.edu.eg", "fayoum.edu.eg", "fue.edu.eg", "guc.edu.eg", "helwan.edu.eg", "hti.edu.eg", "hu.edu.eg", "kfs.edu.eg", "mans.edu.eg", "menofia.edu.eg", "miuegypt.edu.eg", "msa.edu.eg", "mti.edu.eg", "mu.edu.eg", "must.edu.eg", "ngu.edu.eg", "nu.edu.eg", "o6u.edu.eg", "psu.edu.eg", "pua.edu.eg", "scuegypt.edu.eg", "sohag-univ.edu.eg", "svu.edu.eg", "tanta.edu.eg", "zewailcity.edu.eg", "zu.edu.eg"];
const UNIVERSITY_MAIL = new RegExp(`^[^@]+@([a-z0-9-]+[.])*(${UNIVERSITY_DOMAINS.map((d) => d.replace(/\./g, '\\.')).join('|')})$`);
/** A student address of a listed university (a subdomain counts; `evilcu.edu.eg` does not). */
export const isUniversityEmail = (email: unknown) => typeof email === 'string' && UNIVERSITY_MAIL.test(email.toLowerCase());
export const REJECT_REASONS = ['full', 'date', 'other'];
export const REJECT_NOTE_MAX = 300;

const bad = (m: string) => new HttpsError('invalid-argument', m);
const isInt = (v: unknown, min: number, max: number): v is number => Number.isInteger(v) && (v as number) >= min && (v as number) <= max;

/** Today on the Cairo calendar as yyyymmdd. */
export function cairoDay(nowMs: number): number {
  const parts = new Intl.DateTimeFormat('en-CA', { timeZone: 'Africa/Cairo', year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date(nowMs));
  return Number(parts.replace(/-/g, ''));
}

/** `yyyy-MM-dd` as the number yyyymmdd, or null when it is not a real calendar day. */
export function dayNumber(s: unknown): number | null {
  if (typeof s !== 'string' || !/^20[0-9]{2}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$/.test(s)) return null;
  const d = new Date(`${s}T00:00:00Z`);
  if (Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== s) return null;
  return Number(s.replace(/-/g, ''));
}

/** A day a year ahead at the latest. */
const farDay = (nowMs: number) => cairoDay(nowMs + 366 * 86400000);

/** What a student sends to ask for a visit or a booking. The listing's own details are copied by the server. */
export function validateRequest(input: any, nowMs: number) {
  if (!input || typeof input !== 'object') throw bad('Send the request.');
  if (!(KINDS as readonly string[]).includes(input.kind)) throw bad('Choose a visit or a booking.');
  const day = dayNumber(input.date);
  if (day === null) throw bad('Choose a real date.');
  if (day < cairoDay(nowMs)) throw bad('That day has passed.');
  if (day > farDay(nowMs)) throw bad('Choose a date within a year.');
  if (!TIME_SLOTS.includes(input.timeSlot)) throw bad(`Time slot is one of: ${TIME_SLOTS.join(', ')}.`);
  if (input.kind === 'visit' && input.timeSlot === 'Move-in') throw bad('A visit needs a visiting time.');
  let durationMonths: number | null = null;
  if (input.kind === 'booking') {
    if (input.durationMonths !== undefined && input.durationMonths !== null) {
      if (!isInt(input.durationMonths, 1, 24)) throw bad('Stay is 1 to 24 months.');
      durationMonths = input.durationMonths;
    }
  } else if (input.durationMonths !== undefined && input.durationMonths !== null) {
    throw bad('A visit has no length of stay.');
  }
  const roomOption = input.roomOption === undefined ? '' : input.roomOption;
  const notes = input.notes === undefined ? '' : input.notes;
  if (typeof roomOption !== 'string' || roomOption.length > 40) throw bad('Room option is up to 40 characters.');
  if (typeof notes !== 'string' || notes.length > 1000) throw bad('Notes are up to 1000 characters.');
  return { kind: input.kind as 'visit' | 'booking', date: input.date as string, timeSlot: input.timeSlot as string, durationMonths, roomOption: roomOption.trim(), notes: notes.trim() };
}

export interface Change { status?: string; date?: string; timeSlot?: string; rejectReason?: string; rejectNote?: string }

/**
 * What the student or the landlord may do to a request that is still open (Pending or Accepted).
 * The student cancels or moves it (a move puts it back to Pending); the landlord accepts, rejects or cancels,
 * and never moves it. Once the day has passed it can only be cancelled or rejected. Returns the fields to write.
 */
export function applyChange(booking: Record<string, any>, actor: 'student' | 'landlord', change: Change, nowMs: number) {
  if (!['Pending', 'Accepted'].includes(booking.status)) throw new HttpsError('failed-precondition', `The request is ${booking.status}.`);
  const today = cairoDay(nowMs);
  const moving = change.date !== undefined || change.timeSlot !== undefined;
  const patch: Record<string, any> = {};
  if (moving) {
    if (actor !== 'student') throw new HttpsError('permission-denied', 'Only the student can change the day or time.');
    if (change.status !== undefined && change.status !== 'Pending') throw bad('A change of day or time goes back to waiting for an answer.');
    const date = change.date ?? booking.date;
    const slot = change.timeSlot ?? booking.timeSlot;
    const day = dayNumber(date);
    if (day === null) throw bad('Choose a real date.');
    if (day < today || (dayNumber(booking.date) ?? 0) < today) throw new HttpsError('failed-precondition', 'That day has passed.');
    if (day > farDay(nowMs)) throw bad('Choose a date within a year.');
    if (!TIME_SLOTS.includes(slot)) throw bad(`Time slot is one of: ${TIME_SLOTS.join(', ')}.`);
    if (booking.kind === 'visit' && slot === 'Move-in') throw bad('A visit needs a visiting time.');
    if (date === booking.date && slot === booking.timeSlot) throw bad('Nothing changed.');
    return { status: 'Pending', date, timeSlot: slot };
  }
  const to = change.status;
  if (actor === 'student') {
    if (to !== 'Cancelled') throw new HttpsError('permission-denied', 'A student can cancel a request.');
  } else if (!['Accepted', 'Rejected', 'Cancelled'].includes(to ?? '')) {
    throw bad('Accept, reject or cancel.');
  }
  if (to === booking.status) throw new HttpsError('failed-precondition', `The request is already ${booking.status}.`);
  if (to === 'Accepted' && booking.status !== 'Pending') throw new HttpsError('failed-precondition', 'Only a waiting request can be accepted.');
  if (to === 'Accepted' && (dayNumber(booking.date) ?? 0) < today) throw new HttpsError('failed-precondition', 'That day has passed.');
  patch.status = to;
  if (change.rejectReason !== undefined || change.rejectNote !== undefined) {
    if (actor !== 'landlord' || to !== 'Rejected') throw bad('A reason goes with a rejection by the landlord.');
    if (change.rejectReason !== undefined) {
      if (!REJECT_REASONS.includes(change.rejectReason)) throw bad(`Reason is one of: ${REJECT_REASONS.join(', ')}.`);
      patch.rejectReason = change.rejectReason;
    }
    if (change.rejectNote !== undefined) {
      if (typeof change.rejectNote !== 'string' || change.rejectNote.length > REJECT_NOTE_MAX) throw bad(`The note is up to ${REJECT_NOTE_MAX} characters.`);
      if (change.rejectNote.trim()) patch.rejectNote = change.rejectNote.trim();
    }
  }
  return patch;
}

export interface ReviewInput { rating: number; categories: Record<string, number>; comment: string }

export function validateReview(input: any): ReviewInput {
  if (!input || typeof input !== 'object') throw bad('Send the review.');
  if (!isInt(input.rating, 1, 5)) throw bad('Rating is 1 to 5.');
  const c = input.categories;
  if (!c || typeof c !== 'object' || Array.isArray(c)) throw bad('Rate every category.');
  const keys = Object.keys(c).sort();
  if (keys.join() !== [...REVIEW_CATEGORIES].sort().join()) throw bad(`Rate exactly: ${REVIEW_CATEGORIES.join(', ')}.`);
  for (const k of REVIEW_CATEGORIES) if (!isInt(c[k], 1, 5)) throw bad(`${k} is 1 to 5.`);
  if (typeof input.comment !== 'string' || input.comment.trim().length < 1 || input.comment.length > 1000) throw bad('Write a comment of up to 1000 characters.');
  return { rating: input.rating, categories: Object.fromEntries(REVIEW_CATEGORIES.map((k) => [k, c[k] as number])), comment: input.comment.trim() };
}

/** The listing's average rating and count after a review is added (`sign` 1) or removed (-1); one decimal. */
export function withReview(rating: number, count: number, stars: number, sign: 1 | -1) {
  const n = Math.max(0, count) + sign;
  if (n <= 0) return { rating: 0, reviewCount: 0 };
  const total = Math.max(0, (Number(rating) || 0) * Math.max(0, count) + sign * stars);
  return { rating: Math.round((total / n) * 10) / 10, reviewCount: n };
}

// ---- beds ----
// An accepted move-in holds one of the listing's beds (`availableBeds`). A listing with no bed count is not tracked,
// and takes any number of move-ins. The label follows the count; a listing its owner marked Full stays Full.

export const hasBeds = (l: Record<string, any>) => typeof l.availableBeds === 'number';

/** The listing's fields after one of its beds is taken; null when none is free. */
export function withBedTaken(l: Record<string, any>) {
  if (!hasBeds(l)) return {};
  const left = l.availableBeds - 1;
  if (left < 0) return null;
  const patch: Record<string, any> = { availableBeds: left };
  if (left === 0) patch.availability = 'Fully Booked';
  else if (left === 1 && l.availability !== 'Fully Booked') patch.availability = 'Few spaces left';
  return patch;
}

/** The listing's fields after a bed is given back. */
export function withBedReturned(l: Record<string, any>) {
  if (!hasBeds(l)) return {};
  const left = l.availableBeds + 1;
  const patch: Record<string, any> = { availableBeds: left };
  if (l.availability === 'Fully Booked') patch.availability = left === 1 ? 'Few spaces left' : 'Available';
  return patch;
}
