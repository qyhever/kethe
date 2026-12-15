import { Category } from '../user/entities/category.entity'
import { createIconServiceMock } from '../icons/testing/icon-service.mock'
import {
  BadRequestException,
  ConflictException,
  NotFoundException,
} from '@nestjs/common'
import {
  TimePrecision,
  Transaction,
  TransactionType,
} from './entities/transaction.entity'
import { LedgerService } from './ledger.service'
import { Account } from '../user/entities/account.entity'
import {
  AccountNature,
  AccountSubType,
  AccountType,
} from '../user/enums/account-type.enum'

jest.mock('./personal-ledger.service', () => ({
  ...jest.requireActual<typeof import('./personal-ledger.service')>(
    './personal-ledger.service',
  ),
  resolveLedger: jest.fn().mockResolvedValue({ id: '1', isArchived: false }),
  resolveLedgerId: jest.fn().mockResolvedValue('1'),
  resolveWritableLedgerId: jest.fn().mockResolvedValue('1'),
}))

describe('LedgerService 流水视图', () => {
  it('分类列表返回子分类自己的图标，缺失时不继承父图标', async () => {
    const parent = {
      id: '1',
      parentId: null,
      iconId: '10',
      iconKey: 'food',
      svgContent: '<svg>parent</svg>',
      iconColor: '#FF7A1A',
    }
    const own = {
      id: '2',
      parentId: '1',
      iconId: '11',
      iconKey: 'breakfast',
      svgContent: '<svg>child</svg>',
      iconColor: '#FF6B35',
    }
    const missing = {
      id: '3',
      parentId: '1',
      iconId: null,
      iconKey: null,
      svgContent: null,
      iconColor: null,
    }
    const queryBuilder = {
      leftJoin: jest.fn().mockReturnThis(),
      select: jest.fn().mockReturnThis(),
      where: jest.fn().mockReturnThis(),
      andWhere: jest.fn().mockReturnThis(),
      orderBy: jest.fn().mockReturnThis(),
      addOrderBy: jest.fn().mockReturnThis(),
      getRawMany: jest.fn().mockResolvedValue([parent, own, missing]),
    }
    const service = new LedgerService(
      {} as never,
      { createQueryBuilder: () => queryBuilder } as never,
      {} as never,
      {} as never,
      {} as never,
      createIconServiceMock(),
    )
    const [result] = await service.listCategories(42, 1)
    expect(result.children[0]).toMatchObject(own)
    expect(result.children[1]).toMatchObject(missing)
  })

  function createService() {
    return new LedgerService(
      {} as never,
      {} as never,
      {} as never,
      {} as never,
      {} as never,
      createIconServiceMock(),
    )
  }

  it('仅日期流水按上海时间正午归一化，时刻流水保留原时间', () => {
    const service = createService() as unknown as {
      resolveTransactionTime: (dto: {
        transactionTime: string
        timePrecision?: TimePrecision
      }) => Date
    }
    expect(
      service
        .resolveTransactionTime({
          transactionTime: '2026-09-27T18:30:00.000+08:00',
          timePrecision: TimePrecision.DATE,
        })
        .toISOString(),
    ).toBe('2026-09-27T04:00:00.000Z')
    expect(
      service
        .resolveTransactionTime({
          transactionTime: '2026-09-27T18:30:00.000+08:00',
          timePrecision: TimePrecision.MOMENT,
        })
        .toISOString(),
    ).toBe('2026-09-27T10:30:00.000Z')
  })

  it('查询子分类图标并以父分类图标兜底', () => {
    const queryBuilder = {
      leftJoin: jest.fn().mockReturnThis(),
      select: jest.fn().mockReturnThis(),
      where: jest.fn().mockReturnThis(),
    }
    const manager = {
      getRepository: jest.fn().mockReturnValue({
        createQueryBuilder: jest.fn().mockReturnValue(queryBuilder),
      }),
    }

    createService().transactionQuery(manager as never, 14, {}, '1')

    expect(queryBuilder.select).toHaveBeenCalledWith(
      expect.arrayContaining([
        't.timePrecision timePrecision',
        'COALESCE(ci.iconKey, pi.iconKey) iconKey',
        'COALESCE(ci.svgContent, pi.svgContent) svgContent',
        'COALESCE(ci.color, pi.color) iconColor',
      ]),
    )
  })

  it('空分类和账户数组不添加筛选条件', () => {
    const queryBuilder = {
      leftJoin: jest.fn().mockReturnThis(),
      select: jest.fn().mockReturnThis(),
      where: jest.fn().mockReturnThis(),
      andWhere: jest.fn().mockReturnThis(),
    }
    const manager = {
      getRepository: jest.fn().mockReturnValue({
        createQueryBuilder: jest.fn().mockReturnValue(queryBuilder),
      }),
    }

    createService().transactionQuery(
      manager as never,
      14,
      {
        categoryIds: [],
        accountIds: [],
      },
      '1',
    )

    expect(queryBuilder.andWhere).not.toHaveBeenCalled()
  })

  it('转账没有分类与图标时仍正常返回', () => {
    const service = createService() as unknown as {
      transactionView: (row: Record<string, unknown>) => Record<string, unknown>
    }
    const result = service.transactionView({
      id: '1',
      transactionType: 3,
      amount: '8800',
      currency: 'CNY',
      remark: null,
      transactionTime: '2026-09-07T04:00:00.000Z',
      timePrecision: 1,
      createdAt: '2026-09-07T04:00:00.000Z',
      categoryId: null,
      categoryName: null,
      parentCategoryId: null,
      parentCategoryName: null,
      iconKey: null,
      svgContent: null,
      iconColor: null,
      accountId: '10',
      accountName: '支付宝',
      targetAccountId: '11',
      targetAccountName: '银行卡',
    })

    expect(result).toMatchObject({
      transactionType: 3,
      timePrecision: 1,
      categoryId: null,
      iconKey: null,
      svgContent: null,
      iconColor: null,
      accountId: '10',
      targetAccountId: '11',
    })
  })

  it('最近流水查询只读取指定数量且不统计总数', async () => {
    const queryBuilder = {
      orderBy: jest.fn().mockReturnThis(),
      addOrderBy: jest.fn().mockReturnThis(),
      limit: jest.fn().mockReturnThis(),
      getRawMany: jest.fn().mockResolvedValue([]),
    }
    const service = createService()
    jest
      .spyOn(service, 'transactionQuery')
      .mockReturnValue(queryBuilder as never)

    await service.listRecentTransactions(14, 10)

    expect(queryBuilder.orderBy).toHaveBeenCalledWith(
      't.transactionTime',
      'DESC',
    )
    expect(queryBuilder.addOrderBy).toHaveBeenCalledWith('t.id', 'DESC')
    expect(queryBuilder.limit).toHaveBeenCalledWith(10)
    expect(queryBuilder.getRawMany).toHaveBeenCalledTimes(1)
  })

  it.each([
    ['38', '3800'],
    ['38.00', '3800'],
    ['38.5', '3850'],
    ['0.05', '5'],
  ])('将金额关键词 %s 从元转换为分', (keyword, expectedAmount) => {
    const queryBuilder = {
      leftJoin: jest.fn().mockReturnThis(),
      select: jest.fn().mockReturnThis(),
      where: jest.fn().mockReturnThis(),
      andWhere: jest.fn().mockReturnThis(),
    }
    const manager = {
      getRepository: jest.fn().mockReturnValue({
        createQueryBuilder: jest.fn().mockReturnValue(queryBuilder),
      }),
    }

    createService().transactionQuery(
      manager as never,
      14,
      {
        keyword,
      },
      '1',
    )

    expect(queryBuilder.andWhere).toHaveBeenLastCalledWith(
      expect.stringContaining('t.amount = :keywordAmount'),
      { keyword: `%${keyword}%`, keywordAmount: expectedAmount },
    )
  })

  it('按页查询流水并应用筛选条件', async () => {
    const queryBuilder = {
      leftJoin: jest.fn().mockReturnThis(),
      select: jest.fn().mockReturnThis(),
      where: jest.fn().mockReturnThis(),
      andWhere: jest.fn().mockReturnThis(),
      offset: jest.fn().mockReturnThis(),
      limit: jest.fn().mockReturnThis(),
      getCount: jest.fn().mockResolvedValue(0),
      orderBy: jest.fn().mockReturnThis(),
      addOrderBy: jest.fn().mockReturnThis(),
      offset: jest.fn().mockReturnThis(),
      limit: jest.fn().mockReturnThis(),
      getRawMany: jest.fn().mockResolvedValue([]),
    }
    const summaryQueryBuilder = {
      leftJoin: jest.fn().mockReturnThis(),
      select: jest.fn().mockReturnThis(),
      where: jest.fn().mockReturnThis(),
      andWhere: jest.fn().mockReturnThis(),
      groupBy: jest.fn().mockReturnThis(),
      addGroupBy: jest.fn().mockReturnThis(),
      orderBy: jest.fn().mockReturnThis(),
      addOrderBy: jest.fn().mockReturnThis(),
      getRawMany: jest.fn().mockResolvedValue([]),
    }
    const manager = {
      getRepository: jest.fn().mockReturnValue({
        createQueryBuilder: jest
          .fn()
          .mockReturnValueOnce(queryBuilder)
          .mockReturnValueOnce(summaryQueryBuilder),
      }),
    }
    const service = new LedgerService(
      { manager } as never,
      {} as never,
      {} as never,
      {} as never,
      {} as never,
      createIconServiceMock(),
    )
    const query = {
      currentPage: 3,
      pageSize: 20,
      startTime: '2026-09-01T00:00:00.000Z',
      endTime: '2026-10-01T00:00:00.000Z',
      transactionType: 1,
      categoryIds: ['10', '11'],
      accountIds: ['20', '21'],
      expenseProjectIds: ['40', '41'],
      merchantIds: ['50', '9007199254740993'],
      memberIds: ['30', '31'],
      minAmount: '100',
      maxAmount: '5000',
      keyword: '午餐',
    }

    await service.listTransactions(14, query)

    expect(queryBuilder.andWhere).toHaveBeenCalledWith(
      't.memberId IN (:...memberIds)',
      { memberIds: query.memberIds },
    )
    expect(summaryQueryBuilder.andWhere).toHaveBeenCalledWith(
      't.memberId IN (:...memberIds)',
      { memberIds: query.memberIds },
    )
    for (const builder of [queryBuilder, summaryQueryBuilder])
      expect(builder.andWhere).toHaveBeenCalledWith(
        't.expenseProjectId IN (:...expenseProjectIds)',
        { expenseProjectIds: query.expenseProjectIds },
      )
    for (const builder of [queryBuilder, summaryQueryBuilder])
      expect(builder.andWhere).toHaveBeenCalledWith(
        't.merchantId IN (:...merchantIds)',
        { merchantIds: query.merchantIds },
      )
    expect(queryBuilder.offset).toHaveBeenCalledWith(40)
    expect(queryBuilder.limit).toHaveBeenCalledWith(20)
    expect(queryBuilder.andWhere).toHaveBeenCalledWith(
      '(t.categoryId IN (:...categoryIds) OR c.parentId IN (:...categoryIds))',
      { categoryIds: query.categoryIds },
    )
    expect(queryBuilder.andWhere).toHaveBeenCalledWith(
      '(t.accountId IN (:...accountIds) OR t.targetAccountId IN (:...accountIds))',
      { accountIds: query.accountIds },
    )
    expect(queryBuilder.andWhere).toHaveBeenCalledWith(
      't.transactionType = :transactionType',
      query,
    )
    expect(queryBuilder.andWhere).toHaveBeenCalledWith(
      't.transactionTime >= :startTime',
      { startTime: new Date(query.startTime) },
    )
    expect(queryBuilder.andWhere).toHaveBeenCalledWith(
      't.transactionTime < :endTime',
      { endTime: new Date(query.endTime) },
    )
    expect(queryBuilder.andWhere).toHaveBeenCalledWith(
      't.amount >= :minAmount',
      query,
    )
    expect(queryBuilder.andWhere).toHaveBeenCalledWith(
      't.amount <= :maxAmount',
      query,
    )
    expect(summaryQueryBuilder.andWhere).toHaveBeenCalledWith(
      '(t.accountId IN (:...accountIds) OR t.targetAccountId IN (:...accountIds))',
      { accountIds: query.accountIds },
    )
    expect(summaryQueryBuilder.andWhere).toHaveBeenCalledWith(
      expect.stringContaining('t.remark LIKE :keyword'),
      { keyword: '%午餐%', keywordAmount: null },
    )
    expect(summaryQueryBuilder.andWhere).toHaveBeenCalledTimes(
      queryBuilder.andWhere.mock.calls.length,
    )
    expect('offset' in summaryQueryBuilder).toBe(false)
    expect('limit' in summaryQueryBuilder).toBe(false)
    expect(summaryQueryBuilder.select).toHaveBeenLastCalledWith(
      expect.arrayContaining([
        expect.stringContaining(
          "CONVERT_TZ(t.transactionTime, '+00:00', '+08:00')",
        ),
        expect.stringContaining(
          'CASE WHEN t.transactionType = 2 THEN t.amount ELSE 0 END',
        ),
        expect.stringContaining(
          'CASE WHEN t.transactionType = 1 THEN t.amount ELSE 0 END',
        ),
      ]),
    )
  })

  it('按年和月汇总收支，转账不计入收支', () => {
    const service = createService() as unknown as {
      transactionSummaries: (
        rows: Array<{
          year: string
          month: string
          income: string
          expense: string
        }>,
      ) => unknown
    }

    expect(
      service.transactionSummaries([
        { year: '2026', month: '2026-12', income: '12000', expense: '2000' },
        { year: '2026', month: '2026-11', income: '0', expense: '3500' },
        { year: '2025', month: '2025-01', income: '800', expense: '0' },
      ]),
    ).toEqual([
      {
        year: '2026',
        income: '12000',
        expense: '5500',
        balance: '6500',
        months: [
          {
            month: '2026-12',
            income: '12000',
            expense: '2000',
            balance: '10000',
          },
          {
            month: '2026-11',
            income: '0',
            expense: '3500',
            balance: '-3500',
          },
        ],
      },
      {
        year: '2025',
        income: '800',
        expense: '0',
        balance: '800',
        months: [
          {
            month: '2025-01',
            income: '800',
            expense: '0',
            balance: '800',
          },
        ],
      },
    ])
  })

  it('无匹配流水时返回空汇总', () => {
    const service = createService() as unknown as {
      transactionSummaries: (rows: never[]) => unknown
    }

    expect(service.transactionSummaries([])).toEqual([])
  })
})

