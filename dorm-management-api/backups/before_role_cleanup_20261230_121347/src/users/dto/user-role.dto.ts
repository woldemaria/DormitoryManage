import { IsUUID } from 'class-validator';

export class UserRoleDto {
  @IsUUID()
  roleId!: string;
}
