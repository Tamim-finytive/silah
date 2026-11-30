import { Injectable, OnModuleInit, OnModuleDestroy, Logger } from '@nestjs/common';
import { PrismaClient } from '@prisma/client';

@Injectable()
export class PrismaService extends PrismaClient implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(PrismaService.name);

  constructor() {
    const url = process.env.DATABASE_URL || process.env.DIRECT_URL;
    if (!url) throw new Error('Set DATABASE_URL or DIRECT_URL for PostgreSQL.');
    super({
      datasources: {
        db: {
          url,
        },
      },
    });
  }

  async onModuleInit() {
    try {
      await this.$connect();
      this.logger.log('Connected to PostgreSQL.');
    } catch (error) {
      this.logger.error('Failed to connect to database during startup:', error);
    }
  }

  async onModuleDestroy() {
    await this.$disconnect();
  }
}