describe('LedgerService 分类设置', () => {
  function setup() {
    const categories = {
      create: jest.fn((value: Record<string, unknown>) => value),
      save: jest.fn((value: Record<string, unknown>) => Promise.resolve(value)),
      findOneBy: jest.fn(),
      existsBy: jest.fn(),
      findBy: jest.fn(),
      softRemove: jest.fn().mockResolvedValue(undefined),
      update: jest.fn().mockResolvedValue(undefined),
    }
    const icons = {
      existsBy: jest.fn().mockResolvedValue(true),
      find: jest.fn().mockResolvedValue([]),
    }
    const transactions = { exists: jest.fn() }
    const manager = {
      getRepository: (entity: unknown) =>
        entity === Category ? categories : transactions,
    }
    const dataSource = {
      transaction: (work: (value: typeof manager) => unknown) => work(manager),
    }
    const service = new LedgerService(
      dataSource as never,
      categories as never,
      {} as never,
      icons as never,
      transactions as never,
      createIconServiceMock(),
    )
    return { service, categories, icons, transactions }
  }

  it('创建分类时持久化备注并清理空白', async () => {
    const { service, categories } = setup()
    await service.createCategory(14, {
      categoryType: 1,
      name: '  早餐  ',
      remark: '  工作日  ',
      iconId: '1',
    })

    expect(categories.create).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 14,
        name: '早餐',
        remark: '工作日',
        iconId: '1',
      }),
    )
  })

  it('拒绝把含子分类的一级分类改成子分类', async () => {
    const { service, categories } = setup()
    categories.findOneBy
      .mockResolvedValueOnce({
        id: '10',
        userId: 14,
        categoryType: 1,
        parentId: null,
      })
      .mockResolvedValueOnce({
        id: '20',
        userId: 14,
        categoryType: 1,
        parentId: null,
        isEnabled: true,
      })
    categories.existsBy.mockResolvedValue(true)

    await expect(
      service.updateCategory(14, '10', { parentId: '20' }),
    ).rejects.toThrow('包含子分类的一级分类不能设为子分类')
  })

  it('允许叶子支出分类变更到同类型一级分类并更新备注', async () => {
    const { service, categories } = setup()
    const category = {
      id: '10',
      userId: 14,
      categoryType: 1,
      parentId: null,
      remark: null,
    }
    categories.findOneBy.mockResolvedValueOnce(category).mockResolvedValueOnce({
      id: '20',
      userId: 14,
      categoryType: 1,
      parentId: null,
      isEnabled: true,
    })
    categories.existsBy.mockResolvedValue(false)

    await service.updateCategory(14, '10', {
      parentId: '20',
      remark: '  通勤  ',
    })

    expect(categories.save).toHaveBeenCalledWith(
      expect.objectContaining({ parentId: '20', remark: '通勤' }),
    )
  })

  it('拒绝跨层级排序', async () => {
    const { service, categories } = setup()
    categories.findBy.mockResolvedValue([
      { id: '1', categoryType: 1, parentId: null },
      { id: '2', categoryType: 1, parentId: '1' },
    ])

    await expect(
      service.orderCategories(14, {
        items: [
          { id: '1', sortOrder: 0 },
          { id: '2', sortOrder: 1 },
        ],
      }),
    ).rejects.toBeInstanceOf(BadRequestException)
  })

  it('保存同级分类排序', async () => {
    const { service, categories } = setup()
    categories.findBy.mockResolvedValue([
      { id: '1', categoryType: 1, parentId: null, sortOrder: 9 },
      { id: '2', categoryType: 1, parentId: null, sortOrder: 8 },
    ])

    await service.orderCategories(14, {
      items: [
        { id: '1', sortOrder: 0 },
        { id: '2', sortOrder: 1 },
      ],
    })

    expect(categories.save).toHaveBeenCalledWith([
      expect.objectContaining({ id: '1', sortOrder: 0 }),
      expect.objectContaining({ id: '2', sortOrder: 1 }),
    ])
  })

  it('未使用的自定义叶子分类执行软删除', async () => {
    const { service, categories, transactions } = setup()
    const category = { id: '1', userId: 14, isSystemDefault: false }
    categories.findOneBy.mockResolvedValue(category)
    transactions.exists.mockResolvedValue(false)
    categories.existsBy.mockResolvedValue(false)

    await expect(service.deleteCategory(14, '1')).resolves.toEqual({
      action: 'deleted',
    })
    expect(categories.softRemove).toHaveBeenCalledWith(category)
  })

  it('含子分类的分类执行停用并级联停用子分类', async () => {
    const { service, categories, transactions } = setup()
    const category = {
      id: '1',
      userId: 14,
      isSystemDefault: false,
      isEnabled: true,
    }
    categories.findOneBy.mockResolvedValue(category)
    transactions.exists.mockResolvedValue(false)
    categories.existsBy.mockResolvedValue(true)

    await expect(service.deleteCategory(14, '1')).resolves.toEqual({
      action: 'disabled',
    })
    expect(categories.save).toHaveBeenCalledWith(
      expect.objectContaining({ isEnabled: false }),
    )
    expect(categories.update).toHaveBeenCalledWith(
      { parentId: '1', userId: 14, ledgerId: '1' },
      { isEnabled: false },
    )
  })

  it('图标查询保留分组字段', async () => {
    const { service, icons } = setup()
    icons.find.mockResolvedValue([
      { id: '7', iconKey: 'food', groupKey: 'food', isEnabled: true },
    ])

    await expect(service.listIcons()).resolves.toEqual([
      expect.objectContaining({ id: '7', groupKey: 'food' }),
    ])
  })
})

