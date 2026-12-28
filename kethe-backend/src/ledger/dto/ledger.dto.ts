import { LedgerQueryDto } from './personal-ledger.dto'
import { Transform, Type } from 'class-transformer'
import {
  IsArray,
  IsBoolean,
  IsDateString,
  IsEnum,
  IsIn,
  IsInt,
  IsOptional,
  IsUUID,
  IsString,
  Length,
  Matches,
  Max,
  MaxLength,
  Min,
  ValidateNested,
  ValidateIf,
  ValidateBy,
} from 'class-validator'
import {
  AccountNature,
  AccountSubType,
  AccountType,
} from '../../user/enums/account-type.enum'
import { TimePrecision, TransactionType } from '../entities/transaction.entity'

const ID_PATTERN = /^[1-9]\d*$/
const AMOUNT_PATTERN = /^(0|[1-9]\d*)$/
const SIGNED_AMOUNT_PATTERN = /^(0|-?[1-9]\d*)$/
const POSITIVE_AMOUNT_PATTERN = /^[1-9]\d*$/
const ISO_WEEK_PATTERN = /^(\d{4})-W(0[1-9]|[1-4]\d|5[0-3])$/

function isLeapYear(year: number) {
  return year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0)
}

function isoWeeksInYear(year: number) {
  const januaryFirst = new Date(Date.UTC(year, 0, 1)).getUTCDay() || 7
  return januaryFirst === 4 || (januaryFirst === 3 && isLeapYear(year))
    ? 53
    : 52
}

function IsIsoWeek() {
  return ValidateBy({
    name: 'isIsoWeek',
    validator: {
      validate(value: unknown) {
        if (typeof value !== 'string') return false
        const matched = ISO_WEEK_PATTERN.exec(value)
        if (!matched) return false
        return Number(matched[2]) <= isoWeeksInYear(Number(matched[1]))
      },
      defaultMessage: () => 'week must be a valid ISO week in YYYY-Www format',
    },
  })
}
const toNumber = ({ value }: { value: unknown }): unknown =>
  value === undefined ? undefined : Number(value)
const toBoolean = ({ value }: { value: unknown }): unknown =>
  value === true || value === 'true'
    ? true
    : value === false || value === 'false'
      ? false
      : value

export class CreateCategoryDto {
  @Type(() => Number)
  @IsIn([1, 2])
  categoryType!: number

  @IsOptional()
  @Matches(ID_PATTERN)
  parentId?: string

  @IsString()
  @Length(1, 12)
  name!: string

  @IsOptional()
  @IsString()
  @MaxLength(50)
  remark?: string | null

  @IsOptional()
  @Matches(ID_PATTERN)
  iconId?: string

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  sortOrder?: number
}

export class CategoryListQueryDto {
  @IsOptional()
  @IsString()
  ledgerId?: string

  @IsOptional()
  @Transform(toNumber)
  @IsIn([1, 2])
  categoryType?: number
}

export class UpdateCategoryDto {
  @IsOptional()
  @ValidateBy({
    name: 'isNullablePositiveId',
    validator: {
      validate: (value: unknown) =>
        value === null || (typeof value === 'string' && ID_PATTERN.test(value)),
      defaultMessage: () =>
        'parentId must be null or a positive integer string',
    },
  })
  parentId?: string | null

  @IsOptional()
  @IsString()
  @Length(1, 12)
  name?: string

  @IsOptional()
  @IsString()
  @MaxLength(50)
  remark?: string | null

  @IsOptional()
  @Matches(ID_PATTERN)
  iconId?: string

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  sortOrder?: number

  @IsOptional()
  @Transform(toBoolean)
  @IsBoolean()
  isEnabled?: boolean
}

export class OrderItemDto {
  @Matches(ID_PATTERN)
  id!: string

  @Type(() => Number)
  @IsInt()
  @Min(0)
  sortOrder!: number
}

export class UpdateOrderDto {
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => OrderItemDto)
  items!: OrderItemDto[]
}

export class CreateAccountDto {
  @IsString()
  @Length(1, 50)
  name!: string

