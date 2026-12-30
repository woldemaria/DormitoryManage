import { Type } from 'class-transformer';
import {
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
  MinLength,
} from 'class-validator';

export type BuildingStatus = 'ACTIVE' | 'INACTIVE' | 'MAINTENANCE';
export type FloorStatus = 'ACTIVE' | 'INACTIVE' | 'MAINTENANCE';
export type RoomStatus =
  | 'ACTIVE'
  | 'AVAILABLE'
  | 'PARTIALLY_OCCUPIED'
  | 'FULL'
  | 'RESERVED'
  | 'MAINTENANCE'
  | 'INACTIVE';
export type BedStatus =
  'AVAILABLE' | 'OCCUPIED' | 'RESERVED' | 'MAINTENANCE' | 'INACTIVE';
export type AssetCondition =
  'NEW' | 'GOOD' | 'FAIR' | 'DAMAGED' | 'UNDER_MAINTENANCE' | 'UNUSABLE';
export type MaintenanceStatus =
  | 'REPORTED'
  | 'PENDING'
  | 'ASSIGNED'
  | 'IN_PROGRESS'
  | 'COMPLETED'
  | 'REJECTED';

export class UpdateBuildingDto {
  @IsOptional()
  @IsString()
  @MinLength(2)
  @MaxLength(100)
  name?: string;

  @IsOptional()
  @IsString()
  @MaxLength(20)
  code?: string;

  @IsOptional()
  @IsString()
  @MaxLength(120)
  campus?: string;

  @IsOptional()
  @IsString()
  @MaxLength(40)
  buildingType?: string;

  @IsOptional()
  @IsIn(['MALE', 'FEMALE', 'MIXED'])
  gender?: 'MALE' | 'FEMALE' | 'MIXED';

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  @Max(60)
  numberOfFloors?: number;

  @IsOptional()
  @IsString()
  description?: string;

  @IsOptional()
  @IsString()
  imageUrl?: string;

  @IsOptional()
  @IsIn(['ACTIVE', 'INACTIVE', 'MAINTENANCE'])
  status?: BuildingStatus;

  @IsOptional()
  @IsBoolean()
  isActive?: boolean;

  @IsOptional()
  @IsBoolean()
  isAccessible?: boolean;

  @IsOptional()
  supervisorId?: string;
}

export class UpdateFloorDto {
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  @Max(100)
  number?: number;

  @IsOptional()
  @IsString()
  @MaxLength(80)
  name?: string;

  @IsOptional()
  @IsIn(['ACTIVE', 'INACTIVE', 'MAINTENANCE'])
  status?: FloorStatus;
}

export class UpdateRoomDto {
  @IsOptional()
  @IsString()
  @MaxLength(30)
  roomNumber?: string;

  @IsOptional()
  @IsString()
  @MaxLength(80)
  name?: string;

  @IsOptional()
  @IsString()
  @MaxLength(40)
  roomType?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(20)
  capacity?: number;

  @IsOptional()
  @IsIn(['MALE', 'FEMALE', 'MIXED'])
  genderRestriction?: 'MALE' | 'FEMALE' | 'MIXED';

  @IsOptional()
  @IsString()
  description?: string;

  @IsOptional()
  @IsString()
  imageUrl?: string;

  @IsOptional()
  @IsIn([
    'ACTIVE',
    'AVAILABLE',
    'PARTIALLY_OCCUPIED',
    'FULL',
    'RESERVED',
    'MAINTENANCE',
    'INACTIVE',
  ])
  status?: RoomStatus;

  @IsOptional()
  @IsBoolean()
  isAccessible?: boolean;

  @IsOptional()
  @IsString()
  specialNeeds?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  @Max(100)
  priority?: number;
}

export class GenerateBedsDto {
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(20)
  count?: number;

  @IsOptional()
  @IsString()
  @MaxLength(40)
  bedType?: string;

  @IsOptional()
  @IsBoolean()
  accessible?: boolean;
}

export class UpdateBedDto {
  @IsOptional()
  @IsString()
  @MaxLength(30)
  bedNumber?: string;

  @IsOptional()
  @IsString()
  @MaxLength(40)
  bedType?: string;

  @IsOptional()
  @IsIn(['AVAILABLE', 'OCCUPIED', 'RESERVED', 'MAINTENANCE', 'INACTIVE'])
  status?: BedStatus;

  @IsOptional()
  @IsIn(['NONE', 'PENDING', 'IN_PROGRESS', 'COMPLETED'])
  maintenanceStatus?: string;

  @IsOptional()
  @IsString()
  maintenanceNotes?: string;

  @IsOptional()
  @IsBoolean()
  isAccessible?: boolean;

  @IsOptional()
  @IsString()
  notes?: string;
}

export class AssignSupervisorDto {
  @IsUUID()
  supervisorId!: string;
}

export class CreateAssetDto {
  @IsString()
  @MinLength(2)
  @MaxLength(120)
  assetName!: string;

  @IsString()
  @MinLength(2)
  @MaxLength(60)
  assetCode!: string;

