import { IsOptional, IsString, MinLength } from 'class-validator';

export class CreateComplaintDto {
  // Optional: STUDENT users default to their own profile (validated server-side).
  @IsOptional()
  @IsString()
  studentId?: string;

  @IsOptional()
  @IsString()
  @MinLength(3)
  subject?: string;

  @IsString()
  @MinLength(3)
  description!: string;

  @IsOptional()
  @IsString()
  category?: string;

  @IsOptional()
  @IsString()
  title?: string;

  @IsOptional()
  isConfidential?: boolean;
}