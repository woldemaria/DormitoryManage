import { Body, Controller, Get, Param, Patch, Post, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { CreateLeaveDto } from './dto/create-leave.dto.js';
import { ReviewLeaveDto } from './dto/review-leave.dto.js';
import { LeavesService } from './leaves.service.js';

@ApiTags('Leaves')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('leaves')
export class LeavesController {
  constructor(private readonly service: LeavesService) {}

  @Roles('STUDENT', 'ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Post()
  apply(@Body() dto: CreateLeaveDto) {
    return this.service.apply(dto);
  }

  @Roles('STUDENT', 'ADMIN', 'DIRECTOR', 'SUPERVISOR', 'ATTENDANCE_OFFICER')
  @Get()
  list(@Req() req: { user: { userId: string; role: string } }) {
    return this.service.list(req.user.userId, req.user.role);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Patch(':id/status')
  reviewStatus(
    @Param('id') id: string,
    @Body() dto: ReviewLeaveDto,
    @Req() req: { user: { userId: string } },
  ) {
    return this.service.review(id, req.user.userId, dto);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Patch(':id/review')
  review(
    @Param('id') id: string,
    @Body() dto: ReviewLeaveDto,
    @Req() req: { user: { userId: string } },
  ) {
    return this.service.review(id, req.user.userId, dto);
  }

  @Roles('ADMIN', 'SUPERVISOR', 'ATTENDANCE_OFFICER')
  @Patch(':id/return')
  markReturned(@Param('id') id: string) {
    return this.service.markReturned(id);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'ATTENDANCE_OFFICER')
  @Get('overdue')
  overdue() {
    return this.service.overdueReturns();
  }
}
