import { IsIn, IsOptional, IsString, IsUUID } from 'class-validator';

export class ResolveComplaintDto {
  @IsOptional()
  @IsUUID()
  assignedToId?: string;

  @IsIn(['PENDING', 'APPROVED', 'COMPLETED', 'REJECTED', 'RESOLVED'])
  status!: 'PENDING' | 'APPROVED' | 'COMPLETED' | 'REJECTED' | 'RESOLVED';

  @IsOptional()
  @IsString()
  resolution?: string;
}
