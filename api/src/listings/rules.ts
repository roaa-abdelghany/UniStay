import { HttpsError } from '../common/errors';

// Listing rules as pure functions: what an owner may send, what only the server sets, and how a search works.
// The search and its "at most one featured listing in every four results" mirror the apps'
// packages/unistay_domain/lib/src/logic/property_query.dart.

// The same words the apps use (packages/unistay_domain/lib/src/enums.dart), so a listing reads the same in both.
export const TYPES = ['Apartment', 'Private Room', 'Shared Room', 'Bed'];
export const GENDERS = ['Any', 'Male', 'Female'];
export const AVAILABILITY = ['Available', 'Few spaces left', 'Fully Booked'];

/** What the owner may write. Everything else (hidden, paused, featured, rating, counts ...) is the server's. */
export const OWNER_KEYS = [
  'title', 'address', 'area', 'university', 'distanceKm', 'monthlyRent', 'deposit', 'additionalCosts', 'type', 'gender',
  'furnished', 'rooms', 'availableBeds', 'availability', 'description', 'rules', 'amenities', 'photos', 'landlordPhone',
  'nearbyServices', 'lat', 'lng', 'availableFrom', 'pausedByOwner',
] as const;

/** Whether `v` is a real calendar day written yyyy-mm-dd (the apps' `Property.isCalendarDay`). */
export function isCalendarDay(v: unknown): v is string {
  if (typeof v !== 'string') return false;
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(v);
  if (!m) return false;
  const [y, mo, d] = [Number(m[1]), Number(m[2]), Number(m[3])];
  const date = new Date(Date.UTC(y, mo - 1, d));
  return date.getUTCFullYear() === y && date.getUTCMonth() === mo - 1 && date.getUTCDate() === d;
}

/** Whether a student moving in on `moveIn` can have a bed (the apps' `Property.isAvailableOn`). */
export function isAvailableOn(l: Record<string, any>, moveIn: string): boolean {
  if (typeof l.availableFrom === 'string' && l.availableFrom) return l.availableFrom <= moveIn;
  return l.availability !== 'Fully Booked';
}

/** Fields that are the owner's business only: students never see them in a listing. */
export const PRIVATE_KEYS = ['landlordPhone'];

const bad = (m: string) => new HttpsError('invalid-argument', m);
const isInt = (v: unknown, min: number, max: number): v is number => Number.isInteger(v) && (v as number) >= min && (v as number) <= max;
const text = (v: unknown, min: number, max: number, what: string) => {
  if (typeof v !== 'string') throw bad(`${what} is required.`);
  const t = v.trim();
  if (t.length < min || t.length > max) throw bad(`${what} must be ${min} to ${max} characters.`);
  return t;
};
const list = (v: unknown, maxItems: number, maxLen: number, what: string): string[] => {
  if (v === undefined || v === null) return [];
  if (!Array.isArray(v) || v.length > maxItems) throw bad(`${what}: at most ${maxItems} items.`);
  return v.map((x) => {
    if (typeof x !== 'string' || x.length > maxLen) throw bad(`${what}: each item is text up to ${maxLen} characters.`);
    return x.trim();
  });
};

/**
 * Checks what an owner sent and returns the clean fields. `partial` (an edit) accepts any subset; a new listing
 * needs the main ones. Unknown fields are dropped, never stored.
 */
