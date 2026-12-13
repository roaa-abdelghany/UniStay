import { Prisma, Property } from '@prisma/client';
import { asDoc, Doc, ms } from '../common/json';

/** Columns the API owns; a client map can never set them. */
export const SERVER_FIELDS = [
  'id', 'landlordId', 'featured', 'hidden', 'rating', 'reviewCount', 'views', 'favoritesCount',
  'requestsCount', 'inspection', 'createdAt', 'landlordPhone', 'landlordVerified', 'keywords',
];

/** The listing in the shape Property.fromMap reads. The phone is never in it. */
export function toMap(p: Property): Doc {
  return {
    ...asDoc(p.data),
    id: p.id,
    landlordId: p.landlordId,
    university: p.university,
    area: p.area,
    type: p.type,
    gender: p.gender,
    monthlyRent: p.monthlyRent,
    availableBeds: p.availableBeds,
    availability: p.availability,
    availableFrom: p.availableFrom,
    lat: p.lat,
    lng: p.lng,
    keywords: p.keywords,
    featured: p.featured,
    paused: p.paused,
    hidden: p.hidden,
    rating: p.rating,
    reviewCount: p.reviewCount,
    views: p.views,
    favoritesCount: p.favoritesCount,
    requestsCount: p.requestsCount,
    inspection: p.inspection,
    landlordPhone: '',
    createdAt: ms(p.createdAt),
  };
}

/** Search words from the listing's own text, as the Firestore version stored them. */
export function keywordsOf(m: Doc): string[] {
  const text = [m.title, m.area, m.address, m.university, m.type, ...(Array.isArray(m.amenities) ? m.amenities : [])]
    .filter((v) => typeof v === 'string')
    .join(' ')
    .toLowerCase();
  return [...new Set(text.split(/[^\p{L}\p{N}]+/u).filter((w) => w.length >= 2))].slice(0, 100);
}

/** Splits a client map into columns and the JSON rest. */
export function fromClient(m: Doc): Omit<Prisma.PropertyUncheckedCreateInput, 'landlordId'> {
  const clean: Doc = { ...m };
  for (const k of SERVER_FIELDS) delete clean[k];
  const num = (v: unknown, d = 0) => (typeof v === 'number' && Number.isFinite(v) ? v : d);
  const str = (v: unknown, d = '') => (typeof v === 'string' ? v : d);
  const cols = {
    university: str(clean.university),
    area: str(clean.area),
    type: str(clean.type, 'Private Room'),
    gender: str(clean.gender, 'Any'),
    monthlyRent: Math.max(0, Math.round(num(clean.monthlyRent))),
    availableBeds: Math.max(0, Math.round(num(clean.availableBeds))),
    availability: str(clean.availability, 'Available'),
    availableFrom: typeof clean.availableFrom === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(clean.availableFrom) ? clean.availableFrom : null,
    lat: typeof clean.lat === 'number' ? clean.lat : null,
    lng: typeof clean.lng === 'number' ? clean.lng : null,
    paused: clean.paused === true,
  };
  for (const k of Object.keys(cols)) delete clean[k];
  return { ...cols, keywords: keywordsOf(m), data: clean as Prisma.InputJsonObject };
}
