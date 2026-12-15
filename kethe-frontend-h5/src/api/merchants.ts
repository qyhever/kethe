import { selectableIcons } from '../stores/icons'
import { get, patch, post } from '../utils/request'
export interface Merchant {
  id: string
  name: string
  iconKey: string
}
export interface MerchantPayload {
  name: string
  iconKey: string
}
export const fetchMerchants = (ledgerId: string, signal?: AbortSignal) => get<Merchant[]>('/merchants', { ledgerId }, { signal })
export const fetchMerchant = (ledgerId: string, id: string, signal?: AbortSignal) => get<Merchant>('/merchants/' + id, { ledgerId }, { signal })
export const fetchMerchantOptions = () => selectableIcons('merchant')
export const createMerchant = (ledgerId: string, payload: MerchantPayload) =>
  post<Merchant>('/merchants', payload, { params: { ledgerId } })
export const updateMerchant = (ledgerId: string, id: string, payload: MerchantPayload) =>
  patch<Merchant>('/merchants/' + id, payload, { params: { ledgerId } })
