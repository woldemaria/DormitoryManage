import { IsOptional, IsString, IsUUID } from 'class-validator';

export class AllocateRoomDto {
  @IsUUID()
  studentId!: string;

  @IsUUID()
  bedId!: string;

  @IsUUID()
  academicYearId!: string;

  @IsOptional()
  @IsString()
  notes?: string;
}
