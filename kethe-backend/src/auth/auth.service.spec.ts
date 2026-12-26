import { Logger } from '@nestjs/common'
import { Test } from '@nestjs/testing'
import { ConfigService } from '@nestjs/config'
import { JwtService } from '@nestjs/jwt'
import { hash } from 'bcryptjs'
import { DataSource, type EntityManager } from 'typeorm'
import { ResponseMessageEnum } from '../common/enums/response-message.enum'
import { User } from '../user/entities/user.entity'
import { UserService } from '../user/user.service'
import { DefaultUserDataService } from '../user/default-user-data.service'
import { AuthSessionService } from './auth-session.service'
import { AuthService } from './auth.service'
import { RegisterDto } from './dto/register.dto'
import { EmailVerificationCode } from './entities/email-verification-code.entity'
import { VerificationCodeService } from './verification-code.service'

type TokenPayload = {
  sub: number
  type: 'access' | 'refresh'
  jti: string
  sid?: string
  exp?: number
}

type SignToken = (
  payload: TokenPayload,
  options?: { expiresIn: string },
) => Promise<string>

type VerifyToken = (
  token: string,
  options: { issuer: string },
) => Promise<unknown>

const sid = '239531b4-a2ea-4ffc-92af-67a4de25e2c1'
const jti = '118fa3cf-b3aa-473b-82be-3cb08023c91e'
const exp = 2_000_000_000

