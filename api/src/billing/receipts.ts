/** Removes a receipt picture from Firebase Storage (they stay there; only the records moved). */
export function storageReceiptRemover(bucket: string): (path: string) => Promise<void> {
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  const { initializeApp, getApps } = require('firebase-admin/app');
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  const { getStorage } = require('firebase-admin/storage');
  const app = getApps()[0] ?? initializeApp({ projectId: process.env.FIREBASE_PROJECT_ID });
  const files = getStorage(app).bucket(bucket);
  return async (path) => {
    // Only ever a receipt, whatever the record says.
    if (!/^receipts\/[^/]+\/[^/]+$/.test(path) || path.includes('..')) return;
    await files.file(path).delete({ ignoreNotFound: true });
  };
}
