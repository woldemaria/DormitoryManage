import {
  BadRequestException,
  Controller,
  NotFoundException,
  Param,
  Post,
  Req,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { diskStorage } from 'multer';
import { extname, join } from 'path';
import { mkdirSync } from 'fs';
import { randomUUID } from 'crypto';
import type { Request } from 'express';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { Roles } from '../auth/roles.decorator.js';
import { runSql } from '../prisma/db-queries.js';

type UploadedPhoto = {
  filename: string;
  mimetype: string;
  originalname: string;
  size: number;
};

type StudentPhotoRow = {
  id: string;
  photo_url: string;
};

const ALLOWED_MIME = new Map<string, string>([
  ['image/jpeg', '.jpg'],
  ['image/png', '.png'],
  ['image/webp', '.webp'],
]);

const studentPhotoStorage = diskStorage({
  destination: (_req, _file, cb) => {
    const dir = join(process.cwd(), 'uploads', 'students');
    mkdirSync(dir, { recursive: true });
    cb(null, dir);
  },
  filename: (_req, file, cb) => {
    const ext =
      ALLOWED_MIME.get(file.mimetype) ?? extname(file.originalname).toLowerCase();
    cb(null, `${randomUUID()}${ext}`);
  },
});

const photoUploadOptions = {
  storage: studentPhotoStorage,
  limits: { fileSize: 5 * 1024 * 1024 }, // 5 MB
  fileFilter: (
    _req: Request,
    file: Express.Multer.File,
    cb: (error: Error | null, acceptFile: boolean) => void,
  ) => {
    if (!ALLOWED_MIME.has(file.mimetype)) {
      return cb(
        new BadRequestException('Only JPEG, PNG, or WebP images are allowed'),
        false,
      );
    }
    cb(null, true);
  },
};

@Controller('students')
@UseGuards(JwtAuthGuard, RolesGuard)
export class StudentsController {
  @Post('me/photo')
  @Roles('STUDENT', 'ADMIN')
  @UseInterceptors(FileInterceptor('photo', photoUploadOptions))
  async uploadMyPhoto(
    @Req() req: { user: { userId: string; role: string } },
    @UploadedFile() file?: UploadedPhoto,
  ) {
    if (!file) {
      throw new BadRequestException('Missing photo file field');
    }

    const photoUrl = `/uploads/students/${file.filename}`;
    const rows = (await runSql(
      `UPDATE students
       SET photo_url = $1
       WHERE user_id = $2
       RETURNING id, photo_url`,
      [photoUrl, req.user.userId],
    )) as StudentPhotoRow[];

    if (!rows.length) {
      throw new NotFoundException('Student profile is not linked to this account');
    }

    return {
      studentId: rows[0].id,
      photoUrl: rows[0].photo_url,
    };
  }

  @Post(':id/photo')
  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @UseInterceptors(FileInterceptor('photo', photoUploadOptions))
  async uploadStudentPhoto(
    @Param('id') id: string,
    @UploadedFile() file?: UploadedPhoto,
  ) {
    if (!file) {
      throw new BadRequestException('Missing photo file field');
    }

    const photoUrl = `/uploads/students/${file.filename}`;
    const rows = (await runSql(
      `UPDATE students
       SET photo_url = $1
       WHERE id = $2
       RETURNING id, photo_url`,
      [photoUrl, id],
    )) as StudentPhotoRow[];

    if (!rows.length) {
      throw new NotFoundException('Student not found');
    }

    return {
      studentId: rows[0].id,
      photoUrl: rows[0].photo_url,
    };
  }
}