describe('LedgerService 账户分类', () => {
  function setupAccounts() {
    const accounts = {
      create: jest.fn((value: Record<string, unknown>) => ({
        ...value,
        id: '1',
        createdAt: new Date('2026-09-20T00:00:00.000Z'),
        updatedAt: new Date('2026-09-20T00:00:00.000Z'),
      })),
      save: jest.fn((value: Record<string, unknown>) => Promise.resolve(value)),
    }
    const service = new LedgerService(
      {} as never,
      {} as never,
      accounts as never,
      {} as never,
      {} as never,
      createIconServiceMock(),
    )
    return { service, accounts }
  }

  it.each([
    [AccountType.CASH, undefined, undefined, '100'],
    [AccountType.CREDIT, AccountSubType.CREDIT_CARD, undefined, '-100'],
    [AccountType.DEBIT, AccountSubType.PASSBOOK, undefined, '100'],
    [AccountType.VIRTUAL, AccountSubType.ONLINE_PAYMENT, undefined, '100'],
    [AccountType.OTHER, undefined, AccountNature.LIABILITY, '-100'],
  ])(
    '创建合法账户类型 %s',
    async (accountType, accountSubType, accountNature, initialBalance) => {
      const { service, accounts } = setupAccounts()
      await service.createAccount(14, {
        name: '测试账户',
        accountType,
        accountSubType,
        accountNature,
        currency: 'CNY',
        initialBalance,
      })

      expect(accounts.create).toHaveBeenCalledWith(
        expect.objectContaining({
          accountType,
          accountSubType: accountSubType ?? null,
          initialBalance,
          currentBalance: initialBalance,
        }),
      )
    },
  )

  it('返回账户类型和图标选项', async () => {
    const { service } = setupAccounts()
    const options = await service.accountOptions()

    expect(options.accountTypes.length).toBeGreaterThan(0)
    expect(options.accountIcons).toEqual(
      expect.arrayContaining([
        expect.objectContaining({ key: 'cash', label: '现金' }),
        expect.objectContaining({ key: 'bank-card', label: '银行卡' }),
      ]),
    )
  })

  it('创建账户时保存已选图标', async () => {
    const { service, accounts } = setupAccounts()
    await service.createAccount(14, {
      name: '工资卡',
      accountType: AccountType.DEBIT,
      accountSubType: AccountSubType.DEBIT_CARD,
      iconKey: 'bank-card',
      currency: 'CNY',
      initialBalance: '0',
    })

    expect(accounts.create).toHaveBeenCalledWith(
      expect.objectContaining({ iconKey: 'bank-card' }),
    )
  })

  it('未选择图标时使用账户类型默认图标', async () => {
    const { service, accounts } = setupAccounts()
    await service.createAccount(14, {
      name: '现金',
      accountType: AccountType.CASH,
      currency: 'CNY',
      initialBalance: '0',
    })

    expect(accounts.create).toHaveBeenCalledWith(
      expect.objectContaining({ iconKey: 'cash' }),
    )
  })

  function setupAccountUpdate(entityOverrides: Record<string, unknown> = {}) {
    const entity = {
      id: '1',
      userId: 14,
      name: '储蓄卡',
      accountType: AccountType.DEBIT,
      accountSubType: AccountSubType.DEBIT_CARD,
      accountNature: AccountNature.ASSET,
      institutionName: null,
      accountNumberLast4: '1234',
      creditLimit: null,
      initialBalance: '0',
      currentBalance: '0',
      includeInNetWorth: true,
      createdAt: new Date('2026-09-20T00:00:00.000Z'),
      updatedAt: new Date('2026-09-20T00:00:00.000Z'),
      ...entityOverrides,
    }
    const accountRepository = {
      findOne: jest.fn().mockResolvedValue(entity),
      save: jest.fn((value) => Promise.resolve(value)),
    }
    const transactionRepository = { exists: jest.fn().mockResolvedValue(true) }
    const manager = {
      getRepository: jest.fn((target: unknown) =>
        target === Account ? accountRepository : transactionRepository,
      ),
    }
    const dataSource = {
      transaction: jest.fn((work: (value: typeof manager) => unknown) =>
        work(manager),
      ),
    }
    const service = new LedgerService(
      dataSource as never,
      {} as never,
      {} as never,
      {} as never,
      {} as never,
      createIconServiceMock(),
    )
    return { service, entity, accountRepository, transactionRepository }
  }

  it.each([
    {
      label: '一级类型',
      dto: {
        accountType: AccountType.CREDIT,
        accountSubType: AccountSubType.CREDIT_CARD,
      },
    },
    { label: '初始余额', dto: { initialBalance: '100' } },
  ])('已有流水时禁止修改$label', async ({ dto }) => {
    const { service, transactionRepository } = setupAccountUpdate()
    await expect(service.updateAccount(14, '1', dto)).rejects.toBeInstanceOf(
      ConflictException,
    )
    expect(transactionRepository.exists).toHaveBeenCalledWith({
      where: [{ accountId: '1' }, { targetAccountId: '1' }],
      withDeleted: true,
    })
  })

  it('已有流水时允许修改同一一级类型下的子类型并清理后四位', async () => {
    const { service, entity, accountRepository, transactionRepository } =
      setupAccountUpdate({
        accountType: AccountType.CREDIT,
        accountSubType: AccountSubType.CREDIT_CARD,
        accountNature: AccountNature.LIABILITY,
        currentBalance: '-100',
      })
    await service.updateAccount(14, '1', {
      accountSubType: AccountSubType.CONSUMER_CREDIT,
    })

    expect(transactionRepository.exists).toHaveBeenCalledWith({
      where: [{ accountId: '1' }, { targetAccountId: '1' }],
      withDeleted: true,
    })
    expect(entity.accountSubType).toBe(AccountSubType.CONSUMER_CREDIT)
    expect(entity.accountNumberLast4).toBeNull()
    expect(accountRepository.save).toHaveBeenCalledWith(entity)
  })

  it.each([
    {
      label: '子类型不匹配',
      accountType: AccountType.CASH,
      accountSubType: AccountSubType.CREDIT_CARD,
      initialBalance: '0',
    },
    {
      label: '资产使用负余额',
      accountType: AccountType.DEBIT,
      accountSubType: AccountSubType.DEBIT_CARD,
      initialBalance: '-1',
    },
    {
      label: '负债使用正余额',
      accountType: AccountType.CREDIT,
      accountSubType: AccountSubType.CREDIT_CARD,
      initialBalance: '1',
    },
    {
      label: '非信用账户填写额度',
      accountType: AccountType.DEBIT,
      accountSubType: AccountSubType.DEBIT_CARD,
      creditLimit: '10000',
      initialBalance: '0',
    },
    {
      label: '消费信贷填写后四位',
      accountType: AccountType.CREDIT,
      accountSubType: AccountSubType.CONSUMER_CREDIT,
      accountNumberLast4: '1234',
      initialBalance: '0',
    },
    {
      label: '图标与账户类型不匹配',
      accountType: AccountType.CASH,
      iconKey: 'credit-card',
      initialBalance: '0',
    },
  ])('拒绝$label', async (input) => {
    const { service } = setupAccounts()
    await expect(
      service.createAccount(14, {
        name: '测试账户',
        currency: 'CNY',
        ...input,
      }),
    ).rejects.toBeInstanceOf(BadRequestException)
  })

  it('现金券默认不计入净资产', async () => {
    const { service, accounts } = setupAccounts()
    await service.createAccount(14, {
      name: '现金券',
      accountType: AccountType.VIRTUAL,
      accountSubType: AccountSubType.CASH_VOUCHER,
      currency: 'CNY',
      initialBalance: '100',
    })
    expect(accounts.create).toHaveBeenCalledWith(
      expect.objectContaining({ includeInNetWorth: false }),
    )
  })

  it.each([
    [AccountNature.LIABILITY, '-2300', '2300'],
    [AccountNature.LIABILITY, '100', '0'],
    [AccountNature.ASSET, '-2300', '0'],
  ])(
    '按账户性质和余额计算欠款',
    (accountNature, currentBalance, outstandingDebt) => {
      const { service } = setupAccounts()
      const view = (
        service as unknown as {
          accountView: (
            account: Record<string, unknown>,
          ) => Record<string, unknown>
        }
      ).accountView({
        id: '1',
        accountNature,
        initialBalance: '0',
        currentBalance,
        creditLimit: null,
        createdAt: new Date('2026-09-20T00:00:00.000Z'),
        updatedAt: new Date('2026-09-20T00:00:00.000Z'),
      })
      expect(view.outstandingDebt).toBe(outstandingDebt)
    },
  )

  it('列表批量返回账户流水引用标记并包含软删除流水', async () => {
    const account = {
      id: '1',
      userId: 14,
      accountNature: AccountNature.ASSET,
      initialBalance: '0',
      currentBalance: '100',
      creditLimit: null,
      createdAt: new Date('2026-09-20T00:00:00.000Z'),
      updatedAt: new Date('2026-09-20T00:00:00.000Z'),
    }
    const accounts = { find: jest.fn().mockResolvedValue([account]) }
    const transactions = {
      find: jest
        .fn()
        .mockResolvedValue([{ accountId: '1', targetAccountId: null }]),
    }
    const service = new LedgerService(
      {} as never,
      {} as never,
      accounts as never,
      {} as never,
      transactions as never,
      createIconServiceMock(),
    )

    await expect(service.listAccounts(14)).resolves.toEqual([
      expect.objectContaining({ id: '1', hasTransactions: true }),
    ])
    expect(transactions.find).toHaveBeenCalledWith(
      expect.objectContaining({ withDeleted: true }),
    )
  })

  it('详情为无流水账户返回 false', async () => {
    const account = {
      id: '1',
      userId: 14,
      accountNature: AccountNature.ASSET,
      initialBalance: '0',
      currentBalance: '0',
      creditLimit: null,
      createdAt: new Date('2026-09-20T00:00:00.000Z'),
      updatedAt: new Date('2026-09-20T00:00:00.000Z'),
    }
    const accounts = { findOneBy: jest.fn().mockResolvedValue(account) }
    const transactions = { exists: jest.fn().mockResolvedValue(false) }
    const service = new LedgerService(
      {} as never,
      {} as never,
      accounts as never,
      {} as never,
      transactions as never,
      createIconServiceMock(),
    )

    await expect(service.getAccount(14, '1')).resolves.toEqual(
      expect.objectContaining({ hasTransactions: false }),
    )
    expect(transactions.exists).toHaveBeenCalledWith(
      expect.objectContaining({ withDeleted: true }),
    )
  })

  it('普通无流水账户可软删除', async () => {
    const account = { id: '1', userId: 14, isSystemDefault: false }
    const accounts = {
      findOneBy: jest.fn().mockResolvedValue(account),
      softRemove: jest.fn().mockResolvedValue(account),
    }
    const transactions = { exists: jest.fn().mockResolvedValue(false) }
    const service = new LedgerService(
      {} as never,
      {} as never,
      accounts as never,
      {} as never,
      transactions as never,
      createIconServiceMock(),
    )

    await expect(service.deleteAccount(14, '1')).resolves.toBeNull()
    expect(accounts.softRemove).toHaveBeenCalledWith(account)
  })

  it.each([
    ['系统账户', true, false],
    ['已有流水账户', false, true],
  ])('%s只能停用', async (_label, isSystemDefault, referenced) => {
    const accounts = {
      findOneBy: jest
        .fn()
        .mockResolvedValue({ id: '1', userId: 14, isSystemDefault }),
      softRemove: jest.fn(),
    }
    const transactions = { exists: jest.fn().mockResolvedValue(referenced) }
    const service = new LedgerService(
      {} as never,
      {} as never,
      accounts as never,
      {} as never,
      transactions as never,
      createIconServiceMock(),
    )

    await expect(service.deleteAccount(14, '1')).rejects.toBeInstanceOf(
      ConflictException,
    )
    expect(accounts.softRemove).not.toHaveBeenCalled()
  })
})

