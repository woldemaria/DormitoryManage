import { SetMetadata } from '@nestjs/common';

export const ROLES_KEY = 'roles';
export type UserRole =
  | 'ADMIN'
  | 'SUPERVISOR'
  | 'PROCTOR'
  | 'STUDENT';

export const Roles = (...roles: UserRole[]) => SetMetadata(ROLES_KEY, roles);
