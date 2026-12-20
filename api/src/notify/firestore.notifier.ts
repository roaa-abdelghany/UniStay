import { Notifier } from '../billing/store';

/** Where notices are written: one document per event, created once. */
export interface NoticeSink {
  /** Creates `apiNotices/{id}`; false when it already exists (the event was handled before). */
  create(id: string, doc: Record<string, unknown>): Promise<boolean>;
}

/** A Firestore document id for an event: no slashes, not too long. */
export const noticeId = (eventId: string) => eventId.replace(/[^A-Za-z0-9_.:-]/g, '_').slice(0, 200);

/**
 * Tells people things by writing `apiNotices/{eventId}` in Firestore. A Cloud Function (`relayApiNotice` in functions/)
 * turns each into the inbox entry and push the apps already know, so the wording, language and push settings are the
 * ones every other notice has. Best effort: what the person asked for is already saved, so a failure here is logged and
 * never turns their request into an error.
 */
export class FirestoreNotifier implements Notifier {
  constructor(private readonly sink: NoticeSink, private readonly now: () => number = Date.now, private readonly log: (m: string, e?: unknown) => void = console.error) {}

  async tell(n: { uid: string; eventId: string; code: string; args: Record<string, string> }) {
    try {
      await this.sink.create(noticeId(n.eventId), { uid: n.uid, code: n.code, args: n.args, createdAt: this.now() });
    } catch (e) {
      this.log(`notice ${n.code} for ${n.uid} was not written`, e);
    }
  }
}

/** The real sink, on Firestore through firebase-admin (loaded only when this is switched on). */
export function firestoreSink(projectId: string): NoticeSink {
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  const { initializeApp, getApps } = require('firebase-admin/app');
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  const { getFirestore } = require('firebase-admin/firestore');
  const db = getFirestore(getApps()[0] ?? initializeApp({ projectId }));
  return {
    async create(id, doc) {
      try {
        await db.doc(`apiNotices/${id}`).create(doc);
        return true;
      } catch (e: any) {
        if (e?.code === 6 || /already exists/i.test(String(e?.message))) return false;
        throw e;
      }
    },
  };
}
