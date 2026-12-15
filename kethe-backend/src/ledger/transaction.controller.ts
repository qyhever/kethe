import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  Patch,
  Post,
  Req,
  Query,
} from '@nestjs/common'
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger'
import { PositiveBigIntIdPipe } from '../common/pipes/positive-bigint-id.pipe'
import type { RequestWithContext } from '../common/types/request-with-context'
import { CreateTransactionDto, TransactionQueryDto } from './dto/ledger.dto'
import { LedgerService } from './ledger.service'

const userId = (request: RequestWithContext) => request.user!.id

@ApiTags('流水')
@ApiBearerAuth()
@Controller('transactions')
export class TransactionController {
  constructor(private readonly service: LedgerService) {}

  @Post('query')
  @HttpCode(200)
  list(
    @Req() request: RequestWithContext,
    @Body() query: TransactionQueryDto,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.listTransactions(userId(request), query, ledgerId)
  }

  @Get(':id')
  detail(
    @Req() request: RequestWithContext,
    @Param('id', PositiveBigIntIdPipe) id: string,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.getTransaction(userId(request), id, ledgerId)
  }

  @Post()
  create(
    @Req() request: RequestWithContext,
    @Body() dto: CreateTransactionDto,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.createTransaction(userId(request), dto, ledgerId)
  }

  @Patch(':id')
  update(
    @Req() request: RequestWithContext,
    @Param('id', PositiveBigIntIdPipe) id: string,
    @Body() dto: CreateTransactionDto,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.updateTransaction(userId(request), id, dto, ledgerId)
  }

  @Delete(':id')
  remove(
    @Req() request: RequestWithContext,
    @Param('id', PositiveBigIntIdPipe) id: string,
    @Query('ledgerId') ledgerId?: string,
  ) {
    return this.service.deleteTransaction(userId(request), id, ledgerId)
  }
}
