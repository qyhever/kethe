import {
  ensureWritableLedger,
  resolveLedger,
  resolveLedgerId,
  resolveWritableLedgerId,
} from './personal-ledger.service'
import { IconService } from '../icons/icon.service'
import { Merchant } from './entities/merchant.entity'
import { ExpenseProject } from './entities/expense-project.entity'
import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common'
import { InjectRepository } from '@nestjs/typeorm'
import dayjs from 'dayjs'
import utc from 'dayjs/plugin/utc'
import timezone from 'dayjs/plugin/timezone'
import { DataSource, In, Repository } from 'typeorm'
import { Member } from '../user/entities/member.entity'
import { Account } from '../user/entities/account.entity'
import { Category } from '../user/entities/category.entity'
import {
  ACCOUNT_OPTIONS,
  accountTypeOption,
  defaultAccountNature,
  isValidAccountSubType,
} from '../user/account-options'
import {
  AccountNature,
  AccountSubType,
  AccountType,
} from '../user/enums/account-type.enum'
import {
  CreateAccountDto,
  CreateCategoryDto,
  CreateTransactionDto,
  TransactionQueryDto,
  UpdateAccountDto,
  UpdateCategoryDto,
  UpdateOrderDto,
} from './dto/ledger.dto'
import { CategoryIcon } from './entities/category-icon.entity'
import {
  TimePrecision,
  Transaction,
  TransactionType,
} from './entities/transaction.entity'
import { calculateBalanceChanges } from './balance'

dayjs.extend(utc)
dayjs.extend(timezone)
const ZONE = 'Asia/Shanghai'

interface CategoryRow {
  id: string
  categoryType: number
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
}

interface TransactionRow {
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
  memberDeletedAt: Date | null
  id: string
  transactionType: number
  amount: string
  currency: string
  remark: string | null
  transactionTime: Date | string
  timePrecision: number
  createdAt: Date | string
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

interface TransactionSummaryRow {
  year: string
  month: string
  income: string
  expense: string
}

@Injectable()
export class LedgerService {
  constructor(
    private readonly dataSource: DataSource,
    @InjectRepository(Category)
    private readonly categories: Repository<Category>,
    @InjectRepository(Account)
    private readonly accounts: Repository<Account>,
    @InjectRepository(CategoryIcon)
    private readonly icons: Repository<CategoryIcon>,
    @InjectRepository(Transaction)
    private readonly transactions: Repository<Transaction>,
    private readonly iconCatalog: IconService,
  ) {}

  async listIcons() {
    const items = await this.icons.find({
      where: { isEnabled: true },
      order: { sortOrder: 'ASC', id: 'ASC' },
    })
    return items.map((item) => ({ ...item, id: String(item.id) }))
  }

  async listCategories(
    userId: number,
    categoryType?: number,
    requestedLedgerId?: string,
  ) {
    const ledgerId = await resolveLedgerId(
      this.dataSource.manager,
      userId,
      requestedLedgerId,
    )
    const qb = this.categories
      .createQueryBuilder('c')
      .leftJoin(CategoryIcon, 'i', 'i.id = c.iconId')
      .select([
        'c.id id',
        'c.categoryType categoryType',
        'c.parentId parentId',
        'c.name name',
        'c.remark remark',
        'c.iconId iconId',
        'c.systemKey systemKey',
        'c.isSystemDefault isSystemDefault',
        'c.sortOrder sortOrder',
        'c.isEnabled isEnabled',
        'i.iconKey iconKey',
        'i.svgContent svgContent',
        'i.color iconColor',
      ])
      .where('c.userId = :userId AND c.ledgerId = :ledgerId', {
        userId,
        ledgerId,
      })
      .andWhere('c.isEnabled = :isEnabled', { isEnabled: true })
      .orderBy('c.sortOrder', 'ASC')
      .addOrderBy('c.id', 'ASC')
    if (categoryType)
      qb.andWhere('c.categoryType = :categoryType', { categoryType })
    const rows = await qb.getRawMany<CategoryRow>()
    const parents = rows.filter((row) => row.parentId === null)
    return parents.map((parent) => ({
      ...parent,
      id: String(parent.id),
      categoryType: Number(parent.categoryType),
      iconId: parent.iconId === null ? null : String(parent.iconId),
      isSystemDefault: Boolean(parent.isSystemDefault),
      isEnabled: Boolean(parent.isEnabled),
      sortOrder: Number(parent.sortOrder),
      children: rows
        .filter((row) => String(row.parentId) === String(parent.id))
        .map((child) => ({
          ...child,
          id: String(child.id),
          categoryType: Number(child.categoryType),
          parentId: String(child.parentId),
          iconId: child.iconId === null ? null : String(child.iconId),
          iconKey: child.iconKey,
          svgContent: child.svgContent,
          iconColor: child.iconColor,
          isSystemDefault: Boolean(child.isSystemDefault),
          isEnabled: Boolean(child.isEnabled),
          sortOrder: Number(child.sortOrder),
        })),
    }))
  }

