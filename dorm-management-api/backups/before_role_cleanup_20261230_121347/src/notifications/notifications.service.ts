import {
  BadRequestException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { DB_CLIENT } from '../prisma/prisma.module.js';
import { runSql } from '../prisma/db-queries.js';
import { CreateAnnouncementDto } from './dto/create-announcement.dto.js';

@Injectable()
export class NotificationsService {
  constructor(@Inject(DB_CLIENT) private readonly db: unknown) {}

  async createAnnouncement(dto: CreateAnnouncementDto, userId: string) {
    void this.db;
    const raw = dto as unknown as Record<string, unknown>;
    const title = String(raw['title'] ?? raw['subject'] ?? '');
    const body = String(raw['body'] ?? raw['message'] ?? raw['content'] ?? '');
    const targetRole = (raw['targetRole'] ?? raw['target_role'] ?? null) as string | null;

    if (!title || !body) {
      throw new BadRequestException('title and body are required');
    }

    const rows = await runSql(
      `INSERT INTO announcements (title, body, target_role, created_by)
       VALUES ($1, $2, $3, $4)
       RETURNING id, title, body, target_role, created_by, created_at`,
      [title, body, targetRole, userId],
    );
    return rows[0];
  }

  async listAnnouncements() {
    return runSql(
      `SELECT a.id, a.title, a.body, a.target_role, a.created_by, a.created_at,
              u.email AS created_by_email
       FROM announcements a
       LEFT JOIN users u ON u.id = a.created_by
       ORDER BY a.created_at DESC`,
    );
  }

  async listUserNotifications(userId: string) {
    return runSql(
      `SELECT id, user_id, title, message, is_read, read_at, created_at
       FROM notifications
       WHERE user_id = $1
       ORDER BY created_at DESC`,
      [userId],
    );
  }

  async markAsRead(id: string, userId: string) {
    const rows = await runSql(
      `UPDATE notifications
       SET is_read = TRUE,
           read_at = COALESCE(read_at, NOW())
       WHERE id = $1 AND user_id = $2
       RETURNING id, user_id, title, message, is_read, read_at, created_at`,
      [id, userId],
    );
    if (!rows[0]) {
      throw new NotFoundException('Notification not found');
    }
    return rows[0];
  }
}
