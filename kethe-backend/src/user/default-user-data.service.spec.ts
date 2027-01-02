import { PersonalLedger } from '../ledger/entities/personal-ledger.entity'
import type { IconService } from '../icons/icon.service'
import { createIconServiceMock } from '../icons/testing/icon-service.mock'
import { Merchant } from '../ledger/entities/merchant.entity'
import type { EntityManager, Repository } from 'typeorm'
import {
  DEFAULT_MERCHANTS,
  DEFAULT_ACCOUNTS,
  DEFAULT_EXPENSE_CATEGORIES,
  DEFAULT_INCOME_CATEGORIES,
} from './default-user-data.constants'
import { DefaultUserDataService } from './default-user-data.service'
import { Member } from './entities/member.entity'
import { Account } from './entities/account.entity'
import { Category } from './entities/category.entity'
import {
  AccountNature,
  AccountSubType,
  AccountType,
} from './enums/account-type.enum'

describe('DefaultUserDataService', () => {
  let icons: IconService
  let service: DefaultUserDataService
  let categoryRecords: Category[]
  let accountRecords: Account[]
  let merchantRecords: Merchant[]
  let memberRecords: Member[]
  let ledger: PersonalLedger | null
  let manager: EntityManager
  let iconIdByKey: Map<string, string>

  beforeEach(() => {
    icons = createIconServiceMock()
    service = new DefaultUserDataService(icons)
    ledger = null
    categoryRecords = []
    accountRecords = []
    memberRecords = []
    merchantRecords = []
    let nextCategoryId = 1
    iconIdByKey = new Map<string, string>()
    const resolveIconId = (iconKey: string) => {
      let id = iconIdByKey.get(iconKey)
      if (!id) {
        id = String(iconIdByKey.size + 1)
        iconIdByKey.set(iconKey, id)
      }
      return id
    }

    const categoryRepository = {
      create: jest.fn((data: Partial<Category>) => data as Category),
      save: jest.fn((data: Category | Category[]) => {
        const records = Array.isArray(data) ? data : [data]
        for (const record of records) {
          if (!record.id) record.id = String(nextCategoryId++)
          categoryRecords.push(record)
        }
        return Promise.resolve(data)
      }),
      findOne: jest.fn().mockResolvedValue(null),
      find: jest.fn().mockResolvedValue([]),
      manager: {
        query: jest.fn((_sql: string, parameters: [string]) =>
          Promise.resolve([{ id: resolveIconId(parameters[0]) }]),
        ),
      },
    } as unknown as Repository<Category>
    const accountRepository = {
      create: jest.fn((data: Partial<Account>) => data as Account),
      save: jest.fn((data: Account | Account[]) => {
        accountRecords.push(...(Array.isArray(data) ? data : [data]))
        return Promise.resolve(data)
      }),
      find: jest.fn().mockResolvedValue([]),
    } as unknown as Repository<Account>

    const memberRepository = {
      find: jest.fn(() => Promise.resolve([...memberRecords])),
      create: jest.fn((data: Partial<Member>) => data as Member),
      save: jest.fn((data: Member[]) => {
        memberRecords.push(...data)
        return Promise.resolve(data)
      }),
    }
    const merchantRepository = {
      find: jest.fn(() => Promise.resolve([...merchantRecords])),
      create: jest.fn((data: Partial<Merchant>) => data as Merchant),
      save: jest.fn((data: Merchant[]) => {
        merchantRecords.push(...data)
        return Promise.resolve(data)
      }),
    }
    const ledgers = {
      findOneBy: jest.fn(() => Promise.resolve(ledger)),
      create: jest.fn((value: PersonalLedger) => value),
      save: jest.fn((value: PersonalLedger) => {
        ledger = { ...value, id: '1' }
        return Promise.resolve(ledger)
      }),
    }
    manager = {
      getRepository: jest.fn(
        (
          entity:
            | typeof Category
            | typeof Account
            | typeof Member
            | typeof Merchant
            | typeof PersonalLedger,
        ) =>
          entity === PersonalLedger
            ? ledgers
            : entity === Merchant
              ? merchantRepository
              : entity === Member
                ? memberRepository
                : entity === Category
                  ? categoryRepository
                  : accountRepository,
      ),
    } as unknown as EntityManager
  })

  it('初始化默认账本并保留已修改名称', async () => {
    await service.initialize(42, manager)
    expect(ledger).toMatchObject({
      id: '1',
      userId: 42,
      name: '默认账本',
      systemKey: 'default',
      templateId: 'standard',
      isArchived: false,
    })
    ledger!.name = '日常'
    await service.initialize(42, manager)
    expect(ledger!.name).toBe('日常')
  })

  it.each([
    ['simple', '餐饮', 5, 0, 2],
    ['renovation', '设计', 10, 45, 3],
    ['car', '购车', 8, 30, 5],
    ['education', '餐饮', 18, 100, 10],
    ['business', '进货采购', 10, 38, 5],
    ['pet', '主粮零食', 7, 27, 3],
  ] as const)(
    '按 %s 模板初始化独立账本分类',
    async (id, first, expenses, children, incomes) => {
      await service.initializeLedger(42, '12', manager, id)
      const parents = categoryRecords.filter(
        (item) => item.categoryType === 1 && item.parentId === null,
      )
      expect(parents).toHaveLength(expenses)
      expect(parents[0]).toMatchObject({ name: first, sortOrder: 1 })
      expect(
        categoryRecords.filter(
          (item) => item.categoryType === 2 && item.parentId === null,
        ),
      ).toHaveLength(incomes)
      expect(
        categoryRecords.filter((item) => item.parentId !== null),
      ).toHaveLength(children)
      expect(new Set(categoryRecords.map((item) => item.systemKey)).size).toBe(
        expenses + children + incomes,
      )
      expect(
        categoryRecords.every((item) => item.ledgerId === '12' && item.iconId),
      ).toBe(true)
      for (const parent of parents) {
        const items = categoryRecords.filter(
          (item) => item.parentId === parent.id,
        )
        if (id === 'simple' || parent.name === '其他支出')
          expect(items).toHaveLength(0)
        else expect(items.length).toBeGreaterThan(0)
        items.forEach((item, index) => {
          expect(item.categoryType).toBe(1)
          expect(item.systemKey?.startsWith(parent.systemKey + '_')).toBe(true)
          expect(item.sortOrder).toBe(index + 1)
        })
      }
      expect(categoryRecords.map(({ name }) => name)).toEqual(
        expect.arrayContaining(['其他支出', '其他收入']),
      )
    },
  )

  it('子女账本将日常消费独立统计，并将学费和考试归入教育', async () => {
    await service.initializeLedger(42, '12', manager, 'education')
    const parents = categoryRecords.filter(
      (item) => item.categoryType === 1 && item.parentId === null,
    )
    expect(parents.map((item) => item.name)).toEqual(
      expect.arrayContaining([
        '玩具',
        '游戏',
        '亲子',
        '购物',
        '服饰',
        '运动',
        '社交',
      ]),
    )
    const education = parents.find((item) => item.name === '教育')
    expect(
      categoryRecords
        .filter((item) => item.parentId === education?.id)
        .map((item) => item.name),
    ).toEqual(['学费', '教材', '课外书', '文具', '学习设备', '考试竞赛'])
  })

  it('初始图标停用时使用数据库配置的默认项', async () => {
    jest.spyOn(icons, 'list').mockResolvedValue([])
    jest.spyOn(icons, 'defaultKey').mockResolvedValue('database-default')
    jest
      .spyOn(icons, 'defaultAccountKey')
      .mockResolvedValue('database-account-default')
    await service.initialize(42, manager)
    expect(
      memberRecords.every((item) => item.iconKey === 'database-default'),
    ).toBe(true)
    expect(
      merchantRecords.every((item) => item.iconKey === 'database-default'),
    ).toBe(true)
    expect(
      accountRecords.every(
        (item) => item.iconKey === 'database-account-default',
      ),
    ).toBe(true)
  })

  it('应该按定义顺序创建 86 条默认分类并建立父子关系', async () => {
    await service.initialize(42, manager)

    expect(DEFAULT_EXPENSE_CATEGORIES).toHaveLength(13)
    expect(
      DEFAULT_EXPENSE_CATEGORIES.reduce(
        (total, category) => total + category.children.length,
        0,
      ),
    ).toBe(67)
    expect(DEFAULT_INCOME_CATEGORIES).toHaveLength(6)
    expect(categoryRecords).toHaveLength(86)

    const expenseParents = categoryRecords.filter(
      (category) => category.categoryType === 1 && category.parentId === null,
    )
    const expenseChildren = categoryRecords.filter(
      (category) => category.categoryType === 1 && category.parentId !== null,
    )
    const incomeCategories = categoryRecords.filter(
      (category) => category.categoryType === 2,
    )

    expect(expenseParents.map(({ name }) => name)).toEqual(
      DEFAULT_EXPENSE_CATEGORIES.map(({ name }) => name),
    )
    expect(expenseParents.map(({ sortOrder }) => sortOrder)).toEqual(
      Array.from({ length: 13 }, (_, index) => index + 1),
    )
    expect(expenseChildren).toHaveLength(67)
    const transport = expenseParents.find(
      ({ systemKey }) => systemKey === 'expense_transport',
    )
    expect(
      expenseChildren
        .filter(({ parentId }) => parentId === transport?.id)
        .map(({ name }) => name),
    ).toEqual([
      '公交',
      '地铁',
      '打车',
      '火车',
      '飞机',
      '私家车',
      '加油',
      '充电',
      '停车',
      '过路费',
      '租车',
      '游轮',
    ])
    expect(incomeCategories.map(({ name }) => name)).toEqual(
      DEFAULT_INCOME_CATEGORIES.map(({ name }) => name),
    )
    expect(incomeCategories.every(({ parentId }) => parentId === null)).toBe(
      true,
    )
    expect(incomeCategories.map(({ iconId }) => iconId)).toEqual(
      DEFAULT_INCOME_CATEGORIES.map(({ iconKey }) => iconIdByKey.get(iconKey)),
    )

    for (const [index, definition] of DEFAULT_EXPENSE_CATEGORIES.entries()) {
      const parent = expenseParents[index]
      const children = expenseChildren.filter(
        (category) => category.parentId === parent.id,
      )
      expect(children.map(({ name }) => name)).toEqual(
        definition.children.map(({ name }) => name),
      )
      expect(children.map(({ sortOrder }) => sortOrder)).toEqual(
        definition.children.map((_, childIndex) => childIndex + 1),
      )
    }

    expect(
      categoryRecords.every(
        (category) =>
          category.userId === 42 &&
          category.isSystemDefault &&
          category.isEnabled,
      ),
    ).toBe(true)
    expect(expenseParents.every(({ iconId }) => iconId !== null)).toBe(true)
    for (const definition of DEFAULT_EXPENSE_CATEGORIES) {
      for (const child of definition.children) {
        expect(
          expenseChildren.find(({ systemKey }) => systemKey === child.systemKey)
            ?.iconId,
        ).toBe(iconIdByKey.get(child.iconKey))
        expect(child.iconKey).not.toBe(
          definition.systemKey.replace('expense_', ''),
        )
      }
    }
    expect(
      new Set(categoryRecords.map(({ systemKey }) => systemKey)).size,
    ).toBe(86)
  })

  it('创建景点门票、纪念品和住宿分类并使用专属图标', async () => {
    await service.initialize(42, manager)

    const accommodation = categoryRecords.find(
      ({ systemKey }) => systemKey === 'expense_accommodation',
    )!
    expect(accommodation).toMatchObject({
      name: '住宿',
      parentId: null,
      categoryType: 1,
      iconId: iconIdByKey.get('accommodation'),
    })
    expect(
      categoryRecords
        .filter(({ parentId }) => parentId === accommodation.id)
        .map(({ name }) => name),
    ).toEqual(['酒店', '民宿', '其它住宿'])

    for (const [systemKey, name, parentKey, iconKey] of [
      [
        'expense_entertainment_attraction_tickets',
        '景点门票',
        'expense_entertainment',
        'attraction-ticket',
      ],
      ['expense_shopping_souvenir', '纪念品', 'expense_shopping', 'souvenir'],
      ['expense_accommodation_hotel', '酒店', 'expense_accommodation', 'hotel'],
      [
        'expense_accommodation_homestay',
        '民宿',
        'expense_accommodation',
        'homestay',
      ],
      [
        'expense_accommodation_other',
        '其它住宿',
        'expense_accommodation',
        'accommodation-other',
      ],
    ]) {
      const parent = categoryRecords.find(
        (item) => item.systemKey === parentKey,
      )!
      expect(
        categoryRecords.find((item) => item.systemKey === systemKey),
      ).toMatchObject({
        name,
        categoryType: 1,
        parentId: parent.id,
        iconId: iconIdByKey.get(iconKey),
      })
    }
  })

  it('为旧用户补齐新增分类，重复初始化保留修改及软删除状态', async () => {
    await service.initialize(42, manager)
    categoryRecords = categoryRecords.filter(
      ({ systemKey }) =>
        !systemKey?.startsWith('expense_accommodation') &&
        systemKey !== 'expense_entertainment_attraction_tickets',
    )
    const souvenir = categoryRecords.find(
      ({ systemKey }) => systemKey === 'expense_shopping_souvenir',
    )!
    const deletedAt = new Date()
    Object.assign(souvenir, {
      name: '旅行纪念',
      iconId: 'custom-icon',
      isEnabled: false,
      deletedAt,
      sortOrder: 99,
    })

    const repository = manager.getRepository(Category)
    jest.spyOn(repository, 'findOne').mockImplementation((options) => {
      const where = options.where as Partial<Category>
      return Promise.resolve(
        categoryRecords.find(
          (item) =>
            item.userId === where.userId && item.systemKey === where.systemKey,
        ) ?? null,
      )
    })
    jest.spyOn(repository, 'find').mockImplementation((options) => {
      const where = options?.where as Partial<Category>
      return Promise.resolve(
        categoryRecords.filter((item) =>
          Object.entries(where).every(
            ([key, value]) => item[key as keyof Category] === value,
          ),
        ),
      )
    })

    await service.initialize(42, manager)
    await service.initialize(42, manager)

    expect(categoryRecords).toHaveLength(86)
    expect(
      new Set(categoryRecords.map(({ systemKey }) => systemKey)).size,
    ).toBe(86)
    expect(souvenir).toMatchObject({
      name: '旅行纪念',
      iconId: 'custom-icon',
      isEnabled: false,
      deletedAt,
      sortOrder: 99,
    })
    const accommodation = categoryRecords.find(
      ({ systemKey }) => systemKey === 'expense_accommodation',
    )!
    expect(
      categoryRecords.filter(({ parentId }) => parentId === accommodation.id),
    ).toHaveLength(3)
  })

  it('创建六个默认成员，重复初始化保留名称修改和软删除状态', async () => {
    await service.initialize(42, manager)
    expect(memberRecords.map((item) => item.name)).toEqual([
      '本人',
      '老婆',
      '老公',
      '子女',
      '父母',
      '家庭共用',
    ])
    expect(memberRecords.map((item) => item.sortOrder)).toEqual([
      1, 2, 3, 4, 5, 6,
    ])
    memberRecords[0].name = '自己'
    memberRecords[1].deletedAt = new Date()
    await service.initialize(42, manager)
    expect(memberRecords).toHaveLength(6)
    expect(memberRecords[0].name).toBe('自己')
    expect(memberRecords[1].deletedAt).toBeInstanceOf(Date)
  })

  it('默认商家按顺序创建，重复初始化不重复，缺项补齐且保留修改', async () => {
    await service.initialize(42, manager)
    expect(merchantRecords.map((item) => item.name)).toEqual([
      '超市',
      '商场',
      '亚马逊',
      '淘宝',
      '京东',
      '拼多多',
      '其他',
    ])
    expect(merchantRecords.map((item) => item.sortOrder)).toEqual([
      1, 2, 3, 4, 5, 6, 7,
    ])
    expect(merchantRecords.map((item) => item.systemKey)).toEqual(
      DEFAULT_MERCHANTS.map((item) => item.systemKey),
    )
    expect(
      merchantRecords.every(
        (item) => item.userId === 42 && item.isSystemDefault,
      ),
    ).toBe(true)
    merchantRecords[0].name = '自定义超市'
    merchantRecords[0].iconKey = 'gift'
    await service.initialize(42, manager)
    expect(merchantRecords).toHaveLength(7)
    merchantRecords = merchantRecords.filter(
      (item) => item.systemKey !== 'merchant_jd',
    )
    await service.initialize(42, manager)
    expect(merchantRecords).toHaveLength(7)
    expect(merchantRecords[0]).toMatchObject({
      name: '自定义超市',
      iconKey: 'gift',
    })
    expect(
      merchantRecords.find((item) => item.systemKey === 'merchant_jd'),
    ).toMatchObject({ name: '京东', sortOrder: 5 })
  })

  it('应该按顺序创建五个零余额人民币默认账户', async () => {
    await service.initialize(42, manager)

    expect(accountRecords).toHaveLength(5)
    expect(accountRecords.map(({ name }) => name)).toEqual([
      '现金',
      '储蓄卡',
      'PayPal',
      '微信',
      '支付宝',
    ])
    expect(accountRecords.map(({ accountType }) => accountType)).toEqual([
      AccountType.CASH,
      AccountType.DEBIT,
      AccountType.VIRTUAL,
      AccountType.VIRTUAL,
      AccountType.VIRTUAL,
    ])
    expect(accountRecords.map(({ systemKey }) => systemKey)).toEqual(
      DEFAULT_ACCOUNTS.map(({ systemKey }) => systemKey),
    )
    expect(accountRecords.map(({ sortOrder }) => sortOrder)).toEqual([
      1, 2, 3, 4, 5,
    ])
    expect(
      accountRecords.every(
        (account) =>
          account.userId === 42 &&
          typeof account.iconKey === 'string' &&
          account.currency === 'CNY' &&
          account.initialBalance === '0' &&
          account.currentBalance === '0' &&
          account.includeInNetWorth &&
          account.isSystemDefault &&
          account.isEnabled &&
          account.remark === null,
      ),
    ).toBe(true)
    expect(accountRecords.map(({ accountNature }) => accountNature)).toEqual(
      Array(5).fill(AccountNature.ASSET),
    )
    expect(accountRecords.map(({ accountSubType }) => accountSubType)).toEqual([
      null,
      AccountSubType.DEBIT_CARD,
      AccountSubType.ONLINE_PAYMENT,
      AccountSubType.ONLINE_PAYMENT,
      AccountSubType.ONLINE_PAYMENT,
    ])
    expect(accountRecords.map(({ iconKey }) => iconKey)).toEqual([
      'cash',
      'bank-card',
      'paypal',
      'wechat',
      'alipay',
    ])
  })
})