  async createCategory(
    userId: number,
    dto: CreateCategoryDto,
    requestedLedgerId?: string,
  ) {
    return this.dataSource.transaction(async (manager) => {
      const ledgerId = await resolveWritableLedgerId(
        manager,
        userId,
        requestedLedgerId,
      )
      const categories = manager.getRepository(Category)
      let parent: Category | null = null
      if (dto.parentId) {
        parent = await categories.findOneBy({
          id: dto.parentId,
          userId,
          ledgerId,
          isEnabled: true,
        })
        if (!parent) throw new BadRequestException('父分类不存在或无权访问')
        if (parent.parentId)
          throw new BadRequestException('支出分类最多支持两级')
        if (
          dto.categoryType !== 1 ||
          parent.categoryType !== dto.categoryType
        ) {
          throw new BadRequestException(
            '收入不支持子分类，且父子分类类型必须一致',
          )
        }
      }
      if (
        dto.iconId &&
        !(await this.icons.existsBy({ id: dto.iconId, isEnabled: true }))
      ) {
        throw new BadRequestException('分类图标不存在或已停用')
      }
      const entity = categories.create({
        userId,
        ledgerId,
        categoryType: dto.categoryType,
        parentId: parent?.id ?? null,
        name: dto.name.trim(),
        remark: dto.remark?.trim() || null,
        iconId: dto.iconId ?? null,
        systemKey: null,
        isSystemDefault: false,
        sortOrder: dto.sortOrder ?? 0,
        isEnabled: true,
      })
      return categories.save(entity)
    })
  }

  async updateCategory(
    userId: number,
    id: string,
    dto: UpdateCategoryDto,
    requestedLedgerId?: string,
  ) {
    return this.dataSource.transaction(async (manager) => {
      const ledgerId = await resolveWritableLedgerId(
        manager,
        userId,
        requestedLedgerId,
      )
      const categories = manager.getRepository(Category)
      const entity = await categories.findOneBy({ id, userId, ledgerId })
      if (!entity) throw new NotFoundException('分类不存在')
      if (
        dto.iconId &&
        dto.iconId !== entity.iconId &&
        !(await this.icons.existsBy({ id: dto.iconId, isEnabled: true }))
      ) {
        throw new BadRequestException('分类图标不存在或已停用')
      }
      if (dto.parentId !== undefined) {
        if (dto.parentId === id)
          throw new BadRequestException('分类不能作为自己的父分类')
        if (dto.parentId === null) {
          entity.parentId = null
        } else {
          if (entity.categoryType !== 1)
            throw new BadRequestException('收入不支持子分类')
          const parent = await categories.findOneBy({
            id: dto.parentId,
            userId,
            ledgerId,
            isEnabled: true,
          })
          if (!parent) throw new BadRequestException('父分类不存在或无权访问')
          if (parent.categoryType !== entity.categoryType)
            throw new BadRequestException('父子分类类型必须一致')
          if (parent.parentId)
            throw new BadRequestException('支出分类最多支持两级')
          if (await categories.existsBy({ parentId: id, userId, ledgerId }))
            throw new BadRequestException('包含子分类的一级分类不能设为子分类')
          entity.parentId = parent.id
        }
      }
      if (dto.name !== undefined) entity.name = dto.name.trim()
      if (dto.remark !== undefined) entity.remark = dto.remark?.trim() || null
      if (dto.iconId !== undefined) entity.iconId = dto.iconId
      if (dto.sortOrder !== undefined) entity.sortOrder = dto.sortOrder
      if (dto.isEnabled !== undefined) entity.isEnabled = dto.isEnabled
      return categories.save(entity)
    })
  }

  async orderCategories(
    userId: number,
    dto: UpdateOrderDto,
    requestedLedgerId?: string,
  ) {
    return this.dataSource.transaction(async (manager) => {
      const ledgerId = await resolveWritableLedgerId(
        manager,
        userId,
        requestedLedgerId,
      )
      const categories = manager.getRepository(Category)
      const uniqueIds = [...new Set(dto.items.map((item) => item.id))]
      if (uniqueIds.length !== dto.items.length)
        throw new BadRequestException('分类 ID 不能重复')
      const entities = await categories.findBy({
        userId,
        ledgerId,
        id: In(uniqueIds),
      })
      if (entities.length !== uniqueIds.length)
        throw new BadRequestException('分类不存在或无权访问')
      if (entities.length > 1) {
        const first = entities[0]
        const sameLevel = entities.every(
          (entity) =>
            entity.categoryType === first.categoryType &&
            entity.parentId === first.parentId,
        )
        if (!sameLevel) throw new BadRequestException('只能排序同级分类')
      }
      const order = new Map(dto.items.map((item) => [item.id, item.sortOrder]))
      for (const entity of entities)
        entity.sortOrder = order.get(String(entity.id))!
      await categories.save(entities)
      return null
    })
  }

  async deleteCategory(userId: number, id: string, requestedLedgerId?: string) {
    return this.dataSource.transaction(async (manager) => {
      const ledgerId = await resolveWritableLedgerId(
        manager,
        userId,
        requestedLedgerId,
      )
      const categories = manager.getRepository(Category)
      const entity = await categories.findOneBy({ id, userId, ledgerId })
      if (!entity) throw new NotFoundException('分类不存在')
      const referenced = await manager.getRepository(Transaction).exists({
        where: { userId, ledgerId, categoryId: id },
        withDeleted: true,
      })
      const hasChildren = await categories.existsBy({
        parentId: id,
        userId,
        ledgerId,
      })
      if (entity.isSystemDefault || referenced || hasChildren) {
        entity.isEnabled = false
        await categories.save(entity)
        if (hasChildren) {
          await categories.update(
            { parentId: id, userId, ledgerId },
            { isEnabled: false },
          )
        }
        return { action: 'disabled' as const }
      }
      await categories.softRemove(entity)
      return { action: 'deleted' as const }
    })
  }

