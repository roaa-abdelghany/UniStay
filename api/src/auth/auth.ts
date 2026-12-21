import { CanActivate, createParamDecorator, ExecutionContext, Inject, Injectable, Optional } from '@nestjs/common';
import { CLOCK } from '../billing/store';
import { FIREBASE_VERIFIER, FirebaseVerifier } from './firebase';
import { verifyToken } from './jwt';

export const JWT_SECRET = Symbol('JWT_SECRET');

/**
 * Puts the caller's id on the request when a valid token came with it. It never refuses by itself: the service
 * decides what each call needs (unauthenticated, landlord, administrator), exactly as the Cloud Functions do.
 */
@Injectable()
export class AuthGuard implements CanActivate {
  constructor(
    @Inject(JWT_SECRET) private readonly secret: string,
    @Inject(CLOCK) private readonly now: () => number,
    @Optional() @Inject(FIREBASE_VERIFIER) private readonly firebase?: FirebaseVerifier | null,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest();
    const header: string = req.headers?.authorization ?? '';
    const token = header.startsWith('Bearer ') ? header.slice(7) : '';
    // This API's own token (HS256) first; else, when Firebase is set up, a Firebase sign-in token (RS256).
    let uid = token ? verifyToken(token, this.secret, this.now())?.sub : undefined;
    let verified = false;
    let email = '';
    let signedInAt: number | undefined;
    if (!uid && token && this.firebase) {
      const f = await this.firebase.verify(token);
      uid = f?.uid;
      // Firebase says whether the person has confirmed their email; this API's own accounts have no such step yet.
      verified = f?.claims?.email_verified === true;
      email = typeof f?.claims?.email === 'string' ? f.claims.email.toLowerCase() : '';
      signedInAt = typeof f?.claims?.auth_time === 'number' ? f.claims.auth_time * 1000 : 0;
    }
    req.uid = uid;
    req.emailVerified = verified;
    req.email = email;
    req.signedInAt = signedInAt;
    return true;
  }
}

/** Whether the caller's sign-in token says their email address is confirmed (Firebase tokens only). */
export const MailVerified = createParamDecorator((_: unknown, ctx: ExecutionContext): boolean => ctx.switchToHttp().getRequest().emailVerified === true);

/** The email address in a Firebase sign-in token, or ''. */
export const TokenEmail = createParamDecorator((_: unknown, ctx: ExecutionContext): string => ctx.switchToHttp().getRequest().email ?? '');

/** When the person signed in (ms), from a Firebase token; undefined for this API's own tokens. */
export const SignedInAt = createParamDecorator((_: unknown, ctx: ExecutionContext): number | undefined => ctx.switchToHttp().getRequest().signedInAt);

/** The caller's id, or undefined for an anonymous call. */
export const Uid = createParamDecorator((_: unknown, ctx: ExecutionContext): string | undefined => ctx.switchToHttp().getRequest().uid);
