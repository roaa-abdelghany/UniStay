import { Body, Controller, Delete, Get, Param, Patch, Post, Put, UseGuards } from '@nestjs/common';
import { AuthGuard, MailVerified, Uid } from '../auth/auth';
import { MarketService } from './market.service';

@Controller('v1')
@UseGuards(AuthGuard)
export class MarketController {
  constructor(private readonly market: MarketService) {}

  @Post('bookings') request(@Uid() uid: string | undefined, @Body() body: any, @MailVerified() verified: boolean) { return this.market.request(uid, body, verified); }
  @Get('bookings') mine(@Uid() uid?: string) { return this.market.mine(uid); }
  @Get('bookings/:id') get(@Uid() uid: string | undefined, @Param('id') id: string) { return this.market.get(uid, id); }
  @Patch('bookings/:id') change(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) { return this.market.change(uid, id, body); }

  @Get('listings/:id/reviews') reviews(@Uid() uid: string | undefined, @Param('id') id: string) { return this.market.reviews(uid, id); }
  @Post('listings/:id/reviews') review(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any, @MailVerified() verified: boolean) { return this.market.review(uid, id, body, verified); }
  @Get('listings/:id/can-review') canReview(@Uid() uid: string | undefined, @Param('id') id: string) { return this.market.canReview(uid, id); }
  @Delete('listings/:id/reviews/:userId')
  removeReview(@Uid() uid: string | undefined, @Param('id') id: string, @Param('userId') userId: string) { return this.market.removeReview(uid, id, userId); }

  @Get('favourites/ids') favouriteIds(@Uid() uid?: string) { return this.market.favouriteIds(uid); }
  @Get('favourites') favourites(@Uid() uid?: string) { return this.market.favourites(uid); }
  @Put('favourites/:id') favourite(@Uid() uid: string | undefined, @Param('id') id: string) { return this.market.favourite(uid, id); }
  @Delete('favourites/:id') unfavourite(@Uid() uid: string | undefined, @Param('id') id: string) { return this.market.unfavourite(uid, id); }
}
