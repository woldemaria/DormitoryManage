import { IsDateString, IsString, IsUUID, MinLength } from 'class-validator';

export class CreateLeaveDto {
  @IsUUID()
  studentId!: string;

  @IsString()
  @MinLength(5)
  reason!: string;

  @IsDateString()
  departureDate!: string;

  @IsDateString()
  returnDate!: string;
}
