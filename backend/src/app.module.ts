import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { PrismaModule } from './prisma/prisma.module';
import { HealthController } from './health/health.controller';
import { AuthModule } from './auth/auth.module';
import { UsersModule } from './users/users.module';
import { PropertiesModule } from './properties/properties.module';
import { BookingsModule } from './bookings/bookings.module';

@Module({
  imports: [
    JwtModule.register({ global: true, secret: requiredEnv('JWT_SECRET'), signOptions: { expiresIn: '15m' } }),
    PrismaModule,
    AuthModule,
    UsersModule,
    PropertiesModule,
    BookingsModule,
  ],
  controllers: [HealthController],
})
export class AppModule {}

function requiredEnv(name: string): string {
  const v = process.env[name];
  if (!v || v === 'CHANGE_ME') throw new Error(`${name} is not set`);
  return v;
}
