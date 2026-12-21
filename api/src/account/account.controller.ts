import { Body, Controller, Delete, Put, UseGuards } from '@nestjs/common';
import { AuthGuard, SignedInAt, TokenEmail, Uid } from '../auth/auth';
import { AccountService } from './account.service';

@Controller('v1')
@UseGuards(AuthGuard)
export class AccountController {
  constructor(private readonly account: AccountService) {}

  @Put('me') put(@Uid() uid: string | undefined, @TokenEmail() email: string, @Body() body: any) { return this.account.put(uid, email, body); }
  @Delete('me') erase(@Uid() uid: string | undefined, @SignedInAt() signedInAt: number | undefined) { return this.account.erase(uid, signedInAt); }
}
