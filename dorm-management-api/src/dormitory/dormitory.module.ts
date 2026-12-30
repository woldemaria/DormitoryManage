import { Module } from '@nestjs/common';
import { DormitoryController } from './dormitory.controller.js';
import { DormitoryService } from './dormitory.service.js';
import { AccommodationsController } from './accommodations.controller.js';
import { AccommodationsService } from './accommodations.service.js';
import { AssetsService } from './assets.service.js';
import { AllocationReportService } from '../allocations/allocation-report.service.js';

@Module({
  controllers: [DormitoryController, AccommodationsController],
  providers: [
    DormitoryService,
    AccommodationsService,
    AssetsService,
    AllocationReportService,
  ],
  exports: [DormitoryService, AccommodationsService, AssetsService],
})
export class DormitoryModule {}
