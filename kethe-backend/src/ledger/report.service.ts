import { resolveLedgerId } from './personal-ledger.service'
import { BadRequestException, Injectable } from '@nestjs/common'
import { DataSource } from 'typeorm'
import dayjs from 'dayjs'
import utc from 'dayjs/plugin/utc'
import timezone from 'dayjs/plugin/timezone'
import isoWeek from 'dayjs/plugin/isoWeek'
import {
  AccountTransactionsQueryDto,
  CategoryReportQueryDto,
  MonthQueryDto,
  TransactionQueryDto,
  TrendQueryDto,
  YearQueryDto,
} from './dto/ledger.dto'
import { Transaction } from './entities/transaction.entity'
import { Account } from '../user/entities/account.entity'
import { LedgerService } from './ledger.service'

dayjs.extend(utc)
dayjs.extend(timezone)
dayjs.extend(isoWeek)
const ZONE = 'Asia/Shanghai'
const DASHBOARD_RECENT_TRANSACTION_LIMIT = 10

interface SummaryRow {
  income: string | null
  expense: string | null
}

type Summary = { income: string; expense: string }

export interface Trend {
  direction: 'up' | 'down' | 'flat' | null
  percentage: number | null
}

@Injectable()
export class ReportService {
  constructor(
    private readonly dataSource: DataSource,
    private readonly ledger: LedgerService,
  ) {}

  async dashboard(userId: number, requestedLedgerId?: string) {
    const ledgerId = await resolveLedgerId(
      this.dataSource.manager,
      userId,
      requestedLedgerId,
    )
    const currentMonth = dayjs().tz(ZONE).format('YYYY-MM')
    const month = this.monthRange(currentMonth)
    const previousMonth = this.monthRange(
      dayjs
        .tz(`${currentMonth}-01`, ZONE)
        .subtract(1, 'month')
        .format('YYYY-MM'),
    )
    const now = dayjs().tz(ZONE)
    const today = this.range(
      now.startOf('day'),
      now.add(1, 'day').startOf('day'),
    )
    const week = this.range(
      now.startOf('isoWeek'),
      now.startOf('isoWeek').add(1, 'week'),
    )
    const [
      monthSummary,
      previousMonthSummary,
      todaySummary,
      weekSummary,
      recent,
    ] = await Promise.all([
      this.summary(userId, ledgerId, month.start, month.end),
      this.summary(userId, ledgerId, previousMonth.start, previousMonth.end),
      this.summary(userId, ledgerId, today.start, today.end),
      this.summary(userId, ledgerId, week.start, week.end),
      this.ledger.listRecentTransactions(
        userId,
        DASHBOARD_RECENT_TRANSACTION_LIMIT,
        ledgerId,
      ),
    ])
    return {
      month: {
        ...this.withBalance(monthSummary),
        trends: this.summaryTrends(monthSummary, previousMonthSummary),
      },
      today: this.withBalance(todaySummary),
      week: this.withBalance(weekSummary),
      recent: { list: recent.list, groups: recent.groups },
    }
  }

