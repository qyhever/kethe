import { Archive, ArchiveRestore, BookOpen, Car, ChevronRight, GraduationCap, Notebook, PaintRoller, PawPrint, Pencil, Plus, Store } from 'lucide-react'
import type { LucideIcon } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useLocation, useNavigate, useParams } from 'react-router-dom'
import { createLedger, fetchLedgerTemplates, updateLedger } from '../api/personal-ledgers'
import type { LedgerTemplate, PersonalLedger } from '../api/personal-ledgers'
import { useLedgerScope, useLedgerNavigate } from '../components/Auth/ledger-scope'
import { Dialog } from '../components/Dialog'
import { SettingsHeader } from '../components/SettingsHeader'
import { useToast } from '../components/Toast'
import './LedgerManagementPage.css'

const templateIcons: ReadonlyMap<string, LucideIcon> = new Map([
  ['standard', BookOpen],
  ['simple', Notebook],
  ['renovation', PaintRoller],
  ['car', Car],
  ['education', GraduationCap],
  ['business', Store],
  ['pet', PawPrint],
])

function LedgerIcon({ templateId }: { templateId: string }) {
  const Icon = templateIcons.get(templateId) ?? BookOpen
  return <Icon size={20} aria-hidden="true" />
}

export function LedgerManagementPage() {
  const { ledger, ledgers, select, apply } = useLedgerScope()
  const navigate = useNavigate()
  const navigateInLedger = useLedgerNavigate()
  const toast = useToast()
  const [archiving, setArchiving] = useState<PersonalLedger | null>(null)
  const [busy, setBusy] = useState(false)

  const changeArchive = async (item: PersonalLedger) => {
    if (busy) return
    setBusy(true)
    try {
      apply(await updateLedger(item.id, { isArchived: !item.isArchived }))
      setArchiving(null)
      toast.success(item.isArchived ? '账本已恢复' : '账本已归档')
      if (!item.isArchived && item.id === ledger.id) {
        const defaultLedger = ledgers.find((entry) => entry.isDefault)
        if (defaultLedger) select(defaultLedger.id)
        navigate('/home', { replace: true })
      }
    } catch (error) {
      toast.error(error instanceof Error ? error.message : '更新账本失败')
    } finally {
      setBusy(false)
    }
  }

  const openForm = (path: string) => navigateInLedger(path, { state: { fromLedgerList: true } })

  const renderGroup = (archived: boolean) => {
    const items = ledgers.filter((item) => item.isArchived === archived)
    if (!items.length) return null
    return <section className="ledger-management__group">
      <h2>{archived ? '已归档' : '可用账本'} <small>{items.length}</small></h2>
      <ul>{items.map((item) => <li key={item.id} data-current={item.id === ledger.id} data-archived={archived}>
        <div className="ledger-management__identity">
          <span className="ledger-management__cover"><LedgerIcon templateId={item.templateId} /></span>
          <div><strong>{item.name}</strong><small>{[item.isDefault && '默认', item.id === ledger.id && '当前账本'].filter(Boolean).join(' · ')}</small></div>
        </div>
        <div className="ledger-management__actions">
          {(archived || item.id !== ledger.id) && <button className="ledger-management__open" type="button" disabled={busy} onClick={() => {
            if (archived) {
              navigate('/home?ledgerId=' + item.id)
            } else {
              select(item.id)
              navigate('/home')
            }
          }}>{archived ? '查看历史' : '切换'}<ChevronRight size={15} /></button>}
          <button type="button" disabled={busy} onClick={() => openForm('/profile/ledgers/' + item.id + '/edit')}><Pencil size={15} />编辑</button>
          {!item.isDefault && <button type="button" disabled={busy} onClick={() => {
            if (archived) void changeArchive(item)
            else setArchiving(item)
          }}>{archived ? <ArchiveRestore size={15} /> : <Archive size={15} />}{archived ? '恢复' : '归档'}</button>}
        </div>
      </li>)}</ul>
    </section>
  }

  return <main className="ledger-management">
    <div className="settings-layout ledger-management__nav">
      <SettingsHeader title="账本管理" onBack={() => navigateInLedger('/profile')} action={
        <button className="ledger-management__new" type="button" aria-label="新建账本" disabled={busy} onClick={() => openForm('/profile/ledgers/new')}>
          <Plus size={22} aria-hidden="true" />
        </button>
      } />
    </div>
    <div className="settings-layout ledger-management__content">
      {renderGroup(false)}
      {renderGroup(true)}
    </div>
    <Dialog open={!!archiving} title="归档账本" description={`归档后，“${archiving?.name ?? ''}”中的流水仅可查看。恢复后可以继续记账。`} confirmText="归档" loading={busy} onCancel={() => setArchiving(null)} onConfirm={() => { if (archiving) void changeArchive(archiving) }} />
  </main>
}

