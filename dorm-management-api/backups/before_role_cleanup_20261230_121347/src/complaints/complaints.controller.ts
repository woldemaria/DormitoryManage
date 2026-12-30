import { Body, Controller, Get, Param, Patch, Post, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles, UserRole } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { CreateComplaintDto } from './dto/create-complaint.dto.js';
import { ResolveComplaintDto } from './dto/resolve-complaint.dto.js';
import { ComplaintsService } from './complaints.service.js';

@ApiTags('Complaints')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('complaints')
export class ComplaintsController {
  constructor(private readonly service: ComplaintsService) {}

  @Roles('STUDENT', 'ADMIN', 'SUPERVISOR')
  @Post()
  create(@Body() dto: CreateComplaintDto) {
    return this.service.create(dto);
  }

  @Roles('STUDENT', 'ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  @Get()
  list(@Req() req: { user: { userId?: string; sub?: string; id?: string; role: UserRole } }) {
    const userId = req.user?.userId ?? req.user?.sub ?? req.user?.id;
    return this.service.list(userId, req.user?.role);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Patch(':id/resolve')
  resolve(@Param('id') id: string, @Body() dto: ResolveComplaintDto) {
    return this.service.resolve(id, dto);
  }
}
