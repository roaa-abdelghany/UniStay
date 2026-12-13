import { Body, Controller, Delete, HttpCode, Post } from '@nestjs/common';
import { z } from 'zod';
import { Caller, Me, Public } from '../common/auth.guard';
import { AuthService } from './auth.service';

const role = z.enum(['student', 'landlord']);
const SignUp = z.object({
  name: z.string().max(80),
  email: z.string().max(254),
  password: z.string().min(1).max(200),
  role,
  university: z.string().max(120),
  language: z.string().max(5).default('en'),
  budget: z.number().int().min(-1).max(1_000_000).optional(),
});
const SignIn = z.object({ email: z.string().max(254), password: z.string().max(200), role: role.optional() });
const Refresh = z.object({ refreshToken: z.string().min(10).max(200) });
const Password = z.object({ password: z.string().max(200) });

@Controller('auth')
export class AuthController {
  constructor(private readonly auth: AuthService) {}

  @Public() @Post('sign-up')
  signUp(@Body() body: unknown) {
    return this.auth.signUp(SignUp.parse(body));
  }

  @Public() @Post('sign-in') @HttpCode(200)
  signIn(@Body() body: unknown) {
    const b = SignIn.parse(body);
    return this.auth.signIn(b.email, b.password, b.role);
  }

  @Public() @Post('refresh') @HttpCode(200)
  refresh(@Body() body: unknown) {
    return this.auth.refresh(Refresh.parse(body).refreshToken);
  }

  @Public() @Post('sign-out') @HttpCode(204)
  async signOut(@Body() body: unknown) {
    await this.auth.signOut(Refresh.parse(body).refreshToken);
  }

  @Post('password') @HttpCode(204)
  async password(@Me() me: Caller, @Body() body: unknown) {
    await this.auth.changePassword(me.uid, Password.parse(body).password);
  }

  @Delete('account') @HttpCode(204)
  async deleteAccount(@Me() me: Caller) {
    await this.auth.deleteAccount(me.uid);
  }
}
