export interface ApiResponse<T> {
  success: boolean
  data: T
  message: string
  requestId?: string
}

export interface AuthTokens {
  accessToken: string
  refreshToken: string
}

export interface CurrentUser {
  id: number
  username: string
  nickname: string
  avatar: string | null
  isEnabled: boolean
  isSystemDefault: boolean
  email: string
  createdAt: string
  updatedAt: string
  deletedAt: string | null
}

export interface LoginPayload {
  email: string
  password: string
}

export interface RegisterPayload {
  username: string
  nickname: string
  email: string
  password: string
  verificationCode: string
}

export interface PasswordResetPayload {
  email: string
  verificationCode: string
  newPassword: string
}

export interface ClipboardItem {
  id: number
  userId: number
  content: string
  contentType: 'text' | 'link' | 'image'
  title: string | null
  sourceUrl: string | null
  isPinned: boolean
  lastCopiedAt: string | null
  createdAt: string
  updatedAt: string
  deletedAt: string | null
}

export interface ClipboardPageResult {
  list: ClipboardItem[]
  total: number
  currentPage: number
  pageSize: number
}

export interface ClipboardQuery {
  currentPage?: number
  pageSize?: number
  keyword?: string
  contentType?: ClipboardItem['contentType']
  isPinned?: boolean
}

export interface ClipboardPayload {
  title?: string
  content: string
  contentType?: ClipboardItem['contentType']
  isPinned?: boolean
}

export interface AttachUploadResult {
  fileName: string
  originName: string
  url: string
}

export interface LedgerAccount {
  id: string
  userId: number
  name: string
  accountType: number
  accountSubType: number | null
  accountNature: 1 | 2
  institutionName: string | null
  accountNumberLast4: string | null
  creditLimit: string | null
  iconKey: string | null
  systemKey: string | null
  isSystemDefault: boolean
  currency: string
  initialBalance: string
  currentBalance: string
  includeInNetWorth: boolean
  outstandingDebt: string
  hasTransactions: boolean
  sortOrder: number
  isEnabled: boolean
  remark: string | null
  createdAt: string
  updatedAt: string
  deletedAt: string | null
}

export interface AccountSubTypeOption {
  value: number
  code: string
  label: string
  supportsLast4: boolean
}

export interface AccountTypeOption {
  value: number
  code: string
  label: string
  remark?: string
  defaultNature: 1 | 2 | null
  requiresNature: boolean
  supportsInstitution: boolean
  supportsLast4: boolean
  supportsCreditLimit: boolean
  subTypes: AccountSubTypeOption[]
}

export interface AccountOptions {
  accountTypes: AccountTypeOption[]
  accountIcons: AccountIconOption[]
}

export interface AccountIconOption {
  key: string
  label: string
  groupKey: string
  supportedTypes: number[]
  defaultFor: { accountType: number; accountSubType: number | null }[]
}

export interface CreateAccountPayload {
  name: string
  accountType: number
  accountSubType?: number
  accountNature?: 1 | 2
  institutionName?: string | null
  accountNumberLast4?: string | null
  creditLimit?: string | null
  iconKey?: string
  currency?: 'CNY'
  initialBalance?: string
  includeInNetWorth?: boolean
  remark?: string
}

export type UpdateAccountPayload = Partial<
  Omit<CreateAccountPayload, 'currency'>
> & {
  isEnabled?: boolean
}

export interface LedgerCategory {
  id: string
  categoryType: 1 | 2
  parentId: string | null
  name: string
  remark: string | null
  iconId: string | null
  systemKey: string | null
  isSystemDefault: boolean
  sortOrder: number
  isEnabled: boolean
  iconKey: string | null
  svgContent: string | null
  iconColor: string | null
  children: LedgerCategory[]
}

export interface CategoryIconResource {
  isDefault: boolean
  id: string
  iconKey: string
  iconName: string
  groupKey: string
  svgContent: string
  color: string
  isSystemDefault: boolean
  isEnabled: boolean
}

export interface CategoryPayload {
  categoryType: 1 | 2
  parentId?: string | null
  name: string
  iconId?: string
  sortOrder?: number
  remark?: string | null
}

export type UpdateCategoryPayload = Omit<CategoryPayload, 'categoryType'>

export interface CategoryRemovalResult {
  action: 'deleted' | 'disabled'
}