  async listAccounts(userId: number) {
    const items = await this.accounts.find({
      where: { userId },
      order: { sortOrder: 'ASC', id: 'ASC' },
    })
    if (!items.length) return []
    const references = await this.transactions.find({
      where: { userId },
      select: { accountId: true, targetAccountId: true },
      withDeleted: true,
    })
    const usedIds = new Set(
      references.flatMap((item) =>
        [item.accountId, item.targetAccountId].filter(
          (id): id is string => id !== null,
        ),
      ),
    )
    return items.map((item) =>
      this.accountView(item, usedIds.has(String(item.id))),
    )
  }

  async accountOptions() {
    return {
      accountTypes: ACCOUNT_OPTIONS,
      accountIcons: await this.iconCatalog.accountOptions(),
    }
  }

  async getAccount(userId: number, id: string) {
    const item = await this.accounts.findOneBy({ id, userId })
    if (!item) throw new NotFoundException('账户不存在')
    const hasTransactions = await this.transactions.exists({
      where: [{ accountId: id }, { targetAccountId: id }],
      withDeleted: true,
    })
    return this.accountView(item, hasTransactions)
  }

  async createAccount(userId: number, dto: CreateAccountDto) {
    const attributes = this.validateAccountAttributes(dto)
    if (dto.iconKey !== undefined)
      await this.iconCatalog.validateAccount(dto.iconKey, dto.accountType)
    const entity = this.accounts.create({
      userId,
      name: dto.name.trim(),
      accountType: dto.accountType,
      ...attributes,
      iconKey:
        dto.iconKey ??
        (await this.iconCatalog.defaultAccountKey(
          dto.accountType,
          attributes.accountSubType,
        )),
      systemKey: null,
      isSystemDefault: false,
      currency: dto.currency,
      initialBalance: dto.initialBalance,
      currentBalance: dto.initialBalance,
      includeInNetWorth:
        dto.includeInNetWorth ??
        dto.accountSubType !== AccountSubType.CASH_VOUCHER,
      sortOrder: dto.sortOrder ?? 0,
      isEnabled: true,
      remark: dto.remark ?? null,
    })
    return this.accountView(await this.accounts.save(entity), false)
  }

  async updateAccount(userId: number, id: string, dto: UpdateAccountDto) {
    return this.dataSource.transaction(async (manager) => {
      const repository = manager.getRepository(Account)
      const entity = await repository.findOne({
        where: { id, userId },
        lock: { mode: 'pessimistic_write' },
      })
      if (!entity) throw new NotFoundException('账户不存在')
      const accountType = dto.accountType ?? entity.accountType
      const typeChanged = accountType !== entity.accountType
      const targetTypeOption = accountTypeOption(accountType)
      const accountSubType =
        dto.accountSubType === undefined
          ? typeChanged && targetTypeOption?.subTypes.length === 0
            ? null
            : entity.accountSubType
          : dto.accountSubType
      const accountNatureInput =
        dto.accountNature ??
        (typeChanged
          ? (defaultAccountNature(accountType) ?? entity.accountNature)
          : entity.accountNature)
      const targetSupportsLast4 = [
        AccountSubType.CREDIT_CARD,
        AccountSubType.DEBIT_CARD,
        AccountSubType.PASSBOOK,
      ].includes(accountSubType as AccountSubType)
      const attributes = this.validateAccountAttributes({
        accountType,
        accountSubType: accountSubType ?? undefined,
        accountNature: accountNatureInput,
        institutionName:
          dto.institutionName === undefined
            ? accountTypeOption(accountType)?.supportsInstitution
              ? (entity.institutionName ?? undefined)
              : undefined
            : (dto.institutionName ?? undefined),
        accountNumberLast4:
          dto.accountNumberLast4 === undefined
            ? targetSupportsLast4
              ? (entity.accountNumberLast4 ?? undefined)
              : undefined
            : (dto.accountNumberLast4 ?? undefined),
        creditLimit:
          dto.creditLimit === undefined
            ? accountType === AccountType.CREDIT
              ? (entity.creditLimit ?? undefined)
              : undefined
            : (dto.creditLimit ?? undefined),
        initialBalance: dto.initialBalance ?? entity.initialBalance,
        iconKey: dto.iconKey,
      })
      const protectedChanged =
        accountType !== entity.accountType ||
        attributes.accountNature !== entity.accountNature ||
        (dto.initialBalance !== undefined &&
          dto.initialBalance !== entity.initialBalance)
      if (protectedChanged) {
        const used = await manager.getRepository(Transaction).exists({
          where: [{ accountId: id }, { targetAccountId: id }],
          withDeleted: true,
        })
        if (used)
          throw new ConflictException(
            '账户已有流水，不能修改账户类型、账户性质或初始余额',
          )
      }
      if (
        dto.initialBalance !== undefined &&
        dto.initialBalance !== entity.initialBalance
      ) {
        entity.currentBalance = (
          BigInt(entity.currentBalance) +
          BigInt(dto.initialBalance) -
          BigInt(entity.initialBalance)
        ).toString()
        entity.initialBalance = dto.initialBalance
      }
      if (dto.name !== undefined) entity.name = dto.name.trim()
      entity.accountType = accountType
      entity.accountSubType = attributes.accountSubType
      entity.accountNature = attributes.accountNature
      entity.institutionName = attributes.institutionName
      entity.accountNumberLast4 = attributes.accountNumberLast4
      entity.creditLimit = attributes.creditLimit
      if (dto.iconKey !== undefined) {
        await this.iconCatalog.validateAccount(
          dto.iconKey,
          accountType,
          typeChanged ? undefined : entity.iconKey,
          manager,
        )
        entity.iconKey = dto.iconKey
      } else if (typeChanged || !entity.iconKey) {
        entity.iconKey = await this.iconCatalog.defaultAccountKey(
          accountType,
          attributes.accountSubType,
          manager,
        )
      }
      if (dto.includeInNetWorth !== undefined)
        entity.includeInNetWorth = dto.includeInNetWorth
      if (dto.sortOrder !== undefined) entity.sortOrder = dto.sortOrder
      if (dto.isEnabled !== undefined) entity.isEnabled = dto.isEnabled
      if (dto.remark !== undefined) entity.remark = dto.remark
      const saved = await repository.save(entity)
      const hasTransactions = await manager.getRepository(Transaction).exists({
        where: [{ accountId: id }, { targetAccountId: id }],
        withDeleted: true,
      })
      return this.accountView(saved, hasTransactions)
    })
  }

