import { useLedgerScope, useLedgerNavigate } from '../components/Auth/ledger-scope'
import { Loading } from '../components/Loading'
import {
  ArrowDown,
  ArrowUp,
  CalendarRange,
  ChartNoAxesColumnIncreasing,
  ChevronRight,
  ListOrdered,
  Minus,
  Pencil,
  RefreshCw,
  Search,
  Sun,
  Trash2,
  type LucideIcon,
} from 'lucide-react'
import { useCallback, useEffect, useMemo, useState } from 'react'

import { deleteTransaction, fetchDashboardOverview } from '../api/ledger'
import type {
  DashboardOverview,
  DashboardSummary,
  DashboardTransactionGroup,
  DashboardTrend,
  LedgerTransaction,
} from '../api/types'
import { CategoryIcon } from '../components/CategoryIcon/CategoryIcon'
import { Dialog } from '../components/Dialog'
import { Navbar } from '../components/Navbar'
import { SwipeCell } from '../components/SwipeCell'
import { Tabbar, type TabId } from '../components/Tarbar'
import { useToast } from '../components/Toast'
import './HomePage.css'

const ZONE = 'Asia/Shanghai'
const DEFAULT_ICON_COLOR = '#64748b'
const RECENT_TRANSACTION_LIMIT = 10
const WEEKDAYS = ['周日', '周一', '周二', '周三', '周四', '周五', '周六']

interface PeriodSummaryData extends DashboardSummary {
  label: string
  icon: LucideIcon
}

