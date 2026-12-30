import {
  Inject,
  Injectable,
  UnauthorizedException,
  InternalServerErrorException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import * as bcrypt from 'bcrypt';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql, runInTx } from '../prisma/db-queries.js';
import { JwtPayload } from './jwt.strategy.js';
import { UserRole } from './roles.decorator.js';

const ALLOWED_ROLES = new Set<UserRole>([
  'ADMIN',
  'SUPERVISOR',
  'PROCTOR',
  'STUDENT',
]);

function requiredSecret(config: ConfigService, key: string): string {
  const value = config.get<string>(key);
  if (!value || value.length < 32) {
    throw new InternalServerErrorException(
      `${key} must be configured and contain at least 32 characters`,
    );
  }
  return value;
}

interface AuthUserRecord {
  id: string;
  email: string;
  passwordHash: string;
  isActive: boolean;
  role: UserRole;
}

@Injectable()
export class AuthService {
  constructor(
    @Inject(DB_CLIENT) private readonly db: unknown,
    private readonly jwtService: JwtService,
    private readonly configService: ConfigService,
  ) {}

  async login(email: string, password: string) {
    const user = await this.findUserByEmail(email);
    if (!user || !user.isActive) {
      throw new UnauthorizedException(
        'Invalid credentials or inactive account',
      );
    }
    const ok = await bcrypt.compare(password, user.passwordHash);
    if (!ok) throw new UnauthorizedException('Invalid credentials');

    const tokens = await this.issueTokens({
      sub: user.id,
      email: user.email,
      role: user.role,
    });
    await this.saveRefreshTokenHash(user.id, tokens.refreshToken);
    return {
      ...tokens,
      user: { id: user.id, email: user.email, role: user.role },
    };
  }

  async getMe(userId: string) {
    const rows = (await runSql(
      `SELECT u.id, u.email, u.is_active, r.name AS role,
              s.id AS student_id, s.student_id, s.full_name,
              s.department_id, d.name AS department,
              s.academic_year_id, s.year_of_study, s.gender, s.photo_url
       FROM users u
       LEFT JOIN roles r ON r.id = u.role_id
       LEFT JOIN students s ON s.user_id = u.id
       LEFT JOIN departments d ON d.id = s.department_id
       WHERE u.id = $1
       LIMIT 1`,
      [userId],
    )) as Array<Record<string, unknown>>;

    const row = rows[0];
    if (!row) {
      throw new UnauthorizedException('User not found');
    }

    return {
      id: String(row['id']),
      email: String(row['email']),
      isActive: Boolean(row['is_active']),
      role: String(row['role'] ?? 'STUDENT'),
      student: row['student_id']
        ? {
            id: String(row['student_id']),
            studentId: String(row['student_id']),
            fullName: String(row['full_name'] ?? ''),
            departmentId: row['department_id']
              ? String(row['department_id'])
              : null,
            department: row['department'] ? String(row['department']) : null,
            academicYearId: row['academic_year_id']
              ? String(row['academic_year_id'])
              : null,
            yearOfStudy: Number(row['year_of_study'] ?? 0),
            gender: row['gender'] ? String(row['gender']) : null,
            photoUrl: row['photo_url'] ? String(row['photo_url']) : null,
          }
        : null,
    };
  }

