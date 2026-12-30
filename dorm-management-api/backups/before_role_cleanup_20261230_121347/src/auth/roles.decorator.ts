import { SetMetadata } from '@nestjs/common';

export const ROLES_KEY = 'roles';
export type UserRole =
  | 'ADMIN'
  | 'DIRECTOR'
  | 'SUPERVISOR'
  | 'PROCTOR'
  | 'ATTENDANCE_OFFICER'
  | 'STUDENT';

export const Roles = (...roles: UserRole[]) => SetMetadata(ROLES_KEY, roles);