export function validateListing(input: any, { partial }: { partial: boolean }): Record<string, any> {
  if (!input || typeof input !== 'object') throw bad('Send the listing.');
  const out: Record<string, any> = {};
  const has = (k: string) => input[k] !== undefined;
  const need = (k: string) => {
    if (!partial && !has(k)) throw bad(`${k} is required.`);
    return has(k);
  };
  if (need('title')) out.title = text(input.title, 3, 100, 'Title');
  if (need('address')) out.address = text(input.address, 3, 200, 'Address');
  if (need('area')) out.area = text(input.area, 2, 80, 'Area');
  if (need('university')) out.university = text(input.university, 2, 120, 'University');
  if (need('monthlyRent')) {
    if (!isInt(input.monthlyRent, 0, 1_000_000)) throw bad('Monthly rent is a whole number of pounds.');
    out.monthlyRent = input.monthlyRent;
  }
  if (need('type')) {
    if (!TYPES.includes(input.type)) throw bad(`Type is one of: ${TYPES.join(', ')}.`);
    out.type = input.type;
  }
  if (need('gender')) {
    if (!GENDERS.includes(input.gender)) throw bad(`Gender is one of: ${GENDERS.join(', ')}.`);
    out.gender = input.gender;
  }
  if (has('deposit')) {
    if (!isInt(input.deposit, 0, 1_000_000)) throw bad('Deposit is a whole number of pounds.');
    out.deposit = input.deposit;
  }
  if (has('distanceKm')) {
    if (typeof input.distanceKm !== 'number' || !(input.distanceKm >= 0 && input.distanceKm <= 200)) throw bad('Distance is 0 to 200 km.');
    out.distanceKm = input.distanceKm;
  }
  if (has('furnished')) out.furnished = input.furnished === true;
  // The owner's own pause, apart from the server's `paused` (over the plan), which only billing sets.
  if (has('pausedByOwner')) out.pausedByOwner = input.pausedByOwner === true;
  for (const [k, max] of [['rooms', 50], ['availableBeds', 50]] as const) {
    if (has(k)) {
      if (!isInt(input[k], 0, max)) throw bad(`${k} is a whole number up to ${max}.`);
      out[k] = input[k];
    }
  }
  if (has('availability')) {
    if (!AVAILABILITY.includes(input.availability)) throw bad(`Availability is one of: ${AVAILABILITY.join(', ')}.`);
    out.availability = input.availability;
  }
  if (has('availableFrom')) {
    // The first day a free bed can be taken, or null when the listing does not say.
    if (input.availableFrom === null) out.availableFrom = null;
    else if (!isCalendarDay(input.availableFrom)) throw bad('Free from is a day written yyyy-mm-dd.');
    else out.availableFrom = input.availableFrom;
  }
  if (has('description')) out.description = text(input.description, 0, 2000, 'Description');
  if (has('additionalCosts')) out.additionalCosts = text(input.additionalCosts, 0, 300, 'Additional costs');
  if (has('landlordPhone')) {
    const phone = text(input.landlordPhone, 0, 20, 'Phone');
    if (phone && !/^\+?[0-9 ]{7,20}$/.test(phone)) throw bad('Enter a valid phone number.');
    out.landlordPhone = phone;
  }
  if (has('rules')) out.rules = list(input.rules, 30, 120, 'Rules');
  if (has('amenities')) out.amenities = list(input.amenities, 40, 60, 'Amenities');
  if (has('nearbyServices')) {
    // The same shape the apps write: { name, type, distance } with texts, at most 3 (the listing form's limit is lower than ours).
    const v = input.nearbyServices;
    if (!Array.isArray(v) || v.length > 10) throw bad('Nearby services: at most 10.');
    out.nearbyServices = v.map((s: any) => {
      if (!s || typeof s !== 'object' || typeof s.name !== 'string' || typeof s.type !== 'string' || typeof s.distance !== 'string') throw bad('Nearby service needs a name, a type and a distance.');
      if (s.name.length > 80 || s.type.length > 40 || s.distance.length > 20) throw bad('Nearby service text is too long.');
      return { name: s.name.trim(), type: s.type, distance: s.distance.trim() };
    });
  }
  if (has('photos')) {
    out.photos = list(input.photos, 30, 500, 'Photos');
    // Only pictures served over https are accepted: a listing cannot point at a local file or a script.
    for (const p of out.photos) if (!/^https:\/\/[^\s]+$/.test(p)) throw bad('Photos must be https links.');
  }
  for (const k of ['lat', 'lng']) {
    if (has(k)) {
      const [min, max] = k === 'lat' ? [-90, 90] : [-180, 180];
      if (typeof input[k] !== 'number' || input[k] < min || input[k] > max) throw bad(`${k} is out of range.`);
      out[k] = input[k];
    }
  }
  if (partial && Object.keys(out).length === 0) throw bad('Nothing to change.');
  return out;
}

/** What a student (or anyone) may see of a listing. */
export const publicView = (l: Record<string, any>) => {
  const v = { ...l };
  for (const k of PRIVATE_KEYS) delete v[k];
  delete v.pausedReason;
  return v;
};

/** Whether students may see the listing at all. */
export const isLive = (l: Record<string, any>) => l.hidden !== true && l.paused !== true && l.pausedByOwner !== true;

export interface SearchFilters {
  q?: string;
  university?: string;
  minRent?: number;
  maxRent?: number;
  type?: string;
  gender?: string;
  furnished?: boolean;
  minRooms?: number;
  /** Listings at most this far from their campus, in km. */
  maxDistance?: number;
  /** Every one of these must be offered. */
  amenities?: string[];
  /** Only listings with a bed for someone moving in on this day (yyyy-mm-dd). */
  moveIn?: string;
  featured?: boolean;
  area?: string;
  /** Distances are measured from this point: they limit (`maxKm`) and, for the distance sort, order. */
  near?: { lat: number; lng: number };
  maxKm?: number;
  sort?: 'recommended' | 'priceAsc' | 'priceDesc' | 'newest' | 'distance' | 'rating';
  limit?: number;
  offset?: number;
}

