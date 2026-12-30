import { IsOptional, IsString } from 'class-validator';

export class TransferRoomDto {
  @IsString()
  studentId!: string;

  @IsString()
  newBedId!: string;

  @IsOptional()
  @IsString()
  reason?: string;

  @IsOptional()
  @IsString()
  notes?: string;

  @IsOptional()
  @IsString()
  transferRequestId?: string;
}
