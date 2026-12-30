import { Body, Controller, Get, Post, Put, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiQuery, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { UpdateAcademicYearDto } from './dto/update-academic-year.dto.js';
import { SettingsService } from './settings.service.js';

@ApiTags('System Settings & Audit')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('settings')
export class SettingsController {
  constructor(private readonly service: SettingsService) {}

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Get()
  getConfig() {
    return this.service.getConfig();
  }

  @Roles('ADMIN')
  @Put('academic-year')
  upsertAcademicYear(@Body() dto: UpdateAcademicYearDto) {
    return this.service.upsertAcademicYear(dto);
  }

  @Roles('ADMIN', 'DIRECTOR')
  @Get('audit-logs')
  @ApiQuery({ name: 'limit', required: false })
  auditLogs(@Query('limit') limit?: string) {
    return this.service.auditLogs(limit ? Number(limit) : 50);
  }

  @Roles('ADMIN')
  @Post('backup')
  backup() {
    return this.service.backupTrigger();
  }
}
