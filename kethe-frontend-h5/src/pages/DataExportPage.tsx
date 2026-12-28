import { useEffect, useMemo, useRef, useState } from 'react'
import { useLocation } from 'react-router-dom'
import {
  BookOpen,
  CheckCircle2,
  ChevronRight,
  Download,
  FileSpreadsheet,
  FileText,
  Share,
  ShieldCheck,
  SlidersHorizontal,
} from 'lucide-react'
import {
  downloadExport,
  previewExport,
  type ExportFormat,
} from '../api/exports'
import {
  useLedgerNavigate,
  useLedgerScope,
} from '../components/Auth/ledger-scope'
import { DatePicker } from '../components/DatePicker'
import { SettingsHeader } from '../components/SettingsHeader'
import { useToast } from '../components/Toast'
import {
  buildQuery,
  EMPTY_FILTERS,
  filterError,
  flowOptions,
  flowTypes,
  presetRange,
  withFlowType,
  type Filters,
} from './flow-filters'
import { FilterSheet } from './FlowPage'
import './DataExportPage.css'

const periods = [
  ['thisMonth', '本月'],
  ['lastMonth', '上月'],
  ['thisYear', '今年'],
  ['lastYear', '去年'],
] as const
const formats = [
  ['xlsx', 'Excel', '适合查看、编辑和统计分析', FileSpreadsheet],
  ['csv', 'CSV', '适合数据迁移和其他工具导入', FileText],
] as const
const emptyOptions = {
  categories: [],
  accounts: [],
  members: [],
  projects: [],
  merchants: [],
}
type Scope = {
  filters: Filters
  keyword: string
  userId: number
  ledgerId: string
}

function clearAdvanced({ type, datePreset, startDate, endDate }: Filters) {
  return { ...EMPTY_FILTERS, type, datePreset, startDate, endDate }
}

function save(file: File) {
  const link = document.createElement('a')
  link.href = URL.createObjectURL(file)
  link.download = file.name
  document.body.append(link)
  link.click()
  link.remove()
  window.setTimeout(() => URL.revokeObjectURL(link.href), 60000)
}

