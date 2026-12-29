import { IsIn, IsOptional, IsString, MaxLength, MinLength } from 'class-validator';

export class CreateBuildingDto {
  @IsString()
  @MinLength(2)
  @MaxLength(100)
  name!: string;

  @IsString()
  @MinLength(2)
  @MaxLength(20)
  code!: string;

  @IsOptional()
  @IsIn(['MALE', 'FEMALE', 'MIXED'])
  gender?: 'MALE' | 'FEMALE' | 'MIXED';
}