  async accountTransactions(
    userId: number,
    query: AccountTransactionsQueryDto,
  ) {
    if (
      !['month', 'year'].includes(query.view) ||
      (query.view === 'month' &&
        !/^[1-9]\d{3}-(0[1-9]|1[0-2])$/.test(query.month ?? '')) ||
      (query.view === 'year' && !/^[1-9]\d{3}$/.test(query.year ?? ''))
    )
      throw new BadRequestException('必须提供有效的月或年周期')
    const { start, end } =
      query.view === 'month'
        ? this.monthRange(query.month!)
        : this.yearRange(query.year!)
    const ledgerId = await resolveLedgerId(
      this.dataSource.manager,
      userId,
      query.ledgerId,
    )
    const aggregate = (field: 'accountId' | 'targetAccountId') =>
      this.dataSource
        .getRepository(Transaction)
        .createQueryBuilder('t')
        .select(`t.${field}`, 'accountId')
        .addSelect('t.transactionType', 'transactionType')
        .addSelect('COUNT(*)', 'count')
        .where('t.userId = :userId AND t.ledgerId = :ledgerId', {
          userId,
          ledgerId,
        })
        .andWhere('t.deletedAt IS NULL')
        .andWhere('t.transactionTime >= :start AND t.transactionTime < :end', {
          start,
          end,
        })
        .andWhere(
          field === 'targetAccountId'
            ? 't.transactionType = 3'
            : 't.transactionType IN (1, 2, 3)',
        )
        .groupBy(`t.${field}`)
        .addGroupBy('t.transactionType')
        .getRawMany<{
          accountId: string
          transactionType: number | string
          count: string
        }>()
    const [accounts, outgoing, incoming] = await Promise.all([
      this.dataSource.getRepository(Account).find({
        select: {
          id: true,
          name: true,
          iconKey: true,
          isEnabled: true,
          sortOrder: true,
        },
        where: { userId },
        order: { sortOrder: 'ASC', id: 'ASC' },
      }),
      aggregate('accountId'),
      aggregate('targetAccountId'),
    ])
    const counts = new Map<
      string,
      {
        expenseCount: number
        incomeCount: number
        transferOutCount: number
        transferInCount: number
      }
    >()
    for (const row of [...outgoing, ...incoming]) {
      const id = String(row.accountId)
      if (!counts.has(id))
        counts.set(id, {
          expenseCount: 0,
          incomeCount: 0,
          transferOutCount: 0,
          transferInCount: 0,
        })
    }
    for (const row of outgoing) {
      const key =
        Number(row.transactionType) === 1
          ? 'expenseCount'
          : Number(row.transactionType) === 2
            ? 'incomeCount'
            : 'transferOutCount'
      counts.get(String(row.accountId))![key] += Number(row.count)
    }
    for (const row of incoming)
      counts.get(String(row.accountId))!.transferInCount += Number(row.count)
    // Stable sort preserves the account sortOrder / bigint ID ordering for ties.
    const list = accounts
      .map((account) => {
        const detail = counts.get(String(account.id)) ?? {
          expenseCount: 0,
          incomeCount: 0,
          transferOutCount: 0,
          transferInCount: 0,
        }
        return {
          accountId: String(account.id),
          accountName: account.name,
          iconKey: account.iconKey,
          isEnabled: account.isEnabled,
          ...detail,
          totalCount: Object.values(detail).reduce(
            (sum, count) => sum + count,
            0,
          ),
        }
      })
      .sort((a, b) => b.totalCount - a.totalCount)
    return {
      view: query.view,
      ...(query.view === 'month'
        ? { month: query.month }
        : { year: query.year }),
      totalCount: list.reduce((sum, row) => sum + row.totalCount, 0),
      activeAccountCount: list.filter((row) => row.totalCount > 0).length,
      list,
    }
  }

  async trend(userId: number, query: TrendQueryDto) {
    const ledgerId = await resolveLedgerId(
      this.dataSource.manager,
      userId,
      query.ledgerId,
    )
    let start: Date
    let end: Date
    let unit: 'day' | 'month' = 'day'
    if (query.view === 'week') {
      if (!query.week) throw new BadRequestException('周视图必须提供 week')
      ;({ start, end } = this.weekRange(query.week))
    } else if (query.view === 'month') {
      if (!query.month) throw new BadRequestException('月视图必须提供 month')
      ;({ start, end } = this.monthRange(query.month))
    } else if (query.view === 'year') {
      if (!query.year) throw new BadRequestException('年视图必须提供 year')
      ;({ start, end } = this.yearRange(query.year))
      unit = 'month'
    } else {
      if (!query.startTime || !query.endTime)
        throw new BadRequestException('自定义视图必须提供开始和结束时间')
      start = new Date(query.startTime)
      end = new Date(query.endTime)
      if (start >= end)
        throw new BadRequestException('结束时间必须晚于开始时间')
    }
    const format = unit === 'month' ? '%Y-%m' : '%Y-%m-%d'
    const qb = this.dataSource
      .getRepository(Transaction)
      .createQueryBuilder('t')
      .select(
        `DATE_FORMAT(CONVERT_TZ(t.transactionTime, '+00:00', '+08:00'), '${format}')`,
        'period',
      )
      .addSelect(
        'COALESCE(SUM(CASE WHEN t.transactionType = 1 THEN t.amount ELSE 0 END), 0)',
        'expense',
      )
      .addSelect(
        'COALESCE(SUM(CASE WHEN t.transactionType = 2 THEN t.amount ELSE 0 END), 0)',
        'income',
      )
      .where(
        't.userId = :userId AND t.ledgerId = :ledgerId AND t.transactionTime >= :start AND t.transactionTime < :end',
        { userId, ledgerId, start, end },
      )
      .andWhere('t.transactionType IN (1, 2)')
    if (query.accountId)
      qb.andWhere('t.accountId = :accountId', { accountId: query.accountId })
    const rows = await qb
      .groupBy('period')
      .orderBy('period', 'ASC')
      .getRawMany<{ period: string; income: string; expense: string }>()
    const byPeriod = new Map(rows.map((row) => [row.period, row]))
    const cursor = dayjs(start).tz(ZONE).startOf(unit)
    const finish = dayjs(end).tz(ZONE)
    const points: Array<{ period: string; income: string; expense: string }> =
      []
    for (let date = cursor; date.isBefore(finish); date = date.add(1, unit)) {
      const period = date.format(unit === 'month' ? 'YYYY-MM' : 'YYYY-MM-DD')
      const row = byPeriod.get(period)
      points.push({
        period,
        income: String(row?.income ?? '0'),
        expense: String(row?.expense ?? '0'),
      })
    }
    return { view: query.view, points }
  }

