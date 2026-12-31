import { Inject, Injectable } from '@nestjs/common';
import { HttpsError } from '../common/errors';
import { IDENTITY, IdentityStore } from './store';

@Injectable()
export class AuthService {
  constructor(@Inject(IDENTITY) private readonly store: IdentityStore) {}

  async me(uid: string | undefined) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    const user = await this.store.user(uid);
    if (!user) throw new HttpsError('unauthenticated', 'Sign in first.');
    return { id: user.id, role: user.role, name: user.name, email: user.email, admin: await this.store.isAdmin(uid) };
  }
}