export function DataExportPage() {
  const { ledger, ledgers, userId } = useLedgerScope()
  const scope: Scope | undefined = useLocation().state?.exportScope
  const initial =
    scope?.userId === userId && scope.ledgerId === ledger.id ? scope : undefined
  const navigate = useLedgerNavigate()
  const toast = useToast()
  const [target, setTarget] = useState(ledger)
  const [filters, setFilters] = useState<Filters>(
    () =>
      initial?.filters ?? {
        ...EMPTY_FILTERS,
        datePreset: 'thisMonth',
        ...presetRange('thisMonth'),
      },
  )
  const [keyword, setKeyword] = useState(initial?.keyword ?? '')
  const [date, setDate] = useState<'startDate' | 'endDate' | null>(null)
  const [draft, setDraft] = useState<Filters | null>(null)
  const [format, setFormat] = useState<ExportFormat>('xlsx')
  const [options, setOptions] =
    useState<Awaited<ReturnType<typeof flowOptions>>>()
  const [optionsError, setOptionsError] = useState<string | null>(null)
  const [retryOptions, setRetryOptions] = useState(0)
  const [retry, setRetry] = useState(0)
  const [preview, setPreview] = useState<{
    key: string
    total?: number
    error?: string
  }>()
  const [file, setFile] = useState<File>()
  const [busy, setBusy] = useState(false)
  const request = useRef<AbortController | null>(null)
  const { startDate, endDate } = filters
  const query = useMemo(
    () => buildQuery(filters, keyword.trim()),
    [filters, keyword],
  )
  const key = JSON.stringify([target.id, query, retry])
  const result = preview?.key === key ? preview : undefined
  const issue =
    !startDate || !endDate
      ? '请选择开始和结束日期'
      : filterError(filters) ||
        (Date.parse(endDate) - Date.parse(startDate) >= 366 * 86400000
          ? '单次最多导出 366 天'
          : '')
  const selected =
    [
      filters.categoryIds,
      filters.accountIds,
      filters.memberIds,
      filters.expenseProjectIds,
      filters.merchantIds,
    ].filter((ids) => ids.length).length +
    Number(!!(filters.minimum || filters.maximum))

  useEffect(() => {
    const controller = new AbortController()
    setOptionsError(null)
    flowOptions(target.id, controller.signal)
      .then((value) => {
        if (!controller.signal.aborted) setOptions(value)
      })
      .catch((error) => {
        if (!controller.signal.aborted)
          setOptionsError(error.message || '筛选选项加载失败')
      })
    return () => controller.abort()
  }, [target.id, retryOptions])

  useEffect(() => {
    if (issue) return
    const controller = new AbortController()
    const timer = window.setTimeout(() => {
      previewExport(target.id, query, controller.signal)
        .then(({ total }) => {
          if (!controller.signal.aborted) setPreview({ key, total })
        })
        .catch((error) => {
          if (!controller.signal.aborted)
            setPreview({ key, error: error.message || '预览失败' })
        })
    }, 300)
    return () => {
      window.clearTimeout(timer)
      controller.abort()
    }
  }, [key, target.id, query, issue])
  useEffect(() => () => request.current?.abort(), [])

  function openDate(field: 'startDate' | 'endDate') {
    if (!filters[field])
      setFilters({
        ...filters,
        datePreset: 'custom',
        [field]: presetRange('today').startDate,
      })
    setDate(field)
  }

  async function generate() {
    if (request.current || issue || !result?.total || result.total > 50000)
      return
    const controller = new AbortController()
    request.current = controller
    setBusy(true)
    try {
      const blob = await downloadExport(
        target.id,
        query,
        format,
        controller.signal,
      )
      if (controller.signal.aborted) return
      const name = target.name
        .replace(/[\\/:*?"<>|]/g, '_')
        .replace(/\p{Cc}/gu, '_')
      const dates = [startDate, endDate].join('_').replaceAll('-', '')
      const output = new File(
        [blob],
        'Kethe_' + name + '_' + dates + '.' + format,
        { type: blob.type },
      )
      setFile(output)
      if (!navigator.canShare?.({ files: [output] })) save(output)
    } catch (error) {
      if (!controller.signal.aborted)
        toast.error(error instanceof Error ? error.message : '生成文件失败')
    } finally {
      request.current = null
      setBusy(false)
    }
  }

  const total = result?.total
  const hint =
    issue ||
    result?.error ||
    (total === undefined
      ? '正在统计流水…'
      : total === 0
        ? '当前条件下暂无流水'
        : total > 50000
          ? '超过 50000 笔，请缩小范围'
          : '共 ' + total + ' 笔流水')
  return (
    <main className="export-page settings-layout">
      <SettingsHeader
        title="数据导出"
        onBack={() => (initial ? navigate(-1) : navigate('/profile'))}
      />
      <fieldset disabled={busy || !!file}>
        <h2>导出范围</h2>
        <section>
          <label className="export-row">
            <BookOpen size={19} />
            选择账本
            <select
              aria-label="选择账本"
              value={target.id}
              onChange={(event) => {
                const next = ledgers.find(
                  (item) => item.id === event.target.value,
                )
                if (!next) return
                setTarget(next)
                setOptions(undefined)
                setFilters(clearAdvanced(filters))
                setKeyword('')
              }}
            >
              {ledgers.map((item) => (
                <option key={item.id} value={item.id}>
                  {item.name}
                  {item.isArchived ? '（已归档）' : ''}
                </option>
              ))}
            </select>
            <ChevronRight size={17} />
          </label>
          <div className="export-tabs" role="group" aria-label="时间范围">
            {periods.map(([id, label]) => (
              <button
                key={id}
                aria-pressed={filters.datePreset === id}
                onClick={() =>
                  setFilters({ ...filters, datePreset: id, ...presetRange(id) })
                }
              >
                {label}
              </button>
            ))}
          </div>
          <div className="export-dates">
            <button
              aria-label={'开始日期 ' + startDate}
              onClick={() => openDate('startDate')}
            >
              {startDate || '开始日期'}
            </button>
            至
            <button
              aria-label={'结束日期 ' + endDate}
              onClick={() => openDate('endDate')}
            >
              {endDate || '结束日期'}
            </button>
          </div>
        </section>
        <h2>流水筛选</h2>
        <section>
          <div className="export-tabs" role="group" aria-label="流水类型">
            {flowTypes.map(({ id, label }) => (
              <button
                key={id}
                aria-pressed={filters.type === id}
                disabled={
                  !!filters.categoryIds.length &&
                  !options &&
                  id !== 'transfer' &&
                  id !== 'all'
                }
                onClick={() =>
                  setFilters(
                    withFlowType(filters, id, options?.categories ?? []),
                  )
                }
              >
                {label}
              </button>
            ))}
          </div>
          <button className="export-row" onClick={() => setDraft(filters)}>
            <SlidersHorizontal size={19} />
            更多筛选
            <span className="export-summary">{selected ? '已选 ' + selected + ' 项' : '不限'}</span>
            <ChevronRight size={17} />
          </button>
          <input
            type="search"
            aria-label="关键词"
            placeholder="搜索备注、分类、账户"
            maxLength={100}
            value={keyword}
            onChange={(event) => setKeyword(event.target.value)}
          />
        </section>
        <h2>文件格式</h2>
        <section>
          {formats.map(([id, title, detail, Icon]) => (
            <button
              key={id}
              className="export-row"
              aria-pressed={format === id}
              onClick={() => setFormat(id)}
            >
              <Icon
                size={26}
                color={
                  id === 'xlsx' ? 'var(--color-success)' : 'var(--color-brand)'
                }
              />
              <span>
                {title} (.{id})<small>{detail}</small>
              </span>
              {format === id && <CheckCircle2 size={21} />}
            </button>
          ))}
        </section>
        <p>
          <ShieldCheck size={16} />
          文件包含个人财务数据，请妥善保管。
        </p>
      </fieldset>
      <footer aria-live="polite">
        {file ? (
          <>
            <strong>文件已生成</strong>
            <small>{file.name}</small>
            <div className="export-actions">
              <button onClick={() => setFile(undefined)}>完成</button>
              {navigator.canShare?.({ files: [file] }) && (
                <button
                  onClick={() =>
                    navigator.share({ files: [file] }).catch((error) => {
                      if (error.name !== 'AbortError')
                        toast.error('分享失败，请尝试下载文件')
                    })
                  }
                >
                  <Share size={17} />
                  分享
                </button>
              )}
              <button className="export-primary" onClick={() => save(file)}>
                下载文件
              </button>
            </div>
          </>
        ) : (
          <>
            <div>
              {busy ? '正在生成文件…' : hint}{' '}
              {result?.error && (
                <button onClick={() => setRetry(retry + 1)}>重试</button>
              )}
            </div>
            {busy ? (
              <button onClick={() => request.current?.abort()}>取消导出</button>
            ) : (
              <button
                className="export-primary"
                disabled={!!issue || !total || total > 50000}
                onClick={generate}
              >
                <Download size={19} />
                导出数据
              </button>
            )}
          </>
        )}
      </footer>
      {date && (
        <DatePicker
          label={date === 'startDate' ? '开始日期' : '结束日期'}
          value={filters[date] || presetRange('today').startDate}
          onClose={() => setDate(null)}
          onChange={(value) =>
            setFilters({ ...filters, datePreset: 'custom', [date]: value })
          }
        />
      )}
      {draft && (
        <FilterSheet
          advancedOnly
          draft={draft}
          {...(options ?? emptyOptions)}
          optionsLoading={!options && !optionsError}
          optionsError={optionsError}
          isClosing={false}
          onChange={setDraft}
          onClose={() => setDraft(null)}
          onClosed={() => setDraft(null)}
          onRetryOptions={() => setRetryOptions(retryOptions + 1)}
          onReset={() => setDraft(clearAdvanced(filters))}
          onApply={() => {
            const error = filterError(draft)
            if (error) return toast.error(error)
            setFilters(draft)
            setDraft(null)
          }}
        />
      )}
    </main>
  )
}