  async categories(userId: number, query: CategoryReportQueryDto) {
    const ledgerId = await resolveLedgerId(
      this.dataSource.manager,
      userId,
      query.ledgerId,
    )
    if (new Date(query.startTime) >= new Date(query.endTime)) {
      throw new BadRequestException('结束时间必须晚于开始时间')
    }
    const qb = this.dataSource
      .getRepository(Transaction)
      .createQueryBuilder('t')
      .innerJoin('categories', 'c', 'c.id = t.categoryId')
      .leftJoin('categories', 'p', 'p.id = c.parentId')
      .leftJoin('category_icon_resources', 'ci', 'ci.id = c.iconId')
      .leftJoin('category_icon_resources', 'pi', 'pi.id = p.iconId')
      .select(
        query.parentCategoryId ? 'c.id' : 'COALESCE(p.id, c.id)',
        'categoryId',
      )
      .addSelect(
        query.parentCategoryId ? 'c.name' : 'COALESCE(p.name, c.name)',
        'categoryName',
      )
      .addSelect(
        query.parentCategoryId
          ? 'COALESCE(ci.iconKey, pi.iconKey)'
          : 'COALESCE(pi.iconKey, ci.iconKey)',
        'iconKey',
      )
      .addSelect(
        query.parentCategoryId
          ? 'COALESCE(ci.svgContent, pi.svgContent)'
          : 'COALESCE(pi.svgContent, ci.svgContent)',
        'svgContent',
      )
      .addSelect(
        query.parentCategoryId
          ? 'COALESCE(ci.color, pi.color)'
          : 'COALESCE(pi.color, ci.color)',
        'iconColor',
      )
      .addSelect(
        query.parentCategoryId
          ? '0'
          : 'EXISTS(SELECT 1 FROM categories child WHERE child.parentId = COALESCE(p.id, c.id) AND child.userId = :userId AND child.deletedAt IS NULL)',
        'hasChildren',
      )
      .addSelect('SUM(t.amount)', 'amount')
      .where(
        't.userId = :userId AND t.ledgerId = :ledgerId AND t.transactionType = :transactionType',
        {
          userId,
          ledgerId,
          transactionType: query.transactionType,
        },
      )
      .andWhere('t.transactionTime >= :start AND t.transactionTime < :end', {
        start: new Date(query.startTime),
        end: new Date(query.endTime),
      })
    if (query.accountId)
      qb.andWhere('t.accountId = :accountId', { accountId: query.accountId })
    if (query.parentCategoryId)
      qb.andWhere('c.parentId = :parentId', {
        parentId: query.parentCategoryId,
      })
    qb.groupBy(query.parentCategoryId ? 'c.id' : 'COALESCE(p.id, c.id)')
      .addGroupBy('categoryName')
      .addGroupBy('iconKey')
      .addGroupBy('svgContent')
      .addGroupBy('iconColor')
      .addGroupBy('hasChildren')
      .orderBy('amount', 'DESC')
    const rows = await qb.getRawMany<{
      categoryId: string
      categoryName: string
      amount: string
      iconKey: string | null
      svgContent: string | null
      iconColor: string | null
      hasChildren: boolean | number | string
    }>()
    const total = rows.reduce((sum, row) => sum + BigInt(row.amount), 0n)
    return {
      total: total.toString(),
      list: rows.map((row) => ({
        categoryId: String(row.categoryId),
        categoryName: row.categoryName,
        amount: String(row.amount),
        iconKey: row.iconKey,
        svgContent: row.svgContent,
        iconColor: row.iconColor,
        hasChildren: Boolean(Number(row.hasChildren)),
        percentage:
          total === 0n
            ? 0
            : Number((BigInt(row.amount) * 10000n) / total) / 100,
      })),
    }
  }

