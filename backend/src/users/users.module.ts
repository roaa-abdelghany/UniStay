import { Body, Controller, Get, HttpCode, Module, Param, Patch, Put } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { z } from 'zod';
import { Caller, Me } from '../common/auth.guard';
import { forbidden, notFound } from '../common/errors';
import { asDoc } from '../common/json';
import { PrismaService } from '../prisma/prisma.module';

/// Fields of UserProfile.toMap() the account may write. Role and email are fixed by the server.
const Profile = z.object({
  name: z.string().min(1).max(80),
  phone: z.string().max(30).default(''),
  university: z.string().max(120),
  budget: z.number().int().min(-1).max(1_000_000),
  preferredGender: z.string().max(20),
  preferredType: z.string().max(30),
  avatarUrl: z.string().max(500).nullable(),
  pushEnabled: z.boolean(),
  language: z.enum(['en', 'ar']),
}).partial();
const History = z.object({
  recentlyViewed: z.array(z.string().max(64)).max(50).optional(),
  recentSearches: z.array(z.string().max(100)).max(20).optional(),
});

@Controller('me')
export class MeController {
  constructor(private readonly db: PrismaService) {}

  @Get()
  async me(@Me() me: Caller) {
    const u = await this.db.user.findUnique({ where: { id: me.uid }, include: { suspension: true } });
    if (!u) throw notFound();
    return {
      id: u.id, email: u.email, role: u.role, emailVerified: u.emailVerified, admin: me.admin,
      profile: { ...asDoc(u.profile), email: u.email, role: u.role },
      suspension: u.suspension ? { reason: u.suspension.reason, createdAt: u.suspension.createdAt.getTime() } : null,
    };
  }

  @Put('profile') @HttpCode(204)
  async saveProfile(@Me() me: Caller, @Body() body: unknown) {
    const patch = Profile.parse(body);
    await this.update(me.uid, patch, patch.phone);
  }

  @Patch('history') @HttpCode(204)
  async history(@Me() me: Caller, @Body() body: unknown) {
    await this.update(me.uid, History.parse(body));
  }

  @Put('favorites/:propertyId') @HttpCode(204)
  async addFavorite(@Me() me: Caller, @Param('propertyId') pid: string) {
    await this.setFavorite(me.uid, pid, true);
  }

  @Patch('favorites/:propertyId/remove') @HttpCode(204)
  async removeFavorite(@Me() me: Caller, @Param('propertyId') pid: string) {
    await this.setFavorite(me.uid, pid, false);
  }

  private async update(uid: string, patch: object, phone?: string) {
    await this.db.$transaction(async (tx) => {
      const u = await tx.user.findUniqueOrThrow({ where: { id: uid } });
      await tx.user.update({
        where: { id: uid },
        data: { profile: { ...asDoc(u.profile), ...patch } as Prisma.InputJsonObject, ...(phone !== undefined ? { phone } : {}) },
      });
    });
  }

  /** Keeps the profile's list, the favorites table and the listing's count in step. */
  private async setFavorite(uid: string, propertyId: string, favorite: boolean) {
    await this.db.$transaction(async (tx) => {
      const p = await tx.property.findUnique({ where: { id: propertyId } });
      if (!p) throw notFound('listingUnavailable');
      const had = await tx.favorite.findUnique({ where: { userId_propertyId: { userId: uid, propertyId } } });
      if (favorite && !had) {
        await tx.favorite.create({ data: { userId: uid, propertyId } });
        await tx.property.update({ where: { id: propertyId }, data: { favoritesCount: { increment: 1 } } });
      } else if (!favorite && had) {
        await tx.favorite.delete({ where: { userId_propertyId: { userId: uid, propertyId } } });
        await tx.property.update({ where: { id: propertyId }, data: { favoritesCount: { decrement: 1 } } });
      }
      const u = await tx.user.findUniqueOrThrow({ where: { id: uid } });
      const prof = asDoc(u.profile);
      const list = new Set(Array.isArray(prof.favorites) ? (prof.favorites as string[]) : []);
      favorite ? list.add(propertyId) : list.delete(propertyId);
      await tx.user.update({ where: { id: uid }, data: { profile: { ...prof, favorites: [...list] } as Prisma.InputJsonObject } });
    });
  }
}

@Controller('users')
export class UsersController {
  constructor(private readonly db: PrismaService) {}

  /** A student's card: the student, admins, and a landlord the student contacted, unless blocked. */
  @Get(':id/card')
  async card(@Me() me: Caller, @Param('id') id: string) {
    const u = await this.db.user.findUnique({ where: { id } });
    if (!u || u.role !== 'student') throw notFound();
    let allowed = me.uid === id || me.admin;
    if (!allowed) {
      const contact = await this.db.chatContact.findUnique({ where: { landlordId_studentId: { landlordId: me.uid, studentId: id } } });
      const blocked = await this.db.block.findFirst({
        where: { OR: [{ userId: me.uid, otherId: id }, { userId: id, otherId: me.uid }] },
      });
      allowed = !!contact && !blocked;
    }
    if (!allowed) throw forbidden();
    const p = asDoc(u.profile);
    return { id, name: p.name ?? '', university: p.university ?? '', avatarUrl: p.avatarUrl ?? null, verified: false };
  }
}

@Module({ controllers: [MeController, UsersController] })
export class UsersModule {}
