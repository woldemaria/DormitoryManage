import { IsIn, IsOptional, IsString, IsUUID } from 'class-validator';

export class CreateClearanceDto {
  @IsString()
  studentId!: string;

  @IsOptional()
  @IsIn(['TEMPORARY', 'PERMANENT'])
  type?: 'TEMPORARY' | 'PERMANENT';

  @IsOptional()
  @IsString()
  reason?: string;
}