export interface CreateTransactionPayload {
  merchantId?: string | null
  expenseProjectId?: string | null
  memberId?: string | null
  transactionType: 1 | 2 | 3
  amount: string
  categoryId?: string
  accountId: string
  targetAccountId?: string
  currency: 'CNY'
  transactionTime: string
  timePrecision: 1 | 2
  remark?: string
}

export type DashboardTrendDirection = 'up' | 'down' | 'flat' | null

export interface DashboardTrend {
  direction: DashboardTrendDirection
  percentage: number | null
}

export interface DashboardSummary {
  income: string
  expense: string
  balance: string
}

export interface DashboardMonthSummary extends DashboardSummary {
  trends: {
    income: DashboardTrend
    expense: DashboardTrend
    balance: DashboardTrend
  }
}

export interface LedgerTransaction {
  ledgerId: string
  merchantId: string | null
  merchantName: string | null
  merchantIconKey: string | null
  expenseProjectId: string | null
  expenseProjectName: string | null
  expenseProjectIconKey: string | null
  expenseProjectArchived: boolean
  memberId: string | null
  memberName: string | null
  memberIconKey: string | null
  memberDeleted: boolean
  id: string
  transactionType: 1 | 2 | 3
  amount: string
  currency: string
  remark: string | null
  transactionTime: string
  timePrecision: 1 | 2
  createdAt: string
  categoryId: string | null
  categoryName: string | null
  parentCategoryId: string | null
  parentCategoryName: string | null
  iconKey: string | null
  svgContent: string | null
  iconColor: string | null
  accountId: string
  accountName: string
  targetAccountId: string | null
  targetAccountName: string | null
}

export interface TransactionQuery {
  currentPage?: number
  pageSize?: number
  startTime?: string
  endTime?: string
  transactionType?: 1 | 2 | 3
  categoryIds?: string[]
  accountIds?: string[]
  merchantIds?: string[]
  expenseProjectIds?: string[]
  memberIds?: string[]
  minAmount?: string
  maxAmount?: string
  keyword?: string
}

export interface TransactionPageResult {
  list: LedgerTransaction[]
  groups: DashboardTransactionGroup[]
  summaries: TransactionYearSummary[]
  total: number
  currentPage: number
  pageSize: number
}

export interface TransactionMonthSummary extends DashboardSummary {
  month: string
}

export interface TransactionYearSummary extends DashboardSummary {
  year: string
  months: TransactionMonthSummary[]
}

export interface DashboardTransactionGroup {
  date: string
  income: string
  expense: string
  list: LedgerTransaction[]
}

export interface DashboardOverview {
  month: DashboardMonthSummary
  today: DashboardSummary
  week: DashboardSummary
  recent: {
    list: LedgerTransaction[]
    groups: DashboardTransactionGroup[]
  }
}

export interface BillMonthSummary {
  period: string
  income: string
  expense: string
}

export interface YearlyBill extends DashboardSummary {
  year: string
  months: BillMonthSummary[]
}

export type ReportView = 'week' | 'month' | 'year' | 'custom'

export interface TrendQuery {
  view: ReportView
  week?: string
  month?: string
  year?: string
  startTime?: string
  endTime?: string
  accountId?: string
}

export interface TrendPoint {
  period: string
  income: string
  expense: string
}

export interface TrendReport {
  view: ReportView
  points: TrendPoint[]
}

export interface CategoryReportItem {
  categoryId: string
  categoryName: string
  amount: string
  percentage: number
  iconKey: string | null
  svgContent: string | null
  iconColor: string | null
  hasChildren: boolean
}

export interface CategoryReport {
  total: string
  list: CategoryReportItem[]
}

export interface CategoryReportQuery {
  transactionType: 1 | 2
  startTime: string
  endTime: string
  accountId?: string
  parentCategoryId?: string
}

export type AccountTransactionsQuery =
  | { view: 'month'; month: string }
  | { view: 'year'; year: string }

export interface AccountTransactionsReport {
  view: 'month' | 'year'
  month?: string
  year?: string
  totalCount: number
  activeAccountCount: number
  list: Array<{
    accountId: string
    accountName: string
    iconKey: string | null
    isEnabled: boolean
    expenseCount: number
    incomeCount: number
    transferOutCount: number
    transferInCount: number
    totalCount: number
  }>
}

export interface LoginSession {
  id: string
  deviceLabel: string
  createdAt: string
  lastActiveAt: string
}

export interface LoginSessions {
  currentSessionId: string | null
  sessions: LoginSession[]
}
