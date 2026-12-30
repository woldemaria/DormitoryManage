import { Type } from 'class-transformer';
import {
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

export class AssignComplaintDto {
  @IsOptional()
  @IsUUID()
  assignedTo?: string;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  notes?: string;
}

export class ComplaintProgressDto {
  @IsIn([
    'OPEN',
    'ASSIGNED',
    'INVESTIGATING',
    'IN_PROGRESS',
    'RESOLVED',
    'CLOSED',
  ])
  status!: string;

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  progressNotes?: string;
}

export class ComplaintFeedbackDto {
  @IsString()
  @MaxLength(1000)
  feedback!: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(5)
  rating?: number;
}
