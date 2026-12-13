import { Body, Controller, Delete, Get, HttpCode, Module, Param, Patch, Post, Put, Query } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { z } from 'zod';
import { Caller, Me, requireAdmin } from '../common/auth.guard';
import { badRequest, forbidden, notFound } from '../common/errors';
import { PrismaService } from '../prisma/prisma.module';
import { fromClient, toMap } from './property.mapper';

const Search = z.object({
  university: z.string().max(120).optional(),
  minRent: z.coerce.number().int().min(0).optional(),
  maxRent: z.coerce.number().int().min(0).optional(),
  type: z.string().max(30).optional(),
  gender: z.string().max(20).optional(),
  text: z.string().max(100).optional(),
  sort: z.enum(['newest', 'priceLow', 'priceHigh', 'rating']).default('newest'),
  cursor: z.coerce.number().int().min(0).default(0),
  limit: z.coerce.number().int().min(1).max(50).default(20),
});
const Ids = z.object({ ids: z.array(z.string().uuid()).max(100) });
const Availability = z.object({
  availability: z.enum(['Available', 'Few spaces left', 'Fully Booked']),
  availableBeds: z.number().int().min(0).max(500).optional(),
  availableFrom: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).nullable().optional(),
});

/** What a student may see: not paused by the owner and not hidden by moderation. */
const VISIBLE: Prisma.PropertyWhereInput = { hidden: false, paused: false };

@Controller('properties')
export class PropertiesController {
  constructor(private readonly db: PrismaService) {}

  @Get()
  async search(@Query() q: unknown) {
    const s = Search.parse(q);
    const where: Prisma.PropertyWhereInput = {
      ...VISIBLE,
      ...(s.university ? { university: s.university } : {}),
      ...(s.type && s.type !== 'Any' ? { type: s.type } : {}),
      ...(s.gender && s.gender !== 'Any' ? { gender: { in: [s.gender, 'Any'] } } : {}),
      monthlyRent: { gte: s.minRent ?? 0, ...(s.maxRent ? { lte: s.maxRent } : {}) },
      ...(s.text?.trim()
        ? { keywords: { hasSome: s.text.toLowerCase().split(/\s+/).filter((w) => w.length >= 2) } }
        : {}),
    };
    const orderBy: Prisma.PropertyOrderByWithRelationInput[] =
      s.sort === 'priceLow' ? [{ monthlyRent: 'asc' }] :
      s.sort === 'priceHigh' ? [{ monthlyRent: 'desc' }] :
      s.sort === 'rating' ? [{ rating: 'desc' }] : [{ createdAt: 'desc' }];
    const rows = await this.db.property.findMany({ where, orderBy: [...orderBy, { id: 'asc' }], skip: s.cursor, take: s.limit + 1 });
    const items = rows.slice(0, s.limit).map(toMap);
    return { items, cursor: rows.length > s.limit ? s.cursor + s.limit : null };
  }

  @Get('featured')
  async featured(@Query('limit') limit = '10') {
    const rows = await this.db.property.findMany({
      where: { ...VISIBLE, featured: true }, orderBy: { createdAt: 'desc' }, take: Math.min(Number(limit) || 10, 50),
    });
    return rows.map(toMap);
  }

  @Post('by-ids') @HttpCode(200)
  async byIds(@Me() me: Caller, @Body() body: unknown) {
    const { ids } = Ids.parse(body);
    const rows = await this.db.property.findMany({ where: { id: { in: ids } } });
    const byId = new Map(rows.map((r) => [r.id, r]));
    // A paused or hidden listing is returned with its flags so the app can say "not available".
    return ids.flatMap((id) => (byId.has(id) ? [toMap(byId.get(id)!)] : []));
  }

  @Get('mine')
  async mine(@Me() me: Caller) {
    const rows = await this.db.property.findMany({ where: { landlordId: me.uid }, orderBy: { createdAt: 'desc' } });
    return rows.map(toMap);
  }

  @Get('moderation')
  async moderation(@Me() me: Caller, @Query('cursor') cursor = '0', @Query('limit') limit = '20') {
    requireAdmin(me);
    const skip = Number(cursor) || 0;
    const take = Math.min(Number(limit) || 20, 100);
    const rows = await this.db.property.findMany({ orderBy: [{ featured: 'desc' }, { createdAt: 'desc' }], skip, take: take + 1 });
    return { items: rows.slice(0, take).map(toMap), cursor: rows.length > take ? skip + take : null };
  }

  @Get(':id')
  async get(@Param('id') id: string) {
    const p = await this.db.property.findUnique({ where: { id } });
    if (!p) throw notFound('listingUnavailable');
    return toMap(p);
  }

  @Post()
  async create(@Me() me: Caller, @Body() body: unknown) {
    if (me.role !== 'landlord') throw forbidden('landlordAccountOnly');
    const m = asMap(body);
    const p = await this.db.property.create({
      data: { ...fromClient(m), landlordId: me.uid, contactPhone: phoneOf(m) },
    });
    return { id: p.id };
  }

