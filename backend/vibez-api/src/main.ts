import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import { ConsoleLogger } from '@nestjs/common';
import cookieParser from 'cookie-parser';
import { MicroserviceOptions, Transport } from '@nestjs/microservices';
import { type NestExpressApplication } from '@nestjs/platform-express';
import path from 'path';
import { cwd } from 'process';
import express from 'express';
import helmet from 'helmet';

async function bootstrap() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule, {
    logger: new ConsoleLogger({
      colors: true,
      prefix: 'Vibez API',
    }),
  });
  // Caddy runs on the same machine: use the client IP it forwards for rate limits and sessions.
  app.set('trust proxy', 'loopback');
  app.use(helmet());
  app.use('/', express.static(path.join(process.cwd(), 'public')));
  const corsOrigins = process.env.CORS_ORIGINS?.split(',').map((o) => o.trim());
  app.enableCors({ origin: corsOrigins ?? false });
  app.setGlobalPrefix('/api');
  app.use(cookieParser());
  await app.listen(process.env.PORT ?? 3000, () => {
    console.log(`Listening on PORT: ${process.env.PORT}`);
  });
}
bootstrap();