function shanghaiDateParts(date = new Date()) {
  const parts = new Intl.DateTimeFormat('zh-CN', {
    timeZone: ZONE,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(date)
  const get = (type: Intl.DateTimeFormatPartTypes) =>
    parts.find((part) => part.type === type)?.value ?? ''
  return { year: get('year'), month: get('month'), day: get('day') }
}

function formatCents(value: string) {
  if (!/^-?\d+$/.test(value)) return '--'
  const cents = BigInt(value)
  const negative = cents < 0n
  const absolute = negative ? -cents : cents
  const yuan = (absolute / 100n)
    .toString()
    .replace(/\B(?=(\d{3})+(?!\d))/g, ',')
  return `${negative ? '-' : ''}${yuan}.${(absolute % 100n).toString().padStart(2, '0')}`
}

function formatTransactionAmount(transaction: LedgerTransaction) {
  const prefix =
    transaction.transactionType === 1
      ? '-'
      : transaction.transactionType === 2
        ? '+'
        : ''
  return `${prefix}¥ ${formatCents(transaction.amount)}`
}

function dateKey(date: Date) {
  const parts = shanghaiDateParts(date)
  return `${parts.year}-${parts.month}-${parts.day}`
}

function previousDateKey() {
  const formatter = new Intl.DateTimeFormat('en-CA', {
    timeZone: ZONE,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  })
  const now = new Date()
  for (let hours = 24; hours <= 48; hours += 24) {
    const candidate = formatter.format(
      new Date(now.getTime() - hours * 60 * 60 * 1000),
    )
    if (candidate !== dateKey(now)) return candidate
  }
  return formatter.format(new Date(now.getTime() - 24 * 60 * 60 * 1000))
}

function groupHeading(date: string) {
  const [, month, day] = date.split('-')
  if (date === dateKey(new Date())) {
    return { label: '今天', detail: `${month} 月 ${day} 日` }
  }
  if (date === previousDateKey()) {
    return { label: '昨天', detail: `${month} 月 ${day} 日` }
  }
  const weekday = WEEKDAYS[new Date(`${date}T12:00:00+08:00`).getUTCDay()]
  return { label: `${month} 月 ${day} 日`, detail: weekday }
}

function transactionTime(value: string) {
  return new Intl.DateTimeFormat('zh-CN', {
    timeZone: ZONE,
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).format(new Date(value))
}

function limitRecentTransactionGroups(
  groups: DashboardTransactionGroup[],
): DashboardTransactionGroup[] {
  let remaining = RECENT_TRANSACTION_LIMIT

  return groups.flatMap((group) => {
    if (remaining <= 0) return []
    const list = group.list.slice(0, remaining)
    remaining -= list.length
    if (list.length === group.list.length) return [group]

    const totals = list.reduce(
      (sum, transaction) => {
        if (transaction.transactionType === 1) {
          sum.expense += BigInt(transaction.amount)
        }
        if (transaction.transactionType === 2) {
          sum.income += BigInt(transaction.amount)
        }
        return sum
      },
      { income: 0n, expense: 0n },
    )
    return [
      {
        ...group,
        list,
        income: totals.income.toString(),
        expense: totals.expense.toString(),
      },
    ]
  })
}

function TrendValue({ trend }: { trend: DashboardTrend }) {
  if (trend.direction === null || trend.percentage === null) {
    return (
      <span className="trend-value">
        <span>较上月 --</span>
      </span>
    )
  }
  const Icon =
    trend.direction === 'up'
      ? ArrowUp
      : trend.direction === 'down'
        ? ArrowDown
        : Minus
  return (
    <span className={`trend-value trend-value--${trend.direction}`}>
      <span>较上月</span>
      <Icon aria-hidden="true" size={16} strokeWidth={2.6} />
      <span>{trend.percentage.toFixed(1)}%</span>
    </span>
  )
}

function MonthlyOverview({ data, onOpenChart }: { data: DashboardOverview['month']; onOpenChart: () => void }) {
  return (
    <section className="overview-card" aria-labelledby="overview-title">
      <div className="overview-card__wash overview-card__wash--one" />
      <div className="overview-card__wash overview-card__wash--two" />
      <div className="overview-card__header">
        <div>
          <p className="section-kicker" id="overview-title">本月支出</p>
          <p className="overview-card__amount">
            <span>¥</span> {formatCents(data.expense)}
          </p>
          <TrendValue trend={data.trends.expense} />
        </div>
        <button className="overview-card__chart" type="button" aria-label="查看收支图表" onClick={onOpenChart}>
          <ChartNoAxesColumnIncreasing aria-hidden="true" size={28} strokeWidth={2.1} />
        </button>
      </div>
      <div className="overview-card__secondary">
        <div className="overview-metric">
          <p>本月收入</p>
          <strong>¥ {formatCents(data.income)}</strong>
          <TrendValue trend={data.trends.income} />
        </div>
        <div className="overview-metric">
          <p>本月结余</p>
          <strong>¥ {formatCents(data.balance)}</strong>
          <TrendValue trend={data.trends.balance} />
        </div>
      </div>
    </section>
  )
}

function PeriodSummaryCard({ summary }: { summary: PeriodSummaryData }) {
  const Icon = summary.icon
  return (
    <button className="period-card" type="button" aria-label={`查看${summary.label}收支`}>
      <div className="period-card__header">
        <h2>{summary.label}</h2>
        <span className="period-card__icon">
          <Icon aria-hidden="true" size={24} strokeWidth={2.1} />
        </span>
      </div>
      <div className="period-card__figures">
        <div><span>支出</span><strong>¥ {formatCents(summary.expense)}</strong></div>
        <div><span>收入</span><strong className="is-income">¥ {formatCents(summary.income)}</strong></div>
      </div>
    </button>
  )
}

function TransactionRow({
  transaction,
  open,
  onOpenChange,
  onEdit,
  onDelete,
}: {
  transaction: LedgerTransaction
  open: boolean
  onOpenChange: (open: boolean) => void
  onEdit: () => void
  onDelete: () => void
}) {
  const { ledger } = useLedgerScope()
  const isTransfer = transaction.transactionType === 3
  const category = isTransfer
    ? '转账'
    : transaction.parentCategoryName || transaction.categoryName || '未分类'
  const detail =
    !isTransfer && transaction.parentCategoryName
      ? transaction.categoryName
      : null
  const account = isTransfer
    ? `${transaction.accountName || '未知账户'} → ${transaction.targetAccountName || '未知账户'}`
    : transaction.accountName || '未知账户'
  return (
    <SwipeCell
      actionWidth={144}
      disabled={ledger.isArchived}
      open={open}
      onOpenChange={onOpenChange}
      actions={ledger.isArchived ? null : (
        <>
          <button type="button" onClick={onEdit}>
            <Pencil aria-hidden="true" size={17} />
            编辑
          </button>
          <button type="button" onClick={onDelete}>
            <Trash2 aria-hidden="true" size={17} />
            删除
          </button>
        </>
      )}
    >
      <button className="transaction-row" type="button" onClick={onEdit}>
        <span
          className="transaction-row__icon"
          style={{ backgroundColor: transaction.iconColor || DEFAULT_ICON_COLOR }}
        >
          <CategoryIcon
            name={transaction.iconKey || 'other'}
            svgContent={transaction.svgContent}
            size={26}
            color="#fff"
          />
        </span>
        <span className="transaction-row__description">
          <span className="transaction-row__name">
            {category}{detail ? ` · ${detail}` : ''}
          </span>
          <span className="transaction-row__remark">
            {transaction.timePrecision === 1 ? account : `${transactionTime(transaction.transactionTime)} · ${account}`}
          </span>
          <span className="transaction-row__account">
            {
              [
                transaction.memberName,
                transaction.merchantName,
                transaction.remark?.trim(),
              ]
                .filter((text) => text)
                .join(' · ')
            }
          </span>
        </span>
        <span className={`transaction-row__amount transaction-row__amount--${isTransfer ? 'transfer' : transaction.transactionType === 2 ? 'income' : 'expense'}`}>
          {formatTransactionAmount(transaction)}
        </span>
      </button>
    </SwipeCell>
  )
}

function TransactionGroupView({
  group,
  openId,
  onOpenChange,
  onEdit,
  onDelete,
}: {
  group: DashboardTransactionGroup
  openId: string | null
  onOpenChange: (id: string, open: boolean) => void
  onEdit: (transaction: LedgerTransaction) => void
  onDelete: (transaction: LedgerTransaction) => void
}) {
  const heading = groupHeading(group.date)
  return (
    <section className="transaction-group" aria-labelledby={`group-${group.date}`}>
      <header className="transaction-group__header">
        <div><h3 id={`group-${group.date}`}>{heading.label}</h3><span>{heading.detail}</span></div>
        <p><span>支出 ¥ {formatCents(group.expense)}</span><span className="is-income">收入 ¥ {formatCents(group.income)}</span></p>
      </header>
      <div className="transaction-group__list">
        {group.list.map((transaction) => (
          <TransactionRow
            key={transaction.id}
            transaction={transaction}
            open={openId === transaction.id}
            onOpenChange={(open) => onOpenChange(transaction.id, open)}
            onEdit={() => onEdit(transaction)}
            onDelete={() => onDelete(transaction)}
          />
        ))}
      </div>
    </section>
  )
}

function RecentTransactions({
  groups,
  onViewMore,
  openId,
  onOpenChange,
  onEdit,
  onDelete,
}: {
  groups: DashboardTransactionGroup[]
  onViewMore: () => void
  openId: string | null
  onOpenChange: (id: string, open: boolean) => void
  onEdit: (transaction: LedgerTransaction) => void
  onDelete: (transaction: LedgerTransaction) => void
}) {
  return (
    <section className="recent-card" aria-labelledby="recent-title">
      <header className="recent-card__header">
        <h2 id="recent-title">最近流水</h2>
      </header>
      <div className="recent-card__body">
        {groups.length ? (
          groups.map((group) => (
            <TransactionGroupView
              group={group}
              key={group.date}
              openId={openId}
              onOpenChange={onOpenChange}
              onEdit={onEdit}
              onDelete={onDelete}
            />
          ))
        ) : (
          <div className="home-state home-state--empty">暂无流水，去记下第一笔吧</div>
        )}
      </div>
      <button className="recent-card__more" type="button" onClick={onViewMore}>
        <span>查看更多流水</span>
        <ChevronRight aria-hidden="true" size={18} strokeWidth={2.1} />
      </button>
    </section>
  )
}

export function HomePage() {
  const { ledger } = useLedgerScope()
  const navigate = useLedgerNavigate()
  const [data, setData] = useState<DashboardOverview | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [retryKey, setRetryKey] = useState(0)
  const [openTransactionId, setOpenTransactionId] = useState<string | null>(null)
  const [pendingDelete, setPendingDelete] = useState<LedgerTransaction | null>(null)
  const [deleting, setDeleting] = useState(false)
  const toast = useToast()

  const load = useCallback((signal: AbortSignal) => {
    setLoading(true)
    setError(null)
    setData(null)
    fetchDashboardOverview(ledger.id, signal)
      .then(setData)
      .catch((reason: unknown) => {
        if (signal.aborted) return
        setError(reason instanceof Error ? reason.message : '首页数据加载失败')
      })
      .finally(() => {
        if (!signal.aborted) setLoading(false)
      })
  }, [ledger.id])

  useEffect(() => {
    const controller = new AbortController()
    load(controller.signal)
    return () => controller.abort()
  }, [load, retryKey])

  const handleTabClick = (tabId: TabId) => {
    if (tabId === 'add') return navigate('/tally')
    if (tabId === 'chart') return navigate('/chart')
    if (tabId === 'bill') return navigate('/bill')
    if (tabId === 'profile') return navigate('/profile')
  }

  const periodSummaries: PeriodSummaryData[] = data
    ? [
        { label: '今日', ...data.today, icon: Sun },
        { label: '本周', ...data.week, icon: CalendarRange },
      ]
    : []
  const recentGroups = useMemo(
    () => limitRecentTransactionGroups(data?.recent.groups ?? []),
    [data],
  )
  const openEditor = (transaction: LedgerTransaction) => {
    setOpenTransactionId(null)
    navigate(`/tally/${transaction.id}`, { state: { returnTo: '/home' } })
  }
  const requestDelete = (transaction: LedgerTransaction) => {
    setOpenTransactionId(null)
    setPendingDelete(transaction)
  }
  const confirmDelete = async () => {
    if (!pendingDelete || deleting || ledger.isArchived) return
    setDeleting(true)
    try {
      await deleteTransaction(ledger.id, pendingDelete.id)
      setPendingDelete(null)
      toast.success('流水已删除，账户余额已同步调整')
      setRetryKey((key) => key + 1)
    } catch (reason) {
      toast.error(reason instanceof Error ? reason.message : '删除流水失败')
    } finally {
      setDeleting(false)
    }
  }

  return (
    <div className="home-page">
      <main className="home-content">
        <Navbar
          title={ledger.isArchived ? ledger.name + '（已归档）' : ledger.name}
          right={
            <div className="home-navbar__actions">
              <button className="home-navbar__flow" type="button" aria-label="搜索流水" onClick={() => navigate('/search')}>
                <Search aria-hidden="true" size={20} />
              </button>
              <button
                className="home-navbar__flow"
                type="button"
                aria-label="查看全部流水"
                onClick={() => navigate('/flow')}
              >
                <ListOrdered aria-hidden="true" size={20} strokeWidth={2.1} />
                <span>流水</span>
              </button>
            </div>
          }
        />
        {loading && <div className="home-state"><Loading text="正在加载首页数据…" /></div>}
        {!loading && error && (
          <div className="home-state home-state--error" role="alert">
            <p>{error}</p>
            <button type="button" onClick={() => setRetryKey((key) => key + 1)}>
              <RefreshCw aria-hidden="true" size={17} />
              重新加载
            </button>
          </div>
        )}
        {!loading && data && (
          <>
            <MonthlyOverview data={data.month} onOpenChart={() => navigate('/chart')} />
            <section className="period-grid" aria-label="周期统计">
              {periodSummaries.map((summary) => <PeriodSummaryCard key={summary.label} summary={summary} />)}
            </section>
            <RecentTransactions
              groups={recentGroups}
              onViewMore={() => navigate('/flow')}
              openId={openTransactionId}
              onOpenChange={(id, open) => setOpenTransactionId(open ? id : null)}
              onEdit={openEditor}
              onDelete={requestDelete}
            />
          </>
        )}
        <div className="home-scroll-spacer" aria-hidden="true" />
      </main>
      <Tabbar addDisabled={ledger.isArchived} activeTab="home" onTabClick={handleTabClick} />
      <Dialog
        open={pendingDelete !== null}
        title="删除流水"
        description="确定删除这笔流水吗？删除后账户余额将同步调整。"
        confirmText="删除"
        cancelText="取消"
        danger
        loading={deleting}
        onConfirm={confirmDelete}
        onCancel={() => setPendingDelete(null)}
      />
    </div>
  )
}
