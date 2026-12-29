import { SetMetadata } from '@nestjs/common';

export const ROLES_KEY = 'roles';
export type UserRole =
  | 'ADMIN'
  | 'DIRECTOR'
  | 'SUPERVISOR'
  | 'ATTENDANCE_OFFICER'
  | 'MAINTENANCE_STAFF'
  | 'STUDENT';

export const Roles = (...roles: UserRole[]) => SetMetadata(ROLES_KEY, roles);
