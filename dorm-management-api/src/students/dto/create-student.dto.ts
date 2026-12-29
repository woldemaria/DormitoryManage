import { Type } from 'class-transformer';
import { IsEmail, IsIn, IsInt, IsOptional, IsString, IsUUID, Max, Min, MinLength } from 'class-validator';

export class CreateStudentDto {
  @IsString()
  @MinLength(3)
  studentId!: string;

  @IsEmail()
  email!: string;

  @IsString()
  @MinLength(2)
  fullName!: string;

  @IsOptional()
  @IsString()
  phone?: string;

  @IsUUID()
  departmentId!: string;

  @IsUUID()
  academicYearId!: string;

  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(8)
  yearOfStudy!: number;

  @IsIn(['MALE', 'FEMALE'])
  gender!: 'MALE' | 'FEMALE';

  @IsOptional()
  @IsString()
  photoUrl?: string;
}
