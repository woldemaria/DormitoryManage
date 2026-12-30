import { Module } from '@nestjs/common';
import { AllocationsController } from './allocations.controller.js';
import { AllocationsService } from './allocations.service.js';
import { AutoAllocateService } from './auto-allocate.service.js';
import { AllocationStatsService } from './allocation-stats.service.js';
import { AllocationReportService } from './allocation-report.service.js';
import { AllocationPolicyEngine } from './allocation-policy.engine.js';

@Module({
  controllers: [AllocationsController],
  providers: [
    AllocationsService,
    AutoAllocateService,
    AllocationStatsService,
    AllocationReportService,
    AllocationPolicyEngine,
  ],
  exports: [
    AllocationsService,
    AutoAllocateService,
    AllocationStatsService,
    AllocationReportService,
  ],
})
export class AllocationsModule {}
