import { Module } from '@nestjs/common';
import { AttendanceController } from './attendance.controller.js';
import { AttendanceService } from './attendance.service.js';
import { AttendanceLifecycleController } from './attendance-lifecycle.controller.js';
import { AttendanceLifecycleService } from './attendance-lifecycle.service.js';

@Module({
  controllers: [AttendanceController, AttendanceLifecycleController],
  providers: [AttendanceService, AttendanceLifecycleService],
  exports: [AttendanceService, AttendanceLifecycleService],
})
export class AttendanceModule {}
