import { fetchAccounts, fetchCategories } from '../api/ledger'
import { fetchMerchants } from '../api/merchants'
import { fetchMembers } from '../api/members'
import { fetchExpenseProjects } from '../api/expense-projects'
import type { LedgerCategory, TransactionQuery } from '../api/types'

export type FlowType = 'all' | 'expense' | 'income' | 'transfer'
export type DatePreset =
  | 'all'
  | 'today'
  | 'yesterday'
  | 'last7Days'
  | 'last30Days'
  | 'thisWeek'
  | 'lastWeek'
  | 'thisMonth'
  | 'lastMonth'
  | 'thisQuarter'
  | 'lastQuarter'
  | 'thisYear'
  | 'lastYear'
  | 'custom'
export interface Filters {
  type: FlowType
  datePreset: DatePreset
  startDate: string
  endDate: string
  categoryIds: string[]
  accountIds: string[]
  merchantIds: string[]
  expenseProjectIds: string[]
  memberIds: string[]
  minimum: string
  maximum: string
}

export const ZONE = 'Asia/Shanghai'

export const EMPTY_FILTERS: Filters = {
  type: 'all',
  datePreset: 'all',
  startDate: '',
  endDate: '',
  categoryIds: [],
  merchantIds: [],
  expenseProjectIds: [],
  memberIds: [],
  accountIds: [],
  minimum: '',
  maximum: '',
}

function dateFromParts(year: number, month: number, day: number) {
  return `${year.toString().padStart(4, '0')}-${month
    .toString()
    .padStart(2, '0')}-${day.toString().padStart(2, '0')}`
}

function dateParts(date: string) {
  const [year, month, day] = date.split('-').map(Number)
  return { year, month, day }
}

export function shiftDate(date: string, days: number) {
  const { year, month, day } = dateParts(date)
  const value = new Date(Date.UTC(year, month - 1, day + days))
  return dateFromParts(
    value.getUTCFullYear(),
    value.getUTCMonth() + 1,
    value.getUTCDate(),
  )
}

function daysInMonth(year: number, month: number) {
  return new Date(Date.UTC(year, month, 0)).getUTCDate()
}

function endOfMonth(year: number, month: number) {
  return dateFromParts(year, month, daysInMonth(year, month))
}

export function presetRange(
  preset: Exclude<DatePreset, 'custom'>,
  now = new Date(),
) {
  const today = shanghaiDateKey(now)
  const { year, month } = dateParts(today)
  if (preset === 'all') return { startDate: '', endDate: '' }
  if (preset === 'today') return { startDate: today, endDate: today }
  if (preset === 'yesterday') {
    const yesterday = shiftDate(today, -1)
    return { startDate: yesterday, endDate: yesterday }
  }
  if (preset === 'last7Days') {
    return { startDate: shiftDate(today, -6), endDate: today }
  }
  if (preset === 'last30Days') {
    return { startDate: shiftDate(today, -29), endDate: today }
  }
  if (preset === 'thisWeek' || preset === 'lastWeek') {
    const weekday = new Date(`${today}T12:00:00+08:00`).getUTCDay()
    const monday = shiftDate(today, -(weekday === 0 ? 6 : weekday - 1))
    const startDate = preset === 'lastWeek' ? shiftDate(monday, -7) : monday
    return { startDate, endDate: shiftDate(startDate, 6) }
  }
  if (preset === 'thisMonth') {
    return {
      startDate: dateFromParts(year, month, 1),
      endDate: endOfMonth(year, month),
    }
  }
  if (preset === 'lastMonth') {
    const previous = new Date(Date.UTC(year, month - 2, 1))
    const previousYear = previous.getUTCFullYear()
    const previousMonth = previous.getUTCMonth() + 1
    return {
      startDate: dateFromParts(previousYear, previousMonth, 1),
      endDate: endOfMonth(previousYear, previousMonth),
    }
  }
  if (preset === 'thisQuarter' || preset === 'lastQuarter') {
    let quarterStartMonth = Math.floor((month - 1) / 3) * 3 + 1
    let quarterYear = year
    if (preset === 'lastQuarter') {
      quarterStartMonth -= 3
      if (quarterStartMonth < 1) {
        quarterStartMonth += 12
        quarterYear -= 1
      }
    }
    return {
      startDate: dateFromParts(quarterYear, quarterStartMonth, 1),
      endDate: endOfMonth(quarterYear, quarterStartMonth + 2),
    }
  }
  const targetYear = preset === 'lastYear' ? year - 1 : year
  return {
    startDate: `${targetYear}-01-01`,
    endDate: `${targetYear}-12-31`,
  }
}

