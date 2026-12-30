import { IsIn, IsOptional, IsUUID } from 'class-validator';

export class AssignMaintenanceDto {
  @IsUUID()
  assignedToId!: string;

  @IsOptional()
  @IsIn(['PENDING', 'APPROVED', 'COMPLETED', 'CANCELLED'])
  status?: 'PENDING' | 'APPROVED' | 'COMPLETED' | 'CANCELLED';
}
