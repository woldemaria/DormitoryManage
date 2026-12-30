import { Module } from '@nestjs/common';
import { AllocationsController } from './allocations.controller.js';
import { AllocationsService } from './allocations.service.js';
import { AutoAllocateService } from './auto-allocate.service.js';

@Module({
  controllers: [AllocationsController],
  providers: [AllocationsService, AutoAllocateService],
  exports: [AllocationsService, AutoAllocateService],
})
export class AllocationsModule {}
