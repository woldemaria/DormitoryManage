import { IsDateString, IsIn, IsOptional, IsUUID } from 'class-validator';

export class CreateSessionDto {
  @IsOptional()
  @IsUUID()
  buildingId?: string;

  @IsOptional()
  @IsIn(['MORNING', 'EVENING', 'NIGHT_CHECK'])
  type?: 'MORNING' | 'EVENING' | 'NIGHT_CHECK';

  @IsOptional()
  @IsDateString()
  sessionDate?: string;
}