describe('AuthService', () => {
  let sessions: { create: jest.Mock; rotate: jest.Mock }
  let service: AuthService
  let userService: {
    existsByUsername: jest.Mock
    existsByEmail: jest.Mock
    createRegistrationUser: jest.Mock
    findLoginUserByEmail: jest.Mock
    findPasswordUserByEmail: jest.Mock
    findPasswordUserById: jest.Mock
    savePassword: jest.Mock
    findOne: jest.Mock
  }
  let jwtService: {
    signAsync: jest.MockedFunction<SignToken>
    verifyAsync: jest.MockedFunction<VerifyToken>
    decode: jest.Mock
  }
  let verificationCodeService: {
    normalizeEmail: jest.Mock
    verifyRegistrationCode: jest.Mock
    verifyPasswordResetCode: jest.Mock
    consume: jest.Mock
  }
  let defaultUserDataService: { initialize: jest.Mock }
  const manager = {} as EntityManager
  const dto: RegisterDto = {
    username: 'new-user',
    nickname: '新用户',
    email: 'USER@example.com',
    password: 'password123',
    verificationCode: '123456',
  }

  beforeEach(async () => {
    userService = {
      existsByUsername: jest.fn().mockResolvedValue(false),
      existsByEmail: jest.fn().mockResolvedValue(false),
      createRegistrationUser: jest.fn(),
      findLoginUserByEmail: jest.fn(),
      findPasswordUserByEmail: jest.fn(),
      findPasswordUserById: jest.fn(),
      savePassword: jest.fn(),
      findOne: jest.fn(),
    }
    verificationCodeService = {
      normalizeEmail: jest.fn().mockReturnValue('user@example.com'),
      verifyRegistrationCode: jest.fn(),
      verifyPasswordResetCode: jest.fn(),
      consume: jest.fn(),
    }
    defaultUserDataService = { initialize: jest.fn() }
    const dataSource = {
      transaction: jest.fn((work: (manager: EntityManager) => unknown) =>
        work(manager),
      ),
    }
    const signAsync = jest.fn() as jest.MockedFunction<SignToken>
    signAsync
      .mockResolvedValueOnce('access-token')
      .mockResolvedValueOnce('refresh-token')
    sessions = { create: jest.fn(), rotate: jest.fn().mockResolvedValue(true) }
    jwtService = {
      decode: jest.fn().mockReturnValue({ exp }),
      signAsync,
      verifyAsync: jest.fn() as jest.MockedFunction<VerifyToken>,
    }
    const module = await Test.createTestingModule({
      providers: [
        AuthService,
        { provide: AuthSessionService, useValue: sessions },
        { provide: DataSource, useValue: dataSource },
        { provide: UserService, useValue: userService },
        {
          provide: DefaultUserDataService,
          useValue: defaultUserDataService,
        },
        {
          provide: VerificationCodeService,
          useValue: verificationCodeService,
        },
        { provide: JwtService, useValue: jwtService },
        {
          provide: ConfigService,
          useValue: {
            get: jest.fn((key: string) => {
              const values: Record<string, string> = {
                JWT_ACCESS_EXPIRE: '10m',
                JWT_REFRESH_EXPIRE: '7d',
                JWT_ISSUER: 'kethe-test',
                WX_WORK_WEBHOOK_SEND_URL:
                  'https://qyapi.weixin.qq.com/cgi-bin/webhook/send',
                WX_WORK_WEBHOOK_SEND_KEY: 'webhook-test-key',
              }

              return values[key]
            }),
          },
        },
      ],
    }).compile()
    service = module.get(AuthService)
  })

  afterEach(() => {
    jest.restoreAllMocks()
  })

  describe('login', () => {
    it('密码正确时应该并行签发 Access Token 和 Refresh Token', async () => {
      const password = await hash('password123', 10)
      userService.findLoginUserByEmail.mockResolvedValue({
        id: 7,
        password,
        isEnabled: true,
      })

      await expect(
        service.login(
          { email: 'user@example.com', password: 'password123' },
          undefined,
          'iPhone16,1',
        ),
      ).resolves.toEqual({
        accessToken: 'access-token',
        refreshToken: 'refresh-token',
      })
      expect(userService.findLoginUserByEmail).toHaveBeenCalledWith(
        'user@example.com',
      )
      const [accessPayload, accessOptions] = jwtService.signAsync.mock.calls[0]
      const [refreshPayload, refreshOptions] =
        jwtService.signAsync.mock.calls[1]
      expect(accessPayload).toMatchObject({ sub: 7, type: 'access' })
      expect(refreshPayload).toMatchObject({ sub: 7, type: 'refresh' })
      expect(accessPayload.jti).not.toBe(refreshPayload.jti)
      expect(accessOptions).toEqual({ expiresIn: '10m' })
      expect(refreshOptions).toEqual({ expiresIn: '7d' })
      expect(accessPayload.sid).toBe(refreshPayload.sid)
      expect(sessions.create).toHaveBeenCalledWith(
        refreshPayload.sid,
        7,
        refreshPayload.jti,
        new Date(exp * 1000),
        undefined,
        'iPhone16,1',
      )
    })

    it('邮箱不存在时应该返回逻辑错误且不签发令牌', async () => {
      userService.findLoginUserByEmail.mockResolvedValue(null)

      await expect(
        service.login({
          email: 'missing@example.com',
          password: 'password123',
        }),
      ).resolves.toEqual({
        error: true,
        message: ResponseMessageEnum.USER_NOT_FOUND,
      })
      expect(jwtService.signAsync).not.toHaveBeenCalled()
    })

    it('密码错误时应该返回逻辑错误且不签发令牌', async () => {
      userService.findLoginUserByEmail.mockResolvedValue({
        id: 7,
        password: await hash('correct-password', 10),
        isEnabled: true,
      })

      await expect(
        service.login({
          email: 'user@example.com',
          password: 'wrong-password',
        }),
      ).resolves.toEqual({
        error: true,
        message: ResponseMessageEnum.PASSWORD_INCORRECT,
      })
      expect(jwtService.signAsync).not.toHaveBeenCalled()
    })

    it('禁用用户应该抛出 403 且不签发令牌', async () => {
      userService.findLoginUserByEmail.mockResolvedValue({
        id: 7,
        password: 'unused-password-hash',
        isEnabled: false,
      })

      await expect(
        service.login({ email: 'user@example.com', password: 'password123' }),
      ).rejects.toMatchObject({
        message: ResponseMessageEnum.USER_DISABLED,
        status: 403,
      })
      expect(jwtService.signAsync).not.toHaveBeenCalled()
    })
  })

  describe('notifyLoginSuccess', () => {
    const context = {
      email: 'user@example.com',
      event: 'user_login' as const,
      ip: '127.0.0.1',
      message: '用户登录成功',
      requestId: 'request-id',
    }

    it('应该通过带 key 的 webhook URL 发送不提醒群成员的多行文本', async () => {
      const fetchMock = jest.spyOn(global, 'fetch').mockResolvedValue(
        new Response(JSON.stringify({ errcode: 0, errmsg: 'ok' }), {
          status: 200,
          headers: { 'content-type': 'application/json' },
        }),
      )

      await expect(service.notifyLoginSuccess(context)).resolves.toBeUndefined()

      expect(fetchMock).toHaveBeenCalledTimes(1)
      const [url, options] = fetchMock.mock.calls[0]
      expect(url).toBeInstanceOf(URL)
      expect((url as URL).origin + (url as URL).pathname).toBe(
        'https://qyapi.weixin.qq.com/cgi-bin/webhook/send',
      )
      expect((url as URL).searchParams.get('key')).toBe('webhook-test-key')
      expect(options).toMatchObject({
        method: 'POST',
        headers: { 'content-type': 'application/json' },
      })
      expect(options?.signal).toBeInstanceOf(AbortSignal)
      expect(JSON.parse(options?.body as string)).toEqual({
        msgtype: 'text',
        text: {
          content: [
            '用户登录成功',
            '邮箱：user@example.com',
            '事件：user_login',
            'IP：127.0.0.1',
            '请求 ID：request-id',
            'User-Agent：未知',
          ].join('\n'),
        },
      })
      expect(options?.body).not.toContain('mentioned_list')
    })

    it.each([
      [
        'HTTP 非成功状态',
        () => Promise.resolve(new Response(null, { status: 503 })),
      ],
      [
        '企业微信业务错误',
        () =>
          Promise.resolve(
            new Response(JSON.stringify({ errcode: 40014 }), { status: 200 }),
          ),
      ],
      [
        '无效 JSON 响应',
        () => Promise.resolve(new Response('not-json', { status: 200 })),
      ],
      [
        '无效响应结构',
        () =>
          Promise.resolve(
            new Response(JSON.stringify({ errmsg: 'ok' }), { status: 200 }),
          ),
      ],
      ['网络异常', () => Promise.reject(new Error('network failed'))],
    ])('%s时应该只记录错误并正常结束', async (_case, fetchResult) => {
      jest.spyOn(global, 'fetch').mockImplementation(fetchResult)
      const loggerError = jest
        .spyOn(Logger.prototype, 'error')
        .mockImplementation()

      await expect(service.notifyLoginSuccess(context)).resolves.toBeUndefined()

      expect(loggerError).toHaveBeenCalledTimes(1)
      expect(loggerError.mock.calls[0][0]).not.toContain('webhook-test-key')
    })

    it('请求超过 5 秒时应该记录超时且正常结束', async () => {
      const abortController = new AbortController()
      const timeoutSpy = jest
        .spyOn(AbortSignal, 'timeout')
        .mockReturnValue(abortController.signal)
      jest
        .spyOn(global, 'fetch')
        .mockRejectedValue(new DOMException('timed out', 'TimeoutError'))
      const loggerError = jest
        .spyOn(Logger.prototype, 'error')
        .mockImplementation()

      await expect(service.notifyLoginSuccess(context)).resolves.toBeUndefined()

      expect(timeoutSpy).toHaveBeenCalledWith(5000)
      expect(loggerError).toHaveBeenCalledWith(
        '企业微信登录通知发送失败：请求超时',
      )
    })
  })

  describe('refresh', () => {
    it('有效 Refresh Token 应该校验 issuer、查询用户并签发新的双令牌', async () => {
      jwtService.verifyAsync.mockResolvedValue({
        sub: 7,
        type: 'refresh',
        exp,
        sid,
        jti,
      })
      userService.findOne.mockResolvedValue({ id: 7, isEnabled: true })

      await expect(
        service.refresh('valid-refresh-token', 'iPhone17,2'),
      ).resolves.toEqual({
        accessToken: 'access-token',
        refreshToken: 'refresh-token',
      })
      expect(jwtService.verifyAsync).toHaveBeenCalledWith(
        'valid-refresh-token',
        { issuer: 'kethe-test' },
      )
      expect(userService.findOne).toHaveBeenCalledWith(7)
      const [accessPayload, accessOptions] = jwtService.signAsync.mock.calls[0]
      const [refreshPayload, refreshOptions] =
        jwtService.signAsync.mock.calls[1]
      expect(accessPayload).toMatchObject({ sub: 7, type: 'access' })
      expect(refreshPayload).toMatchObject({ sub: 7, type: 'refresh' })
      expect(accessPayload.jti).not.toBe(refreshPayload.jti)
      expect(accessOptions).toEqual({ expiresIn: '10m' })
      expect(refreshOptions).toEqual({ expiresIn: '7d' })
      expect(accessPayload.sid).toBe(sid)
      expect(refreshPayload.sid).toBe(sid)
      expect(sessions.rotate).toHaveBeenCalledWith(
        7,
        sid,
        jti,
        refreshPayload.jti,
        new Date(exp * 1000),
        'iPhone17,2',
      )
    })

    it('轮换条件不再匹配时返回 401', async () => {
      jwtService.verifyAsync.mockResolvedValue({
        sub: 7,
        type: 'refresh',
        exp,
        sid,
        jti,
      })
      userService.findOne.mockResolvedValue({ id: 7, isEnabled: true })
      sessions.rotate.mockResolvedValue(false)

      await expect(service.refresh('used-token')).rejects.toMatchObject({
        status: 401,
      })
    })

    it.each([exp - 1, exp + 1])(
      '旧刷新令牌限制访问期限并原样返回，旧期限 %s',
      async (legacyExp) => {
        jwtService.verifyAsync.mockResolvedValue({
          sub: 7,
          type: 'refresh',
          exp: legacyExp,
        })
        jwtService.signAsync
          .mockReset()
          .mockResolvedValueOnce('configured-access')
          .mockResolvedValueOnce('capped-access')
        userService.findOne.mockResolvedValue({ id: 7, isEnabled: true })

        await expect(service.refresh('legacy-token')).resolves.toEqual({
          accessToken: legacyExp < exp ? 'capped-access' : 'configured-access',
          refreshToken: 'legacy-token',
        })
        expect(jwtService.signAsync.mock.calls[0][0]).not.toHaveProperty('sid')
        if (legacyExp < exp) {
          expect(jwtService.signAsync.mock.calls[1][0].exp).toBe(legacyExp)
        } else {
          expect(jwtService.signAsync).toHaveBeenCalledTimes(1)
        }
        expect(sessions.rotate).not.toHaveBeenCalled()
      },
    )

    it.each(['令牌过期', '签名伪造', '格式错误'])(
      '%s时应该返回 401',
      async () => {
        jwtService.verifyAsync.mockRejectedValue(new Error('invalid token'))

        await expect(service.refresh('invalid-token')).rejects.toMatchObject({
          message: ResponseMessageEnum.REFRESH_TOKEN_INVALID_OR_EXPIRED,
          status: 401,
        })
        expect(userService.findOne).not.toHaveBeenCalled()
        expect(jwtService.signAsync).not.toHaveBeenCalled()
      },
    )

    it.each([
      ['Access Token 冒充', { sub: 7, type: 'access' }],
      ['缺少令牌类型', { sub: 7 }],
      ['用户 ID 为字符串', { sub: '7', type: 'refresh' }],
      ['用户 ID 为零', { sub: 0, type: 'refresh' }],
      ['用户 ID 为小数', { sub: 1.5, type: 'refresh' }],
      ['sid 无效', { sub: 7, type: 'refresh', exp, sid: null, jti }],
      ['缺少轮换凭据', { sub: 7, type: 'refresh', exp, sid }],
    ])('%s时应该返回 401', async (_case, payload) => {
      jwtService.verifyAsync.mockResolvedValue(payload)

      await expect(
        service.refresh('wrong-payload-token'),
      ).rejects.toMatchObject({
        message: ResponseMessageEnum.REFRESH_TOKEN_INVALID_OR_EXPIRED,
        status: 401,
      })
      expect(userService.findOne).not.toHaveBeenCalled()
      expect(jwtService.signAsync).not.toHaveBeenCalled()
    })

    it('用户不存在或已删除时应该返回 401', async () => {
      jwtService.verifyAsync.mockResolvedValue({ sub: 7, type: 'refresh', exp })
      userService.findOne.mockResolvedValue({
        error: true,
        message: ResponseMessageEnum.USER_NOT_FOUND,
      })

      await expect(
        service.refresh('orphan-refresh-token'),
      ).rejects.toMatchObject({
        message: ResponseMessageEnum.REFRESH_TOKEN_INVALID_OR_EXPIRED,
        status: 401,
      })
      expect(jwtService.signAsync).not.toHaveBeenCalled()
    })

    it('用户被禁用时应该返回 403', async () => {
      jwtService.verifyAsync.mockResolvedValue({ sub: 7, type: 'refresh', exp })
      userService.findOne.mockResolvedValue({ id: 7, isEnabled: false })

      await expect(
        service.refresh('disabled-refresh-token'),
      ).rejects.toMatchObject({
        message: ResponseMessageEnum.USER_DISABLED,
        status: 403,
      })
      expect(jwtService.signAsync).not.toHaveBeenCalled()
    })
  })

  it('正确验证码应该在同一事务中创建用户并消费验证码', async () => {
    const codeRecord = { id: 1 } as EmailVerificationCode
    const user = { id: 2, email: 'user@example.com' } as User
    verificationCodeService.verifyRegistrationCode.mockResolvedValue(codeRecord)
    userService.createRegistrationUser.mockResolvedValue(user)

    await expect(service.register(dto)).resolves.toBeNull()
    expect(userService.createRegistrationUser).toHaveBeenCalledWith(
      expect.objectContaining({ email: 'user@example.com' }),
      manager,
    )
    expect(defaultUserDataService.initialize).toHaveBeenCalledWith(
      user.id,
      manager,
    )
    expect(
      defaultUserDataService.initialize.mock.invocationCallOrder[0],
    ).toBeLessThan(verificationCodeService.consume.mock.invocationCallOrder[0])
    expect(verificationCodeService.consume).toHaveBeenCalledWith(
      codeRecord,
      manager,
    )
  })

  it('用户名已存在时应该拒绝注册', async () => {
    userService.existsByUsername.mockResolvedValue(true)

    await expect(service.register(dto)).resolves.toEqual({
      error: true,
      message: ResponseMessageEnum.USERNAME_ALREADY_EXISTS,
    })
    expect(
      verificationCodeService.verifyRegistrationCode,
    ).not.toHaveBeenCalled()
    expect(defaultUserDataService.initialize).not.toHaveBeenCalled()
  })

  it('邮箱已存在时应该拒绝注册且不初始化默认数据', async () => {
    userService.existsByEmail.mockResolvedValue(true)

    await expect(service.register(dto)).resolves.toEqual({
      error: true,
      message: ResponseMessageEnum.EMAIL_ALREADY_EXISTS,
    })
    expect(
      verificationCodeService.verifyRegistrationCode,
    ).not.toHaveBeenCalled()
    expect(userService.createRegistrationUser).not.toHaveBeenCalled()
    expect(defaultUserDataService.initialize).not.toHaveBeenCalled()
  })

  it('验证码错误时不应该创建用户', async () => {
    verificationCodeService.verifyRegistrationCode.mockResolvedValue({
      error: true,
      message: '验证码错误',
    })

    await expect(service.register(dto)).resolves.toEqual({
      error: true,
      message: '验证码错误',
    })
    expect(userService.createRegistrationUser).not.toHaveBeenCalled()
    expect(defaultUserDataService.initialize).not.toHaveBeenCalled()
    expect(verificationCodeService.consume).not.toHaveBeenCalled()
  })

  it('用户创建失败时事务不应该消费验证码', async () => {
    verificationCodeService.verifyRegistrationCode.mockResolvedValue({
      id: 1,
    })
    userService.createRegistrationUser.mockRejectedValue(new Error('DB error'))

    await expect(service.register(dto)).rejects.toThrow('DB error')
    expect(defaultUserDataService.initialize).not.toHaveBeenCalled()
    expect(verificationCodeService.consume).not.toHaveBeenCalled()
  })

  it('默认数据初始化失败时不应该消费验证码', async () => {
    const codeRecord = { id: 1 } as EmailVerificationCode
    const user = { id: 2 } as User
    verificationCodeService.verifyRegistrationCode.mockResolvedValue(codeRecord)
    userService.createRegistrationUser.mockResolvedValue(user)
    defaultUserDataService.initialize.mockRejectedValue(
      new Error('default data failed'),
    )

    await expect(service.register(dto)).rejects.toThrow('default data failed')
    expect(defaultUserDataService.initialize).toHaveBeenCalledWith(
      user.id,
      manager,
    )
    expect(verificationCodeService.consume).not.toHaveBeenCalled()
  })

  it('消费后的并发重放应该只有第一次成功', async () => {
    const record = { id: 1 } as EmailVerificationCode
    const user = { id: 2 } as User
    verificationCodeService.verifyRegistrationCode
      .mockResolvedValueOnce(record)
      .mockResolvedValueOnce({ error: true, message: '验证码无效或已过期' })
    userService.createRegistrationUser.mockResolvedValue(user)

    await expect(service.register(dto)).resolves.toBeNull()
    await expect(service.register(dto)).resolves.toEqual({
      error: true,
      message: '验证码无效或已过期',
    })
    expect(userService.createRegistrationUser).toHaveBeenCalledTimes(1)
    expect(verificationCodeService.consume).toHaveBeenCalledTimes(1)
  })

  describe('resetPassword', () => {
    const resetDto = {
      email: 'USER@example.com',
      verificationCode: '123456',
      newPassword: 'new-password',
    }

    it('应该在同一事务中更新密码并消费验证码', async () => {
      const codeRecord = { id: 3 } as EmailVerificationCode
      const user = {
        id: 7,
        password: await hash('old-password', 10),
      } as User
      verificationCodeService.verifyPasswordResetCode.mockResolvedValue(
        codeRecord,
      )
      userService.findPasswordUserByEmail.mockResolvedValue(user)

      await expect(service.resetPassword(resetDto)).resolves.toBeNull()

      expect(
        verificationCodeService.verifyPasswordResetCode,
      ).toHaveBeenCalledWith('user@example.com', '123456', manager)
      expect(userService.savePassword).toHaveBeenCalledWith(
        user,
        'new-password',
        manager,
      )
      expect(verificationCodeService.consume).toHaveBeenCalledWith(
        codeRecord,
        manager,
      )
    })

    it('验证码失败时不应该更新密码', async () => {
      verificationCodeService.verifyPasswordResetCode.mockResolvedValue({
        error: true,
        message: ResponseMessageEnum.VERIFICATION_CODE_INVALID_OR_EXPIRED,
      })

      await expect(service.resetPassword(resetDto)).resolves.toEqual({
        error: true,
        message: ResponseMessageEnum.VERIFICATION_CODE_INVALID_OR_EXPIRED,
      })
      expect(userService.findPasswordUserByEmail).not.toHaveBeenCalled()
      expect(userService.savePassword).not.toHaveBeenCalled()
      expect(verificationCodeService.consume).not.toHaveBeenCalled()
    })

    it('新密码与原密码相同时应该拒绝且不消费验证码', async () => {
      verificationCodeService.verifyPasswordResetCode.mockResolvedValue({
        id: 3,
      })
      userService.findPasswordUserByEmail.mockResolvedValue({
        id: 7,
        password: await hash('new-password', 10),
      })

      await expect(service.resetPassword(resetDto)).resolves.toEqual({
        error: true,
        message: ResponseMessageEnum.NEW_PASSWORD_SAME_AS_OLD,
      })
      expect(userService.savePassword).not.toHaveBeenCalled()
      expect(verificationCodeService.consume).not.toHaveBeenCalled()
    })

    it('密码保存失败时不应该消费验证码', async () => {
      verificationCodeService.verifyPasswordResetCode.mockResolvedValue({
        id: 3,
      })
      userService.findPasswordUserByEmail.mockResolvedValue({
        id: 7,
        password: await hash('old-password', 10),
      })
      userService.savePassword.mockRejectedValue(new Error('DB error'))

      await expect(service.resetPassword(resetDto)).rejects.toThrow('DB error')
      expect(verificationCodeService.consume).not.toHaveBeenCalled()
    })
  })

  describe('changePassword', () => {
    it('当前密码正确时应该更新密码', async () => {
      const user = {
        id: 7,
        password: await hash('current-password', 10),
      } as User
      userService.findPasswordUserById.mockResolvedValue(user)

      await expect(
        service.changePassword(7, {
          currentPassword: 'current-password',
          newPassword: 'new-password',
        }),
      ).resolves.toBeNull()
      expect(userService.savePassword).toHaveBeenCalledWith(
        user,
        'new-password',
      )
    })

    it('当前密码错误时应该拒绝', async () => {
      userService.findPasswordUserById.mockResolvedValue({
        id: 7,
        password: await hash('current-password', 10),
      })

      await expect(
        service.changePassword(7, {
          currentPassword: 'wrong-password',
          newPassword: 'new-password',
        }),
      ).resolves.toEqual({
        error: true,
        message: ResponseMessageEnum.CURRENT_PASSWORD_INCORRECT,
      })
      expect(userService.savePassword).not.toHaveBeenCalled()
    })

    it('用户不存在时应该返回业务失败', async () => {
      userService.findPasswordUserById.mockResolvedValue(null)

      await expect(
        service.changePassword(999, {
          currentPassword: 'current-password',
          newPassword: 'new-password',
        }),
      ).resolves.toEqual({
        error: true,
        message: ResponseMessageEnum.USER_NOT_FOUND,
      })
    })

    it('新密码与原密码相同时应该拒绝', async () => {
      userService.findPasswordUserById.mockResolvedValue({
        id: 7,
        password: await hash('same-password', 10),
      })

      await expect(
        service.changePassword(7, {
          currentPassword: 'same-password',
          newPassword: 'same-password',
        }),
      ).resolves.toEqual({
        error: true,
        message: ResponseMessageEnum.NEW_PASSWORD_SAME_AS_OLD,
      })
      expect(userService.savePassword).not.toHaveBeenCalled()
    })
  })
})
