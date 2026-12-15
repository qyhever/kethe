import { get, patch, post } from '../utils/request'

export interface LedgerTemplate {
  id: string
  name: string
  description: string
}

export interface PersonalLedger {
  id: string
  name: string
  templateId: string
  isDefault: boolean
  isArchived: boolean
}

export const fetchLedgers = (signal: AbortSignal) =>
  get<PersonalLedger[]>('/ledgers', undefined, { signal })

export const fetchLedgerTemplates = (signal?: AbortSignal) =>
  get<LedgerTemplate[]>('/ledgers/templates', undefined, { signal })

export const createLedger = (name: string, templateId: string) =>
  post<PersonalLedger>('/ledgers', { name, templateId })

export const updateLedger = (id: string, changes: { name?: string; isArchived?: boolean }) =>
  patch<PersonalLedger>('/ledgers/' + id, changes)
