import { IsOptional, IsString, MinLength } from 'class-validator';

export class CreateComplaintDto {
  @IsString()
  studentId!: string;

  @IsOptional()
  @IsString()
  @MinLength(3)
  subject?: string;

  @IsString()
  @MinLength(5)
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