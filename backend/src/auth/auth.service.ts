import { Injectable } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { User } from '@prisma/client';
import * as argon2 from 'argon2';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { ApiError, badRequest, conflict } from '../common/errors';
import { asDoc } from '../common/json';
import { PrismaService } from '../prisma/prisma.module';

const REFRESH_DAYS = 30;
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const sha256 = (s: string) => createHash('sha256').update(s).digest('hex');

export interface Session {
  accessToken: string;
  refreshToken: string;
  user: { id: string; email: string; role: string; emailVerified: boolean; admin: boolean; profile: object };
}

@Injectable()
export class AuthService {
  constructor(private readonly db: PrismaService, private readonly jwt: JwtService) {}

  async signUp(input: {
    name: string; email: string; password: string; role: 'student' | 'landlord';
    university: string; language: string; budget?: number;
  }): Promise<Session> {
    const email = input.email.trim().toLowerCase();
    if (!EMAIL_RE.test(email)) throw badRequest('invalidEmail');
    if (input.password.length < 8) throw badRequest('weakPassword');
    if (!input.name.trim()) throw badRequest('badRequest', 'Name required');
    if (await this.db.user.findUnique({ where: { email } })) throw conflict('emailInUse');
    const profile = {
      name: input.name.trim(),
      email,
      phone: '',
      role: input.role,
      university: input.university,
      budget: input.budget ?? -1,
      preferredGender: 'Any',
      preferredType: 'Any',
      avatarUrl: null,
      favorites: [],
      recentSearches: [],
      recentlyViewed: [],
      pushEnabled: true,
      language: input.language === 'ar' ? 'ar' : 'en',
    };
    const user = await this.db.user.create({
      data: { email, role: input.role, passwordHash: await argon2.hash(input.password), profile },
    });
    return this.issue(user);
  }

  async signIn(emailIn: string, password: string, role?: 'student' | 'landlord'): Promise<Session> {
    const email = emailIn.trim().toLowerCase();
    const user = await this.db.user.findUnique({ where: { email } });
    // Same answer for an unknown email and a wrong password.
    if (!user?.passwordHash || !(await argon2.verify(user.passwordHash, password))) {
      throw new ApiError(401, 'invalidCredential');
    }
    if (user.disabled) throw new ApiError(403, 'userDisabled');
    if (role && user.role !== role) {
      throw new ApiError(403, role === 'student' ? 'studentAccountOnly' : 'landlordAccountOnly');
    }
    return this.issue(user);
  }

  /** Rotates the refresh token. Reusing an old one revokes its whole family (stolen token). */
  async refresh(refreshToken: string): Promise<Session> {
    const row = await this.db.refreshToken.findUnique({ where: { tokenHash: sha256(refreshToken) } });
    if (!row || row.expiresAt < new Date()) throw new ApiError(401, 'notSignedIn');
    if (row.revokedAt) {
      await this.db.refreshToken.updateMany({ where: { family: row.family }, data: { revokedAt: new Date() } });
      throw new ApiError(401, 'notSignedIn');
    }
    await this.db.refreshToken.update({ where: { id: row.id }, data: { revokedAt: new Date() } });
    const user = await this.db.user.findUniqueOrThrow({ where: { id: row.userId } });
    if (user.disabled) throw new ApiError(403, 'userDisabled');
    return this.issue(user, row.family);
  }

  async signOut(refreshToken: string) {
    const row = await this.db.refreshToken.findUnique({ where: { tokenHash: sha256(refreshToken) } });
    if (row) await this.db.refreshToken.updateMany({ where: { family: row.family }, data: { revokedAt: new Date() } });
  }

  async changePassword(uid: string, newPassword: string) {
    if (newPassword.length < 8) throw badRequest('weakPassword');
    await this.db.user.update({ where: { id: uid }, data: { passwordHash: await argon2.hash(newPassword) } });
    // Every other device signs in again.
    await this.db.refreshToken.updateMany({ where: { userId: uid, revokedAt: null }, data: { revokedAt: new Date() } });
  }

  async deleteAccount(uid: string) {
    await this.db.$transaction([
      this.db.booking.deleteMany({ where: { OR: [{ studentId: uid }, { landlordId: uid }] } }),
      this.db.favorite.deleteMany({ where: { userId: uid } }),
      this.db.block.deleteMany({ where: { OR: [{ userId: uid }, { otherId: uid }] } }),
      this.db.user.delete({ where: { id: uid } }),
    ]);
  }

  private async issue(user: User, family: string = randomUUID()): Promise<Session> {
    const admin = !!(await this.db.admin.findUnique({ where: { userId: user.id } }));
    const accessToken = await this.jwt.signAsync({ sub: user.id, role: user.role, admin, ev: user.emailVerified });
    const refreshToken = randomBytes(32).toString('base64url');
    await this.db.refreshToken.create({
      data: {
        userId: user.id,
        tokenHash: sha256(refreshToken),
        family,
        expiresAt: new Date(Date.now() + REFRESH_DAYS * 86_400_000),
      },
    });
    return {
      accessToken,
      refreshToken,
      user: {
        id: user.id, email: user.email, role: user.role, emailVerified: user.emailVerified, admin,
        profile: asDoc(user.profile),
      },
    };
  }
}
