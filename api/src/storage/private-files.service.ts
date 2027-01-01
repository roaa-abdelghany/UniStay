import { randomUUID } from 'node:crypto';
import { Inject, Injectable } from '@nestjs/common';
import { BillingService } from '../billing/billing.service';
import { CLOCK } from '../billing/store';
import { HttpsError } from '../common/errors';
import { PrivateFileStore, PRIVATE_FILE_STORE } from './store';
import { OBJECT_STORAGE, PrivateObjectStorage } from './object-storage';
import { VerificationService } from '../verification/verification.service';

export interface UploadedImage {
  buffer: Buffer;
  size: number;
  originalname: string;
}

const VERIFY_LIMIT = 8 * 1024 * 1024;
const RECEIPT_LIMIT = 5 * 1024 * 1024;
const SIGNED_URL_TTL_SECONDS = 60;
const EXTENSIONS: Record<string, string> = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
  'image/gif': 'gif',
};

function imageType(bytes: Buffer): string | null {
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'image/jpeg';
  if (bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))) return 'image/png';
  if (bytes.length >= 6 && ['GIF87a', 'GIF89a'].includes(bytes.toString('ascii', 0, 6))) return 'image/gif';
  if (bytes.length >= 12 && bytes.toString('ascii', 0, 4) === 'RIFF' && bytes.toString('ascii', 8, 12) === 'WEBP') return 'image/webp';
  return null;
}

function validatedImage(file: UploadedImage | undefined, purpose: 'verification' | 'receipt') {
  if (!file || !Buffer.isBuffer(file.buffer) || file.buffer.length === 0 || file.size !== file.buffer.length) {
    throw new HttpsError('invalid-argument', 'Choose an image to upload.');
  }
  const limit = purpose === 'verification' ? VERIFY_LIMIT : RECEIPT_LIMIT;
  if (file.buffer.length >= limit) {
    throw new HttpsError('resource-exhausted', purpose === 'verification'
      ? 'Verification images must be smaller than 8 MB.'
      : 'Receipt images must be smaller than 5 MB.');
  }
  const contentType = imageType(file.buffer);
  const extension = file.originalname.split('.').pop()?.toLowerCase() ?? '';
  const allowed = purpose === 'verification'
    ? ['image/jpeg', 'image/png', 'image/webp', 'image/gif']
    : ['image/jpeg', 'image/png', 'image/webp'];
  if (!contentType || !allowed.includes(contentType) || EXTENSIONS[contentType] !== extension) {
    throw new HttpsError('invalid-argument', purpose === 'verification'
      ? 'Choose a JPG, PNG, WebP or GIF image.'
      : 'Choose a JPG, PNG or WebP receipt image.');
  }
  return { file, contentType, extension };
}

const safeSegment = (value: string, max: number) => value
  .replace(/[^A-Za-z0-9._-]/g, '_')
  .replace(/^\.+/, '')
  .slice(0, max) || 'image';

@Injectable()
export class PrivateFilesService {
  constructor(
    @Inject(OBJECT_STORAGE) private readonly storage: PrivateObjectStorage,
    @Inject(PRIVATE_FILE_STORE) private readonly files: PrivateFileStore,
    private readonly verification: VerificationService,
    private readonly billing: BillingService,
    @Inject(CLOCK) private readonly now: () => number,
  ) {}

  private async put(ownerId: string, purpose: 'verification' | 'receipt', file: UploadedImage, contentType: string, path: string) {
    if (!/^[A-Za-z0-9_-]{1,128}$/.test(ownerId)) throw new HttpsError('invalid-argument', 'Invalid account.');
    const metadata = {
      owner: ownerId,
      purpose,
      sha256: VerificationService.sha256(file.buffer),
    };
    await this.storage.put(path, file.buffer, contentType, metadata);
    try {
      await this.files.save({
        path, ownerId, purpose, contentType, sizeBytes: file.buffer.length,
        sha256: metadata.sha256, uploadedAt: this.now(), submitted: false,
      });
    } catch (error) {
      try {
        await this.storage.delete(path);
      } catch (cleanupError) {
        console.error('private file metadata rollback failed', path, cleanupError);
      }

      throw error;
    }
    return path;
  }

  async uploadVerification(uid: string | undefined, emailVerified: boolean, file: UploadedImage | undefined) {
    await this.verification.assertCanUpload(uid, emailVerified);
    const image = validatedImage(file, 'verification');
    const name = safeSegment(image.file.originalname.replace(/\.[^.]+$/, ''), 140);
    const path = `verification_docs/${uid}/${name}-${randomUUID()}.${image.extension}`;
    return { path: await this.put(uid!, 'verification', image.file, image.contentType, path) };
  }

  async uploadReceipt(uid: string | undefined, emailVerified: boolean, orderId: string, file: UploadedImage | undefined) {
    if (!emailVerified) throw new HttpsError('permission-denied', 'Verify your email address first.');
    const owner = await this.billing.receiptUploadOwner(uid, orderId, emailVerified);
    const image = validatedImage(file, 'receipt');
    const path = `receipts/${owner.ownerId}/${randomUUID()}.${image.extension}`;
    await this.put(owner.ownerId, 'receipt', image.file, image.contentType, path);
    try {
      return await this.billing.attachReceipt(uid, { orderId, receiptPath: path });
    } catch (error) {
      await this.remove(path);
      throw error;
    }
  }

  async verificationUrl(uid: string | undefined, path: string) {
    const file = await this.verification.adminDocument(uid, path);
    if (!(await this.storage.exists(file.path))) throw new HttpsError('not-found', 'The verification document is missing.');
    return { url: await this.storage.signGet(file.path, SIGNED_URL_TTL_SECONDS), expiresIn: SIGNED_URL_TTL_SECONDS };
  }

  async receiptUrl(uid: string | undefined, path: string) {
    const order = await this.billing.receiptForAdmin(uid, path);
    const file = await this.files.get(path);
    if (!file || file.ownerId !== order.landlordId || file.purpose !== 'receipt') {
      throw new HttpsError('not-found', 'The receipt image is missing.');
    }
    if (!(await this.storage.exists(path))) throw new HttpsError('not-found', 'The receipt image is missing.');
    return { url: await this.storage.signGet(path, SIGNED_URL_TTL_SECONDS), expiresIn: SIGNED_URL_TTL_SECONDS };
  }

  async remove(path: string) {
    await this.storage.delete(path);
    await this.files.remove(path);
  }

  async removeOwnerFiles(ownerId: string) {
    for (const file of await this.files.filesOf(ownerId)) await this.remove(file.path);
  }

  async verificationUpkeep() {
    return this.verification.runUpkeep(this.storage);
  }
}

@Injectable()
export class VerificationUploadGuard {
  constructor(private readonly verification: VerificationService) {}

  async canActivate(context: import('@nestjs/common').ExecutionContext) {
    const request = context.switchToHttp().getRequest();
    await this.verification.assertCanUpload(request.uid, request.emailVerified === true);
    return true;
  }
}

@Injectable()
export class ReceiptUploadGuard {
  constructor(private readonly billing: BillingService) {}

  async canActivate(context: import('@nestjs/common').ExecutionContext) {
    const request = context.switchToHttp().getRequest();
    await this.billing.receiptUploadOwner(
      request.uid,
      request.params.id,
      request.emailVerified === true,
    );
    return true;
  }
}