export function LedgerFormPage() {
  const { id } = useParams()
  const { ledgers } = useLedgerScope()
  const item = ledgers.find((entry) => entry.id === id)
  return <LedgerForm key={id ?? 'new'} item={item} missing={!!id && !item} />
}

function LedgerForm({ item, missing }: { item?: PersonalLedger; missing: boolean }) {
  const { apply } = useLedgerScope()
  const navigate = useLedgerNavigate()
  const location = useLocation()
  const toast = useToast()
  const [attempt, setAttempt] = useState(0)
  const [templates, setTemplates] = useState<LedgerTemplate[]>([])
  const [templateId, setTemplateId] = useState('standard')
  const [templateStatus, setTemplateStatus] = useState<'idle' | 'loading' | 'error'>('idle')
  const [name, setName] = useState(item?.name ?? '')
  const [busy, setBusy] = useState(false)
  const length = [...name.trim()].length

  const canSave = !busy && length >= 1 && length <= 32 &&
    (!!item || templates.some((template) => template.id === templateId))

  useEffect(() => {
    if (item || missing) return
    const controller = new AbortController()
    setTemplateStatus('loading')
    fetchLedgerTemplates(controller.signal).then((items) => {
      if (controller.signal.aborted) return
      setTemplates(items)
      setTemplateStatus(items.some((entry) => entry.id === 'standard') ? 'idle' : 'error')
    }).catch(() => {
      if (!controller.signal.aborted) setTemplateStatus('error')
    })
    return () => controller.abort()
  }, [item, missing, attempt])

  const close = () => location.state?.fromLedgerList
    ? navigate(-1)
    : navigate('/profile/ledgers', { replace: true })

  const saveName = async () => {
    if (!canSave || missing) return
    setBusy(true)
    try {
      apply(await (item ? updateLedger(item.id, { name }) : createLedger(name, templateId)))
      toast.success(item ? '账本已改名' : '账本已创建')
      close()
    } catch (error) {
      toast.error(error instanceof Error ? error.message : '保存账本失败')
    } finally {
      setBusy(false)
    }
  }

  return <main className="settings-layout ledger-management">
    <SettingsHeader title={item || missing ? '编辑账本' : '新建账本'} onBack={() => { if (!busy) close() }} />
    <div className="ledger-management__content">
      {missing ? <p role="alert">账本不存在</p> : <form className="ledger-management__form" onSubmit={(event) => { event.preventDefault(); void saveName() }}>
        <label htmlFor="ledger-name">账本名称</label>
        <input id="ledger-name" autoFocus value={name} onChange={(event) => setName(event.target.value)} disabled={busy} />
        <small>去除首尾空白后须为 1 至 32 个字符</small>
        {!item && <fieldset className="ledger-management__templates" disabled={busy}>
          <legend>账本模板（必选）</legend>
          {templateStatus === 'loading' && <p role="status">正在加载账本模板…</p>}
          {templateStatus === 'error' && <div>
            <p role="alert">账本模板加载失败</p>
            <button type="button" onClick={() => setAttempt((value) => value + 1)}>重试</button>
          </div>}
          {templates.map((template) => <label className="ledger-management__template" key={template.id}>
            <input type="radio" name="ledger-template" value={template.id} checked={template.id === templateId} onChange={() => setTemplateId(template.id)} required />
            <LedgerIcon templateId={template.id} />
            <span><strong>{template.name}</strong><small>{template.description}</small></span>
          </label>)}
        </fieldset>}
        <div className="ledger-management__actions">
          <button type="button" disabled={busy} onClick={close}>取消</button>
          <button type="submit" disabled={!canSave}>{busy ? '保存中…' : '保存'}</button>
        </div>
      </form>}
    </div>
  </main>
}