  @IsString()
  @IsIn(['BEDROOM_FURNITURE', 'ELECTRICAL_EQUIPMENT', 'OTHER_FACILITIES'])
  category!: string;

  @IsOptional()
  @IsString()
  @MaxLength(80)
  assetType?: string;

  @IsOptional()
  @IsUUID()
  buildingId?: string;

  @IsOptional()
  @IsUUID()
  floorId?: string;

  @IsOptional()
  @IsUUID()
  roomId?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(10000)
  quantity?: number;

  @IsOptional()
  @IsIn(['NEW', 'GOOD', 'FAIR', 'DAMAGED', 'UNDER_MAINTENANCE', 'UNUSABLE'])
  condition?: AssetCondition;

  @IsOptional()
  @IsString()
  purchaseDate?: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  purchasePrice?: number;

  @IsOptional()
  @IsString()
  @MaxLength(160)
  supplier?: string;

  @IsOptional()
  @IsString()
  warrantyInformation?: string;

  @IsOptional()
  @IsString()
  description?: string;

  @IsOptional()
  @IsString()
  imageUrl?: string;

  @IsOptional()
  @IsIn(['ACTIVE', 'IN_STORAGE', 'RETIRED', 'DISPOSED'])
  status?: string;
}

export class UpdateAssetDto {
  @IsOptional()
  @IsString()
  @MinLength(2)
  @MaxLength(120)
  assetName?: string;

  @IsOptional()
  @IsString()
  @MaxLength(60)
  assetCode?: string;

  @IsOptional()
  @IsString()
  @MaxLength(80)
  assetType?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(10000)
  quantity?: number;

  @IsOptional()
  @IsIn(['NEW', 'GOOD', 'FAIR', 'DAMAGED', 'UNDER_MAINTENANCE', 'UNUSABLE'])
  condition?: AssetCondition;

  @IsOptional()
  @IsString()
  purchaseDate?: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  purchasePrice?: number;

  @IsOptional()
  @IsString()
  @MaxLength(160)
  supplier?: string;

  @IsOptional()
  @IsString()
  warrantyInformation?: string;

  @IsOptional()
  @IsString()
  description?: string;

  @IsOptional()
  @IsString()
  imageUrl?: string;

  @IsOptional()
  @IsIn(['ACTIVE', 'IN_STORAGE', 'RETIRED', 'DISPOSED'])
  status?: string;

  @IsOptional()
  @IsString()
  notes?: string;
}

export class MoveAssetDto {
  @IsOptional()
  @IsUUID()
  buildingId?: string;

  @IsOptional()
  @IsUUID()
  floorId?: string;

  @IsOptional()
  @IsUUID()
  roomId?: string;

  @IsOptional()
  @IsString()
  notes?: string;
}

export class UpdateAssetConditionDto {
  @IsIn(['NEW', 'GOOD', 'FAIR', 'DAMAGED', 'UNDER_MAINTENANCE', 'UNUSABLE'])
  condition!: AssetCondition;

  @IsOptional()
  @IsString()
  notes?: string;
}

export class CreateMaintenanceRequestDto {
  @IsOptional()
  @IsUUID()
  buildingId?: string;

  @IsOptional()
  @IsUUID()
  floorId?: string;

  @IsOptional()
  @IsUUID()
  roomId?: string;

  @IsOptional()
  @IsUUID()
  bedId?: string;

  @IsOptional()
  @IsUUID()
  assetId?: string;

  @IsOptional()
  @IsString()
  @MaxLength(160)
  title?: string;

  @IsOptional()
  @IsString()
  category?: string;

  @IsOptional()
  @IsIn(['LOW', 'MEDIUM', 'HIGH', 'URGENT'])
  priority?: string;

  @IsString()
  description!: string;

  @IsOptional()
  @IsString()
  beforeImageUrl?: string;
}

export class UpdateMaintenanceRequestDto {
  @IsOptional()
  @IsIn([
    'REPORTED',
    'PENDING',
    'ASSIGNED',
    'IN_PROGRESS',
    'COMPLETED',
    'REJECTED',
  ])
  status?: MaintenanceStatus;

  @IsOptional()
  @IsString()
  @MaxLength(120)
  technicianName?: string;

  @IsOptional()
  assignedTo?: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  estimatedCost?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  actualCost?: number;

  @IsOptional()
  @IsString()
  repairDescription?: string;

  @IsOptional()
  @IsString()
  maintenanceDate?: string;

  @IsOptional()
  @IsString()
  beforeImageUrl?: string;

  @IsOptional()
  @IsString()
  afterImageUrl?: string;

  @IsOptional()
  @IsString()
  rejectionReason?: string;

  @IsOptional()
  @IsIn(['LOW', 'MEDIUM', 'HIGH', 'URGENT'])
  priority?: string;
}

export class CreateAssetCategoryDto {
  @IsString()
  @MinLength(2)
  @MaxLength(40)
  code!: string;

  @IsString()
  @MinLength(2)
  @MaxLength(80)
  name!: string;
}
