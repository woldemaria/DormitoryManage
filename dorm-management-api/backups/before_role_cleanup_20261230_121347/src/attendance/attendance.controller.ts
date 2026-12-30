import { Body, Controller, Get, Param, Post, Query, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiQuery, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles, UserRole } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { AttendanceService } from './attendance.service.js';
import { CreateSessionDto } from './dto/create-session.dto.js';
import { RecordAttendanceDto } from './dto/record-attendance.dto.js';
import { CheckInAttendanceDto } from './dto/check-in-attendance.dto.js';

@ApiTags('Attendance')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('attendance')
export class AttendanceController {
  constructor(private readonly service: AttendanceService) {}

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'ATTENDANCE_OFFICER')
  @Post('sessions')
  createSession(@Body() dto: CreateSessionDto, @Req() req: { user: { userId: string } }) {
    return this.service.createSession(dto, req.user.userId);
  }


  @Roles('ADMIN', 'SUPERVISOR', 'ATTENDANCE_OFFICER')
  @Post('check-in')
  checkIn(
    @Body() dto: CheckInAttendanceDto,
    @Req() req: { user: { userId: string } },
  ) {
    return this.service.checkIn(dto, req.user.userId);
  }

  @Roles('ADMIN', 'SUPERVISOR', 'ATTENDANCE_OFFICER')
  @Post('records')
  record(@Body() dto: RecordAttendanceDto, @Req() req: { user: { userId: string } }) {
    return this.service.record(dto, req.user.userId);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'ATTENDANCE_OFFICER')
  @Post('sessions/:sessionId/detect-absents')
  detectAbsents(@Param('sessionId') sessionId: string) {
    return this.service.detectAbsents(sessionId);
  }

  @Roles('STUDENT', 'ADMIN', 'DIRECTOR', 'SUPERVISOR', 'ATTENDANCE_OFFICER')
  @Get('me')
  me(@Req() req: { user?: { sub?: string; id?: string; userId?: string; role?: UserRole } }) {
    const userId = req.user?.userId ?? req.user?.sub ?? req.user?.id ?? req.user?.userId ?? '';
    return this.service.getMyAttendance(userId);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'ATTENDANCE_OFFICER')
  @Get('report')
  @ApiQuery({ name: 'sessionId', required: false })
  report(@Query('sessionId') sessionId?: string) {
    return this.service.report(sessionId);
  }
}
