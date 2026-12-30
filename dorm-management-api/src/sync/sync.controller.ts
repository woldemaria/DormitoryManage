import {
  BadRequestException,
  Body,
  Controller,
  Get,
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
import { Roles, UserRole } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { SyncService, SyncOperationInput } from './sync.service.js';

type AuthedReq = { user: { userId: string; role: UserRole } };

interface PushBody {
  deviceId?: string;
  operations?: SyncOperationInput[];
}

@ApiTags('Sync')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('sync')
export class SyncController {
  constructor(private readonly service: SyncService) {}

  @Post('push')
  @Roles(
    'ADMIN',
    'DIRECTOR',
    'SUPERVISOR',
    'PROCTOR',
    'ATTENDANCE_OFFICER',
    'STUDENT',
  )
  @ApiOperation({
    summary:
      'Apply queued offline operations (idempotent by operationId). Returns per-operation status.',
  })
  push(@Body() body: PushBody, @Req() req: AuthedReq) {
    const operations = body?.operations;
    if (!Array.isArray(operations)) {
      throw new BadRequestException('operations[] is required');
    }
    return this.service.push(operations, req.user, body?.deviceId ?? null);
  }

  @Get('pull')
  @Roles(
    'ADMIN',
    'DIRECTOR',
    'SUPERVISOR',
    'PROCTOR',
    'ATTENDANCE_OFFICER',
    'STUDENT',
  )
  @ApiOperation({
    summary:
      'Pull the data the mobile app needs for its offline cache (scoped by role/building).',
  })
  @ApiQuery({ name: 'since', required: false })
  pull(@Req() req: AuthedReq, @Query('since') since?: string) {
    return this.service.pull(req.user, since);
  }

  @Get('operations')
  @Roles(
    'ADMIN',
    'DIRECTOR',
    'SUPERVISOR',
    'PROCTOR',
    'ATTENDANCE_OFFICER',
    'STUDENT',
  )
  @ApiOperation({
    summary: 'Look up the status of previously submitted operation IDs',
  })
  @ApiQuery({ name: 'ids', required: true })
  operations(@Req() req: AuthedReq, @Query('ids') ids?: string) {
    const list = (ids ?? '')
      .split(',')
      .map((s) => s.trim())
      .filter((s) => s.length > 0)
      .slice(0, 200);
    if (list.length === 0) {
      throw new BadRequestException('ids query parameter is required');
    }
    return this.service.operationStatus(list, req.user);
  }
}
