import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Req,
  Query,
} from '@nestjs/common'
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger'
import { PositiveBigIntIdPipe } from '../common/pipes/positive-bigint-id.pipe'
import type { RequestWithContext } from '../common/types/request-with-context'
import { CreateMemberDto, UpdateMemberDto } from './dto/member.dto'
import { MemberService } from './member.service'

@ApiTags('成员')
@ApiBearerAuth()
@Controller('members')
export class MemberController {
  constructor(private readonly service: MemberService) {}
  @Get()
  list(@Req() req: RequestWithContext, @Query('ledgerId') ledgerId?: string) {
    return this.service.list(req.user!.id, ledgerId)
  }
  @Get('options')
  options() {
    return this.service.options()
  }
  @Get(':id')
  get(
    @Req() req: RequestWithContext,
    @Param('id', PositiveBigIntIdPipe) id: string,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.get(req.user!.id, id, ledgerId)
  }
  @Post()
  create(
    @Req() req: RequestWithContext,
    @Body() dto: CreateMemberDto,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.create(req.user!.id, dto, ledgerId)
  }
  @Patch(':id')
  update(
    @Req() req: RequestWithContext,
    @Param('id', PositiveBigIntIdPipe) id: string,
    @Body() dto: UpdateMemberDto,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.update(req.user!.id, id, dto, ledgerId)
  }
  @Delete(':id')
  remove(
    @Req() req: RequestWithContext,
    @Param('id', PositiveBigIntIdPipe) id: string,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.remove(req.user!.id, id, ledgerId)
  }
}
