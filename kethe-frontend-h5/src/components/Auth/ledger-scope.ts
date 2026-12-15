import { createContext, useContext, useCallback } from 'react'
import { parsePath, useNavigate } from 'react-router-dom'
import type { NavigateOptions, To } from 'react-router-dom'
import type { PersonalLedger } from '../../api/personal-ledgers'

export interface LedgerScope {
  ledger: PersonalLedger
  ledgers: PersonalLedger[]
  userId: number
  signal: () => AbortSignal
  select: (id: string) => void
  apply: (ledger: PersonalLedger) => void
}

export const LedgerContext = createContext<LedgerScope | null>(null)

export function useLedgerScope() {
  const scope = useContext(LedgerContext)
  if (!scope) throw new Error('缺少账本上下文')
  return scope
}

export function useLedgerNavigate() {
  const navigate = useNavigate()
  const { ledger } = useLedgerScope()
  return useCallback((to: To | number, options?: NavigateOptions) => {
    if (typeof to === 'number') return navigate(to)
    const path = typeof to === 'string' ? parsePath(to) : to
    const query = new URLSearchParams(path.search)
    query.set('ledgerId', ledger.id)
    return navigate({ ...path, search: '?' + query }, options)
  }, [ledger.id, navigate])
}