export const flowTypes: Array<{
  id: FlowType
  label: string
  apiValue?: 1 | 2 | 3
}> = [
  { id: 'all', label: '全部' },
  { id: 'expense', label: '支出', apiValue: 1 },
  { id: 'income', label: '收入', apiValue: 2 },
  { id: 'transfer', label: '转账', apiValue: 3 },
]

function yuanToCents(value: string) {
  const [yuan, fraction = ''] = value.split('.')
  return `${yuan}${fraction.padEnd(2, '0')}`.replace(/^0+(?=\d)/, '')
}

export function shanghaiDateKey(value: string | Date) {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: ZONE,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(new Date(value))
}

function nextShanghaiDay(date: string) {
  const next = new Date(`${date}T00:00:00Z`)
  next.setUTCDate(next.getUTCDate() + 1)
  return next.toISOString().slice(0, 10)
}

export function buildQuery(
  filters: Filters,
  keyword: string,
): TransactionQuery {
  return {
    startTime: filters.startDate
      ? new Date(`${filters.startDate}T00:00:00+08:00`).toISOString()
      : undefined,
    endTime: filters.endDate
      ? new Date(
          `${nextShanghaiDay(filters.endDate)}T00:00:00+08:00`,
        ).toISOString()
      : undefined,
    transactionType: flowTypes.find((item) => item.id === filters.type)
      ?.apiValue,
    categoryIds: filters.categoryIds,
    accountIds: filters.accountIds,
    merchantIds: filters.merchantIds,
    expenseProjectIds: filters.expenseProjectIds,
    memberIds: filters.memberIds,
    minAmount: filters.minimum ? yuanToCents(filters.minimum) : undefined,
    maxAmount: filters.maximum ? yuanToCents(filters.maximum) : undefined,
    keyword: keyword || undefined,
  }
}

export function categoryIds(category: LedgerCategory) {
  return [category.id, ...category.children.map((child) => child.id)]
}

export function withFlowType(
  draft: Filters,
  type: FlowType,
  categories: LedgerCategory[],
): Filters {
  const apiType = flowTypes.find((item) => item.id === type)?.apiValue
  const validIds = new Set(
    categories
      .filter((category) => !apiType || category.categoryType === apiType)
      .flatMap(categoryIds),
  )
  return {
    ...draft,
    type,
    merchantIds:
      type === 'income' || type === 'transfer' ? [] : draft.merchantIds,
    expenseProjectIds:
      type === 'income' || type === 'transfer' ? [] : draft.expenseProjectIds,
    categoryIds: !apiType
      ? draft.categoryIds
      : apiType === 3
        ? []
        : draft.categoryIds.filter((id) => validIds.has(id)),
  }
}

export function filterError(draft: Filters) {
  const pattern = /^(0|[1-9]\d*)(\.\d{1,2})?$/
  if (draft.startDate && draft.endDate && draft.startDate > draft.endDate)
    return '开始日期不能晚于结束日期'
  if (
    (draft.minimum && !pattern.test(draft.minimum)) ||
    (draft.maximum && !pattern.test(draft.maximum))
  )
    return '金额须为非负数，且最多保留两位小数'
  if (
    draft.minimum &&
    draft.maximum &&
    BigInt(yuanToCents(draft.minimum)) > BigInt(yuanToCents(draft.maximum))
  )
    return '最低金额不能大于最高金额'
}

export async function flowOptions(id: string, signal: AbortSignal) {
  const [expense, income, accounts, members, projects, merchants] =
    await Promise.all([
      fetchCategories(id, 1, signal),
      fetchCategories(id, 2, signal),
      fetchAccounts(),
      fetchMembers(id, signal),
      fetchExpenseProjects(id, 'all', signal),
      fetchMerchants(id, signal),
    ])
  return {
    categories: [...expense, ...income],
    accounts,
    members,
    projects,
    merchants,
  }
}
