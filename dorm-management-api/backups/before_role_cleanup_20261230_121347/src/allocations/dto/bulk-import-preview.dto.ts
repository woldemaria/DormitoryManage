import { IsArray, IsOptional, IsString, ValidateNested } from 'class-validator';
import { Type } from 'class-transformer';

export class ImportStudentRowDto {
  @IsString()
  studentId!: string;

  @IsString()
  fullName!: string;

  @IsString()
  department!: string;

  @IsString()
  academicYear!: string;

  @IsOptional()
  @IsString()
  roomCode?: string;
}

export class BulkImportDto {
  @IsString()
  fileName!: string;

  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => ImportStudentRowDto)
  rows!: ImportStudentRowDto[];
}
