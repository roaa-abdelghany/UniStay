import { Inject, Injectable } from '@nestjs/common';
import { CLOCK } from '../billing/store';
import { HttpsError } from '../common/errors';
import { IDENTITY, IdentityStore } from '../identity/store';
import { LISTING_STORE, ListingStore } from '../listings/store';
import { ERASER, Eraser } from './eraser';
import { PrivateFilesService } from '../storage/private-files.service';

const bad = (m: string) => new HttpsError('invalid-argument', m);
const unauth = () => new HttpsError('unauthenticated', 'Sign in first.');

@Injectable()
export class AccountService {
  constructor(
    @Inject(IDENTITY) private readonly identity: IdentityStore,
    @Inject(LISTING_STORE) private readonly listings: ListingStore,
    @Inject(ERASER) private readonly eraser: Eraser,
    @Inject(CLOCK) private readonly now: () => number,
    private readonly files: PrivateFilesService,
  ) {}

  /**
   * The app tells the API who is signed in: creates the record of someone who signed up with Firebase, or updates the
   * name and phone (and what their listings show). The role is set once; the email comes from the sign-in token.
   */
  async put(uid: string | undefined, email: string, data: any) {
    if (!uid) throw unauth();
    const name = typeof data?.name === 'string' ? data.name.trim() : '';
    if (name.length < 1 || name.length > 100) throw bad('Name is 1 to 100 characters.');
    const phone = typeof data.phone === 'string' ? data.phone.trim() : '';
    if (phone.length > 40) throw bad('Phone is at most 40 characters.');
    const had = await this.identity.user(uid);
    const role = had?.role ?? data.role;
    if (role !== 'student' && role !== 'landlord') throw bad('Say student or landlord.');
    if (!had && !email) throw unauth();
    const saved = await this.identity.putUser({
      ...(had ?? { suspended: false, createdAt: this.now() }), id: uid, role, name, phone, email: had?.email || email,
    });
    if (saved === 'email-taken') throw new HttpsError('already-exists', 'This email belongs to another account.');
    if (role === 'landlord') {
      const avatar = typeof data.avatarUrl === 'string' && data.avatarUrl.length <= 2000 ? data.avatarUrl : undefined;
      for (const l of await this.listings.byLandlord(uid)) {
        await this.listings.update(l.id, { landlordName: name, ...(avatar ? { landlordAvatarUrl: avatar } : {}) });
      }
    }
    return { id: uid, role, name };
  }

  /** A Firebase sign-in must be recent, as Firebase itself asks before deleting an account. */
  async erase(uid: string | undefined, signedInAt?: number) {
    if (!uid) throw unauth();
    if (signedInAt !== undefined && this.now() - signedInAt > 10 * 60_000) {
      throw new HttpsError('failed-precondition', 'Sign in again, then delete the account.');
    }
    await this.files.removeOwnerFiles(uid);
    await this.eraser.erase(uid);
    return { status: 'deleted' };
  }
}
