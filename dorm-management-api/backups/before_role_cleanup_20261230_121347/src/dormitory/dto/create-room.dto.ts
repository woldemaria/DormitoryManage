import { Type } from 'class-transformer';
import { IsInt, IsString, IsUUID, Max, Min } from 'class-validator';

export class CreateRoomDto {
  @IsUUID()
  floorId!: string;

  @IsString()
  roomNumber!: string;

  @IsString()
  roomType!: string;

  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(20)
  capacity!: number;
}