  async orderAccounts(userId: number, dto: UpdateOrderDto) {
    const uniqueIds = [...new Set(dto.items.map((item) => item.id))]
    if (uniqueIds.length !== dto.items.length)
      throw new BadRequestException('账户 ID 不能重复')
    const entities = await this.accounts.findBy({ userId, id: In(uniqueIds) })
    if (entities.length !== uniqueIds.length)
      throw new BadRequestException('账户不存在或无权访问')
    const order = new Map(dto.items.map((item) => [item.id, item.sortOrder]))
    for (const entity of entities)
      entity.sortOrder = order.get(String(entity.id))!
    await this.accounts.save(entities)
    return null
  }

  async deleteAccount(userId: number, id: string) {
    const entity = await this.accounts.findOneBy({ id, userId })
    if (!entity) throw new NotFoundException('账户不存在')
    const referenced = await this.transactions.exists({
      where: [{ accountId: id }, { targetAccountId: id }],
      withDeleted: true,
    })
    if (entity.isSystemDefault || referenced) {
      throw new ConflictException('系统默认或已使用的账户只能停用')
    }
    await this.accounts.softRemove(entity)
    return null
  }

  async createTransaction(
    userId: number,
    dto: CreateTransactionDto,
    requestedLedgerId?: string,
  ) {
    return this.dataSource.transaction(async (manager) => {
      const ledger = await resolveLedger(
        manager,
        userId,
        requestedLedgerId,
        true,
      )
      const ledgerId = String(ledger.id)
      if (dto.clientRequestId) {
        // resolveLedger holds the write lock until both balances and entry commit.
        const existing = await manager.getRepository(Transaction).findOne({
          where: { userId, ledgerId, clientRequestId: dto.clientRequestId },
          withDeleted: true,
        })
        if (existing) {
          if (existing.deletedAt) throw new ConflictException('该流水已删除')
          return this.getTransactionWithManager(
            manager,
            userId,
            existing.id,
            ledgerId,
          )
        }
      }
      ensureWritableLedger(ledger)
      const accountIds = [dto.accountId, dto.targetAccountId].filter(
        (id): id is string => !!id,
      )
      const accounts = await this.lockAccounts(manager, userId, accountIds)
      const category = await this.validateTransactionResources(
        manager,
        userId,
        ledgerId,
        dto,
        accounts,
      )
      const expenseProjectId = await this.resolveExpenseProject(
        manager,
        userId,
        ledgerId,
        dto,
      )
      const memberId = await this.resolveMember(manager, userId, ledgerId, dto)
      const merchantId = await this.resolveMerchant(
        manager,
        userId,
        ledgerId,
        dto,
      )
      const entity = manager.getRepository(Transaction).create({
        clientRequestId: dto.clientRequestId ?? null,
        merchantId,
        expenseProjectId,
        memberId,
        ledgerId,
        userId,
        transactionType: dto.transactionType,
        amount: dto.amount,
        categoryId: category?.id ?? null,
        accountId: dto.accountId,
        targetAccountId: dto.targetAccountId ?? null,
        currency: dto.currency,
        transactionTime: this.resolveTransactionTime(dto),
        timePrecision: dto.timePrecision ?? TimePrecision.MOMENT,
        remark: dto.remark ?? null,
      })
      this.applyBalance(accounts, entity, 1)
      await manager.getRepository(Account).save([...accounts.values()])
      const saved = await manager.getRepository(Transaction).save(entity)
      return this.getTransactionWithManager(manager, userId, saved.id, ledgerId)
    })
  }

