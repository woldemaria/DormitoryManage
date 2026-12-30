import { IsBoolean, IsOptional, IsString } from 'class-validator';

export class InspectClearanceDto {
  @IsOptional()
  @IsBoolean()
  keyReturned?: boolean;

  @IsOptional()
  @IsBoolean()
  propertyIntact?: boolean;

  @IsOptional()
  @IsString()
  damageNotes?: string;

  @IsOptional()
  @IsBoolean()
  paymentCleared?: boolean;

  @IsOptional()
  @IsBoolean()
  inspectionPassed?: boolean;
}