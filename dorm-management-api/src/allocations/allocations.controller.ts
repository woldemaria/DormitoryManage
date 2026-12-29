import { Body, Controller, Get, Param, Post, Query, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiQuery, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles, UserRole } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { AllocationsService } from './allocations.service.js';
import { AllocateRoomDto } from './dto/allocate-room.dto.js';
import { TransferRoomDto } from './dto/transfer-room.dto.js';
import { BulkImportDto } from './dto/bulk-import-preview.dto.js';

@ApiTags('Allocations')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('allocations')
export class AllocationsController {
  constructor(private readonly service: AllocationsService) {}

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Post()
  allocate(@Body() dto: AllocateRoomDto) {
    return this.service.allocate(dto);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Post('transfer')
  transfer(@Body() dto: TransferRoomDto) {
    return this.service.transfer(dto);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Post('import')
  importBatch(@Body() dto: BulkImportDto, @Req() req: { user: { userId: string } }) {
    return this.service.importBatch(dto, req.user.userId);
  }

    @Roles('STUDENT', 'ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Get('me')
  myAllocation(@Req() req: { user?: { sub?: string; id?: string; userId?: string; role?: UserRole } }) {
    const userId = req.user?.userId ?? req.user?.sub ?? req.user?.id ?? req.user?.userId ?? '';
    return this.service.getMyAllocation(userId);
  }

@Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'ATTENDANCE_OFFICER')
  @Get('summary')
  @ApiQuery({ name: 'academicYearId', required: false })
  summary(@Query('academicYearId') academicYearId?: string) {
    return this.service.summary(academicYearId);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'STUDENT')
  @Get('students/:studentId/history')
  history(@Param('studentId') studentId: string) {
    return this.service.history(studentId);
  }
}