describe('LedgerService 删除流水', () => {
  function setupDelete(transaction: Partial<Transaction> | null) {
    const transactionRepository = {
      findOne: jest.fn().mockResolvedValue(transaction),
      softRemove: jest.fn().mockResolvedValue(transaction),
    }
    const accountIds = transaction
      ? [transaction.accountId, transaction.targetAccountId].filter(
          (id): id is string => !!id,
        )
      : []
    const accountRepository = {
      find: jest.fn().mockImplementation(() =>
        Promise.resolve(
          accountIds.map((id) => ({
            id,
            userId: 14,
            currentBalance: id === '2' ? '5000' : '10000',
          })),
        ),
      ),
      save: jest
        .fn()
        .mockImplementation((accounts) => Promise.resolve(accounts)),
    }
    const manager = {
      getRepository: jest.fn((entity) =>
        entity === Transaction ? transactionRepository : accountRepository,
      ),
    }
    const dataSource = {
      transaction: jest.fn((work: (value: typeof manager) => unknown) =>
        work(manager),
      ),
    }
    const service = new LedgerService(
      dataSource as never,
      {} as never,
      {} as never,
      {} as never,
      {} as never,
      createIconServiceMock(),
    )
    return { service, transactionRepository, accountRepository, manager }
  }

  it.each([
    {
      label: '支出',
      transactionType: TransactionType.EXPENSE,
      targetAccountId: null,
      expectedBalances: ['11000'],
    },
    {
      label: '收入',
      transactionType: TransactionType.INCOME,
      targetAccountId: null,
      expectedBalances: ['9000'],
    },
    {
      label: '转账',
      transactionType: TransactionType.TRANSFER,
      targetAccountId: '2',
      expectedBalances: ['11000', '4000'],
    },
  ])(
    '删除$label流水时回滚账户余额并软删除',
    async ({ transactionType, targetAccountId, expectedBalances }) => {
      const transaction = {
        id: '9',
        userId: 14,
        transactionType,
        amount: '1000',
        accountId: '1',
        targetAccountId,
      }
      const { service, transactionRepository, accountRepository } =
        setupDelete(transaction)

      await expect(service.deleteTransaction(14, '9')).resolves.toBeNull()

      expect(transactionRepository.findOne).toHaveBeenCalledWith({
        where: { id: '9', userId: 14, ledgerId: '1' },
        lock: { mode: 'pessimistic_write' },
      })
      expect(accountRepository.find).toHaveBeenCalledWith(
        expect.objectContaining({
          // eslint-disable-next-line @typescript-eslint/no-unsafe-assignment
          where: expect.objectContaining({ userId: 14 }),
          lock: { mode: 'pessimistic_write' },
        }),
      )
      expect(accountRepository.save).toHaveBeenCalledWith(
        expect.arrayContaining(
          expectedBalances.map((currentBalance) =>
            // eslint-disable-next-line @typescript-eslint/no-unsafe-return
            expect.objectContaining({ currentBalance }),
          ),
        ),
      )
      expect(transactionRepository.softRemove).toHaveBeenCalledWith(transaction)
    },
  )

  it('不存在或不属于当前用户的流水不会调整账户', async () => {
    const { service, transactionRepository, accountRepository } =
      setupDelete(null)

    await expect(service.deleteTransaction(14, '9')).rejects.toBeInstanceOf(
      NotFoundException,
    )

    expect(transactionRepository.findOne).toHaveBeenCalledWith({
      where: { id: '9', userId: 14, ledgerId: '1' },
      lock: { mode: 'pessimistic_write' },
    })
    expect(accountRepository.find).not.toHaveBeenCalled()
    expect(transactionRepository.softRemove).not.toHaveBeenCalled()
  })
})
