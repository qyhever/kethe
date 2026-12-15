import { del, get, patch, post, put } from '../utils/request'
import type {
  AccountTransactionsQuery,
  AccountTransactionsReport,
  CreateTransactionPayload,
  DashboardOverview,
  LedgerAccount,
  LedgerCategory,
  LedgerTransaction,
  TransactionPageResult,
  TransactionQuery,
  TrendQuery,
  TrendReport,
  CategoryReportQuery,
  CategoryReport,
  YearlyBill,
  CategoryIconResource,
  CategoryPayload,
  UpdateCategoryPayload,
  CategoryRemovalResult,
  AccountOptions,
  CreateAccountPayload,
  UpdateAccountPayload,
} from './types'

export function fetchAccounts() {
  return get<LedgerAccount[]>('/accounts')
}

export function fetchAccount(id: string) {
  return get<LedgerAccount>(`/accounts/${id}`)
}

export function fetchAccountOptions() {
  return get<AccountOptions>('/accounts/options')
}

export function createAccount(payload: CreateAccountPayload) {
  return post<LedgerAccount>('/accounts', {
    currency: 'CNY',
    initialBalance: '0',
    ...payload,
  })
}

export function updateAccount(id: string, payload: UpdateAccountPayload) {
  return patch<LedgerAccount>(`/accounts/${id}`, payload)
}


export function removeAccount(id: string) {
  return del<null>(`/accounts/${id}`)
}

export function fetchCategories(ledgerId: string, categoryType: 1 | 2, signal?: AbortSignal) {
  return get<LedgerCategory[]>('/categories', { categoryType, ledgerId }, { signal })
}

export function fetchCategoryIcons() {
  return get<CategoryIconResource[]>('/category-icons')
}

export function createCategory(ledgerId: string, payload: CategoryPayload) {
  return post<LedgerCategory>('/categories', payload, { params: { ledgerId } })
}

export function updateCategory(ledgerId: string, id: string, payload: UpdateCategoryPayload) {
  return patch<LedgerCategory>(`/categories/${id}`, payload, { params: { ledgerId } })
}

export function removeCategory(ledgerId: string, id: string) {
  return del<CategoryRemovalResult>(`/categories/${id}`, { params: { ledgerId } })
}

export function orderCategories(ledgerId: string, items: { id: string; sortOrder: number }[]) {
  return put<null>('/categories/order', { items }, { params: { ledgerId } })
}

export function createTransaction(ledgerId: string, payload: CreateTransactionPayload) {
  return post<LedgerTransaction>('/transactions', payload, { params: { ledgerId } })
}

export function fetchTransaction(ledgerId: string, id: string, signal?: AbortSignal) {
  return get<LedgerTransaction>(`/transactions/${id}`, { ledgerId }, { signal })
}

export function updateTransaction(
  ledgerId: string,
  id: string,
  payload: CreateTransactionPayload,
) {
  return patch<LedgerTransaction>(`/transactions/${id}`, payload, { params: { ledgerId } })
}

export function deleteTransaction(ledgerId: string, id: string) {
  return del<null>(`/transactions/${id}`, { params: { ledgerId } })
}

export function fetchTransactions(
  ledgerId: string,
  query: TransactionQuery,
  signal?: AbortSignal,
) {
  return post<TransactionPageResult>('/transactions/query', query, { params: { ledgerId }, signal })
}

export function fetchDashboardOverview(ledgerId: string, signal?: AbortSignal) {
  return get<DashboardOverview>('/dashboard/overview', { ledgerId }, { signal })
}

export function fetchYearlyBill(ledgerId: string, year: string, signal?: AbortSignal) {
  return get<YearlyBill>('/bills/yearly', { year, ledgerId }, { signal })
}

export function fetchTrend(ledgerId: string, query: TrendQuery, signal?: AbortSignal) {
  return get<TrendReport>('/reports/trend', { ...query, ledgerId }, { signal })
}

export function fetchCategoryReport(
  ledgerId: string,
  query: CategoryReportQuery,
  signal?: AbortSignal,
) {
  return get<CategoryReport>('/reports/categories', { ...query, ledgerId }, { signal })
}

export function fetchAccountTransactions(ledgerId: string, query: AccountTransactionsQuery, signal?: AbortSignal) {
  return get<AccountTransactionsReport>('/reports/account-transactions', { ...query, ledgerId }, { signal })
}
