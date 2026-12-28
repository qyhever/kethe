import {
  BadRequestException,
  ConflictException,
  Injectable,
} from '@nestjs/common'
import type { Response } from 'express'
import { DataSource, type EntityManager } from 'typeorm'
import type {
  ExportTransactionsDto,
  TransactionQueryDto,
} from './dto/ledger.dto'
import { LedgerService } from './ledger.service'
import { resolveLedger } from './personal-ledger.service'
import { writeCsv, writeExcel } from './transaction-export'

@Injectable()
export class ExportService {
  private readonly active = new Set<number>()
  constructor(
    private readonly ledger: LedgerService,
    private readonly dataSource: DataSource,
  ) {}

  private async prepare(
    manager: EntityManager,
    userId: number,
    query: TransactionQueryDto,
    ledgerId?: string,
  ) {
    const duration =
      Date.parse(query.endTime ?? '') - Date.parse(query.startTime ?? '')
    if (!(duration > 0 && duration <= 366 * 86400000))
      throw new BadRequestException('请选择有效日期，单次最多导出 366 天')
    if (
      query.minAmount &&
      query.maxAmount &&
      BigInt(query.minAmount) > BigInt(query.maxAmount)
    )
      throw new BadRequestException('最低金额不能大于最高金额')
    const ledger = await resolveLedger(manager, userId, ledgerId)
    const qb = this.ledger.transactionQuery(
      manager,
      userId,
      query,
      String(ledger.id),
    )
    return { qb, name: ledger.name, total: await qb.getCount() }
  }

  async preview(userId: number, query: TransactionQueryDto, ledgerId?: string) {
    const { total } = await this.prepare(
      this.dataSource.manager,
      userId,
      query,
      ledgerId,
    )
    return { total }
  }

  async download(
    userId: number,
    query: ExportTransactionsDto,
    response: Response,
    format: 'xlsx' | 'csv',
  ) {
    if (this.active.has(userId))
      throw new ConflictException('已有导出任务，请稍后重试')
    this.active.add(userId)
    try {
      // Count and stream the same snapshot so changes cannot invalidate the row limit.
      await this.dataSource.transaction('REPEATABLE READ', async (manager) => {
        const { qb, name, total } = await this.prepare(
          manager,
          userId,
          query,
          query.ledgerId,
        )
        if (total > 50000)
          throw new BadRequestException('单次最多导出 50000 笔，请缩小范围')
        if (!total && (format === 'xlsx' || query.template))
          throw new BadRequestException('当前条件下暂无流水')
        if (response.destroyed) return
        const rows = await qb
          .orderBy('t.transactionTime', 'DESC')
          .addOrderBy('t.id', 'DESC')
          .stream()
        const stop = () => rows.destroy()
        response.once('close', stop)
        try {
          if (response.destroyed) return
          response.setHeader('Cache-Control', 'no-store')
          response.setHeader(
            'Content-Disposition',
            'attachment; filename="transactions.' + format + '"',
          )
          response.setHeader(
            'Content-Type',
            format === 'csv'
              ? 'text/csv; charset=utf-8'
              : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          )
          if (format === 'csv')
            await writeCsv(rows, response, name, !query.template)
          else await writeExcel(rows, response, name)
        } catch (error) {
          response.destroy()
          throw error
        } finally {
          response.off('close', stop)
          rows.destroy()
        }
      })
    } finally {
      this.active.delete(userId)
    }
  }
}
