import { IsOptional, IsString, IsUUID } from 'class-validator';

export class TransferRoomDto {
  @IsUUID()
  studentId!: string;

  @IsUUID()
  newBedId!: string;

  @IsOptional()
  @IsString()
  notes?: string;
}
