import {
  IsBoolean,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
} from 'class-validator';
import { Type } from 'class-transformer';

export class AllocateRoomDto {
  @IsOptional()
  @IsString()
  studentId?: string;

  @IsOptional()
  @IsString()
  bedId?: string;

  @IsOptional()
  @IsString()
  academicYearId?: string;

  @IsOptional()
  @IsString()
  room?: string;

  @IsOptional()
  @IsString()
  roomNumber?: string;

  @IsOptional()
  @IsString()
  building?: string;

  @IsOptional()
  @IsString()
  roomType?: string;

  @IsOptional()
  @IsString()
  academicYear?: string;

  @IsOptional()
  @IsString()
  notes?: string;
}

export class TransferRoomDto {
  @IsString()
  studentId!: string;

  @IsString()
  newBedId!: string;

  @IsOptional()
  @IsString()
  reason?: string;

  @IsOptional()
  @IsString()
  notes?: string;

  @IsOptional()
  @IsString()
  transferRequestId?: string;
}

export class TransferRequestDto {
  @IsOptional()
  @IsString()
  studentId?: string;

  @IsOptional()
  @IsString()
  requestedBedId?: string;

  @IsOptional()
  @IsString()
  requestedRoomId?: string;

  @IsOptional()
  @IsString()
  requestedBuildingId?: string;

  @IsOptional()
  @IsString()
  reason?: string;
}

export class ApproveTransferDto {
  @IsOptional()
  @IsString()
  bedId?: string;

  @IsOptional()
  @IsString()
  reason?: string;

  @IsOptional()
  @IsString()
  notes?: string;
}

export class ReasonDto {
  @IsOptional()
  @IsString()
  reason?: string;
}

export class ConfirmBatchDto {
  @IsString()
  batchId!: string;
}

export class StudentEligibilityDto {
  @IsOptional()
  @IsBoolean()
  eligible?: boolean;

  @IsOptional()
  @IsString()
  reason?: string;

  @IsOptional()
  @IsBoolean()
  accessibilityRequired?: boolean;

  @IsOptional()
  @IsBoolean()
  hasDisability?: boolean;

  @IsOptional()
  @IsString()
  specialAccommodation?: string;

  @IsOptional()
  @IsBoolean()
  isReturningStudent?: boolean;

  @IsOptional()
  @IsUUID()
  preferredBuildingId?: string;

  @IsOptional()
  @IsUUID()
  preferredRoomId?: string;
}

export class PriorityRuleDto {
  @IsString()
  key!: string;

  @IsOptional()
  @IsString()
  label?: string;

  @IsNumber()
  weight!: number;

  @IsOptional()
  @IsBoolean()
  enabled?: boolean;
}

export class AllocationPolicyDto {
  @IsOptional()
  @IsBoolean()
  requireEligibility?: boolean;

  @IsOptional()
  @IsBoolean()
  enforceGenderRestrictions?: boolean;

  @IsOptional()
  @IsBoolean()
  enforceAcademicYearRestrictions?: boolean;

  @IsOptional()
  @IsBoolean()
  enforceDepartmentRestrictions?: boolean;

  @IsOptional()
  @IsBoolean()
  enforceAccessibility?: boolean;

  @IsOptional()
  @IsBoolean()
  enforceSpecialAccommodation?: boolean;

  @IsOptional()
  @IsBoolean()
  enforceRoomCapacity?: boolean;

  @IsOptional()
  @IsBoolean()
  requireActiveAccommodation?: boolean;

  @IsOptional()
  @IsBoolean()
  availableBedsOnly?: boolean;

  @IsOptional()
  @IsString()
  ordering?: 'BUILDING_CODE_ASC' | 'PRIORITY_DESC';

  @IsOptional()
  @IsBoolean()
  packRooms?: boolean;
}

export class PreviewAutoAllocateQueryDto {
  @IsOptional()
  @IsString()
  academicYearId?: string;

  @IsOptional()
  @IsString()
  departmentId?: string;

  @IsOptional()
  @IsString()
  gender?: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  yearOfStudy?: number;
}
