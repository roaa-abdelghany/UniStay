import { Body, Controller, Delete, Get, Param, Post, Query, UseGuards } from '@nestjs/common';
import { AuthGuard, Uid } from '../auth/auth';
import { AdminService } from './admin.service';

@Controller('v1')
@UseGuards(AuthGuard)
export class AdminController {
  constructor(private readonly admin: AdminService) {}

  @Post('listings/:id/report') report(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.admin.report(uid, id, body?.reason); }
  @Get('admin/reports') reports(@Uid() uid: string | undefined, @Query('status') status?: string) { return this.admin.reports(uid, status); }
  @Post('admin/reports/:id') resolve(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.admin.resolveReport(uid, id, body?.status); }
  @Get('admin/users') users(@Uid() uid: string | undefined, @Query('q') q?: string, @Query('limit') limit?: string) { return this.admin.users(uid, q, limit ? Number(limit) : undefined); }
  @Get('admin/users/:id') user(@Uid() uid: string | undefined, @Param('id') id: string) { return this.admin.user(uid, id); }
  @Post('admin/users/:id/suspended') suspend(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.admin.setSuspended(uid, id, body?.suspended, body?.reason); }
  @Delete('admin/bookings/:id') deleteBooking(@Uid() uid: string | undefined, @Param('id') id: string) { return this.admin.deleteBooking(uid, id); }
  @Get('admin/stats') stats(@Uid() uid?: string) { return this.admin.stats(uid); }
}