  async refresh(refreshToken: string) {
    let payload: JwtPayload;

    try {
      payload = await this.jwtService.verifyAsync<JwtPayload>(refreshToken, {
        secret: requiredSecret(this.configService, 'JWT_REFRESH_SECRET'),
      });
    } catch {
      throw new UnauthorizedException('Invalid or expired refresh token');
    }

    if (
      !payload ||
      typeof payload.sub !== 'string' ||
      !payload.sub ||
      typeof payload.email !== 'string' ||
      !ALLOWED_ROLES.has(payload.role)
    ) {
      throw new UnauthorizedException('Invalid refresh token claims');
    }

    return runInTx(async (txRun) => {
      // Lock the account row so concurrent refresh attempts cannot both rotate it.
      const rows = await txRun(
        `SELECT u.id, u.email, u.password_hash, u.is_active,
                r.name AS role, u.refresh_token
         FROM users u
         JOIN roles r ON r.id = u.role_id
         WHERE u.id = $1
         FOR UPDATE OF u`,
        [payload.sub],
      );

      const row = rows[0];
      if (!row || !Boolean(row['is_active'])) {
        throw new UnauthorizedException('Account unavailable');
      }

      const currentRole = String(row['role']);
      if (!ALLOWED_ROLES.has(currentRole as UserRole)) {
        throw new UnauthorizedException('Account role is not permitted');
      }

      // Reject tokens issued before a role change.
      if (
        currentRole !== payload.role ||
        String(row['email']) !== payload.email
      ) {
        throw new UnauthorizedException('Refresh token is no longer valid');
      }

      const storedHash = row['refresh_token'];
      if (typeof storedHash !== 'string' || !storedHash) {
        throw new UnauthorizedException('Refresh token not found');
      }

      const matches = await bcrypt.compare(refreshToken, storedHash);
      if (!matches) {
        throw new UnauthorizedException('Invalid refresh token');
      }

      const user: AuthUserRecord = {
        id: String(row['id']),
        email: String(row['email']),
        passwordHash: String(row['password_hash']),
        isActive: Boolean(row['is_active']),
        role: currentRole as UserRole,
      };

      const tokens = await this.issueTokens({
        sub: user.id,
        email: user.email,
        role: user.role,
      });

      const newHash = await bcrypt.hash(tokens.refreshToken, 10);
      await txRun(
        `UPDATE users
         SET refresh_token = $2, updated_at = NOW()
         WHERE id = $1`,
        [user.id, newHash],
      );

      return tokens;
    });
  }

  async logout(userId: string) {
    await this.saveRefreshTokenHash(userId, null);
    return { loggedOut: true };
  }

  private async issueTokens(payload: JwtPayload) {
    const accessToken = await this.jwtService.signAsync(payload, {
      secret: requiredSecret(this.configService, 'JWT_SECRET'),
      expiresIn: '15m',
    });
    const refreshToken = await this.jwtService.signAsync(payload, {
      secret: requiredSecret(this.configService, 'JWT_REFRESH_SECRET'),
      expiresIn: '7d',
    });
    return { accessToken, refreshToken };
  }

  private async findUserByEmail(email: string): Promise<AuthUserRecord | null> {
    void this.db;
    const rows = (await runSql(
      `SELECT u.id, u.email, u.password_hash, u.is_active, r.name AS role
       FROM users u
       LEFT JOIN roles r ON r.id = u.role_id
       WHERE LOWER(u.email) = LOWER($1)
       LIMIT 1`,
      [email.trim()],
    )) as Array<Record<string, unknown>>;
    const row = rows[0];
    if (!row) return null;
    return {
      id: String(row['id'] ?? ''),
      email: String(row['email'] ?? ''),
      passwordHash: String(row['password_hash'] ?? ''),
      isActive: Boolean(row['is_active']),
      role: (() => {
        const role = String(row['role'] ?? '');
        if (!ALLOWED_ROLES.has(role as UserRole)) {
          throw new UnauthorizedException('Account role is not permitted');
        }
        return role as UserRole;
      })(),
    };
  }

  private async findUserById(id: string): Promise<AuthUserRecord | null> {
    void this.db;
    const rows = (await runSql(
      `SELECT u.id, u.email, u.password_hash, u.is_active, r.name AS role
       FROM users u
       LEFT JOIN roles r ON r.id = u.role_id
       WHERE u.id = $1
       LIMIT 1`,
      [id],
    )) as Array<Record<string, unknown>>;
    const row = rows[0];
    if (!row) return null;
    return {
      id: String(row['id'] ?? ''),
      email: String(row['email'] ?? ''),
      passwordHash: String(row['password_hash'] ?? ''),
      isActive: Boolean(row['is_active']),
      role: (() => {
        const role = String(row['role'] ?? '');
        if (!ALLOWED_ROLES.has(role as UserRole)) {
          throw new UnauthorizedException('Account role is not permitted');
        }
        return role as UserRole;
      })(),
    };
  }

  private async getRefreshTokenHash(userId: string): Promise<string | null> {
    const rows = (await runSql(
      `SELECT refresh_token FROM users WHERE id = $1 LIMIT 1`,
      [userId],
    )) as Array<Record<string, unknown>>;
    const token = rows[0]?.['refresh_token'];
    return typeof token === 'string' && token.length > 0 ? token : null;
  }

  private async saveRefreshTokenHash(
    userId: string,
    token: string | null,
  ): Promise<void> {
    const hash = token ? await bcrypt.hash(token, 10) : null;
    await runSql(
      `UPDATE users
       SET refresh_token = $2,
           updated_at = NOW()
       WHERE id = $1`,
      [userId, hash],
    );
  }
}
