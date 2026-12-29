import { Body, Controller, Get, Param, Patch, Post, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { ClearanceService } from './clearance.service.js';
import { CreateClearanceDto } from './dto/create-clearance.dto.js';
import { InspectClearanceDto } from './dto/inspect-clearance.dto.js';

@ApiTags('Clearance')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('clearance')
export class ClearanceController {
  constructor(private readonly service: ClearanceService) {}

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'MAINTENANCE_STAFF')
  @Get('pending')
  pending() {
    return this.service.listPending();
  }

  @Roles('STUDENT', 'ADMIN', 'SUPERVISOR')
  @Post()
  apply(@Body() dto: CreateClearanceDto) {
    return this.service.apply(dto);
  }

  @Roles('ADMIN', 'SUPERVISOR', 'MAINTENANCE_STAFF')
  @Post(':id/inspect')
  inspect(
    @Param('id') id: string,
    @Body() dto: InspectClearanceDto,
    @Req() req: { user: { userId: string } },
  ) {
    return this.service.inspect(id, req.user.userId, dto);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Patch(':id/approve')
  approve(
    @Param('id') id: string,
    @Body() body: { inspectionPassed: boolean },
    @Req() req: { user: { userId: string } },
  ) {
    return this.service.approve(id, Boolean(body.inspectionPassed), req.user.userId);
  }
}
