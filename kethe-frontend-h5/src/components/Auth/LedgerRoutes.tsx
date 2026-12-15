import { useEffect, useLayoutEffect, useRef, useState, useCallback } from 'react'
import { Outlet, useLocation } from 'react-router-dom'
import { fetchLedgers } from '../../api/personal-ledgers'
import type { PersonalLedger } from '../../api/personal-ledgers'
import { useAuthStore } from '../../stores/auth'
import { Loading } from '../Loading'

import { LedgerContext } from './ledger-scope'
import type { LedgerScope } from './ledger-scope'

function ActiveLedger({ scope }: { scope: Omit<LedgerScope, 'signal'> }) {
  const controller = useRef<AbortController | null>(null)
  const signal = useCallback(() => {
    controller.current ??= new AbortController()
    return controller.current.signal
  }, [])
  useLayoutEffect(() => {
    if (controller.current?.signal.aborted) controller.current = new AbortController()
    return () => controller.current?.abort()
  }, [])

  return <LedgerContext.Provider value={{ ...scope, signal }}><Outlet /></LedgerContext.Provider>
}

function UserLedgers({ userId }: { userId: number }) {
  const { search } = useLocation()
  const storageKey = 'kethe.ledger.' + userId
  const [selected, setSelected] = useState<string | null>(null)
  const [ledgers, setLedgers] = useState<PersonalLedger[]>([])
  const [error, setError] = useState('')
  const [attempt, setAttempt] = useState(0)

  const select = useCallback((id: string) => {
    setSelected(id)
    try { localStorage.setItem(storageKey, id) } catch { /* 当前会话仍可切换 */ }
  }, [storageKey])

  useEffect(() => {
    const controller = new AbortController()
    fetchLedgers(controller.signal).then((items) => {
      if (controller.signal.aborted) return
      const defaultLedger = items.find((item) => item.isDefault && !item.isArchived)
      if (!defaultLedger) {
        setError('默认账本加载失败')
        return
      }
      setLedgers(items)
      let savedId: string | null = null
      try { savedId = localStorage.getItem(storageKey) } catch { /* 使用默认账本 */ }
      select(items.find((item) => item.id === savedId && !item.isArchived)?.id ?? defaultLedger.id)
    }).catch((reason: unknown) => {
      if (!controller.signal.aborted)
        setError(reason instanceof Error ? reason.message : '账本加载失败')
    })
    return () => controller.abort()
  }, [attempt, select, storageKey])

  const defaultLedger = ledgers.find((item) => item.isDefault)
  const active = ledgers.find((item) => item.id === selected && !item.isArchived) ?? defaultLedger
  const requested = new URLSearchParams(search).get('ledgerId')
  const ledger = ledgers.find((item) => item.id === requested) ?? active

  const apply = (item: PersonalLedger) => {
    setLedgers((current) => current.some(({ id }) => id === item.id)
      ? current.map((existing) => existing.id === item.id ? item : existing)
      : [...current, item])
    if (item.isArchived && item.id === active?.id && defaultLedger)
      select(defaultLedger.id)
  }

  if (error) return <LedgerLoadError message={error} retry={() => {
    setError('')
    setAttempt((value) => value + 1)
  }} />
  if (!ledger) return <main className="auth-checking"><Loading text="正在加载账本…" /></main>

  return <ActiveLedger key={ledger.id + ':' + ledger.isArchived} scope={{ ledger, ledgers, userId, select, apply }} />
}

function LedgerLoadError({ message, retry }: { message: string; retry: () => void }) {
  return <main className="auth-checking"><div role="alert"><p>{message}</p><button type="button" onClick={retry}>重试</button></div></main>
}

export function LedgerRoutes() {
  const user = useAuthStore((state) => state.user)
  const refreshProfile = useAuthStore((state) => state.refreshProfile)
  const [error, setError] = useState(false)
  const [attempt, setAttempt] = useState(0)

  useEffect(() => {
    if (user) return
    let active = true
    void refreshProfile().catch(() => { if (active) setError(true) })
    return () => { active = false }
  }, [attempt, refreshProfile, user])

  if (user) return <UserLedgers key={user.id} userId={user.id} />
  if (error) return <LedgerLoadError message="用户资料加载失败" retry={() => {
    setError(false)
    setAttempt((value) => value + 1)
  }} />
  return <main className="auth-checking"><Loading text="正在加载用户资料…" /></main>
}
