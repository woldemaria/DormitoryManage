import { BadRequestException } from '@nestjs/common';
import { runSql } from '../prisma/db-queries.js';

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export async function resolveStudentId(rawStudentId: unknown): Promise<string> {
  const value = String(rawStudentId ?? '').trim();
  if (!value) {
    throw new BadRequestException('studentId is required');
  }

  if (UUID_PATTERN.test(value)) {
    const byId = await runSql(
      `SELECT id FROM students WHERE id = $1 LIMIT 1`,
      [value],
    );
    if (byId[0]) return String(byId[0]['id']);
  }

  const byNumber = await runSql(
    `SELECT id FROM students WHERE student_id = $1 LIMIT 1`,
    [value],
  );
  if (!byNumber[0]) {
    throw new BadRequestException(`Student '${value}' was not found`);
  }
  return String(byNumber[0]['id']);
}