  async updateTransaction(
    userId: number,
    id: string,
    dto: CreateTransactionDto,
    requestedLedgerId?: string,
  ) {
    return this.dataSource.transaction(async (manager) => {
      const ledger = await resolveLedger(
        manager,
        userId,
        requestedLedgerId,
        true,
      )
      const ledgerId = String(ledger.id)
      const repository = manager.getRepository(Transaction)
      const old = await repository.findOne({
        where: { id, userId, ledgerId },
        lock: { mode: 'pessimistic_write' },
      })
      if (!old) throw new NotFoundException('流水不存在')
      ensureWritableLedger(ledger)
      const accountIds = [
        old.accountId,
        old.targetAccountId,
        dto.accountId,
        dto.targetAccountId,
      ].filter((value): value is string => !!value)
      const accounts = await this.lockAccounts(manager, userId, accountIds)
      const category = await this.validateTransactionResources(
        manager,
        userId,
        ledgerId,
        dto,
        accounts,
      )
      const memberId = await this.resolveMember(
        manager,
        userId,
        ledgerId,
        dto,
        old.memberId,
      )
      const expenseProjectId = await this.resolveExpenseProject(
        manager,
        userId,
        ledgerId,
        dto,
        old.expenseProjectId,
      )
      const merchantId = await this.resolveMerchant(
        manager,
        userId,
        ledgerId,
        dto,
        old.merchantId,
      )
      this.applyBalance(accounts, old, -1)
      Object.assign(old, {
        merchantId,
        expenseProjectId,
        memberId,
        transactionType: dto.transactionType,
        amount: dto.amount,
        categoryId: category?.id ?? null,
        accountId: dto.accountId,
        targetAccountId: dto.targetAccountId ?? null,
        currency: dto.currency,
        transactionTime: this.resolveTransactionTime(dto),
        timePrecision: dto.timePrecision ?? TimePrecision.MOMENT,
        remark: dto.remark ?? null,
      })
      this.applyBalance(accounts, old, 1)
      await manager.getRepository(Account).save([...accounts.values()])
      await repository.save(old)
      return this.getTransactionWithManager(manager, userId, id, ledgerId)
    })
  }

  async deleteTransaction(
    userId: number,
    id: string,
    requestedLedgerId?: string,
  ) {
    return this.dataSource.transaction(async (manager) => {
      const ledger = await resolveLedger(
        manager,
        userId,
        requestedLedgerId,
        true,
      )
      const ledgerId = String(ledger.id)
      const repository = manager.getRepository(Transaction)
      const entity = await repository.findOne({
        where: { id, userId, ledgerId },
        lock: { mode: 'pessimistic_write' },
      })
      if (!entity) throw new NotFoundException('流水不存在')
      ensureWritableLedger(ledger)
      const accounts = await this.lockAccounts(
        manager,
        userId,
        [entity.accountId, entity.targetAccountId].filter(
          (value): value is string => !!value,
        ),
      )
      this.applyBalance(accounts, entity, -1)
      await manager.getRepository(Account).save([...accounts.values()])
      await repository.softRemove(entity)
      return null
    })
  }

  async getTransaction(userId: number, id: string, requestedLedgerId?: string) {
    const manager = this.dataSource.manager
    const ledgerId = await resolveLedgerId(manager, userId, requestedLedgerId)
    return this.getTransactionWithManager(manager, userId, id, ledgerId)
  }

  async listTransactions(
    userId: number,
    query: TransactionQueryDto,
    requestedLedgerId?: string,
  ) {
    const ledgerId = await resolveLedgerId(
      this.dataSource.manager,
      userId,
      requestedLedgerId,
    )
    const listQuery = this.transactionQuery(
      this.dataSource.manager,
      userId,
      query,
      ledgerId,
    )
    const summaryQuery = this.transactionQuery(
      this.dataSource.manager,
      userId,
      query,
      ledgerId,
    )
      .select([
        "DATE_FORMAT(CONVERT_TZ(t.transactionTime, '+00:00', '+08:00'), '%Y') year",
        "DATE_FORMAT(CONVERT_TZ(t.transactionTime, '+00:00', '+08:00'), '%Y-%m') month",
        'COALESCE(SUM(CASE WHEN t.transactionType = 2 THEN t.amount ELSE 0 END), 0) income',
        'COALESCE(SUM(CASE WHEN t.transactionType = 1 THEN t.amount ELSE 0 END), 0) expense',
      ])
      .groupBy(
        "DATE_FORMAT(CONVERT_TZ(t.transactionTime, '+00:00', '+08:00'), '%Y')",
      )
      .addGroupBy(
        "DATE_FORMAT(CONVERT_TZ(t.transactionTime, '+00:00', '+08:00'), '%Y-%m')",
      )
      .orderBy('year', 'DESC')
      .addOrderBy('month', 'DESC')
    const [total, summaryRows] = await Promise.all([
      listQuery.getCount(),
      summaryQuery.getRawMany<TransactionSummaryRow>(),
    ])
    const currentPage = query.currentPage ?? 1
    const pageSize = query.pageSize ?? 20
    if (query.currentPage !== undefined || query.pageSize !== undefined)
      listQuery.offset((currentPage - 1) * pageSize).limit(pageSize)
    const rows = await listQuery
      .orderBy('t.transactionTime', 'DESC')
      .addOrderBy('t.id', 'DESC')
      .getRawMany<TransactionRow>()
    const { list, groups } = this.transactionListView(rows)
    return {
      list,
      groups,
      summaries: this.transactionSummaries(summaryRows),
      total,
      currentPage,
      pageSize,
    }
  }

  private transactionSummaries(rows: TransactionSummaryRow[]) {
    const years = new Map<
      string,
      {
        year: string
        income: bigint
        expense: bigint
        months: Array<{
          month: string
          income: string
          expense: string
          balance: string
        }>
      }
    >()
    for (const row of rows) {
      const income = BigInt(String(row.income))
      const expense = BigInt(String(row.expense))
      const year = years.get(row.year) ?? {
        year: row.year,
        income: 0n,
        expense: 0n,
        months: [],
      }
      year.income += income
      year.expense += expense
      year.months.push({
        month: row.month,
        income: income.toString(),
        expense: expense.toString(),
        balance: (income - expense).toString(),
      })
      years.set(row.year, year)
    }
    return [...years.values()].map((year) => ({
      year: year.year,
      income: year.income.toString(),
      expense: year.expense.toString(),
      balance: (year.income - year.expense).toString(),
      months: year.months,
    }))
  }

