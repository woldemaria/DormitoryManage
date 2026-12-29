import { IsIn, IsOptional, IsString, IsUUID } from 'class-validator';

export class ResolveComplaintDto {
  @IsOptional()
  @IsUUID()
  assignedToId?: string;

  @IsIn(['PENDING', 'APPROVED', 'COMPLETED', 'REJECTED'])
  status!: 'PENDING' | 'APPROVED' | 'COMPLETED' | 'REJECTED';

  @IsOptional()
  @IsString()
  resolution?: string;
}
