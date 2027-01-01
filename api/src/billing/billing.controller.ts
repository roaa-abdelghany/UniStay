import { Body, Controller, Get, HttpCode, Inject, Param, Post, Put, Query, Res, UploadedFile, UseGuards, UseInterceptors } from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { AuthGuard, MailVerified, Uid } from '../auth/auth';
import { HttpsError } from '../common/errors';
import { PrivateFilesService, ReceiptUploadGuard, UploadedImage } from '../storage/private-files.service';
import { BillingService, Providers } from './billing.service';
import { PROVIDERS } from './store';

const receiptUpload = FileInterceptor('file', { limits: { fileSize: 5 * 1024 * 1024 - 1 } });

/** REST under /v1. The paths mirror the Cloud Functions' callables so the apps can switch one call at a time. */
@Controller('v1')
@UseGuards(AuthGuard)
export class BillingController {
  constructor(
    private readonly billing: BillingService,
    @Inject(PROVIDERS) private readonly providers: Providers,
    private readonly files: PrivateFilesService,
  ) {}

  @Get('billing/catalog')
  catalog(@Uid() uid?: string) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    return this.billing.catalog();
  }

  @Put('billing/catalog')
  setCatalog(@Uid() uid: string | undefined, @Body() body: any) {
    return this.billing.setCatalog(uid, body);
  }

  @Post('billing/orders')
  createOrder(@Uid() uid: string | undefined, @Body() body: any) {
    return this.billing.createOrder(uid, body ?? {});
  }

  @Get('billing/me')
  myBilling(@Uid() uid?: string) {
    return this.billing.myBilling(uid);
  }

  @Get('billing/orders')
  myOrders(@Uid() uid?: string) {
    return this.billing.myOrders(uid);
  }

  @Get('billing/admin/orders')
  allOrders(@Uid() uid: string | undefined, @Query('status') status?: string) {
    return this.billing.allOrders(uid, status);
  }

  @Post('billing/orders/:id/receipt')
  @UseGuards(ReceiptUploadGuard)
  @UseInterceptors(receiptUpload)
  receipt(
    @Uid() uid: string | undefined,
    @MailVerified() emailVerified: boolean,
    @Param('id') id: string,
    @UploadedFile() file?: UploadedImage,
  ) {
    return this.files.uploadReceipt(uid, emailVerified, id, file);
  }

  @Get('billing/receipt-url')
  receiptUrl(@Uid() uid: string | undefined, @Query('path') path?: string) {
    return this.files.receiptUrl(uid, path ?? '');
  }

  @Post('billing/orders/:id/cancel')
  cancel(@Uid() uid: string | undefined, @Param('id') id: string) {
    return this.billing.cancelOrder(uid, { orderId: id });
  }

  @Post('billing/orders/:id/review')
  review(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) {
    return this.billing.reviewOrder(uid, { ...body, orderId: id });
  }

  @Post('billing/orders/:id/pay-online')
  payOnline(@Uid() uid: string | undefined, @Param('id') id: string) {
    return this.billing.startOnlinePayment(uid, { orderId: id });
  }

  @Post('billing/orders/:id/refund')
  refund(@Uid() uid: string | undefined, @Param('id') id: string, @Body() body: any) {
    return this.billing.refundOrder(uid, { ...body, orderId: id });
  }

  @Post('billing/grants')
  grant(@Uid() uid: string | undefined, @Body() body: any) {
    return this.billing.grant(uid, body ?? {});
  }

  @Get('billing/payment-report')
  report(@Uid() uid: string | undefined, @Query('days') days?: string) {
    return this.billing.paymentReport(uid, { days });
  }

  /** Runs the daily upkeep now (an administrator). It also runs by itself every few hours. */
  @Post('admin/billing/upkeep')
  upkeep(@Uid() uid?: string) {
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in first.');
    return this.billing.dailyUpkeep(uid);
  }

  /** Paymob calls this. No sign-in: the signature is the proof. */
  @Post('webhooks/paymob')
  @HttpCode(200)
  async paymob(@Query('hmac') hmac: string, @Body() body: any, @Res() res: any) {
    const provider = this.providers.get('paymob');
    if (!provider) return res.status(503).send('not set up');
    try {
      const r = await this.billing.handleWebhook(provider, { hmac: String(hmac || ''), body });
      return res.status(r.status).send(r.body);
    } catch (e) {
      console.error('paymob callback failed', e);
      return res.status(500).send('try again');
    }
  }
}
