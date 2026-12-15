import { selectableIcons } from '../stores/icons'
import { del, get, patch, post } from '../utils/request'
export interface ExpenseProject {
  id: string
  name: string
  iconKey: string
  startDate: string | null
  endDate: string | null
  remark: string | null
  isArchived: boolean
  expenseAmount: string
  transactionCount: number
  hasTransactions: boolean
}
export interface ExpenseProjectPayload {
  name?: string
  iconKey?: string
  startDate?: string | null
  endDate?: string | null
  remark?: string | null
  isArchived?: boolean
}
export interface ProjectCategories {
  expenseAmount: string
  list: {
    categoryId: string | null
    name: string
    amount: string
    percentage: number
    canDrillDown: boolean
  }[]
}
export const fetchExpenseProjects = (ledgerId: string, status = 'active', signal?: AbortSignal) =>
  get<ExpenseProject[]>('/expense-projects', { status, ledgerId }, { signal })
export const fetchExpenseProject = (ledgerId: string, id: string, signal?: AbortSignal) =>
  get<ExpenseProject>('/expense-projects/' + id, { ledgerId }, { signal })
export const fetchExpenseProjectOptions = () => selectableIcons('expense-project')
export const createExpenseProject = (ledgerId: string, payload: ExpenseProjectPayload) =>
  post<ExpenseProject>('/expense-projects', payload, { params: { ledgerId } })
export const updateExpenseProject = (
  ledgerId: string,
  id: string,
  payload: ExpenseProjectPayload,
) => patch<ExpenseProject>('/expense-projects/' + id, payload, { params: { ledgerId } })
export const removeExpenseProject = (ledgerId: string, id: string) =>
  del<null>('/expense-projects/' + id, { params: { ledgerId } })
export const fetchProjectCategories = (ledgerId: string, id: string, parentCategoryId?: string, signal?: AbortSignal) =>
  get<ProjectCategories>('/expense-projects/' + id + '/categories', {
    ledgerId, parentCategoryId,
  }, { signal })
