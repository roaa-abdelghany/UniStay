import { HttpException, HttpStatus } from '@nestjs/common';

/**
 * The codes the Cloud Functions use (`HttpsError`), so the rules ported from there keep their words and the
 * apps see the same kind of refusal from either backend.
 */
const STATUS: Record<string, HttpStatus> = {
  'invalid-argument': HttpStatus.BAD_REQUEST,
  unauthenticated: HttpStatus.UNAUTHORIZED,
  'permission-denied': HttpStatus.FORBIDDEN,
  'not-found': HttpStatus.NOT_FOUND,
  'failed-precondition': HttpStatus.CONFLICT,
  aborted: HttpStatus.CONFLICT,
  'already-exists': HttpStatus.CONFLICT,
  'resource-exhausted': HttpStatus.TOO_MANY_REQUESTS,
  unavailable: HttpStatus.SERVICE_UNAVAILABLE,
  listingChanged: HttpStatus.CONFLICT,
  listingUnavailable: HttpStatus.NOT_FOUND,
};

export class HttpsError extends HttpException {
  constructor(public readonly code: string, message: string) {
    super({ error: { code, message } }, STATUS[code] ?? HttpStatus.INTERNAL_SERVER_ERROR);
    this.message = message;
  }
}
