import { Module } from '@nestjs/common';
import { MaintenanceService } from './maintenance.service.js';
import { MaintenanceWorkflowController } from './maintenance-workflow.controller.js';
import { MaintenanceWorkflowService } from './maintenance-workflow.service.js';

@Module({
  controllers: [MaintenanceWorkflowController],
  providers: [MaintenanceService, MaintenanceWorkflowService],
  exports: [MaintenanceService, MaintenanceWorkflowService],
})
export class MaintenanceModule {}