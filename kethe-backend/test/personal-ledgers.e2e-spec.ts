import ExcelJS from 'exceljs'
import { ConfigModule } from '@nestjs/config'
import { ValidationPipe, type INestApplication } from '@nestjs/common'
import { Test } from '@nestjs/testing'
import { TypeOrmModule } from '@nestjs/typeorm'
import { readFileSync } from 'node:fs'
import { randomUUID } from 'node:crypto'
import type { Server } from 'node:http'
import { createConnection, type Connection } from 'mysql2/promise'
import request from 'supertest'
import { DataSource } from 'typeorm'
import { StripCacheBustingQueryPipe } from '../src/common/pipes/strip-cache-busting-query.pipe'
import type { RequestWithContext } from '../src/common/types/request-with-context'
import { IconService } from '../src/icons/icon.service'
import { LedgerModule } from '../src/ledger/ledger.module'
import { DefaultUserDataService } from '../src/user/default-user-data.service'

const port = Number(process.env.LEDGER_TEST_MYSQL_PORT)
const mysqlTests = port ? describe : describe.skip
const schema = () => readFileSync('sql/init.sql', 'utf8')
async function loadSchema(db: Connection, sql: string) {
  const [before, routine, after] = sql.split(/^DELIMITER .+$/m)
  await db.query(before)
  await db.query(routine.trim().replace(/\$\$$/, ''))
  await db.query(after)
}

const databaseName = () =>
  'kethe_ledgers_test_' + randomUUID().replaceAll('-', '')
const dbOptions = { host: '127.0.0.1', port, user: 'root' }
const seedUser = async (db: Connection, id: number) => {
  await db.query(
    'INSERT INTO users (id, username, nickname, password, email) VALUES (?, ?, ?, ?, ?)',
    [id, 'ledger-user-' + id, '测试用户', 'unused', id + '@example.invalid'],
  )
}