  async listRecentTransactions(
    userId: number,
    limit: number,
    requestedLedgerId?: string,
  ) {
    const ledgerId = await resolveLedgerId(
      this.dataSource.manager,
      userId,
      requestedLedgerId,
    )
    const rows = await this.transactionQuery(
      this.dataSource.manager,
      userId,
      new TransactionQueryDto(),
      ledgerId,
    )
      .orderBy('t.transactionTime', 'DESC')
      .addOrderBy('t.id', 'DESC')
      .limit(limit)
      .getRawMany<TransactionRow>()
    return this.transactionListView(rows)
  }

  private transactionListView(rows: TransactionRow[]) {
    const list = rows.map((row) => this.transactionView(row))
    const groups = new Map<
      string,
      { date: string; income: bigint; expense: bigint; list: unknown[] }
    >()
    for (const item of list) {
      const date = dayjs(item.transactionTime).tz(ZONE).format('YYYY-MM-DD')
      const group = groups.get(date) ?? {
        date,
        income: 0n,
        expense: 0n,
        list: [],
      }
      if (item.transactionType === 2) group.income += BigInt(item.amount)
      if (item.transactionType === 1) group.expense += BigInt(item.amount)
      group.list.push(item)
      groups.set(date, group)
    }
    return {
      list,
      groups: [...groups.values()].map((group) => ({
        ...group,
        income: group.income.toString(),
        expense: group.expense.toString(),
      })),
    }
  }

  async listAllTransactions(
    userId: number,
    query: TransactionQueryDto,
    requestedLedgerId?: string,
  ) {
    const ledgerId = await resolveLedgerId(
      this.dataSource.manager,
      userId,
      requestedLedgerId,
    )
    const rows = await this.transactionQuery(
      this.dataSource.manager,
      userId,
      query,
      ledgerId,
    )
      .orderBy('t.transactionTime', 'DESC')
      .addOrderBy('t.id', 'DESC')
      .getRawMany<TransactionRow>()
    return rows.map((row) => this.transactionView(row))
  }

  transactionQuery(
    manager: DataSource['manager'],
    userId: number,
    query: TransactionQueryDto,
    ledgerId: string,
  ) {
    const qb = manager
      .getRepository(Transaction)
      .createQueryBuilder('t')
      .leftJoin(Category, 'c', 'c.id = t.categoryId')
      .leftJoin(Category, 'p', 'p.id = c.parentId')
      .leftJoin(CategoryIcon, 'ci', 'ci.id = c.iconId')
      .leftJoin(CategoryIcon, 'pi', 'pi.id = p.iconId')
      .leftJoin(Account, 'a', 'a.id = t.accountId')
      .leftJoin(Account, 'ta', 'ta.id = t.targetAccountId')
      .leftJoin(
        '(SELECT * FROM members)',
        'm',
        'm.id = t.memberId AND m.userId = t.userId',
      )
      .leftJoin(
        '(SELECT * FROM expense_projects)',
        'ep',
        'ep.id = t.expenseProjectId AND ep.userId = t.userId',
      )
      .leftJoin(
        Merchant,
        'merchant',
        'merchant.id = t.merchantId AND merchant.userId = t.userId',
      )
      .select([
        't.merchantId merchantId',
        'merchant.name merchantName',
        'merchant.iconKey merchantIconKey',
        't.expenseProjectId expenseProjectId',
        'ep.name expenseProjectName',
        'ep.iconKey expenseProjectIconKey',
        'ep.isArchived expenseProjectArchived',
        't.id id',
        't.ledgerId ledgerId',
        't.memberId memberId',
        'm.name memberName',
        'm.iconKey memberIconKey',
        'm.deletedAt memberDeletedAt',
        't.transactionType transactionType',
        't.amount amount',
        't.currency currency',
        't.remark remark',
        't.transactionTime transactionTime',
        't.timePrecision timePrecision',
        't.createdAt createdAt',
        'c.id categoryId',
        'c.name categoryName',
        'p.id parentCategoryId',
        'p.name parentCategoryName',
        'COALESCE(ci.iconKey, pi.iconKey) iconKey',
        'COALESCE(ci.svgContent, pi.svgContent) svgContent',
        'COALESCE(ci.color, pi.color) iconColor',
        'a.id accountId',
        'a.name accountName',
        'ta.id targetAccountId',
        'ta.name targetAccountName',
      ])
      .where('t.userId = :userId AND t.ledgerId = :ledgerId', {
        userId,
        ledgerId,
      })
    if (query.startTime)
      qb.andWhere('t.transactionTime >= :startTime', {
        startTime: new Date(query.startTime),
      })
    if (query.endTime)
      qb.andWhere('t.transactionTime < :endTime', {
        endTime: new Date(query.endTime),
      })
    if (query.transactionType)
      qb.andWhere('t.transactionType = :transactionType', query)
    if (query.categoryIds?.length)
      qb.andWhere(
        '(t.categoryId IN (:...categoryIds) OR c.parentId IN (:...categoryIds))',
        { categoryIds: query.categoryIds },
      )
    if (query.accountIds?.length)
      qb.andWhere(
        '(t.accountId IN (:...accountIds) OR t.targetAccountId IN (:...accountIds))',
        { accountIds: query.accountIds },
      )
    if (query.merchantIds?.length)
      qb.andWhere('t.merchantId IN (:...merchantIds)', {
        merchantIds: query.merchantIds,
      })
    if (query.expenseProjectIds?.length)
      qb.andWhere('t.expenseProjectId IN (:...expenseProjectIds)', {
        expenseProjectIds: query.expenseProjectIds,
      })
    if (query.memberIds?.length)
      qb.andWhere('t.memberId IN (:...memberIds)', {
        memberIds: query.memberIds,
      })
    if (query.minAmount) qb.andWhere('t.amount >= :minAmount', query)
    if (query.maxAmount) qb.andWhere('t.amount <= :maxAmount', query)
    if (query.keyword) {
      const amountMatch = query.keyword.match(/^(0|[1-9]\d*)(?:\.(\d{1,2}))?$/)
      const amount = amountMatch
        ? `${amountMatch[1]}${(amountMatch[2] ?? '').padEnd(2, '0')}`.replace(
            /^0+(?=\d)/,
            '',
          )
        : null
      qb.andWhere(
        '(t.remark LIKE :keyword OR c.name LIKE :keyword OR p.name LIKE :keyword OR a.name LIKE :keyword OR ta.name LIKE :keyword' +
          (amount ? ' OR t.amount = :keywordAmount)' : ')'),
        { keyword: `%${query.keyword}%`, keywordAmount: amount },
      )
    }
    return qb
  }

