import { IsBoolean, IsOptional, IsString } from 'class-validator';

export class InspectClearanceDto {
  @IsBoolean()
  keyReturned!: boolean;

  @IsBoolean()
  propertyIntact!: boolean;

  @IsOptional()
  @IsString()
  damageNotes?: string;

  @IsBoolean()
  paymentCleared!: boolean;
}
