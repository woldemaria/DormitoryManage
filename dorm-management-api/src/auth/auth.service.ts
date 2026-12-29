import { Inject, Injectable, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import * as bcrypt from 'bcrypt';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { JwtPayload } from './jwt.strategy.js';
import { UserRole } from './roles.decorator.js';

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
      throw new UnauthorizedException('Invalid credentials or inactive account');
    }
    const ok = await bcrypt.compare(password, user.passwordHash);
    if (!ok) throw new UnauthorizedException('Invalid credentials');

    const tokens = await this.issueTokens({ sub: user.id, email: user.email, role: user.role });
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

  async refresh(userId: string, refreshToken: string) {
    const storedHash = await this.getRefreshTokenHash(userId);
    if (!storedHash) throw new UnauthorizedException('Refresh token not found');
    const ok = await bcrypt.compare(refreshToken, storedHash);
    if (!ok) throw new UnauthorizedException('Invalid refresh token');

    const user = await this.findUserById(userId);
    if (!user || !user.isActive) throw new UnauthorizedException('Account unavailable');

    const tokens = await this.issueTokens({ sub: user.id, email: user.email, role: user.role });
    await this.saveRefreshTokenHash(user.id, tokens.refreshToken);
    return tokens;
  }

  async logout(userId: string) {
    await this.saveRefreshTokenHash(userId, null);
    return { loggedOut: true };
  }

  private async issueTokens(payload: JwtPayload) {
    const accessToken = await this.jwtService.signAsync(payload, {
      secret: this.configService.get<string>('JWT_SECRET') ?? 'dev-secret',
      expiresIn: '15m',
    });
    const refreshToken = await this.jwtService.signAsync(payload, {
      secret: this.configService.get<string>('JWT_REFRESH_SECRET') ?? 'dev-refresh-secret',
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
      role: (String(row['role'] ?? 'STUDENT') as UserRole),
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
      role: (String(row['role'] ?? 'STUDENT') as UserRole),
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

  private async saveRefreshTokenHash(userId: string, token: string | null): Promise<void> {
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