  private async resolveMerchant(
    manager: DataSource['manager'],
    userId: number,
    ledgerId: string,
    dto: CreateTransactionDto,
    previous?: string | null,
  ) {
    if (dto.transactionType !== TransactionType.EXPENSE) {
      if (dto.merchantId != null)
        throw new BadRequestException('仅支出流水可关联商家')
      return null
    }
    const id =
      dto.merchantId === undefined ? (previous ?? null) : dto.merchantId
    if (id === null) return null
    const item = await manager.getRepository(Merchant).findOne({
      where: { id, userId, ledgerId },
      lock: { mode: 'pessimistic_write' },
    })
    if (!item) throw new BadRequestException('商家不存在或无权访问')
    return String(item.id)
  }

  private async resolveExpenseProject(
    manager: DataSource['manager'],
    userId: number,
    ledgerId: string,
    dto: CreateTransactionDto,
    previous?: string | null,
  ) {
    if (dto.transactionType !== TransactionType.EXPENSE) {
      if (dto.expenseProjectId != null)
        throw new BadRequestException('仅支出流水可关联消费项目')
      return null
    }
    const id =
      dto.expenseProjectId === undefined
        ? (previous ?? null)
        : dto.expenseProjectId
    if (id === null) return null
    const item = await manager.getRepository(ExpenseProject).findOne({
      where: { id, userId, ledgerId },
      lock: { mode: 'pessimistic_write' },
    })
    if (!item || (item.isArchived && id !== previous))
      throw new BadRequestException('消费项目不存在、已归档或无权访问')
    return String(item.id)
  }

  private async resolveMember(
    manager: DataSource['manager'],
    userId: number,
    ledgerId: string,
    dto: CreateTransactionDto,
    previous?: string | null,
  ) {
    if (dto.transactionType === TransactionType.TRANSFER) {
      if (dto.memberId != null)
        throw new BadRequestException('转账不能关联成员')
      return null
    }
    const id = dto.memberId === undefined ? (previous ?? null) : dto.memberId
    if (id === null) return null
    const member = await manager.getRepository(Member).findOne({
      where: { id, userId, ledgerId },
      withDeleted: true,
      lock: { mode: 'pessimistic_write' },
    })
    if (!member || (member.deletedAt && id !== previous))
      throw new BadRequestException('成员不存在、已删除或无权访问')
    return String(member.id)
  }

  private async lockAccounts(
    manager: DataSource['manager'],
    userId: number,
    ids: string[],
  ) {
    const uniqueIds = [...new Set(ids)].sort((a, b) =>
      BigInt(a) < BigInt(b) ? -1 : 1,
    )
    const rows = uniqueIds.length
      ? await manager.getRepository(Account).find({
          where: { userId, id: In(uniqueIds) },
          order: { id: 'ASC' },
          lock: { mode: 'pessimistic_write' },
        })
      : []
    if (rows.length !== uniqueIds.length)
      throw new BadRequestException('账户不存在或无权访问')
    return new Map(rows.map((account) => [String(account.id), account]))
  }

  private async validateTransactionResources(
    manager: DataSource['manager'],
    userId: number,
    ledgerId: string,
    dto: CreateTransactionDto,
    accounts: Map<string, Account>,
  ) {
    const account = accounts.get(dto.accountId)!
    if (!account.isEnabled) throw new BadRequestException('账户已停用')
    if (account.currency !== dto.currency)
      throw new BadRequestException('流水币种必须与账户一致')
    if (dto.transactionType === TransactionType.TRANSFER) {
      if (dto.categoryId || !dto.targetAccountId)
        throw new BadRequestException('转账不能选择分类，且必须指定目标账户')
      if (dto.targetAccountId === dto.accountId)
        throw new BadRequestException('转出和转入账户不能相同')
      const target = accounts.get(dto.targetAccountId)!
      if (!target.isEnabled) throw new BadRequestException('目标账户已停用')
      if (
        target.currency !== dto.currency ||
        target.currency !== account.currency
      ) {
        throw new BadRequestException('转账双方账户币种必须一致')
      }
      return null
    }
    if (!dto.categoryId || dto.targetAccountId)
      throw new BadRequestException('收支流水必须选择分类且不能指定目标账户')
    const category = await manager
      .getRepository(Category)
      .findOneBy({ id: dto.categoryId, userId, ledgerId })
    if (!category || !category.isEnabled)
      throw new BadRequestException('分类不存在、已删除或已停用')
    if (category.categoryType !== Number(dto.transactionType))
      throw new BadRequestException('分类类型与流水类型不一致')
    return category
  }