  @Type(() => Number)
  @IsEnum(AccountType)
  accountType!: AccountType

  @IsOptional()
  @Type(() => Number)
  @IsEnum(AccountSubType)
  accountSubType?: AccountSubType

  @IsOptional()
  @Type(() => Number)
  @IsEnum(AccountNature)
  accountNature?: AccountNature

  @IsOptional()
  @IsString()
  @MaxLength(100)
  institutionName?: string

  @IsOptional()
  @Matches(/^\d{4}$/)
  accountNumberLast4?: string

  @IsOptional()
  @Matches(AMOUNT_PATTERN)
  creditLimit?: string

  @IsOptional()
  @IsString()
  @MaxLength(64)
  @Matches(/^[a-z0-9]+(?:-[a-z0-9]+)*$/)
  iconKey?: string

  @IsIn(['CNY'])
  currency!: 'CNY'

  @Matches(SIGNED_AMOUNT_PATTERN)
  initialBalance!: string

  @IsOptional()
  @Transform(toBoolean)
  @IsBoolean()
  includeInNetWorth?: boolean

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  sortOrder?: number

  @IsOptional()
  @IsString()
  @MaxLength(255)
  remark?: string
}

export class UpdateAccountDto {
  @IsOptional()
  @IsString()
  @Length(1, 50)
  name?: string

  @IsOptional()
  @Type(() => Number)
  @IsEnum(AccountType)
  accountType?: AccountType

  @IsOptional()
  @Type(() => Number)
  @IsEnum(AccountSubType)
  accountSubType?: AccountSubType | null

  @IsOptional()
  @Type(() => Number)
  @IsEnum(AccountNature)
  accountNature?: AccountNature

  @IsOptional()
  @IsString()
  @MaxLength(100)
  institutionName?: string | null

  @IsOptional()
  @Matches(/^\d{4}$/)
  accountNumberLast4?: string | null

  @IsOptional()
  @Matches(AMOUNT_PATTERN)
  creditLimit?: string | null

  @IsOptional()
  @IsString()
  @MaxLength(64)
  @Matches(/^[a-z0-9]+(?:-[a-z0-9]+)*$/)
  iconKey?: string

  @IsOptional()
  @Matches(SIGNED_AMOUNT_PATTERN)
  initialBalance?: string

  @IsOptional()
  @Transform(toBoolean)
  @IsBoolean()
  includeInNetWorth?: boolean

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  sortOrder?: number

  @IsOptional()
  @Transform(toBoolean)
  @IsBoolean()
  isEnabled?: boolean

  @IsOptional()
  @IsString()
  @MaxLength(255)
  remark?: string
}

export class CreateTransactionDto {
  @IsOptional()
  @IsUUID('4')
  clientRequestId?: string

  @IsOptional()
  @Matches(ID_PATTERN)
  merchantId?: string | null

  @IsOptional()
  @Matches(ID_PATTERN)
  expenseProjectId?: string | null

  @IsOptional()
  @Matches(ID_PATTERN)
  memberId?: string | null

  @Type(() => Number)
  @IsEnum(TransactionType)
  transactionType!: TransactionType

  @Matches(POSITIVE_AMOUNT_PATTERN)
  amount!: string

  @IsOptional()
  @Matches(ID_PATTERN)
  categoryId?: string

  @Matches(ID_PATTERN)
  accountId!: string

  @IsOptional()
  @Matches(ID_PATTERN)
  targetAccountId?: string

  @IsIn(['CNY'])
  currency!: 'CNY'

  @IsDateString({ strict: true })
  transactionTime!: string

  @IsOptional()
  @IsEnum(TimePrecision)
  timePrecision?: TimePrecision

  @IsOptional()
  @IsString()
  @MaxLength(500)
  remark?: string
}

export class UpdateTransactionDto extends CreateTransactionDto {}

export class TransactionQueryDto {
  @IsOptional()
  @IsArray()
  @Matches(ID_PATTERN, { each: true })
  merchantIds?: string[]

  @IsOptional()
  @IsArray()
  @Matches(ID_PATTERN, { each: true })
  expenseProjectIds?: string[]

