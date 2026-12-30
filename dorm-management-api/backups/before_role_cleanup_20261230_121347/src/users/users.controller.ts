import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import { Roles } from '../auth/roles.decorator.js';
import { RolesGuard } from '../auth/roles.guard.js';
import { UsersService, PaginatedUsers } from './users.service.js';
import { CreateUserDto } from './dto/create-user.dto.js';
import { UpdateUserDto } from './dto/update-user.dto.js';
import { ChangePasswordDto } from './dto/change-password.dto.js';
import { UserRoleDto } from './dto/user-role.dto.js';
import { UserStatusDto } from './dto/user-status.dto.js';

@ApiTags('Users')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard, RolesGuard)
@Controller('users')
export class UsersController {
  constructor(private readonly service: UsersService) {}

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Get('roles')
  async getRoles() {
    return this.service.getRoles();
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Get()
  async list(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('search') search?: string,
    @Query('role') role?: string,
    @Query('isActive') isActive?: string,
    @Query('sortBy') sortBy?: string,
    @Query('sortOrder') sortOrder?: string,
  ): Promise<PaginatedUsers> {
    return this.service.list({
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 10,
      search,
      role,
      isActive: isActive !== undefined ? isActive === 'true' : undefined,
      sortBy,
      sortOrder,
    });
  }

  @Roles('ADMIN', 'DIRECTOR', 'SUPERVISOR')
  @Get(':id')
  async findOne(@Param('id') id: string) {
    return this.service.findOne(id);
  }

  @Roles('ADMIN')
  @Post()
  async create(
    @Body() dto: CreateUserDto,
    @Req() req: { user: { userId: string } },
  ) {
    return this.service.create(dto, req.user?.userId);
  }

  @Roles('ADMIN')
  @Patch(':id')
  async update(
    @Param('id') id: string,
    @Body() dto: UpdateUserDto,
    @Req() req: { user: { userId: string } },
  ) {
    return this.service.update(id, dto, req.user?.userId);
  }

  @Roles('ADMIN')
  @Patch(':id/role')
  async changeRole(
    @Param('id') id: string,
    @Body() dto: UserRoleDto,
    @Req() req: { user: { userId: string } },
  ) {
    return this.service.changeRole(id, dto, req.user?.userId);
  }

  @Roles('ADMIN')
  @Patch(':id/status')
  async changeStatus(
    @Param('id') id: string,
    @Body() dto: UserStatusDto,
    @Req() req: { user: { userId: string } },
  ) {
    return this.service.changeStatus(id, dto, req.user?.userId, req.user?.userId);
  }

  @Roles('ADMIN')
  @Patch(':id/password')
  async changePassword(
    @Param('id') id: string,
    @Body() dto: ChangePasswordDto,
    @Req() req: { user: { userId: string } },
  ) {
    await this.service.changePassword(id, dto, req.user?.userId);
    return { message: 'Password changed successfully' };
  }

  @Roles('ADMIN')
  @Delete(':id')
  async remove(
    @Param('id') id: string,
    @Req() req: { user: { userId: string } },
  ) {
    await this.service.remove(id, req.user?.userId, req.user?.userId);
    return { deleted: true };
  }
}