/** At most one featured listing in every four results, the first at the top; the rest keep their order. */
export function spreadFeatured<T extends { featured?: boolean }>(list: T[], every = 4): T[] {
  const featured = list.filter((p) => p.featured);
  const others = list.filter((p) => !p.featured);
  if (featured.length === 0) return list;
  if (featured.length === 1) return [...featured, ...others];
  const out: T[] = [];
  let f = 0;
  let o = 0;
  while (f < featured.length || o < others.length) {
    const slot = out.length % every === 0;
    if (f < featured.length && (slot || o >= others.length)) out.push(featured[f++]);
    else out.push(others[o++]);
  }
  return out;
}

export function kmBetween(a: { lat: number; lng: number }, b: { lat: number; lng: number }) {
  const rad = (d: number) => (d * Math.PI) / 180;
  const h = Math.sin(rad(b.lat - a.lat) / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(rad(b.lng - a.lng) / 2) ** 2;
  return 2 * 6371 * Math.asin(Math.sqrt(h));
}

/** Filters and orders live listings. A featured one is never placed above an exact title match for the query. */
export function searchListings(all: Record<string, any>[], f: SearchFilters) {
  const q = (f.q ?? '').trim().toLowerCase();
  let list = all.filter((l) => isLive(l)).filter((l) => {
    if (f.university && l.university !== f.university) return false;
    if (f.area && l.area !== f.area) return false;
    // Around a point, a listing without a position cannot be measured, so it is left out.
    if (f.near && !(typeof l.lat === 'number' && typeof l.lng === 'number' && (f.maxKm === undefined || kmBetween(f.near, { lat: l.lat, lng: l.lng }) <= f.maxKm))) return false;
    if (f.type && l.type !== f.type) return false;
    if (f.gender && f.gender !== 'Any' && l.gender !== f.gender && l.gender !== 'Any') return false;
    if (f.furnished !== undefined && (l.furnished === true) !== f.furnished) return false;
    if (f.minRent !== undefined && l.monthlyRent < f.minRent) return false;
    if (f.maxRent !== undefined && l.monthlyRent > f.maxRent) return false;
    if (f.minRooms !== undefined && (Number(l.rooms) || 1) < f.minRooms) return false;
    if (f.maxDistance !== undefined && !(typeof l.distanceKm === 'number' && l.distanceKm <= f.maxDistance)) return false;
    if (f.amenities?.length && !f.amenities.every((a) => Array.isArray(l.amenities) && l.amenities.includes(a))) return false;
    if (f.moveIn && !isAvailableOn(l, f.moveIn)) return false;
    if (f.featured !== undefined && (l.featured === true) !== f.featured) return false;
    if (q && ![l.title, l.area, l.address, l.university].some((x) => String(x ?? '').toLowerCase().includes(q))) return false;
    return true;
  });
  const created = (l: Record<string, any>) => Number(l.createdAt) || 0;
  switch (f.sort) {
    case 'priceAsc': list.sort((a, b) => a.monthlyRent - b.monthlyRent || created(b) - created(a)); break;
    case 'priceDesc': list.sort((a, b) => b.monthlyRent - a.monthlyRent || created(b) - created(a)); break;
    case 'newest': list.sort((a, b) => created(b) - created(a)); break;
    case 'distance': {
      const km = (l: Record<string, any>) => (f.near ? kmBetween(f.near, { lat: l.lat, lng: l.lng }) : l.distanceKm ?? Infinity);
      list.sort((a, b) => km(a) - km(b) || created(b) - created(a));
      break;
    }
    case 'rating': list.sort((a, b) => (Number(b.rating) || 0) - (Number(a.rating) || 0) || (Number(b.reviewCount) || 0) - (Number(a.reviewCount) || 0) || created(b) - created(a)); break;
    default: {
      list.sort((a, b) => created(b) - created(a));
      if (q) {
        const exact = list.filter((l) => String(l.title ?? '').toLowerCase() === q);
        const rest = list.filter((l) => String(l.title ?? '').toLowerCase() !== q);
        list = [...exact, ...spreadFeatured(rest)];
      } else {
        list = spreadFeatured(list);
      }
    }
  }
  const offset = Math.max(0, Math.floor(f.offset ?? 0));
  const limit = Math.min(100, Math.max(1, Math.floor(f.limit ?? 20)));
  return { total: list.length, items: list.slice(offset, offset + limit) };
}