  /** Replaces the owner's listing. With keepBeds, free beds and availability stay as stored. */
  @Put(':id') @HttpCode(204)
  async replace(@Me() me: Caller, @Param('id') id: string, @Query('keepBeds') keepBeds: string, @Body() body: unknown) {
    const p = await this.owned(me, id);
    const m = asMap(body);
    const next = fromClient(m);
    if (keepBeds === 'true') {
      next.availableBeds = p.availableBeds;
      next.availability = p.availability;
      next.availableFrom = p.availableFrom;
    }
    const placeChanged = (m.address ?? null) !== ((p.data as any)?.address ?? null) || next.lat !== p.lat || next.lng !== p.lng;
    await this.db.property.update({
      where: { id },
      data: {
        ...next,
        ...(phoneOf(m) ? { contactPhone: phoneOf(m) } : {}),
        // An inspection only holds for the place that was inspected.
        ...(placeChanged ? { inspection: Prisma.DbNull } : {}),
      },
    });
  }

  @Delete(':id') @HttpCode(204)
  async remove(@Me() me: Caller, @Param('id') id: string) {
    const p = me.admin ? await this.db.property.findUnique({ where: { id } }) : await this.owned(me, id);
    if (!p) throw notFound('listingUnavailable');
    if (!me.admin && p.reviewCount > 0) throw forbidden('forbidden', 'A listing with reviews cannot be deleted');
    await this.db.property.delete({ where: { id } });
  }

  @Patch(':id/paused') @HttpCode(204)
  async pause(@Me() me: Caller, @Param('id') id: string, @Body() body: unknown) {
    await this.owned(me, id);
    await this.db.property.update({ where: { id }, data: { paused: z.object({ paused: z.boolean() }).parse(body).paused } });
  }

  @Patch(':id/availability') @HttpCode(204)
  async availability(@Me() me: Caller, @Param('id') id: string, @Body() body: unknown) {
    await this.owned(me, id);
    const a = Availability.parse(body);
    await this.db.property.update({
      where: { id },
      data: {
        availability: a.availability,
        ...(a.availableBeds !== undefined ? { availableBeds: a.availableBeds } : {}),
        ...(a.availableFrom !== undefined ? { availableFrom: a.availableFrom } : {}),
      },
    });
  }

  /** One view per account and listing, counted on the listing and in today's figures. */
  @Post(':id/views') @HttpCode(204)
  async view(@Me() me: Caller, @Param('id') id: string) {
    const day = new Date().toISOString().slice(0, 10).replace(/-/g, '');
    await this.db.$transaction(async (tx) => {
      const created = await tx.propertyView.createMany({ data: [{ userId: me.uid, propertyId: id }], skipDuplicates: true });
      if (created.count === 0) return;
      await tx.property.update({ where: { id }, data: { views: { increment: 1 } } });
      await tx.dailyStat.upsert({
        where: { propertyId_day: { propertyId: id, day } },
        create: { propertyId: id, day, views: 1 },
        update: { views: { increment: 1 } },
      });
    });
  }

  @Get(':id/daily-stats')
  async dailyStats(@Me() me: Caller, @Param('id') id: string, @Query('from') from: string) {
    if (!me.admin) await this.owned(me, id);
    const rows = await this.db.dailyStat.findMany({ where: { propertyId: id, day: { gte: from ?? '00000000' } }, orderBy: { day: 'asc' } });
    return rows.map((r) => ({ day: r.day, views: r.views, favorites: r.favorites, requests: r.requests }));
  }

  /** The owner's phone: the owner, admins, and a student with an accepted request at the listing. */
  @Get(':id/contact-phone')
  async contactPhone(@Me() me: Caller, @Param('id') id: string) {
    const p = await this.db.property.findUnique({ where: { id } });
    if (!p) throw notFound('listingUnavailable');
    let allowed = me.admin || p.landlordId === me.uid;
    if (!allowed) {
      allowed = !!(await this.db.booking.findFirst({ where: { propertyId: id, studentId: me.uid, status: 'Accepted' } }));
    }
    return { phone: allowed ? p.contactPhone : null };
  }

  @Patch(':id/featured') @HttpCode(204)
  async feature(@Me() me: Caller, @Param('id') id: string, @Body() body: unknown) {
    requireAdmin(me);
    const { featured } = z.object({ featured: z.boolean() }).parse(body);
    await this.db.$transaction([
      this.db.property.update({ where: { id }, data: { featured } }),
      this.db.adminLog.create({ data: { adminId: me.uid, action: featured ? 'feature' : 'unfeature', targetId: id } }),
    ]);
  }

  private async owned(me: Caller, id: string) {
    const p = await this.db.property.findUnique({ where: { id } });
    if (!p) throw notFound('listingUnavailable');
    if (p.landlordId !== me.uid) throw forbidden();
    return p;
  }
}

function asMap(body: unknown): Record<string, unknown> {
  if (!body || typeof body !== 'object' || Array.isArray(body)) throw badRequest();
  if (JSON.stringify(body).length > 100_000) throw badRequest('badRequest', 'Listing too large');
  return body as Record<string, unknown>;
}

const phoneOf = (m: Record<string, unknown>) =>
  typeof m.landlordPhone === 'string' ? m.landlordPhone.slice(0, 30) : '';

@Module({ controllers: [PropertiesController] })
export class PropertiesModule {}
