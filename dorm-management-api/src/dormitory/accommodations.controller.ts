import {
  BadRequestException,
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Put,
  Query,
  Req,
  Res,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import {
  ApiBearerAuth,
  ApiOperation,
  ApiQuery,
  ApiTags,
} from '@nestjs/swagger';
import type { Response } from 'express';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { AccommodationsService } from './accommodations.service.js';
import { AssetsService } from './assets.service.js';
import { AllocationReportService } from '../allocations/allocation-report.service.js';
import {
  buildXlsxBuffer,
  buildCsvBuffer,
} from '../import-export/import-export.service.js';
import {
  AssignSupervisorDto,
  CreateAssetCategoryDto,
  CreateAssetDto,
  GenerateBedsDto,
  MoveAssetDto,
  UpdateAssetConditionDto,
  UpdateAssetDto,
  UpdateBedDto,
  UpdateBuildingDto,
  UpdateFloorDto,
  UpdateRoomDto,
} from './dto/accommodation.dto.js';

type AuthedReq = { user: { userId: string; role: string } };

const num = (v?: string): number | undefined => {
  if (v === undefined || v === '') return undefined;
  const n = Number(v);
  return Number.isFinite(n) ? n : undefined;
};

@ApiTags('Accommodations')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('accommodations')
export class AccommodationsController {
  constructor(
    private readonly service: AccommodationsService,
    private readonly assets: AssetsService,
    private readonly reporter: AllocationReportService,
  ) {}

  // =========================================================================
  // BUILDINGS
  // =========================================================================

  @Post('buildings')
  @Roles('ADMIN', 'DIRECTOR')
  @ApiOperation({ summary: 'Create a building' })
  createBuilding(@Body() body: Record<string, unknown>, @Req() req: AuthedReq) {
    return this.service.createBuilding(body, req.user);
  }

  @Get('buildings')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  @ApiQuery({ name: 'search', required: false })
  @ApiQuery({ name: 'status', required: false })
  @ApiQuery({ name: 'campus', required: false })
  @ApiQuery({ name: 'gender', required: false })
  @ApiQuery({ name: 'page', required: false })
  @ApiQuery({ name: 'limit', required: false })
  @ApiQuery({ name: 'sortBy', required: false })
  @ApiQuery({ name: 'sortOrder', required: false })
  listBuildings(
    @Req() req: AuthedReq,
    @Query('search') search?: string,
    @Query('status') status?: string,
    @Query('campus') campus?: string,
    @Query('gender') gender?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('sortBy') sortBy?: string,
    @Query('sortOrder') sortOrder?: string,
  ) {
    return this.service.listBuildings(req.user, {
      search,
      status,
      campus,
      gender,
      page: num(page),
      limit: num(limit),
      sortBy,
      sortOrder,
    });
  }

  @Get('buildings/stats')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  buildingStats(@Req() req: AuthedReq) {
    return this.service.buildingStats(req.user);
  }

  @Get('buildings/:buildingId')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  buildingDetails(
    @Param('buildingId') buildingId: string,
    @Req() req: AuthedReq,
  ) {
    return this.service.getBuildingDetails(buildingId, req.user);
  }

  @Patch('buildings/:buildingId')
  @Roles('ADMIN', 'DIRECTOR')
  updateBuilding(
    @Param('buildingId') buildingId: string,
    @Body() dto: UpdateBuildingDto,
    @Req() req: AuthedReq,
  ) {
    return this.service.updateBuilding(buildingId, dto, req.user);
  }

  @Put('buildings/:buildingId/supervisor')
  @Roles('ADMIN', 'DIRECTOR')
  assignSupervisor(
    @Param('buildingId') buildingId: string,
    @Body() dto: AssignSupervisorDto,
    @Req() req: AuthedReq,
  ) {
    return this.service.assignSupervisor(
      buildingId,
      dto.supervisorId,
      req.user,
    );
  }

  @Delete('buildings/:buildingId')
  @Roles('ADMIN', 'DIRECTOR')
  deleteBuilding(
    @Param('buildingId') buildingId: string,
    @Req() req: AuthedReq,
  ) {
    return this.service.deleteBuilding(buildingId, req.user);
  }

  @Get('buildings/:buildingId/structure')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  @ApiOperation({ summary: 'Floor → Room → Bed visualization structure' })
  buildingStructure(
    @Param('buildingId') buildingId: string,
    @Req() req: AuthedReq,
  ) {
    return this.service.getBuildingStructure(buildingId, req.user);
  }

  @Get('campus-overview')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  campusOverview(@Req() req: AuthedReq) {
    return this.service.getCampusOverview(req.user);
  }

  // =========================================================================
  // FLOORS
  // =========================================================================

  @Get('floors')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  listFloors(@Req() req: AuthedReq, @Query('buildingId') buildingId?: string) {
    return this.service.listFloors(req.user, buildingId);
  }

  @Post('floors')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  createFloor(@Body() body: Record<string, unknown>, @Req() req: AuthedReq) {
    const buildingId = String(body['buildingId'] ?? '').trim();
    const number = Number(body['number']);
    if (!buildingId) throw new BadRequestException('buildingId is required');
    if (!Number.isInteger(number) || number < 0) {
      throw new BadRequestException(
        'floor number must be a non-negative integer',
      );
    }
    return this.service.createFloor(
      {
        buildingId,
        number,
        name: body['name'] ? String(body['name']) : undefined,
        status: body['status'] ? String(body['status']) : undefined,
      },
      req.user,
    );
  }

  @Patch('floors/:floorId')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  updateFloor(
    @Param('floorId') floorId: string,
    @Body() dto: UpdateFloorDto,
    @Req() req: AuthedReq,
  ) {
    return this.service.updateFloor(floorId, dto, req.user);
  }

  @Delete('floors/:floorId')
  @Roles('ADMIN', 'DIRECTOR')
  deleteFloor(@Param('floorId') floorId: string, @Req() req: AuthedReq) {
    return this.service.deleteFloor(floorId, req.user);
  }

  // =========================================================================
  // ROOMS
  // =========================================================================

  @Get('rooms')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  @ApiQuery({ name: 'search', required: false })
  @ApiQuery({ name: 'buildingId', required: false })
  @ApiQuery({ name: 'floorId', required: false })
  @ApiQuery({ name: 'status', required: false })
  @ApiQuery({ name: 'roomType', required: false })
  @ApiQuery({ name: 'gender', required: false })
  @ApiQuery({ name: 'minCapacity', required: false })
  @ApiQuery({ name: 'maxCapacity', required: false })
  @ApiQuery({ name: 'page', required: false })
  @ApiQuery({ name: 'limit', required: false })
  @ApiQuery({ name: 'sortBy', required: false })
  @ApiQuery({ name: 'sortOrder', required: false })
  listRooms(
    @Req() req: AuthedReq,
    @Query('search') search?: string,
    @Query('buildingId') buildingId?: string,
    @Query('floorId') floorId?: string,
    @Query('status') status?: string,
    @Query('roomType') roomType?: string,
    @Query('gender') gender?: string,
    @Query('minCapacity') minCapacity?: string,
    @Query('maxCapacity') maxCapacity?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('sortBy') sortBy?: string,
    @Query('sortOrder') sortOrder?: string,
  ) {
    return this.service.listRooms(req.user, {
      search,
      buildingId,
      floorId,
      status,
      roomType,
      gender,
      minCapacity: num(minCapacity),
      maxCapacity: num(maxCapacity),
      page: num(page),
      limit: num(limit),
      sortBy,
      sortOrder,
    });
  }

  @Post('rooms')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  createRoom(@Body() body: Record<string, unknown>, @Req() req: AuthedReq) {
    return this.service.createRoom(body, req.user);
  }

  @Get('rooms/:roomId')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  roomDetails(@Param('roomId') roomId: string, @Req() req: AuthedReq) {
    return this.service.getRoomDetails(roomId, req.user);
  }

  @Patch('rooms/:roomId')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  updateRoom(
    @Param('roomId') roomId: string,
    @Body() dto: UpdateRoomDto,
    @Req() req: AuthedReq,
  ) {
    return this.service.updateRoom(roomId, dto, req.user);
  }

  @Delete('rooms/:roomId')
  @Roles('ADMIN', 'DIRECTOR')
  deleteRoom(@Param('roomId') roomId: string, @Req() req: AuthedReq) {
    return this.service.deleteRoom(roomId, req.user);
  }

  @Post('rooms/:roomId/generate-beds')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @ApiOperation({ summary: 'Create beds in a room up to its capacity' })
  generateBeds(
    @Param('roomId') roomId: string,
    @Body() dto: GenerateBedsDto,
    @Req() req: AuthedReq,
  ) {
    return this.service.generateBeds(roomId, dto, req.user);
  }

  // =========================================================================
  // BEDS
  // =========================================================================

  @Get('beds')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  listBeds(
    @Req() req: AuthedReq,
    @Query('buildingId') buildingId?: string,
    @Query('floorId') floorId?: string,
    @Query('roomId') roomId?: string,
    @Query('status') status?: string,
    @Query('bedType') bedType?: string,
    @Query('search') search?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    return this.service.listBeds(req.user, {
      buildingId,
      floorId,
      roomId,
      status,
      bedType,
      search,
      page: num(page),
      limit: num(limit),
    });
  }

  @Post('beds')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  createBed(@Body() body: Record<string, unknown>, @Req() req: AuthedReq) {
    return this.service.createBed(body, req.user);
  }

  @Get('beds/:bedId')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  bedDetails(@Param('bedId') bedId: string, @Req() req: AuthedReq) {
    return this.service.getBedDetails(bedId, req.user);
  }

  @Patch('beds/:bedId')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  updateBed(
    @Param('bedId') bedId: string,
    @Body() dto: UpdateBedDto,
    @Req() req: AuthedReq,
  ) {
    return this.service.updateBed(bedId, dto, req.user);
  }

  @Delete('beds/:bedId')
  @Roles('ADMIN', 'DIRECTOR')
  deleteBed(@Param('bedId') bedId: string, @Req() req: AuthedReq) {
    return this.service.deleteBed(bedId, req.user);
  }

  @Post('beds/:bedId/release')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @ApiOperation({
    summary: 'Release the bed by cancelling its active allocation',
  })
  releaseBed(
    @Param('bedId') bedId: string,
    @Body() body: { reason?: string },
    @Req() req: AuthedReq,
  ) {
    return this.service.releaseBed(bedId, req.user, body?.reason);
  }

  // =========================================================================
  // VISUALIZATION + REPORTS
  // =========================================================================

  @Get('occupancy-report')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  occupancyReport(
    @Req() req: AuthedReq,
    @Query('buildingId') buildingId?: string,
  ) {
    return this.service.occupancyReport(req.user, buildingId);
  }

  @Get('occupancy-report/xlsx')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  async occupancyReportXlsx(
    @Req() req: AuthedReq,
    @Res() res: Response,
    @Query('buildingId') buildingId?: string,
  ) {
    const report = await this.service.occupancyReport(req.user, buildingId);
    const rows = report.buildings.map((b) => ({
      building: b.code,
      name: b.name,
      campus: b.campus ?? '',
      floors: b.floorCount,
      rooms: b.roomCount,
      total_beds: b.totalBeds,
      occupied: b.occupiedBeds,
      available: b.availableBeds,
      reserved: b.reservedBeds,
      maintenance: b.maintenanceBeds,
      occupancy_percent: b.occupancyPercentage,
    }));
    const buffer = await buildXlsxBuffer(
      'Occupancy Report',
      [
        'building',
        'name',
        'campus',
        'floors',
        'rooms',
        'total_beds',
        'occupied',
        'available',
        'reserved',
        'maintenance',
        'occupancy_percent',
      ],
      rows,
    );
    res.set({
      'Content-Type':
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'Content-Disposition': 'attachment; filename="occupancy-report.xlsx"',
    });
    res.send(buffer);
  }

  @Get('occupancy-report/csv')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  async occupancyReportCsv(
    @Req() req: AuthedReq,
    @Res() res: Response,
    @Query('buildingId') buildingId?: string,
  ) {
    const report = await this.service.occupancyReport(req.user, buildingId);
    const rows = report.buildings.map((b) => ({
      building: b.code,
      name: b.name,
      campus: b.campus ?? '',
      floors: b.floorCount,
      rooms: b.roomCount,
      total_beds: b.totalBeds,
      occupied: b.occupiedBeds,
      available: b.availableBeds,
      reserved: b.reservedBeds,
      maintenance: b.maintenanceBeds,
      occupancy_percent: b.occupancyPercentage,
    }));
    const buffer = buildCsvBuffer(
      [
        'building',
        'name',
        'campus',
        'floors',
        'rooms',
        'total_beds',
        'occupied',
        'available',
        'reserved',
        'maintenance',
        'occupancy_percent',
      ],
      rows,
    );
    res.set({
      'Content-Type': 'text/csv; charset=utf-8',
      'Content-Disposition': 'attachment; filename="occupancy-report.csv"',
    });
    res.send(buffer);
  }

  // =========================================================================
  // FURNITURE / ASSETS
  // =========================================================================

  @Get('asset-categories')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  listCategories() {
    return this.assets.listCategories();
  }

  @Post('asset-categories')
  @Roles('ADMIN', 'DIRECTOR')
  createCategory(@Body() dto: CreateAssetCategoryDto, @Req() req: AuthedReq) {
    return this.assets.createCategory(dto, req.user);
  }

  @Get('assets')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  @ApiQuery({ name: 'search', required: false })
  @ApiQuery({ name: 'category', required: false })
  @ApiQuery({ name: 'condition', required: false })
  @ApiQuery({ name: 'status', required: false })
  @ApiQuery({ name: 'buildingId', required: false })
  @ApiQuery({ name: 'roomId', required: false })
  @ApiQuery({ name: 'assetType', required: false })
  @ApiQuery({ name: 'page', required: false })
  @ApiQuery({ name: 'limit', required: false })
  listAssets(
    @Req() req: AuthedReq,
    @Query('search') search?: string,
    @Query('category') category?: string,
    @Query('condition') condition?: string,
    @Query('status') status?: string,
    @Query('buildingId') buildingId?: string,
    @Query('floorId') floorId?: string,
    @Query('roomId') roomId?: string,
    @Query('assetType') assetType?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('sortBy') sortBy?: string,
    @Query('sortOrder') sortOrder?: string,
  ) {
    return this.assets.listAssets(req.user, {
      search,
      category,
      condition,
      status,
      buildingId,
      floorId,
      roomId,
      assetType,
      page: num(page),
      limit: num(limit),
      sortBy,
      sortOrder,
    });
  }

  @Get('assets/stats')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  inventoryStats(
    @Req() req: AuthedReq,
    @Query('buildingId') buildingId?: string,
  ) {
    return this.assets.inventoryStats(req.user, buildingId);
  }

  @Post('assets')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  createAsset(@Body() dto: CreateAssetDto, @Req() req: AuthedReq) {
    return this.assets.createAsset(dto, req.user);
  }

  @Get('assets/:assetId')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  assetDetails(@Param('assetId') assetId: string, @Req() req: AuthedReq) {
    return this.assets.getAssetDetails(assetId, req.user);
  }

  @Patch('assets/:assetId')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  updateAsset(
    @Param('assetId') assetId: string,
    @Body() dto: UpdateAssetDto,
    @Req() req: AuthedReq,
  ) {
    return this.assets.updateAsset(assetId, dto, req.user);
  }

  @Delete('assets/:assetId')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  deleteAsset(@Param('assetId') assetId: string, @Req() req: AuthedReq) {
    return this.assets.deleteAsset(assetId, req.user);
  }

  @Post('assets/:assetId/move')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @ApiOperation({ summary: 'Move an asset to another building/floor/room' })
  moveAsset(
    @Param('assetId') assetId: string,
    @Body() dto: MoveAssetDto,
    @Req() req: AuthedReq,
  ) {
    return this.assets.moveAsset(assetId, dto, req.user);
  }

  @Post('assets/:assetId/condition')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  updateAssetCondition(
    @Param('assetId') assetId: string,
    @Body() dto: UpdateAssetConditionDto,
    @Req() req: AuthedReq,
  ) {
    return this.assets.updateCondition(assetId, dto, req.user);
  }

  @Get('assets/report/xlsx')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  async assetsReportXlsx(
    @Req() req: AuthedReq,
    @Res() res: Response,
    @Query('buildingId') buildingId?: string,
  ) {
    const rows = await this.assets.inventoryReportRows(req.user, buildingId);
    const buffer = await buildXlsxBuffer(
      'Furniture & Equipment Inventory',
      [
        'asset_code',
        'asset_name',
        'category',
        'category_name',
        'asset_type',
        'quantity',
        'condition',
        'status',
        'building_code',
        'building_name',
        'floor_number',
        'room_number',
        'purchase_date',
        'purchase_price',
        'supplier',
        'warranty_information',
      ],
      rows,
    );
    res.set({
      'Content-Type':
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'Content-Disposition': 'attachment; filename="furniture-inventory.xlsx"',
    });
    res.send(buffer);
  }

  @Get('assets/report/csv')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  async assetsReportCsv(
    @Req() req: AuthedReq,
    @Res() res: Response,
    @Query('buildingId') buildingId?: string,
  ) {
    const rows = await this.assets.inventoryReportRows(req.user, buildingId);
    const buffer = buildCsvBuffer(
      [
        'asset_code',
        'asset_name',
        'category',
        'category_name',
        'asset_type',
        'quantity',
        'condition',
        'status',
        'building_code',
        'building_name',
        'floor_number',
        'room_number',
        'purchase_date',
        'purchase_price',
        'supplier',
        'warranty_information',
      ],
      rows,
    );
    res.set({
      'Content-Type': 'text/csv; charset=utf-8',
      'Content-Disposition': 'attachment; filename="furniture-inventory.csv"',
    });
    res.send(buffer);
  }

  @Get('assets/report/pdf')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR', 'PROCTOR')
  async assetsReportPdf(
    @Req() req: AuthedReq,
    @Res() res: Response,
    @Query('buildingId') buildingId?: string,
  ) {
    const rows = await this.assets.inventoryReportRows(req.user, buildingId);
    const lines = [
      'Furniture & Equipment Inventory',
      `Generated: ${new Date().toISOString()}`,
      `Assets: ${rows.length}`,
      '',
      'Code | Name | Category | Qty | Condition | Location',
      '-'.repeat(110),
      ...rows.map((r) =>
        [
          r['asset_code'],
          r['asset_name'],
          r['category'],
          r['quantity'],
          r['condition'],
          [r['building_code'], r['floor_number'], r['room_number']]
            .filter(Boolean)
            .join('/'),
        ]
          .map((v) => String(v ?? '').slice(0, 30))
          .join(' | '),
      ),
    ];
    const pdf = buildSimplePdfBuffer(lines);
    res.set({
      'Content-Type': 'application/pdf',
      'Content-Disposition': 'attachment; filename="furniture-inventory.pdf"',
    });
    res.send(pdf);
  }
}

/** Minimal valid PDF builder (shared with allocation reports). */
function buildSimplePdfBuffer(lines: string[]): Buffer {
  const escape = (text: string) =>
    text.replace(/\\/g, '\\\\').replace(/\(/g, '\\(').replace(/\)/g, '\\)');
  const contentLines: string[] = ['BT', '/F1 8 Tf', '40 810 Td', '12 TL'];
  for (const line of lines) {
    contentLines.push(`(${escape(line.slice(0, 160))}) Tj`);
    contentLines.push('T*');
  }
  contentLines.push('ET');
  const stream = contentLines.join('\n');
  const objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>',
    `<< /Length ${Buffer.byteLength(stream, 'latin1')} >>\nstream\n${stream}\nendstream`,
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  let pdf = '%PDF-1.4\n';
  const offsets: number[] = [];
  objects.forEach((body, index) => {
    offsets.push(Buffer.byteLength(pdf, 'latin1'));
    pdf += `${index + 1} 0 obj\n${body}\nendobj\n`;
  });
  const xrefOffset = Buffer.byteLength(pdf, 'latin1');
  pdf += `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`;
  for (const offset of offsets) {
    pdf += `${String(offset).padStart(10, '0')} 00000 n \n`;
  }
  pdf += `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xrefOffset}\n%%EOF\n`;
  return Buffer.from(pdf, 'latin1');
}

// Keep the multipart imports referenced for future upload endpoints.
export const _multipart = { FileInterceptor, UploadedFile };