  private applyBalance(
    accounts: Map<string, Account>,
    transaction: Transaction,
    direction: 1 | -1,
  ) {
    for (const [id, delta] of calculateBalanceChanges(transaction, direction)) {
      const account = accounts.get(String(id))!
      account.currentBalance = (
        BigInt(account.currentBalance) + delta
      ).toString()
    }
  }

  private async getTransactionWithManager(
    manager: DataSource['manager'],
    userId: number,
    id: string,
    ledgerId: string,
  ) {
    const row = await this.transactionQuery(
      manager,
      userId,
      new TransactionQueryDto(),
      ledgerId,
    )
      .andWhere('t.id = :id', { id })
      .getRawOne<TransactionRow>()
    if (!row) throw new NotFoundException('流水不存在')
    return this.transactionView(row)
  }

  private transactionView(row: TransactionRow) {
    return {
      ...row,
      id: String(row.id),
      ledgerId: String(row.ledgerId),
      transactionType: Number(row.transactionType),
      timePrecision: Number(row.timePrecision),
      memberId: row.memberId == null ? null : String(row.memberId),
      memberDeleted: !!row.memberDeletedAt,
      merchantId: row.merchantId == null ? null : String(row.merchantId),
      merchantName: row.merchantName ?? null,
      merchantIconKey: row.merchantIconKey ?? null,
      expenseProjectId:
        row.expenseProjectId == null ? null : String(row.expenseProjectId),
      expenseProjectArchived: !!row.expenseProjectArchived,
      amount: String(row.amount),
      categoryId: row.categoryId === null ? null : String(row.categoryId),
      parentCategoryId:
        row.parentCategoryId === null ? null : String(row.parentCategoryId),
      accountId: String(row.accountId),
      targetAccountId:
        row.targetAccountId === null ? null : String(row.targetAccountId),
      transactionTime: new Date(String(row.transactionTime)).toISOString(),
      createdAt: new Date(String(row.createdAt)).toISOString(),
    }
  }

  private resolveTransactionTime(dto: CreateTransactionDto) {
    if (dto.timePrecision !== TimePrecision.DATE)
      return new Date(dto.transactionTime)

    const date = dayjs(dto.transactionTime).tz(ZONE).format('YYYY-MM-DD')
    return dayjs.tz(`${date} 12:00:00`, ZONE).toDate()
  }

  private accountView(account: Account, hasTransactions = false) {
    return {
      ...account,
      id: String(account.id),
      initialBalance: String(account.initialBalance),
      currentBalance: String(account.currentBalance),
      creditLimit:
        account.creditLimit === null ? null : String(account.creditLimit),
      outstandingDebt:
        account.accountNature === AccountNature.LIABILITY &&
        BigInt(account.currentBalance) < 0n
          ? (-BigInt(account.currentBalance)).toString()
          : '0',
      hasTransactions,
      createdAt: account.createdAt.toISOString(),
      updatedAt: account.updatedAt.toISOString(),
    }
  }

  private validateAccountAttributes(input: {
    accountType: AccountType
    accountSubType?: AccountSubType
    accountNature?: AccountNature
    institutionName?: string
    accountNumberLast4?: string
    creditLimit?: string
    initialBalance: string
    iconKey?: string
  }) {
    const accountSubType = input.accountSubType ?? null
    if (!isValidAccountSubType(input.accountType, accountSubType)) {
      throw new BadRequestException('账户子类型与一级类型不匹配')
    }
    const fixedNature = defaultAccountNature(input.accountType)
    if (
      fixedNature !== null &&
      input.accountNature !== undefined &&
      input.accountNature !== fixedNature
    ) {
      throw new BadRequestException('该账户类型不允许自定义账户性质')
    }
    if (input.accountType === AccountType.OTHER && !input.accountNature) {
      throw new BadRequestException('其他账户必须选择账户性质')
    }
    const accountNature = fixedNature ?? input.accountNature!
    const initialBalance = BigInt(input.initialBalance)
    if (accountNature === AccountNature.ASSET && initialBalance < 0n) {
      throw new BadRequestException('资产账户的初始余额不能为负数')
    }
    if (accountNature === AccountNature.LIABILITY && initialBalance > 0n) {
      throw new BadRequestException('负债账户的初始余额不能为正数')
    }
    if (
      input.creditLimit !== undefined &&
      input.accountType !== AccountType.CREDIT
    ) {
      throw new BadRequestException('只有信用账户可以填写信用额度')
    }
    const supportsLast4 = [
      AccountSubType.CREDIT_CARD,
      AccountSubType.DEBIT_CARD,
      AccountSubType.PASSBOOK,
    ].includes(accountSubType as AccountSubType)
    if (input.accountNumberLast4 !== undefined && !supportsLast4) {
      throw new BadRequestException('该账户子类型不能填写账号后四位')
    }
    return {
      accountSubType,
      accountNature,
      institutionName: accountTypeOption(input.accountType)?.supportsInstitution
        ? input.institutionName?.trim() || null
        : null,
      accountNumberLast4: supportsLast4
        ? (input.accountNumberLast4 ?? null)
        : null,
      creditLimit:
        input.accountType === AccountType.CREDIT
          ? (input.creditLimit ?? null)
          : null,
    }
  }
}
