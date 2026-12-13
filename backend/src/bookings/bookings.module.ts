import { Body, Controller, Get, HttpCode, Module, Param, Patch, Post, Query } from '@nestjs/common';
import { Booking, Prisma } from '@prisma/client';
import { z } from 'zod';
import { Caller, Me, requireAdmin } from '../common/auth.guard';
import { badRequest, conflict, forbidden, notFound } from '../common/errors';
import { asDoc, ms } from '../common/json';
import { PrismaService } from '../prisma/prisma.module';

const DAY = /^20\d{2}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/;
const SLOT = /^(0?[1-9]|1[0-2]):[0-5]\d (AM|PM)$/;
const REASONS = ['noBed', 'badDate', 'other'];

const Create = z.object({
  propertyId: z.string().uuid(),
  kind: z.enum(['visit', 'booking']),
  date: z.string().regex(DAY),
  timeSlot: z.string().regex(SLOT).or(z.literal('')).default(''),
  durationMonths: z.number().int().min(1).max(24).nullable().optional(),
  roomOption: z.string().max(40).default(''),
  notes: z.string().max(1000).default(''),
});
const Status = z.object({
  status: z.enum(['Accepted', 'Rejected', 'Cancelled', 'Pending']),
  date: z.string().regex(DAY).optional(),
  timeSlot: z.string().regex(SLOT).optional(),
  rejectReason: z.string().max(20).optional(),
  rejectNote: z.string().max(300).optional(),
});

