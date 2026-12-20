import { CanActivate, createParamDecorator, ExecutionContext, Inject, Injectable } from '@nestjs/common';
import { CLOCK } from '../billing/store';
import { verifyToken } from './jwt';

export const JWT_SECRET = Symbol('JWT_SECRET');

/**
 * Puts the caller's id on the request when a valid token came with it. It never refuses by itself: the service
 * decides what each call needs (unauthenticated, landlord, administrator), exactly as the Cloud Functions do.
 */
@Injectable()
export class AuthGuard implements CanActivate {
  constructor(@Inject(JWT_SECRET) private readonly secret: string, @Inject(CLOCK) private readonly now: () => number) {}

  canActivate(context: ExecutionContext): boolean {
    const req = context.switchToHttp().getRequest();
    const header: string = req.headers?.authorization ?? '';
    const claims = header.startsWith('Bearer ') ? verifyToken(header.slice(7), this.secret, this.now()) : null;
    req.uid = claims?.sub;
    return true;
  }
}

/** The caller's id, or undefined for an anonymous call. */
export const Uid = createParamDecorator((_: unknown, ctx: ExecutionContext): string | undefined => ctx.switchToHttp().getRequest().uid);
