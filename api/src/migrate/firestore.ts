import { Doc } from '../billing/store';
import { IdentityStore, UserRecord } from '../identity/store';
import { ListingStore } from '../listings/store';
import { AVAILABILITY, GENDERS, OWNER_KEYS, TYPES } from '../listings/rules';

// The copy of Firestore data into this API's database (Stage 2 of docs/plans/DEPLOY.md). It only READS Firestore.
// Conversions are pure and lenient: old documents may lack fields or hold them in older shapes, so nothing is
// validated as strictly as a new listing is; what cannot be used is skipped and listed in the report.

export interface Source {
  users(): AsyncIterable<[string, Record<string, any>]>;
  listings(): AsyncIterable<[string, Record<string, any>]>;
  admins(): AsyncIterable<string>;
}

const SERVER_KEYS = ['hidden', 'paused', 'pausedReason', 'featured', 'featuredUntil', 'landlordVerified', 'landlordName',
  'landlordAvatarUrl', 'rating', 'reviewCount', 'views', 'favoritesCount', 'createdAt', 'keywords', 'videoUrl', 'nearbyServices', 'deposit', 'additionalCosts'];
const KNOWN = new Set<string>([...OWNER_KEYS, ...SERVER_KEYS, 'landlordId']);

const str = (v: unknown, max = 5000) => (typeof v === 'string' ? v.slice(0, max) : undefined);
const int = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) ? Math.trunc(v) : undefined);

/** `null` with a reason when the document cannot be used. */
export function convertUser(id: string, d: Record<string, any>): { user: UserRecord } | { skip: string } {
  if (!id || id.length > 128) return { skip: 'bad id' };
  if (d.role !== 'student' && d.role !== 'landlord') return { skip: `role "${String(d.role)}"` };
  return {
    user: {
      id, role: d.role, name: (str(d.name, 100) ?? '').trim(), email: (str(d.email, 320) ?? '').trim().toLowerCase(),
      phone: str(d.phone, 40) ?? '', suspended: d.suspended === true, createdAt: int(d.createdAt),
    },
  };
}

export function convertListing(id: string, d: Record<string, any>): { listing: Doc; dropped: string[] } | { skip: string } {
  if (!id || id.length > 128) return { skip: 'bad id' };
  if (typeof d.landlordId !== 'string' || !d.landlordId) return { skip: 'no landlordId' };
  if (typeof d.title !== 'string' || !d.title.trim()) return { skip: 'no title' };
  const out: Doc = { landlordId: d.landlordId };
  const dropped: string[] = [];
  for (const [k, v] of Object.entries(d)) {
    if (k === 'landlordId') continue;
    if (!KNOWN.has(k)) { dropped.push(k); continue; }
    if (v === undefined || v === null) continue;
    out[k] = v;
  }
  if (typeof out.availability === 'string') {
    if (!AVAILABILITY.includes(out.availability)) delete out.availability;
  }
  out.createdAt = int(out.createdAt) ?? 0;
  for (const k of ['monthlyRent', 'rooms', 'availableBeds', 'reviewCount', 'views', 'favoritesCount']) {
    if (k in out) { const n = int(out[k]); if (n === undefined) delete out[k]; else out[k] = n; }
  }
  if (typeof out.type === 'string' && !TYPES.includes(out.type)) delete out.type;
  if (typeof out.gender === 'string' && !GENDERS.includes(out.gender)) delete out.gender;
  for (const k of ['hidden', 'paused', 'featured']) out[k] = out[k] === true;
  if (Array.isArray(out.photos)) out.photos = out.photos.filter((p: unknown) => typeof p === 'string');
  if (Array.isArray(out.amenities)) out.amenities = out.amenities.filter((p: unknown) => typeof p === 'string');
  return { listing: out, dropped };
}

export interface Report {
  dryRun: boolean;
  users: { read: number; created: number; updated: number; skipped: { id: string; reason: string }[] };
  admins: { read: number; copied: number; unknownUsers: string[] };
  listings: { read: number; written: number; skipped: { id: string; reason: string }[]; droppedFields: Record<string, number>; withoutOwner: number };
  after?: { users: { student: number; landlord: number; admin: number; suspended: number }; listings: { total: number } };
}

/** Copies users, administrators and listings. Safe to run again: everything is an upsert by Firestore's id. */
export async function copyFirestore(source: Source, to: { identity: IdentityStore; listings: ListingStore }, opts: { dryRun?: boolean } = {}): Promise<Report> {
  const dryRun = opts.dryRun === true;
  const r: Report = {
    dryRun,
    users: { read: 0, created: 0, updated: 0, skipped: [] },
    admins: { read: 0, copied: 0, unknownUsers: [] },
    listings: { read: 0, written: 0, skipped: [], droppedFields: {}, withoutOwner: 0 },
  };
  const owners = new Set<string>();

  for await (const [id, data] of source.users()) {
    r.users.read++;
    const c = convertUser(id, data);
    if ('skip' in c) { r.users.skipped.push({ id, reason: c.skip }); continue; }
    owners.add(id);
    if (dryRun) continue;
    const res = await to.identity.putUser(c.user);
    if (res === 'email-taken') r.users.skipped.push({ id, reason: 'email already used by another account' });
    else r.users[res]++;
  }
  for await (const id of source.admins()) {
    r.admins.read++;
    if (!owners.has(id) && !(await to.identity.user(id))) { r.admins.unknownUsers.push(id); continue; }
    if (!dryRun) await to.identity.addAdmin(id);
    r.admins.copied++;
  }
  for await (const [id, data] of source.listings()) {
    r.listings.read++;
    const c = convertListing(id, data);
    if ('skip' in c) { r.listings.skipped.push({ id, reason: c.skip }); continue; }
    for (const k of c.dropped) r.listings.droppedFields[k] = (r.listings.droppedFields[k] ?? 0) + 1;
    if (!owners.has(c.listing.landlordId) && !(await to.identity.user(c.listing.landlordId))) r.listings.withoutOwner++;
    if (!dryRun) await to.listings.put(id, c.listing);
    r.listings.written++;
  }
  if (!dryRun) r.after = { users: await to.identity.userCounts(), listings: { total: (await to.listings.counts()).total } };
  return r;
}