/** Today on the Cairo calendar, as the apps count days. */
export const cairoToday = () =>
  new Intl.DateTimeFormat('en-CA', { timeZone: 'Africa/Cairo', year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date());

/** The booking in the shape Booking.fromMap reads. The student's phone only once accepted. */
export function bookingMap(b: Booking, viewer?: string) {
  const d = asDoc(b.data);
  const showPhone = b.status === 'Accepted' || viewer === b.studentId;
  return {
    ...d,
    id: b.id, propertyId: b.propertyId, studentId: b.studentId, landlordId: b.landlordId, kind: b.kind,
    status: b.status, date: b.date, updatedBy: b.updatedBy, createdAt: ms(b.createdAt),
    studentPhone: showPhone ? d.studentPhone ?? '' : '',
    ...(b.rejectReason ? { rejectReason: b.rejectReason, rejectNote: b.rejectNote } : {}),
  };
}

@Controller('bookings')
export class BookingsController {
  constructor(private readonly db: PrismaService) {}

  @Get()
  async list(
    @Me() me: Caller,
    @Query('as') as: 'student' | 'landlord' = 'student',
    @Query('status') status?: string,
    @Query('fromDay') fromDay?: string,
    @Query('propertyId') propertyId?: string,
    @Query('limit') limit = '50',
  ) {
    const take = Math.min(Number(limit) || 50, 2000);
    const where: Prisma.BookingWhereInput = {
      ...(as === 'landlord' ? { landlordId: me.uid } : { studentId: me.uid }),
      ...(status ? { status } : {}),
      ...(fromDay ? { date: { gte: fromDay } } : {}),
      ...(propertyId ? { propertyId } : {}),
    };
    const orderBy: Prisma.BookingOrderByWithRelationInput = fromDay ? { date: 'asc' } : { createdAt: 'desc' };
    const rows = await this.db.booking.findMany({ where, orderBy, take });
    return rows.map((b) => bookingMap(b, me.uid));
  }

  @Get('admin')
  async adminList(@Me() me: Caller, @Query('limit') limit = '200') {
    requireAdmin(me);
    const rows = await this.db.booking.findMany({ orderBy: { createdAt: 'desc' }, take: Math.min(Number(limit) || 200, 1000) });
    return rows.map((b) => bookingMap(b));
  }

  @Get(':id')
  async get(@Me() me: Caller, @Param('id') id: string) {
    const b = await this.db.booking.findUnique({ where: { id } });
    if (!b || (b.studentId !== me.uid && b.landlordId !== me.uid && !me.admin)) throw notFound();
    return bookingMap(b, me.uid);
  }

  /**
   * A student's request. What it says about the listing and the student is copied by the server
   * from the stored records, so a client cannot put words in anyone's mouth.
   */
  @Post()
  async create(@Me() me: Caller, @Body() body: unknown) {
    const c = Create.parse(body);
    if (me.role !== 'student') throw forbidden('studentAccountOnly');
    if (!me.emailVerified) throw forbidden('verifyEmailFirst');
    if (c.date < cairoToday()) throw badRequest('pastDate');
    return this.db.$transaction(async (tx) => {
      // Lock the listing row: two requests for the last bed are decided one after the other.
      await tx.$queryRaw`SELECT id FROM properties WHERE id = ${c.propertyId}::uuid FOR UPDATE`;
      const p = await tx.property.findUnique({ where: { id: c.propertyId } });
      if (!p) throw notFound('listingUnavailable');
      if (p.hidden || p.paused) throw forbidden('listingHidden');
      if (p.landlordId === me.uid) throw forbidden('ownListing');
      if (c.kind === 'booking' && (p.availability === 'Fully Booked' || p.availableBeds <= 0)) throw conflict('fullyBooked');
      const suspended = await tx.suspension.findUnique({ where: { userId: me.uid } });
      if (suspended) throw forbidden('accountSuspended');
      const blocked = await tx.block.findFirst({
        where: { OR: [{ userId: me.uid, otherId: p.landlordId }, { userId: p.landlordId, otherId: me.uid }] },
      });
      if (blocked) throw forbidden();
      const active = await tx.booking.findFirst({
        where: { propertyId: p.id, studentId: me.uid, kind: c.kind, status: { in: ['Pending', 'Accepted'] }, date: { gte: cairoToday() } },
      });
      if (active) throw conflict('activeRequest');
      const student = await tx.user.findUniqueOrThrow({ where: { id: me.uid } });
      const pd = asDoc(p.data);
      const photos = Array.isArray(pd.photos) ? (pd.photos as string[]) : [];
      const b = await tx.booking.create({
        data: {
          propertyId: p.id, studentId: me.uid, landlordId: p.landlordId, kind: c.kind, date: c.date,
          status: 'Pending', updatedBy: me.uid,
          data: {
            propertyTitle: pd.title ?? '', propertyPhoto: photos[0] ?? '', propertyRent: p.monthlyRent,
            studentName: asDoc(student.profile).name ?? '', studentPhone: student.phone,
            timeSlot: c.timeSlot, durationMonths: c.durationMonths ?? null, roomOption: c.roomOption, notes: c.notes,
            studentVerified: student.email.endsWith('.edu.eg'),
          },
        },
      });
      await tx.property.update({ where: { id: p.id }, data: { requestsCount: { increment: 1 } } });
      await tx.notification.create({
        data: { userId: p.landlordId, data: { type: 'booking', title: 'New request', body: pd.title ?? '', bookingId: b.id } },
      });
      return { id: b.id };
    });
  }

  /**
   * The landlord accepts or rejects a pending request; the student cancels or reschedules their own.
   * Accepting a move-in takes one free bed; the last one marks the listing fully booked.
   */
  @Patch(':id/status') @HttpCode(204)
  async status(@Me() me: Caller, @Param('id') id: string, @Body() body: unknown) {
    const s = Status.parse(body);
    await this.db.$transaction(async (tx) => {
      const b = await tx.booking.findUnique({ where: { id } });
      if (!b) throw notFound();
      const isLandlord = b.landlordId === me.uid;
      const isStudent = b.studentId === me.uid;
      if (!isLandlord && !isStudent) throw notFound();

      const data: Prisma.BookingUpdateInput = { status: s.status, updatedBy: me.uid };
      if (isLandlord && (s.status === 'Accepted' || s.status === 'Rejected')) {
        if (b.status !== 'Pending') throw conflict('activeRequest', 'Only a pending request can be answered');
        if (s.status === 'Rejected') {
          if (s.rejectReason && !REASONS.includes(s.rejectReason)) throw badRequest('reasonRequired');
          data.rejectReason = s.rejectReason ?? '';
          data.rejectNote = s.rejectNote ?? '';
        } else if (b.kind === 'booking') {
          await tx.$queryRaw`SELECT id FROM properties WHERE id = ${b.propertyId}::uuid FOR UPDATE`;
          const p = await tx.property.findUniqueOrThrow({ where: { id: b.propertyId } });
          if (p.availableBeds <= 0) throw conflict('fullyBooked');
          const beds = p.availableBeds - 1;
          await tx.property.update({
            where: { id: p.id },
            data: { availableBeds: beds, ...(beds === 0 ? { availability: 'Fully Booked' } : {}) },
          });
        }
      } else if (isStudent && s.status === 'Cancelled') {
        if (b.status !== 'Pending' && b.status !== 'Accepted') throw conflict('activeRequest');
      } else if (isStudent && s.status === 'Pending' && s.date) {
        // Rescheduling sends the request back to the landlord.
        if (s.date < cairoToday()) throw badRequest('pastDate');
        data.date = s.date;
        data.data = { ...asDoc(b.data), ...(s.timeSlot ? { timeSlot: s.timeSlot } : {}) };
      } else {
        throw forbidden();
      }
      await tx.booking.update({ where: { id }, data });
      await tx.notification.create({
        data: {
          userId: isLandlord ? b.studentId : b.landlordId,
          data: { type: 'booking', title: `Request ${s.status.toLowerCase()}`, body: asDoc(b.data).propertyTitle ?? '', bookingId: id },
        },
      });
    });
  }
}

@Module({ controllers: [BookingsController] })
export class BookingsModule {}