  async yearlyBill(userId: number, query: YearQueryDto) {
    const ledgerId = await resolveLedgerId(
      this.dataSource.manager,
      userId,
      query.ledgerId,
    )
    const range = this.yearRange(query.year)
    const trend = await this.trend(userId, {
      view: 'year',
      year: query.year,
      ledgerId,
    })
    const summary = await this.summary(userId, ledgerId, range.start, range.end)
    return {
      year: query.year,
      ...this.withBalance(summary),
      months: trend.points,
    }
  }

  async monthlyBill(userId: number, query: MonthQueryDto) {
    const ledgerId = await resolveLedgerId(
      this.dataSource.manager,
      userId,
      query.ledgerId,
    )
    const range = this.monthRange(query.month)
    const [summary, trend, categories, transactions] = await Promise.all([
      this.summary(userId, ledgerId, range.start, range.end),
      this.trend(userId, { view: 'month', month: query.month, ledgerId }),
      Promise.all(
        [1, 2].map((transactionType) =>
          this.categories(userId, {
            ledgerId,
            transactionType: transactionType as 1 | 2,
            startTime: range.start.toISOString(),
            endTime: range.end.toISOString(),
          }),
        ),
      ),
      this.ledger.listAllTransactions(
        userId,
        Object.assign(new TransactionQueryDto(), {
          startTime: range.start.toISOString(),
          endTime: range.end.toISOString(),
        }),
        ledgerId,
      ),
    ])
    return {
      month: query.month,
      ...this.withBalance(summary),
      dailyTrend: trend.points,
      categories: { expense: categories[0], income: categories[1] },
      transactions,
      transactionTotal: transactions.length,
    }
  }

  private async summary(
    userId: number,
    ledgerId: string,
    start: Date,
    end: Date,
  ): Promise<{ income: string; expense: string }> {
    const row = (await this.dataSource
      .getRepository(Transaction)
      .createQueryBuilder('t')
      .select(
        'COALESCE(SUM(CASE WHEN t.transactionType = 1 THEN t.amount ELSE 0 END), 0)',
        'expense',
      )
      .addSelect(
        'COALESCE(SUM(CASE WHEN t.transactionType = 2 THEN t.amount ELSE 0 END), 0)',
        'income',
      )
      .where(
        't.userId = :userId AND t.ledgerId = :ledgerId AND t.transactionTime >= :start AND t.transactionTime < :end',
        { userId, ledgerId, start, end },
      )
      .andWhere('t.transactionType IN (1, 2)')
      .getRawOne()) as SummaryRow
    return {
      income: String(row.income ?? '0'),
      expense: String(row.expense ?? '0'),
    }
  }

  private withBalance(summary: { income: string; expense: string }) {
    return {
      ...summary,
      balance: (BigInt(summary.income) - BigInt(summary.expense)).toString(),
    }
  }

  private summaryTrends(current: Summary, previous: Summary) {
    const currentWithBalance = this.withBalance(current)
    const previousWithBalance = this.withBalance(previous)
    return {
      income: this.calculateTrend(
        currentWithBalance.income,
        previousWithBalance.income,
      ),
      expense: this.calculateTrend(
        currentWithBalance.expense,
        previousWithBalance.expense,
      ),
      balance: this.calculateTrend(
        currentWithBalance.balance,
        previousWithBalance.balance,
      ),
    }
  }

  private calculateTrend(currentValue: string, previousValue: string): Trend {
    const current = BigInt(currentValue)
    const previous = BigInt(previousValue)
    if (previous === 0n) return { direction: null, percentage: null }
    if (current === previous) return { direction: 'flat', percentage: 0 }

    const difference = current - previous
    const denominator = previous < 0n ? -previous : previous
    const percentageTenths =
      ((difference < 0n ? -difference : difference) * 1000n +
        denominator / 2n) /
      denominator
    return {
      direction: difference > 0n ? 'up' : 'down',
      percentage: Number(percentageTenths) / 10,
    }
  }

  private monthRange(month: string) {
    const start = dayjs.tz(`${month}-01`, ZONE).startOf('month')
    return this.range(start, start.add(1, 'month'))
  }

  private weekRange(week: string) {
    const [yearText, weekText] = week.split('-W')
    const start = dayjs
      .tz(`${yearText}-01-04`, ZONE)
      .startOf('isoWeek')
      .add(Number(weekText) - 1, 'week')
    return this.range(start, start.add(1, 'week'))
  }

  private yearRange(year: string) {
    const start = dayjs.tz(`${year}-01-01`, ZONE).startOf('year')
    return this.range(start, start.add(1, 'year'))
  }

  private range(start: dayjs.Dayjs, end: dayjs.Dayjs) {
    return { start: start.utc().toDate(), end: end.utc().toDate() }
  }
}
