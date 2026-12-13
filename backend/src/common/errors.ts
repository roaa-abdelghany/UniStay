import { ArgumentsHost, Catch, ExceptionFilter, HttpException, HttpStatus, Logger } from '@nestjs/common';
import { Response } from 'express';
import { ZodError } from 'zod';

/// The failure codes the apps already translate (FailureCodes in unistay_domain).
export type FailureCode =
  | 'notSignedIn' | 'invalidEmail' | 'userDisabled' | 'invalidCredential' | 'emailInUse' | 'weakPassword'
  | 'tooManyAttempts' | 'somethingWrong' | 'studentAccountOnly' | 'landlordAccountOnly' | 'listingUnavailable'
  | 'listingHidden' | 'pastDate' | 'fullyBooked' | 'ownListing' | 'activeRequest' | 'notAccepted'
  | 'accountSuspended' | 'rateLimited' | 'verifyEmailFirst' | 'verificationRequired' | 'alreadyReviewed'
  | 'alreadyReported' | 'reasonRequired' | 'forbidden' | 'notFound' | 'badRequest';

/** A refusal with a stable code: the apps show their own translation of it. */
export class ApiError extends HttpException {
  constructor(status: number, readonly code: FailureCode, message: string = code) {
    super({ code, message }, status);
  }
}

export const forbidden = (code: FailureCode = 'forbidden', msg?: string) => new ApiError(403, code, msg);
export const notFound = (code: FailureCode = 'notFound', msg?: string) => new ApiError(404, code, msg);
export const badRequest = (code: FailureCode = 'badRequest', msg?: string) => new ApiError(400, code, msg);
export const conflict = (code: FailureCode, msg?: string) => new ApiError(409, code, msg);

@Catch()
export class ApiExceptionFilter implements ExceptionFilter {
  private readonly log = new Logger('API');

  catch(err: unknown, host: ArgumentsHost) {
    const res = host.switchToHttp().getResponse<Response>();
    if (err instanceof ZodError) {
      res.status(400).json({ code: 'badRequest', message: 'Invalid request', details: err.issues });
      return;
    }
    if (err instanceof HttpException) {
      const body = err.getResponse();
      const status = err.getStatus();
      if (typeof body === 'object' && body && 'code' in body) {
        res.status(status).json(body);
      } else {
        res.status(status).json({ code: status === 401 ? 'notSignedIn' : 'somethingWrong', message: err.message });
      }
      return;
    }
    this.log.error(err);
    res.status(HttpStatus.INTERNAL_SERVER_ERROR).json({ code: 'somethingWrong', message: 'Something went wrong' });
  }
}
