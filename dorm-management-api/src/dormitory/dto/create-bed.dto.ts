import { IsIn, IsOptional, IsString, IsUUID } from 'class-validator';

export class CreateBedDto {
  @IsUUID()
  roomId!: string;

  @IsString()
  bedNumber!: string;

  @IsOptional()
  @IsIn(['AVAILABLE', 'OCCUPIED', 'MAINTENANCE', 'RESERVED'])
  status?: 'AVAILABLE' | 'OCCUPIED' | 'MAINTENANCE' | 'RESERVED';
}
