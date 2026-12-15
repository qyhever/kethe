import { Body, Controller, Get, Param, Patch, Post, Req } from '@nestjs/common'
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger'
import { PositiveBigIntIdPipe } from '../common/pipes/positive-bigint-id.pipe'
import type { RequestWithContext } from '../common/types/request-with-context'
import {
  CreatePersonalLedgerDto,
  UpdatePersonalLedgerDto,
} from './dto/personal-ledger.dto'
import { PersonalLedgerService } from './personal-ledger.service'

@ApiTags('账本')
@ApiBearerAuth()
@Controller('ledgers')
export class PersonalLedgerController {
  constructor(private readonly service: PersonalLedgerService) {}

  @Get()
  list(@Req() request: RequestWithContext) {
    return this.service.list(request.user!.id)
  }

  @Get('templates')
  listTemplates() {
    return this.service.listTemplates()
  }

  @Post()
  create(
    @Req() request: RequestWithContext,
    @Body() dto: CreatePersonalLedgerDto,
  ) {
    return this.service.create(request.user!.id, dto.name, dto.templateId)
  }

  @Patch(':id')
  update(
    @Req() request: RequestWithContext,
    @Param('id', PositiveBigIntIdPipe) id: string,
    @Body() dto: UpdatePersonalLedgerDto,
  ) {
    return this.service.update(request.user!.id, id, dto)
  }
}
