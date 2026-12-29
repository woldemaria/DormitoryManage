import { IsBoolean, IsOptional, IsString, IsUUID, MinLength } from 'class-validator';

export class CreateComplaintDto {
  @IsUUID()
  studentId!: string;

  @IsString()
  @MinLength(3)
  subject!: string;

  @IsString()
  @MinLength(5)
  description!: string;

  @IsOptional()
  @IsBoolean()
  isConfidential?: boolean;
}
