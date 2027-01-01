import {
  DeleteObjectCommand,
  HeadObjectCommand,
  PutObjectCommand,
  S3Client,
  GetObjectCommand,
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { HttpsError } from '../common/errors';
import { PrivateObjectStorage } from './object-storage';

const SIGNED_URL_TTL_SECONDS = 60;

export class R2ObjectStorage implements PrivateObjectStorage {
  private client?: S3Client;
  private bucket?: string;

  constructor(private readonly env: NodeJS.ProcessEnv = process.env) {}

  private configured() {
    if (this.client && this.bucket) return { client: this.client, bucket: this.bucket };
    const { R2_ENDPOINT, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET } = this.env;
    if (!R2_ENDPOINT || !R2_ACCESS_KEY_ID || !R2_SECRET_ACCESS_KEY || !R2_BUCKET) {
      throw new HttpsError('unavailable', 'Private file storage is not configured.');
    }
    let endpoint: URL;
    try {
      endpoint = new URL(R2_ENDPOINT);
    } catch {
      throw new HttpsError('unavailable', 'R2_ENDPOINT must be a valid HTTPS URL.');
    }
    if (endpoint.protocol !== 'https:' || endpoint.username || endpoint.password || endpoint.search || endpoint.hash) {
      throw new HttpsError('unavailable', 'R2_ENDPOINT must be a valid HTTPS URL.');
    }
    this.bucket = R2_BUCKET;
    this.client = new S3Client({
      endpoint: endpoint.toString().replace(/\/$/, ''),
      region: 'auto',
      forcePathStyle: true,
      credentials: { accessKeyId: R2_ACCESS_KEY_ID, secretAccessKey: R2_SECRET_ACCESS_KEY },
    });
    return { client: this.client, bucket: this.bucket };
  }

  async put(path: string, bytes: Buffer, contentType: string, metadata: Record<string, string>) {
    const { client, bucket } = this.configured();
    await client.send(new PutObjectCommand({
      Bucket: bucket,
      Key: path,
      Body: bytes,
      ContentLength: bytes.length,
      ContentType: contentType,
      CacheControl: 'private, no-store',
      Metadata: metadata,
    }));
  }

  async signGet(path: string, expiresInSeconds = SIGNED_URL_TTL_SECONDS) {
    const { client, bucket } = this.configured();
    return getSignedUrl(client, new GetObjectCommand({ Bucket: bucket, Key: path }), {
      expiresIn: Math.min(SIGNED_URL_TTL_SECONDS, Math.max(1, expiresInSeconds)),
    });
  }

  async exists(path: string) {
    const { client, bucket } = this.configured();
    try {
      await client.send(new HeadObjectCommand({ Bucket: bucket, Key: path }));
      return true;
    } catch (error) {
      const e = error as { name?: string; $metadata?: { httpStatusCode?: number } };
      if (e.name === 'NotFound' || e.name === 'NoSuchKey' || e.$metadata?.httpStatusCode === 404) return false;
      throw error;
    }
  }

  async delete(path: string) {
    const { client, bucket } = this.configured();
    await client.send(new DeleteObjectCommand({ Bucket: bucket, Key: path }));
  }
}

/** An in-memory private store used by API tests; production always injects R2ObjectStorage. */
export class MemoryObjectStorage implements PrivateObjectStorage {
  readonly objects = new Map<string, { bytes: Buffer; contentType: string; metadata: Record<string, string> }>();

  async put(path: string, bytes: Buffer, contentType: string, metadata: Record<string, string>) {
    this.objects.set(path, { bytes: Buffer.from(bytes), contentType, metadata: { ...metadata } });
  }
  async signGet(path: string, expiresInSeconds = SIGNED_URL_TTL_SECONDS) {
    if (!this.objects.has(path)) throw new HttpsError('not-found', 'The private file is missing.');
    return `https://r2.test/${encodeURIComponent(path)}?expires=${Math.min(SIGNED_URL_TTL_SECONDS, expiresInSeconds)}`;
  }
  async exists(path: string) { return this.objects.has(path); }
  async delete(path: string) { this.objects.delete(path); }
}
