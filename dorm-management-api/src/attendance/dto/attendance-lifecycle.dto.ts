import { Type } from 'class-transformer';
import {
  ArrayMaxSize,
  IsArray,
  IsBoolean,
  IsDateString,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
  MinLength,
} from 'class-validator';

export type SessionStatus =
  'SCHEDULED' | 'OPEN' | 'CLOSED' | 'FINALIZED' | 'CANCELLED';

export type AttendanceType = 'MORNING' | 'EVENING' | 'NIGHT' | 'CUSTOM';

export type AttendanceStatus = 'PRESENT' | 'ABSENT' | 'LATE' | 'EXCUSED';

export type MissingResolution = 'ABSENT' | 'EXCUSED' | 'OVERRIDE';

export class CreateAttendanceSessionDto {
  @IsString()
  @MinLength(2)
  @MaxLength(160)
  title!: string;

  @IsDateString()
  attendanceDate!: string;

  @IsString()
  @MaxLength(20)
  startTime!: string;

  @IsString()
  @MaxLength(20)
  scheduledCloseTime!: string;

  @IsIn(['MORNING', 'EVENING', 'NIGHT', 'CUSTOM'])
  attendanceType!: AttendanceType;

  @IsOptional()
  @IsUUID()
  buildingId?: string;

  @IsOptional()
  @IsUUID()
  @IsString()
  building?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  @Max(10000)
  expectedStudents?: number;

  @IsOptional()
  @IsArray()
  @ArrayMaxSize(50)
  @IsString({ each: true })
  officerIds?: string[];

  @IsOptional()
  @IsString()
  instructions?: string;

  @IsOptional()
  @IsIn(['SCHEDULED', 'OPEN', 'CLOSED', 'FINALIZED', 'CANCELLED'])
  status?: SessionStatus;
}

export class UpdateAttendanceSessionDto {
  @IsOptional()
  @IsString()
  @MaxLength(160)
  title?: string;

  @IsOptional()
  @IsDateString()
  attendanceDate?: string;

  @IsOptional()
  @IsString()
  @MaxLength(20)
  startTime?: string;

  @IsOptional()
  @IsString()
  @MaxLength(20)
  scheduledCloseTime?: string;

  @IsOptional()
  @IsIn(['MORNING', 'EVENING', 'NIGHT', 'CUSTOM'])
  attendanceType?: AttendanceType;

  @IsOptional()
  @IsUUID()
  buildingId?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  @Max(10000)
  expectedStudents?: number;

  @IsOptional()
  @IsArray()
  @ArrayMaxSize(50)
  @IsString({ each: true })
  officerIds?: string[];

  @IsOptional()
  @IsString()
  instructions?: string;

  @IsOptional()
  @IsIn(['CANCELLED'])
  status?: 'CANCELLED';

  @IsOptional()
  @IsString()
  cancelReason?: string;
}

export class OpenAttendanceSessionDto {
  @IsOptional()
  @IsString()
  @MaxLength(200)
  notes?: string;
}

export class RecordAttendanceDto {
  @IsOptional()
  @IsString()
  studentId?: string;

  @IsOptional()
  @IsString()
  studentNumber?: string;

  @IsIn(['PRESENT', 'ABSENT', 'LATE', 'EXCUSED'])
  status!: AttendanceStatus;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  remarks?: string;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  notes?: string;

  @IsOptional()
  @IsBoolean()
  verified?: boolean;
}

export class CloseAttendanceSessionDto {
  /** How to resolve students with no recorded attendance. */
  @IsOptional()
  @IsIn(['ABSENT', 'EXCUSED', 'OVERRIDE'])
  missingResolution?: MissingResolution;

  /** Explicit authorized override: the caller acknowledges unrecorded students. */
  @IsOptional()
  @IsBoolean()
  override?: boolean;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  overrideReason?: string;

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  notes?: string;

  @IsOptional()
  @IsBoolean()
  markUnverifiedAsPresent?: boolean;
}

export class ReopenAttendanceSessionDto {
  @IsString()
  @MinLength(3)
  @MaxLength(500)
  reason!: string;
}

export class AttendanceHistoryQueryDto {
  @IsOptional()
  @IsString()
  from?: string;

  @IsOptional()
  @IsString()
  to?: string;

  @IsOptional()
  @IsUUID()
  buildingId?: string;

  @IsOptional()
  @IsString()
  attendanceType?: string;

  @IsOptional()
  @IsString()
  status?: string;

  @IsOptional()
  @IsString()
  search?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(200)
  limit?: number;
}

export class VerifyAttendanceRecordDto {
  @IsBoolean()
  verified!: boolean;
}
