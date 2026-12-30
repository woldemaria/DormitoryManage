import { IsDateString, IsOptional, IsString, MinLength } from 'class-validator';

export class CreateLeaveDto {
  @IsString()
  studentId!: string;

  @IsOptional()
  @IsString()
  @MinLength(5)
  reason?: string;

  @IsOptional()
  @IsDateString()
  startDate?: string;

  @IsOptional()
  @IsDateString()
  endDate?: string;

  @IsOptional()
  @IsDateString()
  departureDate?: string;

  @IsOptional()
  @IsDateString()
  returnDate?: string;
}