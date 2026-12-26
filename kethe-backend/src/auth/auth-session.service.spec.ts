import type { Repository } from 'typeorm'
import { AuthSessionService } from './auth-session.service'
import type { AuthSession } from './entities/auth-session.entity'

describe('AuthSessionService 设备名称', () => {
  const expiresAt = new Date('2030-01-01')
  const insert = jest.fn()
  const query = {
    update: jest.fn().mockReturnThis(),
    setParameters: jest.fn().mockReturnThis(),
    set: jest.fn().mockReturnThis(),
    where: jest.fn().mockReturnThis(),
    execute: jest.fn(),
  }
  const service = new AuthSessionService({
    insert,
    createQueryBuilder: () => query,
  } as unknown as Repository<AuthSession>)

  beforeEach(() => jest.clearAllMocks())

  it.each([
    ['iPhone16,1', 'CFNetwork', 'iPhone 15 Pro'],
    ['iPhone17,2', 'iPhone Safari/1', 'iPhone 16 Pro Max'],
    ['iPad16,4', '', 'iPad Pro 11-inch (M4)'],
    ['Simulator', '', 'iOS 模拟器'],
    ['iPhone99,1', '', 'iPhone'],
    ['iPad99,1', '', 'iPad'],
    ['iPhone16,1, iPhone17,2', 'iPhone Safari/1', 'iPhone · Safari'],
    [undefined, 'Windows Chrome/1', 'Windows · Chrome'],
    [undefined, 'CFNetwork', '未知设备'],
  ])('登录型号 %s 和 UA %s 显示 %s', async (model, agent, label) => {
    await service.create('sid', 1, 'jti', expiresAt, agent, model)
    expect(insert).toHaveBeenCalledWith(
      expect.objectContaining({ deviceLabel: label }),
    )
  })

  it('在当前有效会话轮换时仅补全未知设备', async () => {
    query.execute.mockResolvedValue({ affected: 1 })
    await expect(
      service.rotate(1, 'sid', 'old', 'new', expiresAt, 'iPhone16,1'),
    ).resolves.toBe(true)
    expect(query.where).toHaveBeenCalledWith({
      userId: 1,
      id: 'sid',
      refreshJti: 'old',
      revokedAt: expect.anything() as unknown,
      expiresAt: expect.anything() as unknown,
    })
    expect(query.setParameters).toHaveBeenCalledWith({
      unknownDevice: '未知设备',
      deviceLabel: 'iPhone 15 Pro',
    })
    const [values] = query.set.mock.calls[0] as [{ deviceLabel: () => string }]
    expect(values.deviceLabel()).toBe(
      'CASE WHEN device_label = :unknownDevice THEN :deviceLabel ELSE device_label END',
    )
    expect(query.execute).toHaveBeenCalledTimes(1)
  })

  it.each([undefined, 'unknown'])(
    '刷新型号 %s 时不写入设备名',
    async (model) => {
      query.execute.mockResolvedValue({ affected: 1 })
      await service.rotate(1, 'sid', 'old', 'new', expiresAt, model)
      expect(query.setParameters).not.toHaveBeenCalled()
      expect(query.set).toHaveBeenCalledWith({
        refreshJti: 'new',
        expiresAt,
        deviceLabel: undefined,
      })
    },
  )

  it('旧令牌失效时不再单独更新设备名', async () => {
    query.execute.mockResolvedValue({ affected: 0 })
    await expect(
      service.rotate(1, 'sid', 'old', 'new', expiresAt, 'iPhone16,1'),
    ).resolves.toBe(false)
    expect(query.execute).toHaveBeenCalledTimes(1)
  })
})
