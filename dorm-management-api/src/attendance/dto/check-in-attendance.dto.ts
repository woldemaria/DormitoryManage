import { IsIn, IsOptional, IsString, MaxLength } from 'class-validator';

export class CheckInAttendanceDto {
  @IsString()
  @MaxLength(50)
  studentNumber!: string;

  @IsIn(['PRESENT', 'ABSENT', 'LATE', 'ON_LEAVE'])
  status!: 'PRESENT' | 'ABSENT' | 'LATE' | 'ON_LEAVE';

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  notes?: string;

  @IsOptional()
  @IsIn(['MORNING', 'EVENING', 'NIGHT_CHECK'])
  sessionType?: 'MORNING' | 'EVENING' | 'NIGHT_CHECK';
}
