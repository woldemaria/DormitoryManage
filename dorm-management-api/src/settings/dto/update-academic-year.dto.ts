import { IsBoolean, IsDateString, IsOptional, IsString } from 'class-validator';

export class UpdateAcademicYearDto {
  @IsString()
  name!: string;

  @IsString()
  semester!: string;

  @IsOptional()
  @IsBoolean()
  isCurrent?: boolean;

  @IsDateString()
  startDate!: string;

  @IsDateString()
  endDate!: string;
}
