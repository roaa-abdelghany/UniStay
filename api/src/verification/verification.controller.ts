import {
  Body, Controller, Get, Inject, Param, Post, Put, Query, UploadedFile,
  UseGuards, UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { MailVerified, AuthGuard, Uid } from '../auth/auth';
import { PrivateFilesService, UploadedImage, VerificationUploadGuard } from '../storage/private-files.service';
import { VerificationService } from './verification.service';

const verificationUpload = FileInterceptor('file', { limits: { fileSize: 8 * 1024 * 1024 - 1 } });

@Controller('v1')
@UseGuards(AuthGuard)
export class VerificationController {
  constructor(
    private readonly verification: VerificationService,
    private readonly files: PrivateFilesService,
  ) {}

  @Get('verifications/me')
  own(@Uid() uid?: string) { return this.verification.own(uid); }

  @Get('verifications/enforcement')
  enforced(@Uid() uid?: string) { return this.verification.isEnforced(uid); }

  @Post('verifications/me/documents')
  @UseGuards(VerificationUploadGuard)
  @UseInterceptors(verificationUpload)
  upload(
    @Uid() uid: string | undefined,
    @MailVerified() emailVerified: boolean,
    @UploadedFile() file?: UploadedImage,
  ) {
    return this.files.uploadVerification(uid, emailVerified, file);
  }

  @Put('verifications/me')
  submit(@Uid() uid: string | undefined, @MailVerified() emailVerified: boolean, @Body() body: any) {
    return this.verification.submit(uid, emailVerified, body);
  }

  @Get('admin/verifications')
  list(@Uid() uid: string | undefined, @Query('status') status?: string, @Query('limit') limit?: string) {
    return this.verification.adminList(uid, status, limit === undefined ? undefined : Number(limit));
  }

  @Get('admin/verifications/counts')
  counts(@Uid() uid?: string) { return this.verification.adminCounts(uid); }

  @Get('admin/verifications/document-url')
  documentUrl(@Uid() uid: string | undefined, @Query('path') path?: string) {
    return this.files.verificationUrl(uid, path ?? '');
  }

  @Get('admin/verifications/:userId/flags')
  flags(@Uid() uid: string | undefined, @Param('userId') userId: string) {
    return this.verification.flags(uid, userId);
  }

  @Post('admin/verifications/:userId/decision')
  decide(@Uid() uid: string | undefined, @Param('userId') userId: string, @Body() body: any) {
    return this.verification.decide(uid, userId, body);
  }

  @Put('admin/verifications/enforcement')
  setEnforced(@Uid() uid: string | undefined, @Body() body: any) {
    return this.verification.setEnforced(uid, body?.enforced);
  }
}
