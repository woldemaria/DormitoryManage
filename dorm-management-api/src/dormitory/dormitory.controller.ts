import { Body, Controller, Get, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiQuery, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { DormitoryService } from './dormitory.service.js';
import { CreateBuildingDto } from './dto/create-building.dto.js';
import { CreateFloorDto } from './dto/create-floor.dto.js';
import { CreateRoomDto } from './dto/create-room.dto.js';
import { CreateBedDto } from './dto/create-bed.dto.js';

@ApiTags('Dormitory')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('dormitory')
export class DormitoryController {
  constructor(private readonly service: DormitoryService) {}

  @Roles('ADMIN', 'DIRECTOR')
  @Post('buildings')
  createBuilding(@Body() dto: CreateBuildingDto) {
    return this.service.createBuilding(dto);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'ATTENDANCE_OFFICER', 'MAINTENANCE_STAFF')
  @Get('buildings')
  listBuildings() {
    return this.service.listBuildings();
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Post('floors')
  createFloor(@Body() dto: CreateFloorDto) {
    return this.service.createFloor(dto);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'ATTENDANCE_OFFICER', 'MAINTENANCE_STAFF')
  @Get('rooms')
  listRooms() {
    return this.service.listRooms();
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Post('rooms')
  createRoom(@Body() dto: CreateRoomDto) {
    return this.service.createRoom(dto);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Post('beds')
  createBed(@Body() dto: CreateBedDto) {
    return this.service.createBed(dto);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'ATTENDANCE_OFFICER')
  @Get('availability')
  @ApiQuery({ name: 'buildingId', required: false })
  availability(@Query('buildingId') buildingId?: string) {
    return this.service.availabilitySummary(buildingId);
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'MAINTENANCE_STAFF')
  @Patch('beds/:bedId/status')
  updateBedStatus(
    @Param('bedId') bedId: string,
    @Body() body: { status: 'AVAILABLE' | 'OCCUPIED' | 'MAINTENANCE' | 'RESERVED' },
  ) {
    return this.service.updateBedStatus(bedId, body.status);
  }
}
