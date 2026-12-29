import { Body, Controller, Get, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiQuery, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { CreateMaintenanceDto } from './dto/create-maintenance.dto.js';
import { AssignMaintenanceDto } from './dto/assign-maintenance.dto.js';
import { MaintenanceService } from './maintenance.service.js';

@ApiTags('Maintenance')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('maintenance')
export class MaintenanceController {
  constructor(private readonly service: MaintenanceService) {}

  @Roles('STUDENT', 'ADMIN', 'SUPERVISOR')
  @Post()
  create(@Body() dto: CreateMaintenanceDto) {
    return this.service.create(dto);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'MAINTENANCE_STAFF')
  @Get()
  @ApiQuery({ name: 'category', required: false })
  @ApiQuery({ name: 'status', required: false })
  list(@Query('category') category?: string, @Query('status') status?: string) {
    return this.service.list(category, status);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Patch(':id/assign')
  assign(@Param('id') id: string, @Body() dto: AssignMaintenanceDto) {
    return this.service.assign(id, dto);
  }

  @Roles('MAINTENANCE_STAFF', 'SUPERVISOR', 'ADMIN')
  @Patch(':id/complete')
  complete(@Param('id') id: string) {
    return this.service.complete(id);
  }
}
