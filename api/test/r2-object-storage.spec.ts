import { R2ObjectStorage } from '../src/storage/r2-object-storage';

describe('R2 private object storage', () => {
  it('uses region auto and caps every presigned read at one minute', async () => {
    const secret = 'test-secret-never-returned';
    const storage = new R2ObjectStorage({
      R2_ENDPOINT: 'https://account.r2.cloudflarestorage.com',
      R2_ACCESS_KEY_ID: 'test-access-id',
      R2_SECRET_ACCESS_KEY: secret,
      R2_BUCKET: 'private-documents',
    } as NodeJS.ProcessEnv);

    const signed = new URL(await storage.signGet('verification_docs/user-1/doc.png', 900));

    expect(signed.searchParams.get('X-Amz-Expires')).toBe('60');
    expect(signed.pathname).toContain('/private-documents/verification_docs/user-1/doc.png');
    expect(signed.toString()).not.toContain(secret);
  });

  it('fails explicitly when private storage credentials are missing', async () => {
    const storage = new R2ObjectStorage({});

    await expect(storage.signGet('receipts/user-1/receipt.png'))
      .rejects.toMatchObject({ code: 'unavailable' });
  });
});
