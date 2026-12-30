import { Global, Module } from '@nestjs/common';
import { db, contract } from './db.js';

export const DB_CLIENT = Symbol('DB_CLIENT');
export const DB_CONTRACT = Symbol('DB_CONTRACT');

@Global()
@Module({
  providers: [
    { provide: DB_CLIENT, useValue: db },
    { provide: DB_CONTRACT, useValue: contract },
  ],
  exports: [DB_CLIENT, DB_CONTRACT],
})
export class PrismaModule {}
