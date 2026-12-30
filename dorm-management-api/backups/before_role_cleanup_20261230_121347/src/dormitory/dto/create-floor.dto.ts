import { Type } from 'class-transformer';
import { IsInt, IsUUID, Min } from 'class-validator';

export class CreateFloorDto {
  @IsUUID()
  buildingId!: string;

  @Type(() => Number)
  @IsInt()
  @Min(0)
  number!: number;
}