  @IsOptional()
  @Transform(toNumber)
  @IsInt()
  @Min(1)
  @Max(Math.floor(Number.MAX_SAFE_INTEGER / 100))
  currentPage?: number

  @IsOptional()
  @Transform(toNumber)
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize?: number

  @IsOptional()
  @IsDateString({ strict: true })
  startTime?: string

  @IsOptional()
  @IsDateString({ strict: true })
  endTime?: string

  @IsOptional()
  @Transform(toNumber)
  @IsEnum(TransactionType)
  transactionType?: TransactionType

  @IsOptional()
  @IsArray()
  @Matches(ID_PATTERN, { each: true })
  categoryIds?: string[]

  @IsOptional()
  @IsArray()
  @Matches(ID_PATTERN, { each: true })
  accountIds?: string[]

  @IsOptional()
  @IsArray()
  @Matches(ID_PATTERN, { each: true })
  memberIds?: string[]

  @IsOptional()
  @Matches(AMOUNT_PATTERN)
  minAmount?: string

  @IsOptional()
  @Matches(AMOUNT_PATTERN)
  maxAmount?: string

  @IsOptional()
  @IsString()
  @MaxLength(100)
  keyword?: string
}

export class TransactionGetQueryDto extends TransactionQueryDto {
  @IsOptional()
  @IsString()
  ledgerId?: string
}

// A single GET parameter is parsed as a string, repeated keys as an array.
const exportIds = ({ value }: { value: unknown }): unknown =>
  typeof value === 'string' ? [value] : value

export class ExportTransactionsDto extends TransactionGetQueryDto {
  @IsOptional()
  @IsIn(['2'])
  template?: '2'

  @Transform(exportIds)
  declare categoryIds?: string[]

  @Transform(exportIds)
  declare accountIds?: string[]

  @Transform(exportIds)
  declare memberIds?: string[]

  @Transform(exportIds)
  declare merchantIds?: string[]

  @Transform(exportIds)
  declare expenseProjectIds?: string[]
}

export class MonthQueryDto extends LedgerQueryDto {
  @Matches(/^\d{4}-(0[1-9]|1[0-2])$/)
  month!: string
}

export class YearQueryDto extends LedgerQueryDto {
  @Matches(/^\d{4}$/)
  year!: string
}

export class TrendQueryDto extends LedgerQueryDto {
  @IsIn(['week', 'month', 'year', 'custom'])
  view!: 'week' | 'month' | 'year' | 'custom'

  @IsOptional()
  @IsIsoWeek()
  week?: string

  @IsOptional()
  @Matches(/^\d{4}-(0[1-9]|1[0-2])$/)
  month?: string

  @IsOptional()
  @Matches(/^\d{4}$/)
  year?: string

  @IsOptional()
  @IsDateString({ strict: true })
  startTime?: string

  @IsOptional()
  @IsDateString({ strict: true })
  endTime?: string

  @IsOptional()
  @Matches(ID_PATTERN)
  accountId?: string
}

export class CategoryReportQueryDto extends LedgerQueryDto {
  @Type(() => Number)
  @IsIn([1, 2])
  transactionType!: 1 | 2

  @IsDateString({ strict: true })
  startTime!: string

  @IsDateString({ strict: true })
  endTime!: string

  @IsOptional()
  @Matches(ID_PATTERN)
  accountId?: string

  @IsOptional()
  @Matches(ID_PATTERN)
  parentCategoryId?: string
}

export class AccountTransactionsQueryDto extends LedgerQueryDto {
  @IsIn(['month', 'year'])
  view!: 'month' | 'year'

  @ValidateIf(
    (query: AccountTransactionsQueryDto, value: unknown) =>
      query.view === 'month' || value !== undefined,
  )
  @Matches(/^[1-9]\d{3}-(0[1-9]|1[0-2])$/)
  month?: string

  @ValidateIf(
    (query: AccountTransactionsQueryDto, value: unknown) =>
      query.view === 'year' || value !== undefined,
  )
  @Matches(/^[1-9]\d{3}$/)
  year?: string
}
