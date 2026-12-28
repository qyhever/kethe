import {
  Body,
  Controller,
  Get,
  HttpCode,
  Post,
  Query,
  Req,
  Res,
} from '@nestjs/common'
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger'
import type { Response } from 'express'
import { SkipResponseWrap } from '../common/decorators/skip-response-wrap.decorator'
import type { RequestWithContext } from '../common/types/request-with-context'
import { ExportTransactionsDto, TransactionQueryDto } from './dto/ledger.dto'
import { ExportService } from './export.service'

@ApiTags('导出')
@ApiBearerAuth()
@Controller('exports')
export class ExportController {
  constructor(private readonly service: ExportService) {}

  @Post('transactions/preview')
  @HttpCode(200)
  preview(
    @Req() request: RequestWithContext,
    @Body() query: TransactionQueryDto,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.preview(request.user!.id, query, ledgerId)
  }

  @Get('transactions.csv')
  @SkipResponseWrap()
  csv(
    @Req() request: RequestWithContext,
    @Query() query: ExportTransactionsDto,
    @Res() response: Response,
  ) {
    return this.service.download(request.user!.id, query, response, 'csv')
  }

  @Get('transactions.xlsx')
  @SkipResponseWrap()
  xlsx(
    @Req() request: RequestWithContext,
    @Query() query: ExportTransactionsDto,
    @Res() response: Response,
  ) {
    return this.service.download(request.user!.id, query, response, 'xlsx')
  }
}
