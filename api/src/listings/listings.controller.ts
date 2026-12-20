import { Body, Controller, Delete, Get, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { AuthGuard, Uid } from '../auth/auth';
import { ListingsService } from './listings.service';
import { SearchFilters } from './rules';

const num = (v?: string) => (v === undefined || v === '' || Number.isNaN(Number(v)) ? undefined : Number(v));

@Controller('v1')
@UseGuards(AuthGuard)
export class ListingsController {
  constructor(private readonly listings: ListingsService) {}

  @Get('listings')
  search(@Query() q: Record<string, string>) {
    const f: SearchFilters = {
      q: q.q, university: q.university, type: q.type, gender: q.gender,
      furnished: q.furnished === undefined ? undefined : q.furnished === 'true',
      minRent: num(q.minRent), maxRent: num(q.maxRent), limit: num(q.limit), offset: num(q.offset),
      sort: (['recommended', 'priceAsc', 'priceDesc', 'newest'] as const).find((s) => s === q.sort),
    };
    return this.listings.search(f);
  }

  @Get('my/listings')
  mine(@Uid() uid?: string) {
    return this.listings.mine(uid);
  }

  @Post('listings')
  create(@Uid() uid: string | undefined, @Body() body: any) {
    return this.listings.create(uid, body);
  }

  @Get('listings/:id')
  get(@Uid() uid: string | undefined, @Param('id') id: string) {
    return this.listings.get(uid, id);
  }

  @Patch('listings/:id')
  update(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) {
    return this.listings.update(uid, id, body);
  }

  @Delete('listings/:id')
  remove(@Uid() uid: string | undefined, @Param('id') id: string) {
    return this.listings.remove(uid, id);
  }

  @Post('admin/listings/:id/hidden')
  hide(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) {
    return this.listings.setHidden(uid, id, body?.hidden === true);
  }
}
