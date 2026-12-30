import {
  BadRequestException,
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiOperation,
  ApiQuery,
  ApiTags,
} from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { MaintenanceWorkflowService } from './maintenance-workflow.service.js';
import {
  CreateMaintenanceRequestDto,
  UpdateMaintenanceRequestDto,
} from '../dormitory/dto/accommodation.dto.js';

type AuthedReq = { user: { userId: string; role: string } };

const toNum = (v?: string): number | undefined => {
  if (v === undefined || v === '') return undefined;
  const n = Number(v);
  return Number.isFinite(n) ? n : undefined;
};

@ApiTags('Maintenance')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('maintenance')
export class MaintenanceWorkflowController {
  constructor(private readonly service: MaintenanceWorkflowService) {}

  @Post()
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR', 'STUDENT')
  @ApiOperation({
    summary: 'Submit a maintenance request (building/room/bed/asset)',
  })
  create(@Body() dto: CreateMaintenanceRequestDto, @Req() req: AuthedReq) {
    const raw = dto as unknown as Record<string, unknown>;
    const description = String(raw['description'] ?? raw['issue'] ?? '').trim();
    if (!description) {
      throw new BadRequestException('description is required');
    }
    return this.service.create(
      { ...dto, description } as CreateMaintenanceRequestDto,
      req.user,
    );
  }

  @Get()
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR', 'STUDENT')
  @ApiQuery({ name: 'status', required: false })
  @ApiQuery({ name: 'priority', required: false })
  @ApiQuery({ name: 'category', required: false })
  @ApiQuery({ name: 'buildingId', required: false })
  @ApiQuery({ name: 'roomId', required: false })
  @ApiQuery({ name: 'assetId', required: false })
  @ApiQuery({ name: 'search', required: false })
  @ApiQuery({ name: 'page', required: false })
  @ApiQuery({ name: 'limit', required: false })
  list(
    @Req() req: AuthedReq,
    @Query('status') status?: string,
    @Query('priority') priority?: string,
    @Query('category') category?: string,
    @Query('buildingId') buildingId?: string,
    @Query('roomId') roomId?: string,
    @Query('assetId') assetId?: string,
    @Query('search') search?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    return this.service.list(req.user, {
      status,
      priority,
      category,
      buildingId,
      roomId,
      assetId,
      search,
      page: toNum(page),
      limit: toNum(limit),
    });
  }

  @Get('stats')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  stats(@Req() req: AuthedReq, @Query('buildingId') buildingId?: string) {
    return this.service.stats(req.user, buildingId);
  }

  @Get(':id')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR', 'STUDENT')
  details(@Param('id') id: string, @Req() req: AuthedReq) {
    return this.service.getDetails(id, req.user);
  }

  @Patch(':id')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  @ApiOperation({
    summary: 'Update status, technician, costs, photos and repair notes',
  })
  async update(
    @Param('id') id: string,
    @Body() dto: UpdateMaintenanceRequestDto,
    @Req() req: AuthedReq,
  ) {
    await this.service.update(id, dto, req.user);
    return this.service.getDetails(id, req.user);
  }

  @Post(':id/assign')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  assign(
    @Param('id') id: string,
    @Body()
    body: {
      technicianName?: string;
      assignedTo?: string;
      estimatedCost?: number;
    },
    @Req() req: AuthedReq,
  ) {
    return this.service.assign(id, body ?? {}, req.user);
  }

  @Post(':id/close')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  @ApiOperation({ summary: 'Close a completed maintenance request' })
  async close(
    @Param('id') id: string,
    @Body()
    body: {
      repairDescription?: string;
      actualCost?: number;
      afterImageUrl?: string;
    },
    @Req() req: AuthedReq,
  ) {
    await this.service.close(id, body ?? {}, req.user);
    return this.service.getDetails(id, req.user);
  }

  /** Legacy routes kept for existing mobile clients. */
  @Patch(':id/status')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  async updateStatusLegacy(
    @Param('id') id: string,
    @Body() body: { status?: string },
    @Req() req: AuthedReq,
  ) {
    const raw = String(body?.status ?? '').toUpperCase();
    const mapped: Record<string, string | undefined> = {
      OPEN: 'REPORTED',
      REPORTED: 'REPORTED',
      PENDING: 'PENDING',
      ASSIGNED: 'ASSIGNED',
      IN_PROGRESS: 'IN_PROGRESS',
      COMPLETED: 'COMPLETED',
      RESOLVED: 'COMPLETED',
      CLOSED: 'COMPLETED',
      CANCELLED: 'REJECTED',
      REJECTED: 'REJECTED',
    };
    const next = mapped[raw];
    if (!next) {
      throw new BadRequestException(
        `Invalid status '${body?.status}'. Allowed: OPEN, IN_PROGRESS, RESOLVED, COMPLETED, CANCELLED, REJECTED`,
      );
    }
    return this.service.update(id, { status: next as never }, req.user);
  }

  @Patch(':id/complete')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  async completeLegacy(@Param('id') id: string, @Req() req: AuthedReq) {
    await this.service.close(id, {}, req.user);
    return this.service.getDetails(id, req.user);
  }

  @Patch(':id/assign-legacy')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  assignLegacy(
    @Param('id') id: string,
    @Body()
    body: { assignedTo?: string; staffId?: string; technicianName?: string },
    @Req() req: AuthedReq,
  ) {
    return this.service.assign(
      id,
      {
        assignedTo: body?.assignedTo ?? body?.staffId,
        technicianName: body?.technicianName,
      },
      req.user,
    );
  }
}
