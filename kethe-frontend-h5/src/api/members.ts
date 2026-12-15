import { selectableIcons } from '../stores/icons'
import { del, get, patch, post } from '../utils/request'
export interface LedgerMember {
  id: string
  name: string
  iconKey: string
  expenseAmount?: string
}
export interface MemberPayload { name: string; iconKey: string }
export const fetchMembers = (ledgerId: string, signal?: AbortSignal) => get<LedgerMember[]>('/members', { ledgerId }, { signal })
export const fetchMember = (ledgerId: string, id: string, signal?: AbortSignal) => get<LedgerMember>('/members/' + id, { ledgerId }, { signal })
export const fetchMemberOptions = () => selectableIcons('member')
export const createMember = (ledgerId: string, payload: MemberPayload) => post<LedgerMember>('/members', payload, { params: { ledgerId } })
export const updateMember = (ledgerId: string, id: string, payload: MemberPayload) => patch<LedgerMember>('/members/' + id, payload, { params: { ledgerId } })
export const removeMember = (ledgerId: string, id: string) => del<null>('/members/' + id, { params: { ledgerId } })
