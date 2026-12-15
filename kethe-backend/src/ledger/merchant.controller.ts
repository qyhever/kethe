import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  Query,
  Req,
} from '@nestjs/common'
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger'
import { PositiveBigIntIdPipe } from '../common/pipes/positive-bigint-id.pipe'
import type { RequestWithContext } from '../common/types/request-with-context'
import { CreateMerchantDto, UpdateMerchantDto } from './dto/merchant.dto'
import { MerchantService } from './merchant.service'

@ApiTags('商家')
@ApiBearerAuth()
@Controller('merchants')
export class MerchantController {
  constructor(private readonly service: MerchantService) {}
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
    @Body() dto: CreateMerchantDto,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.create(req.user!.id, dto, ledgerId)
  }
  @Patch(':id')
  update(
    @Req() req: RequestWithContext,
    @Param('id', PositiveBigIntIdPipe) id: string,
    @Body() dto: UpdateMerchantDto,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.update(req.user!.id, id, dto, ledgerId)
  }
}
