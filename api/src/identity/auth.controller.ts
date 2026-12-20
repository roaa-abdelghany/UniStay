import { Body, Controller, Get, Post, Req, UseGuards } from '@nestjs/common';
import { AuthGuard, Uid } from '../auth/auth';
import { AuthService } from './auth.service';

@Controller('v1')
@UseGuards(AuthGuard)
export class AuthController {
  constructor(private readonly auth: AuthService) {}

  @Post('auth/register')
  register(@Body() body: any) {
    return this.auth.register(body);
  }

  @Post('auth/login')
  login(@Body() body: any, @Req() req: any) {
    return this.auth.login(body, req.ip);
  }

  @Post('auth/refresh')
  refresh(@Body() body: any) {
    return this.auth.refresh(body?.refreshToken);
  }

  @Post('auth/logout')
  logout(@Body() body: any) {
    return this.auth.logout(body?.refreshToken);
  }

  @Get('me')
  me(@Uid() uid?: string) {
    return this.auth.me(uid);
  }
}
