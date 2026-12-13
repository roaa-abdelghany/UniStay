import { Prisma } from '@prisma/client';

export type Doc = Record<string, unknown>;

export const asDoc = (v: Prisma.JsonValue | null | undefined): Doc =>
  v && typeof v === 'object' && !Array.isArray(v) ? (v as Doc) : {};

export const ms = (d: Date | null | undefined) => (d ? d.getTime() : 0);

/** Drops the keys a client may not write from a map it sent. */
export function without(m: Doc, keys: string[]): Doc {
  const out: Doc = { ...m };
  for (const k of keys) delete out[k];
  return out;
}

export const todayIso = () => new Date().toISOString().slice(0, 10);
