import { Controller, Get, UseGuards } from '@nestjs/common';
import { AuthGuard, Uid } from '../auth/auth';
import { AuthService } from './auth.service';

@Controller('v1')
@UseGuards(AuthGuard)
export class AuthController {
  constructor(private readonly auth: AuthService) {}

  @Get('me')
  me(@Uid() uid?: string) {
    return this.auth.me(uid);
  }
}