mysqlTests('个人多账本 MySQL 验收', () => {
  let db: Connection
  let app: INestApplication
  let source: DataSource
  const database = databaseName()
  const ledgerId = (id: string) => ({ ledgerId: id })
  const api = () => request(app.getHttpServer() as Server)

  beforeAll(async () => {
    db = await createConnection({ ...dbOptions, multipleStatements: true })
    await db.query('CREATE DATABASE ??', [database])
    await db.query('USE ??', [database])
    await loadSchema(db, schema())
    await seedUser(db, 21)
    await seedUser(db, 22)
    const module = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({ isGlobal: true, ignoreEnvFile: true }),
        TypeOrmModule.forRoot({
          type: 'mysql',
          host: dbOptions.host,
          port,
          username: dbOptions.user,
          database,
          timezone: 'Z',
          autoLoadEntities: true,
          retryAttempts: 0,
        }),
        LedgerModule,
      ],
    }).compile()
    app = module.createNestApplication()
    app.use((req: RequestWithContext, _res: unknown, next: () => void) => {
      req.user = { id: req.header('X-Test-User') === '22' ? 22 : 21 }
      next()
    })
    app.useGlobalPipes(
      new StripCacheBustingQueryPipe(),
      new ValidationPipe({
        whitelist: true,
        forbidNonWhitelisted: true,
      }),
    )
    await app.init()
    source = app.get(DataSource)
    const defaults = new DefaultUserDataService(app.get(IconService))
    await source.transaction(async (manager) => {
      await defaults.initialize(21, manager)
      await defaults.initialize(22, manager)
    })
  }, 30_000)

  afterAll(async () => {
    await app?.close()
    if (db) {
      await db.query('DROP DATABASE IF EXISTS ??', [database])
      await db.end()
    }
  })

  it('要求有效模板并为每个账本独立创建分类', async () => {
    const templates = (await api().get('/ledgers/templates').expect(200))
      .body as Array<{ id: string; name: string; description: string }>
    expect(templates.map(({ id }) => id)).toEqual([
      'standard',
      'simple',
      'renovation',
      'car',
      'education',
      'business',
      'pet',
    ])
    expect(templates.every(({ description }) => description.length > 0)).toBe(
      true,
    )
    await api().post('/ledgers').send({ name: '缺少模板' }).expect(400)
    await api()
      .post('/ledgers')
      .send({ name: '未知模板', templateId: 'invalid' })
      .expect(400)
    const first = (
      await api()
        .post('/ledgers')
        .send({ name: '养猫', templateId: 'pet' })
        .expect(201)
    ).body as { id: string }
    const second = (
      await api()
        .post('/ledgers')
        .send({ name: '养狗', templateId: 'pet' })
        .expect(201)
    ).body as { id: string }
    const fetchExpense = async (id: string) =>
      (
        await api()
          .get('/categories')
          .query({ ...ledgerId(id), categoryType: 1 })
          .expect(200)
      ).body as Array<{ id: string; name: string }>
    const [firstFood] = await fetchExpense(first.id)
    expect(firstFood.name).toBe('主粮零食')
    await api()
      .patch('/categories/' + firstFood.id)
      .query(ledgerId(first.id))
      .send({ name: '猫粮' })
      .expect(200)
    expect((await fetchExpense(second.id))[0].name).toBe('主粮零食')
    const list = (await api().get('/ledgers').expect(200)).body as unknown
    expect(list).toContainEqual(
      expect.objectContaining({ id: first.id, templateId: 'pet' }),
    )
  })

  it('隔离收支和报表，共享余额，支持归档只读和恢复', async () => {
    const [defaultLedger] = (await api().get('/ledgers?t=1').expect(200))
      .body as Array<{ id: string }>
    expect(defaultLedger).toMatchObject({
      name: '默认账本',
      isDefault: true,
      templateId: 'standard',
      isArchived: false,
    })
    const otherDefault = (
      (await api().get('/ledgers').set('X-Test-User', '22').expect(200))
        .body as Array<{ id: string }>
    )[0]
    const home = (
      await api()
        .post('/ledgers')
        .send({ name: ' 家庭 ', templateId: 'standard' })
        .expect(201)
    ).body as { id: string }
    expect(home).toMatchObject({
      name: '家庭',
      isDefault: false,
      isArchived: false,
    })
    await api()
      .post('/ledgers')
      .send({ name: '家庭', templateId: 'standard' })
      .expect(409)
    await api().post('/ledgers').send({ name: ' 	 ' }).expect(400)
    await api()
      .patch('/ledgers/' + defaultLedger.id)
      .send({ isArchived: true })
      .expect(409)
    await api()
      .patch('/ledgers/' + defaultLedger.id)
      .send({ name: '日常' })
      .expect(200)
    await api()
      .patch('/ledgers/' + home.id)
      .set('X-Test-User', '22')
      .send({ name: '其他' })
      .expect(404)
    await api()
      .get('/dashboard/overview')
      .query({ ledgerId: '1,2' })
      .expect(400)
    await api()
      .get('/dashboard/overview')
      .query(ledgerId(otherDefault.id))
      .expect(404)

    const accounts = (await api().get('/accounts').expect(200)).body as Array<{
      id: string
      currentBalance: string
    }>
    const category = (
      (await api().get('/categories?categoryType=1').expect(200))
        .body as Array<{ id: string }>
    )[0]
    const member = (
      (await api().get('/members').expect(200)).body as Array<{ id: string }>
    )[0]
    const project = (
      await api().post('/expense-projects').send({ name: '旅行' }).expect(201)
    ).body as { id: string }
    const homeScope = ledgerId(home.id)
    const [homeCategory] = (
      await api()
        .get('/categories')
        .query({ ...homeScope, categoryType: 1 })
        .expect(200)
    ).body as Array<{ id: string }>
    const [homeMember] = (
      await api().get('/members').query(homeScope).expect(200)
    ).body as Array<{ id: string }>
    const [merchant] = (await api().get('/merchants').expect(200))
      .body as Array<{ id: string }>
    const [homeMerchant] = (
      await api().get('/merchants').query(homeScope).expect(200)
    ).body as Array<{ id: string }>
    await api().get('/expense-projects').query(homeScope).expect(200, [])
    const homeProject = (
      await api()
        .post('/expense-projects')
        .query(homeScope)
        .send({ name: '旅行' })
        .expect(201)
    ).body as { id: string }
    await api()
      .patch('/categories/' + homeCategory.id)
      .query(homeScope)
      .send({ name: '家庭分类' })
      .expect(200)
    await api()
      .patch('/categories/' + homeCategory.id)
      .send({ name: '越界' })
      .expect(404)
    await api()
      .get('/members/' + member.id)
      .query(homeScope)
      .expect(404)
    await api()
      .get('/merchants/' + merchant.id)
      .query(homeScope)
      .expect(404)
    await api()
      .get('/expense-projects/' + project.id)
      .query(homeScope)
      .expect(404)
    const time = new Date().toISOString()
    const month = new Intl.DateTimeFormat('sv-SE', {
      timeZone: 'Asia/Shanghai',
      year: 'numeric',
      month: '2-digit',
    }).format(new Date(time))
    const year = month.slice(0, 4)
    const period = {
      startTime: '2000-01-01T00:00:00.000Z',
      endTime: '2099-01-01T00:00:00.000Z',
    }
    const payload = {
      transactionType: 1,
      amount: '500',
      categoryId: category.id,
      accountId: accounts[0].id,
      memberId: member.id,
      expenseProjectId: project.id,
      merchantId: merchant.id,
      currency: 'CNY',
      transactionTime: time,
      remark: '日常支出',
    }

    const legacy = (await api().post('/transactions').send(payload).expect(201))
      .body as { id: string }
    expect(legacy).toMatchObject({ ledgerId: defaultLedger.id })
    const homePayload = {
      ...payload,
      categoryId: homeCategory.id,
      memberId: homeMember.id,
      expenseProjectId: homeProject.id,
      merchantId: homeMerchant.id,
    }
    for (const field of [
      'categoryId',
      'memberId',
      'expenseProjectId',
      'merchantId',
    ] as const) {
      await api()
        .post('/transactions')
        .query(homeScope)
        .send({ ...homePayload, [field]: payload[field] })
        .expect(400)
    }
    const created = (
      await api()
        .post('/transactions')
        .query(ledgerId(home.id))
        .send({ ...homePayload, amount: '300', remark: '家庭支出' })
        .expect(201)
    ).body as { id: string }
    expect(created).toMatchObject({ ledgerId: home.id })
    await api()
      .get('/transactions/' + created.id)
      .expect(404)
    await api()
      .patch('/transactions/' + created.id)
      .send(payload)
      .expect(404)
    await api()
      .delete('/transactions/' + created.id)
      .expect(404)
    await api()
      .post('/transactions/query')
      .query(ledgerId(home.id))
      .set('X-Test-User', '22')
      .send({})
      .expect(404)
    await api()
      .post('/transactions/query')
      .send({ keyword: '家庭支出' })
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({ total: 0, list: [] })
      })
    await api()
      .post('/transactions/query')
      .query(ledgerId(home.id))
      .send({ keyword: '家庭支出', currentPage: 1, pageSize: 1 })
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({
          total: 1,
          list: [{ ledgerId: home.id }],
          summaries: [{ expense: '300' }],
        })
      })
    await api()
      .post('/transactions/query')
      .query(ledgerId(home.id))
      .send({ currentPage: 2, pageSize: 1 })
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({
          total: 1,
          list: [],
          summaries: [{ expense: '300' }],
        })
      })
    await api()
      .get('/dashboard/overview')
      .query(ledgerId(home.id))
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({
          month: { expense: '300' },
          recent: { list: [{ id: created.id }] },
        })
      })
    await api()
      .get('/reports/categories')
      .query({ ...period, ...ledgerId(home.id), transactionType: 1 })
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({ total: '300' })
      })
    await api()
      .get('/bills/yearly')
      .query({ year, ...ledgerId(home.id) })
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({ expense: '300' })
      })
    await api()
      .get('/bills/monthly')
      .query({ month, ...ledgerId(home.id) })
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({ expense: '300', transactionTotal: 1 })
      })
    await api()
      .get('/reports/account-transactions')
      .query({ year, view: 'year', ...ledgerId(home.id) })
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({ totalCount: 1 })
      })
    await api()
      .get('/members')
      .query(ledgerId(home.id))
      .expect(200)
      .expect(({ body }) => {
        expect(body).toEqual(
          expect.arrayContaining([
            expect.objectContaining({
              id: homeMember.id,
              expenseAmount: '300',
            }),
          ]),
        )
      })
    await api()
      .get('/expense-projects/' + homeProject.id + '/categories')
      .query(ledgerId(home.id))
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({ expenseAmount: '300' })
      })
    await api()
      .get('/expense-projects/' + homeProject.id)
      .query(ledgerId(home.id))
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({
          expenseAmount: '300',
          transactionCount: 1,
          hasTransactions: true,
        })
      })
    const exportRange = {
      startTime: new Date(Date.parse(time) - 86_400_000).toISOString(),
      endTime: new Date(Date.parse(time) + 86_400_000).toISOString(),
      memberIds: [homeMember.id],
    }
    await api()
      .post('/exports/transactions/preview')
      .query(ledgerId(home.id))
      .send(exportRange)
      .expect(200, { total: 1 })
    await api()
      .post('/exports/transactions/preview')
      .query(ledgerId(home.id))
      .send({ ...exportRange, endTime: exportRange.startTime })
      .expect(400)
    await api()
      .get('/exports/transactions.csv')
      .query({ ...exportRange, ...ledgerId(home.id), template: '2' })
      .expect(200)
      .expect('Cache-Control', 'no-store')
      .expect(({ text }) => {
        expect(text).toContain('"支出","3.00"')
        expect(text).toContain('家庭支出')
      })
    await api()
      .post('/exports/transactions/preview')
      .query(ledgerId(home.id))
      .send({
        ...exportRange,
        startTime: '2024-01-01T00:00:00Z',
        endTime: '2025-01-02T00:00:00Z',
      })
      .expect(400)
    await api()
      .get('/exports/transactions.xlsx')
      .query({ ...exportRange, ...ledgerId(otherDefault.id) })
      .expect(404)
    const exported = await api()
      .get('/exports/transactions.xlsx')
      .responseType('arraybuffer')
      .query({ ...exportRange, ...ledgerId(home.id) })
      .expect(200)
      .expect('Content-Type', /spreadsheetml/)
    const workbook = new ExcelJS.Workbook()
    await workbook.xlsx.load(exported.body as Buffer)
    const details = workbook.getWorksheet('流水明细')!
    expect(details.rowCount).toBe(2)
    expect(details.getCell('D2').value).toBe(3)
    expect(details.getCell('M2').value).toBe('家庭支出')
    expect(details.getCell('P2').value).toBe(created.id)
    await api()
      .get('/exports/transactions.csv')
      .query({
        startTime: new Date(Date.parse(time) - 86_400_000).toISOString(),
        endTime: new Date(Date.parse(time) + 86_400_000).toISOString(),
        ...ledgerId(home.id),
      })
      .expect(200)
      .expect(({ text }) => {
        expect(text).toContain('家庭支出')
        expect(text).not.toContain('日常支出')
      })
    await api()
      .get('/exports/transactions.csv')
      .query({
        startTime: time,
        endTime: new Date(Date.parse(time) + 86_400_000).toISOString(),
        ...ledgerId(otherDefault.id),
      })
      .expect(404)

    const balance = async (accountId: string, currentBalance: string) => {
      await api()
        .get('/accounts/' + accountId)
        .expect(200)
        .expect(({ body }) => {
          expect(body).toMatchObject({ currentBalance })
        })
    }
    await balance(accounts[0].id, '-800')
    await api()
      .patch('/transactions/' + created.id)
      .query(ledgerId(home.id))
      .send({ ...homePayload, amount: '400' })
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({ ledgerId: home.id, amount: '400' })
      })
    await balance(accounts[0].id, '-900')
    const transfer = {
      transactionType: 3,
      amount: '100',
      accountId: accounts[0].id,
      targetAccountId: accounts[1].id,
      transactionTime: time,
      currency: 'CNY',
    }
    await api()
      .post('/transactions')
      .query(ledgerId(home.id))
      .send(transfer)
      .expect(201)
    await balance(accounts[0].id, '-1000')
    await balance(accounts[1].id, '100')

    await api()
      .patch('/ledgers/' + home.id)
      .send({ isArchived: true })
      .expect(200)
    await api()
      .patch('/merchants/' + homeMerchant.id)
      .query(homeScope)
      .send({ name: '新商家' })
      .expect(409)
    await api()
      .get('/transactions/' + created.id)
      .query(ledgerId(home.id))
      .expect(200)
    await api()
      .post('/transactions')
      .query(ledgerId(home.id))
      .send(payload)
      .expect(409)
    await api()
      .patch('/transactions/' + created.id)
      .query(ledgerId(home.id))
      .send(payload)
      .expect(409)
    await api()
      .delete('/transactions/' + created.id)
      .query(ledgerId(home.id))
      .expect(409)
    await api()
      .delete('/transactions/' + legacy.id)
      .query(ledgerId(home.id))
      .expect(404)
    await api()
      .patch('/ledgers/' + home.id)
      .send({ isArchived: false })
      .expect(200)
    await api()
      .delete('/transactions/' + created.id)
      .query(ledgerId(home.id))
      .expect(200)
    await balance(accounts[0].id, '-600')
  }, 30_000)

  it('归档持有行锁时记账等待，并在提交后重新检查归档状态', async () => {
    const ledger = (
      await api()
        .post('/ledgers')
        .send({ name: '并发测试', templateId: 'standard' })
        .expect(201)
    ).body as { id: string }
    const txn = source.createQueryRunner()
    await txn.connect()
    await txn.startTransaction()
    let write: Promise<unknown> | undefined
    try {
      await txn.query('UPDATE ledgers SET isArchived = 1 WHERE id = ?', [
        ledger.id,
      ])
      const accounts = (await api().get('/accounts').expect(200))
        .body as Array<{ id: string }>
      write = api()
        .post('/transactions')
        .query(ledgerId(ledger.id))
        .send({
          transactionType: 3,
          amount: '100',
          accountId: accounts[0].id,
          targetAccountId: accounts[1].id,
          currency: 'CNY',
          transactionTime: new Date().toISOString(),
        })
        .expect(409)
        .then((result) => result)
      let waiting = false
      for (let attempt = 0; attempt < 100; attempt++) {
        const rows = (await txn.query(
          'SELECT 1 FROM performance_schema.data_lock_waits LIMIT 1',
        )) as unknown[]
        if (rows.length) {
          waiting = true
          break
        }
        await new Promise((resolve) => setTimeout(resolve, 25))
      }
      expect(waiting).toBe(true)
    } finally {
      await txn.commitTransaction()
      await txn.release()
      await write
    }
    await api()
      .post('/transactions/query')
      .query(ledgerId(ledger.id))
      .send({})
      .expect(200)
      .expect(({ body }) => {
        expect(body).toMatchObject({ total: 0 })
      })
  }, 15_000)

  it('升级保留活跃及软删除流水和账户余额，复合外键校验用户归属', async () => {
    const upgradeDb = databaseName()
    await db.query('CREATE DATABASE ??', [upgradeDb])
    try {
      await db.query('USE ??', [upgradeDb])
      const legacySchema = schema()
        .replace(
          /(fk_categories_parent|fk_transactions_(?:category|member|merchant|expense_project))_ledger\b/g,
          '$1',
        )
        .replace(
          /^ {4}(?:UNIQUE KEY uq_(?:categories|members|merchants|expense_projects)_ledger_id|CONSTRAINT fk_(?:categories|members|merchants|expense_projects)_ledger).*\r?\n/gm,
          '',
        )
        .replace(
          /FOREIGN KEY \(userId, ledgerId, (\w+)\)\s+REFERENCES (\w+)\(userId, ledgerId, id\)/g,
          'FOREIGN KEY ($1) REFERENCES $2(id)',
        )
        .replace(
          /uk_(categories|members|merchants)_ledger_system \(ledgerId, systemKey\)/g,
          (_, table: string) =>
            'uk_' +
            table +
            '_user_system' +
            (table === 'categories' ? '_key' : '') +
            ' (userId, systemKey)',
        )
        .replace(
          /CREATE TABLE ledgers \([\s\S]+?ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;/,
          '',
        )
        .replace(
          /^ {4}(?:ledgerId BIGINT|KEY idx_transactions_user_ledger_time|CONSTRAINT fk_transactions_ledger).*\r?\n/gm,
          '',
        )
      await loadSchema(db, legacySchema)
      for (const userId of [31, 32]) {
        await seedUser(db, userId)
        await db.execute(
          'INSERT INTO accounts (userId, name, accountType, accountNature, currentBalance) VALUES (?, ?, 1, 1, 456)',
          [userId, '现金'],
        )
        await db.execute(
          'INSERT INTO categories (userId, categoryType, name) VALUES (?, 1, ?)',
          [userId, '支出'],
        )
        await db.execute(
          `INSERT INTO transactions (userId, transactionType, amount, categoryId, accountId, transactionTime, updatedAt, deletedAt)
          SELECT a.userId, 1, 123, c.id, a.id, '2025-01-01', '2025-01-02', IF(a.userId = 31, NULL, '2025-01-03')
          FROM accounts a JOIN categories c ON a.userId = c.userId WHERE a.userId = ?`,
          [userId],
        )
      }
      const snapshot = async () =>
        Promise.all([
          db
            .query(
              'SELECT id, userId, amount, transactionTime, updatedAt, deletedAt FROM transactions ORDER BY id',
            )
            .then(([rows]) => rows),
          db
            .query(
              'SELECT userId, SUM(amount) AS total FROM transactions WHERE deletedAt IS NULL GROUP BY userId',
            )
            .then(([rows]) => rows),
          db
            .query('SELECT id, currentBalance FROM accounts ORDER BY id')
            .then(([rows]) => rows),
        ])
      const before = await snapshot()
      await db.query(
        readFileSync('sql/2026-12-09-personal-ledgers.sql', 'utf8'),
      )
      expect(await snapshot()).toEqual(before)
      await db.query(
        "INSERT INTO ledgers (userId, name, isArchived) VALUES (31, '归档账本', 1)",
      )
      await db.query(
        "INSERT INTO categories (userId, categoryType, parentId, name, isEnabled) VALUES (31, 1, 1, '子分类', 0)",
      )
      await db.query(
        "INSERT INTO members (userId, name, iconKey, deletedAt) VALUES (31, '旧成员', 'user', '2025-01-03')",
      )
      await db.query(
        "INSERT INTO expense_projects (userId, name, isArchived) VALUES (31, '旧项目', 1)",
      )
      await db.query(
        "INSERT INTO merchants (userId, name) VALUES (31, '旧商家')",
      )
      await db.query(`INSERT INTO transactions (userId, ledgerId, transactionType, amount, categoryId, accountId, memberId, expenseProjectId, merchantId, transactionTime, deletedAt)
        SELECT 31, id, 1, 55, 3, 1, 1, 1, 1, '2025-01-01', '2025-01-03' FROM ledgers WHERE userId=31 AND isArchived=1`)
      const beforeSettings = await snapshot()
      await db.query(readFileSync('sql/2026-12-10-ledger-settings.sql', 'utf8'))
      await db.query(
        readFileSync('sql/2026-12-10-ledger-templates.sql', 'utf8'),
      )
      expect(await snapshot()).toEqual(beforeSettings)
      const [templateRows] = await db.query(
        'SELECT DISTINCT templateId FROM ledgers',
      )
      expect(templateRows).toEqual([{ templateId: 'standard' }])
      const [migrated] =
        await db.query(`SELECT c.name AS category, p.name AS parent, m.name AS member, e.name AS project, r.name AS merchant
        FROM transactions t JOIN categories c ON c.id=t.categoryId AND c.ledgerId=t.ledgerId
        JOIN categories p ON p.id=c.parentId AND p.ledgerId=t.ledgerId
        JOIN members m ON m.id=t.memberId AND m.ledgerId=t.ledgerId
        JOIN expense_projects e ON e.id=t.expenseProjectId AND e.ledgerId=t.ledgerId
        JOIN merchants r ON r.id=t.merchantId AND r.ledgerId=t.ledgerId WHERE t.amount=55`)
      expect(migrated).toEqual([
        {
          category: '子分类',
          parent: '支出',
          member: '旧成员',
          project: '旧项目',
          merchant: '旧商家',
        },
      ])
      await expect(
        db.query('UPDATE transactions SET memberId=1 WHERE amount=55'),
      ).rejects.toMatchObject({ code: 'ER_NO_REFERENCED_ROW_2' })
      const [links] =
        await db.query(`SELECT t.userId, l.userId AS owner, l.systemKey
        FROM transactions t JOIN ledgers l ON l.id = t.ledgerId WHERE t.amount=123 ORDER BY t.id`)
      expect(links).toEqual([
        { userId: 31, owner: 31, systemKey: 'default' },
        { userId: 32, owner: 32, systemKey: 'default' },
      ])
      await expect(
        db.query(`UPDATE transactions
        SET ledgerId = (SELECT id FROM ledgers WHERE userId = 32) WHERE userId = 31`),
      ).rejects.toMatchObject({
        code: 'ER_NO_REFERENCED_ROW_2',
      })
    } finally {
      await db.query('USE ??', [database])
      await db.query('DROP DATABASE ??', [upgradeDb])
    }
  }, 30_000)
})
