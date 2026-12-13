import { CanActivate, createParamDecorator, ExecutionContext, Injectable, SetMetadata } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { JwtService } from '@nestjs/jwt';
import { ApiError } from './errors';

export interface Caller {
  uid: string;
  role: 'student' | 'landlord';
  admin: boolean;
  emailVerified: boolean;
}

const PUBLIC = 'public';
/** Marks a route that needs no sign-in. */
export const Public = () => SetMetadata(PUBLIC, true);

/** The signed-in account, from the access token. */
export const Me = createParamDecorator((_: unknown, ctx: ExecutionContext): Caller => ctx.switchToHttp().getRequest().caller);

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private readonly jwt: JwtService, private readonly reflector: Reflector) {}

  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    if (this.reflector.getAllAndOverride<boolean>(PUBLIC, [ctx.getHandler(), ctx.getClass()])) return true;
    const req = ctx.switchToHttp().getRequest();
    const header: string = req.headers.authorization ?? '';
    const token = header.startsWith('Bearer ') ? header.slice(7) : '';
    if (!token) throw new ApiError(401, 'notSignedIn');
    try {
      const p = await this.jwt.verifyAsync(token);
      req.caller = { uid: p.sub, role: p.role, admin: !!p.admin, emailVerified: !!p.ev } satisfies Caller;
      return true;
    } catch {
      throw new ApiError(401, 'notSignedIn');
    }
  }
}

/** Refuses anyone who is not an administrator. */
export function requireAdmin(c: Caller) {
  if (!c.admin) throw new ApiError(403, 'forbidden');
}
