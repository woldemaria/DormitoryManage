import { IsIn, IsOptional, IsString, IsUUID } from 'class-validator';

export class CreateClearanceDto {
  @IsUUID()
  studentId!: string;

  @IsIn(['TEMPORARY', 'PERMANENT'])
  type!: 'TEMPORARY' | 'PERMANENT';

  @IsOptional()
  @IsString()
  reason?: string;
}
