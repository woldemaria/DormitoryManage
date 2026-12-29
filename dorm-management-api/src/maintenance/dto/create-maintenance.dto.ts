import { IsArray, IsIn, IsOptional, IsString, IsUUID, MinLength } from 'class-validator';

export class CreateMaintenanceDto {
  @IsUUID()
  studentId!: string;

  @IsUUID()
  roomId!: string;

  @IsIn(['ELECTRICAL', 'PLUMBING', 'FURNITURE', 'OTHER'])
  category!: 'ELECTRICAL' | 'PLUMBING' | 'FURNITURE' | 'OTHER';

  @IsString()
  @MinLength(5)
  description!: string;

  @IsOptional()
  @IsArray()
  @IsString({ each: true })
  photoUrls?: string[];
}
