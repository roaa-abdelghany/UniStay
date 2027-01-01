import { Body, Controller, Delete, Get, Param, Patch, Post, Put, Query, UseGuards } from '@nestjs/common';
import { AuthGuard, Uid } from '../auth/auth';
import { ChatService } from './chat.service';
import { SupportService } from './support.service';

@Controller('v1')
@UseGuards(AuthGuard)
export class ChatController {
  constructor(private readonly chat: ChatService, private readonly support: SupportService) {}

  @Post('messages') send(@Uid() uid: string | undefined, @Body() body: any) { return this.chat.send(uid, body); }
  @Post('messages/:id/report')
  report(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.chat.report(uid, id, body); }
  @Post('reviews/:id/report')
  reportReview(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.chat.reportReview(uid, id, body); }
  @Post('bookings/:id/report')
  reportBooking(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.chat.reportBooking(uid, id, body); }
  @Get('admin/review-reports')
  reviewReports(@Uid() uid: string | undefined, @Query('closed') closed?: string, @Query('limit') limit?: string) { return this.chat.reports(uid, closed === 'true', Number(limit) || undefined, 'review'); }
  @Get('admin/booking-reports')
  bookingReports(@Uid() uid: string | undefined, @Query('closed') closed?: string, @Query('limit') limit?: string) { return this.chat.reports(uid, closed === 'true', Number(limit) || undefined, 'booking'); }
  @Get('admin/message-reports')
  reports(@Uid() uid: string | undefined, @Query('closed') closed?: string, @Query('limit') limit?: string) {
    return this.chat.reports(uid, closed === 'true', limit !== undefined && !Number.isNaN(Number(limit)) ? Number(limit) : undefined);
  }
  @Patch('admin/message-reports/:id')
  closeReport(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.chat.closeReport(uid, id, body?.status); }
  @Patch('admin/review-reports/:id')
  closeReviewReport(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.chat.closeReport(uid, id, body?.status); }
  @Patch('admin/booking-reports/:id')
  closeBookingReport(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.chat.closeReport(uid, id, body?.status); }
  @Get('threads') threads(@Uid() uid?: string) { return this.chat.threads(uid); }
  @Get('messages/unread')
  unread(@Uid() uid: string | undefined, @Query('limit') limit?: string) {
    return this.chat.unread(uid, limit !== undefined && !Number.isNaN(Number(limit)) ? Number(limit) : undefined);
  }
  @Get('threads/:id/messages')
  messages(@Uid() uid: string | undefined, @Param('id') id: string, @Query('after') after?: string) {
    return this.chat.messages(uid, id, after !== undefined && !Number.isNaN(Number(after)) ? Number(after) : undefined);
  }
  @Get('contacts')
  contact(@Uid() uid: string | undefined, @Query('landlordId') landlordId?: string, @Query('studentId') studentId?: string) {
    return this.chat.contact(uid, landlordId ?? '', studentId ?? '');
  }
  @Delete('admin/messages/:id') removeMessage(@Uid() uid: string | undefined, @Param('id') id: string) { return this.chat.removeMessage(uid, id); }

  @Get('blocks') blocks(@Uid() uid?: string) { return this.chat.blocks(uid); }
  @Put('blocks/:userId') block(@Uid() uid: string | undefined, @Param('userId') other: string) { return this.chat.block(uid, other); }
  @Delete('blocks/:userId') unblock(@Uid() uid: string | undefined, @Param('userId') other: string) { return this.chat.unblock(uid, other); }

  @Post('support/tickets') open(@Uid() uid: string | undefined, @Body() body: any) { return this.support.open(uid, body); }
  @Get('support/tickets') mine(@Uid() uid?: string) { return this.support.mine(uid); }
  @Get('admin/support/tickets') all(@Uid() uid: string | undefined, @Query('status') status?: string) { return this.support.all(uid, status); }
  @Get('support/tickets/:id') ticket(@Uid() uid: string | undefined, @Param('id') id: string) { return this.support.get(uid, id); }
  @Post('support/tickets/:id/messages') reply(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.support.reply(uid, id, body); }
  @Patch('support/tickets/:id') status(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.support.setStatus(uid, id, body?.status); }
}
