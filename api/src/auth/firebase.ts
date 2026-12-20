import * as crypto from 'node:crypto';

export const FIREBASE_VERIFIER = Symbol('FIREBASE_VERIFIER');

const CERTS_URL = 'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com';
const SKEW_MS = 5 * 60 * 1000;

/** Public keys by key id (PEM, a certificate or a public key). */
export type KeyFetcher = () => Promise<{ keys: Record<string, string>; maxAgeMs: number }>;

/** Google's current signing certificates; they rotate, and the response says how long it may be kept. */
export const googleKeys: KeyFetcher = async () => {
  const res = await fetch(CERTS_URL);
  if (!res.ok) throw new Error(`certificates: ${res.status}`);
  const maxAge = /max-age=(\d+)/.exec(res.headers.get('cache-control') ?? '')?.[1];
  return { keys: (await res.json()) as Record<string, string>, maxAgeMs: (maxAge ? Number(maxAge) : 3600) * 1000 };
};

/**
 * Checks the sign-in token the Firebase apps already hold (RS256, signed by Google), so people keep their Firebase
 * accounts while the data moves to this API. The rules are Firebase's own: signature by a current Google key, issuer and
 * audience are this project, not expired, not from the future, and a subject.
 */
export class FirebaseVerifier {
  private cache: { keys: Record<string, string>; fetchedAt: number; until: number } | null = null;

  constructor(
    private readonly projectId: string,
    private readonly now: () => number = Date.now,
    private readonly fetchKeys: KeyFetcher = googleKeys,
  ) {
    if (!projectId) throw new Error('FIREBASE_PROJECT_ID is required');
  }

  private async keyFor(kid: string): Promise<string | undefined> {
    const t = this.now();
    const c = this.cache;
    if (c && c.until > t && c.keys[kid]) return c.keys[kid];
    // Expired, or a key id we do not know (Google rotates keys): fetch again, but at most once a minute.
    if (!c || c.until <= t || t - c.fetchedAt > 60_000) {
      const got = await this.fetchKeys();
      this.cache = { keys: got.keys, fetchedAt: t, until: t + got.maxAgeMs };
    }
    return this.cache!.keys[kid];
  }

  /** The user id (Firebase `sub`) of a valid token, or null. Never throws. */
  async verify(token: string): Promise<{ uid: string; claims: Record<string, any> } | null> {
    try {
      const [h, p, s] = token.split('.');
      if (!h || !p || !s) return null;
      const header = JSON.parse(Buffer.from(h, 'base64url').toString('utf8'));
      if (header.alg !== 'RS256' || typeof header.kid !== 'string') return null;
      const pem = await this.keyFor(header.kid);
      if (!pem) return null;
      const ok = crypto.verify('RSA-SHA256', Buffer.from(`${h}.${p}`), crypto.createPublicKey(pem), Buffer.from(s, 'base64url'));
      if (!ok) return null;
      const c = JSON.parse(Buffer.from(p, 'base64url').toString('utf8'));
      const t = this.now();
      if (c.aud !== this.projectId || c.iss !== `https://securetoken.google.com/${this.projectId}`) return null;
      if (typeof c.sub !== 'string' || !c.sub || c.sub.length > 128) return null;
      if (typeof c.exp !== 'number' || c.exp * 1000 <= t) return null;
      if (typeof c.iat !== 'number' || c.iat * 1000 > t + SKEW_MS) return null;
      if (typeof c.auth_time === 'number' && c.auth_time * 1000 > t + SKEW_MS) return null;
      return { uid: c.sub, claims: c };
    } catch {
      return null;
    }
  }
}
