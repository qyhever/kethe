import { PasskeyController } from '../src/auth/passkey.controller'
import { PasskeyService } from '../src/auth/passkey.service'
import {
  ForbiddenException,
  INestApplication,
  UnauthorizedException,
  ValidationPipe,
} from '@nestjs/common'
import { Test } from '@nestjs/testing'
import { ConfigService } from '@nestjs/config'
import { APP_GUARD } from '@nestjs/core'
import { JwtService } from '@nestjs/jwt'
import request from 'supertest'
import { App } from 'supertest/types'
import { AuthController } from '../src/auth/auth.controller'
import {
  AuthService,
  type LoginSuccessNotificationContext,
} from '../src/auth/auth.service'
import { VerificationCodeService } from '../src/auth/verification-code.service'
import { ResponseInterceptor } from '../src/common/interceptors/response.interceptor'
import { GlobalExceptionFilter } from '../src/common/filters/global-exception.filter'
import { ResponseMessageEnum } from '../src/common/enums/response-message.enum'
import { AuthSessionService } from '../src/auth/auth-session.service'
import { AccessTokenGuard } from '../src/auth/guards/access-token.guard'
import { RequestContextMiddleware } from '../src/common/middleware/request-context.middleware'
import { UserController } from '../src/user/user.controller'
import { UserService } from '../src/user/user.service'

describe('AuthController (e2e)', () => {
  let app: INestApplication<App>
  const sessions = {
    checkAccess: jest.fn(),
    list: jest.fn(),
    revoke: jest.fn(),
  }
  const passkeys = {
    authenticate: jest.fn(),
    loginOptions: jest.fn(),
    rename: jest.fn(),
  }
  const authService = {
    createLoginSession: jest.fn(),
    login: jest.fn(),
    notifyLoginSuccess: jest
      .fn<Promise<void>, [LoginSuccessNotificationContext]>()
      .mockResolvedValue(undefined),
    refresh: jest.fn(),
    register: jest.fn(),
    resetPassword: jest.fn(),
    changePassword: jest.fn(),
  }
  const verificationCodeService = {
    sendRegistrationCode: jest.fn(),
    sendPasswordResetCode: jest.fn(),
  }
  const jwtService = { verifyAsync: jest.fn() }
  const userService = {
    batchDelete: jest.fn(),
    create: jest.fn(),
    findAll: jest.fn(),
    findPage: jest.fn(),
    findOne: jest.fn(),
    remove: jest.fn(),
    update: jest.fn(),
  }

  beforeEach(async () => {
    jest.clearAllMocks()
    const module = await Test.createTestingModule({
      controllers: [AuthController, UserController, PasskeyController],
      providers: [
        { provide: PasskeyService, useValue: passkeys },
        { provide: AuthService, useValue: authService },
        {
          provide: VerificationCodeService,
          useValue: verificationCodeService,
        },
        { provide: JwtService, useValue: jwtService },
        {
          provide: ConfigService,
          useValue: { get: jest.fn().mockReturnValue('kethe-test') },
        },
        { provide: UserService, useValue: userService },
        { provide: AuthSessionService, useValue: sessions },
        { provide: APP_GUARD, useClass: AccessTokenGuard },
      ],
    }).compile()

    app = module.createNestApplication()
    app.setGlobalPrefix('/api')
    const requestContextMiddleware = new RequestContextMiddleware()
    app.use(requestContextMiddleware.use.bind(requestContextMiddleware))
    app.useGlobalPipes(
      new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true }),
    )
    app.useGlobalInterceptors(new ResponseInterceptor())
    app.useGlobalFilters(new GlobalExceptionFilter())
    await app.init()
  })

  it('通行密钥登录复用会话并通知登录成功', async () => {
    const challenge = 'a'.repeat(43)
    const tokens = { accessToken: 'access', refreshToken: 'refresh' }
    passkeys.loginOptions.mockResolvedValue({ challenge })
    passkeys.authenticate.mockResolvedValue({
      id: 1,
      email: 'user@example.org',
    })
    authService.createLoginSession.mockResolvedValue(tokens)
    await request(app.getHttpServer())
      .post('/api/auth/passkeys/login/options')
      .expect(200)
    await request(app.getHttpServer())
      .post('/api/auth/passkeys/login')
      .set('User-Agent', 'browser')
      .set('X-Device-Model', 'iPad16,3')
      .send({ challenge, credential: { id: 'key' } })
      .expect(200)
      .expect({ success: true, data: tokens, message: '请求成功' })
    expect(authService.createLoginSession).toHaveBeenCalledWith(
      1,
      'browser',
      'iPad16,3',
    )
    expect(authService.notifyLoginSuccess).toHaveBeenCalledWith(
      expect.objectContaining({ email: 'user@example.org' }),
    )
  })

  it('拒绝非法挑战及匿名管理请求', async () => {
    const server = app.getHttpServer()
    await request(server)
      .post('/api/auth/passkeys/login')
      .send({ challenge: 'short', credential: [] })
      .expect(200)
    expect(passkeys.authenticate).not.toHaveBeenCalled()
    await request(server).get('/api/auth/passkeys').expect(401)
    await request(server)
      .post('/api/auth/passkeys/register/options')
      .expect(401)
    await request(server).post('/api/auth/passkeys/register').expect(401)
    await request(server).patch('/api/auth/passkeys/key').expect(401)
    await request(server).delete('/api/auth/passkeys/key').expect(401)
  })

  it('使用当前账号重命名并清除空白', async () => {
    const id = '51a33080-9597-4be4-8f73-bdee43df501d'
    jwtService.verifyAsync.mockResolvedValueOnce({ type: 'access', sub: 9 })
    passkeys.rename.mockResolvedValue(null)
    await request(app.getHttpServer())
      .patch('/api/auth/passkeys/' + id)
      .set('Authorization', 'Bearer test')
      .send({ name: '  我的密钥  ' })
      .expect(200)
    expect(passkeys.rename).toHaveBeenCalledWith(9, id, '我的密钥')
  })

  it('POST /auth/registration-code 应该发送注册验证码', async () => {
    verificationCodeService.sendRegistrationCode.mockResolvedValue(undefined)

    await request(app.getHttpServer())
      .post('/api/auth/registration-code')
      .send({ email: ' USER@example.com ' })
      .expect(201)
      .expect({ success: true, data: null, message: '请求成功' })

    expect(verificationCodeService.sendRegistrationCode).toHaveBeenCalledWith(
      'user@example.com',
    )
  })

  it('POST /auth/register 应该注册用户', async () => {
    authService.register.mockResolvedValue({
      id: 1,
      username: 'new-user',
      email: 'new-user@example.com',
    })

    await request(app.getHttpServer())
      .post('/api/auth/register')
      .send({
        username: 'new-user',
        nickname: '新用户',
        email: 'new-user@example.com',
        password: 'password123',
        verificationCode: '123456',
      })
      .expect(201)
      .expect(({ body }: { body: { success: boolean } }) => {
        expect(body.success).toBe(true)
      })
  })

  it('POST /auth/password-reset-code 应该无需令牌并返回中性成功响应', async () => {
    verificationCodeService.sendPasswordResetCode.mockResolvedValue(undefined)

    await request(app.getHttpServer())
      .post('/api/auth/password-reset-code')
      .send({ email: ' USER@example.com ' })
      .expect(201)
      .expect({
        success: true,
        data: null,
        message: ResponseMessageEnum.PASSWORD_RESET_CODE_SENT,
      })

    expect(verificationCodeService.sendPasswordResetCode).toHaveBeenCalledWith(
      'user@example.com',
    )
  })

  it('POST /auth/reset-password 应该无需令牌并以 HTTP 200 重置密码', async () => {
    authService.resetPassword.mockResolvedValue(null)

    await request(app.getHttpServer())
      .post('/api/auth/reset-password')
      .send({
        email: ' USER@example.com ',
        verificationCode: '123456',
        newPassword: 'new-password',
      })
      .expect(200)
      .expect({
        success: true,
        data: null,
        message: ResponseMessageEnum.PASSWORD_RESET_SUCCESS,
      })

    expect(authService.resetPassword).toHaveBeenCalledWith({
      email: 'user@example.com',
      verificationCode: '123456',
      newPassword: 'new-password',
    })
  })

  it('POST /auth/reset-password 应该拒绝非六位数字验证码和额外字段', async () => {
    await request(app.getHttpServer())
      .post('/api/auth/reset-password')
      .send({
        email: 'user@example.com',
        verificationCode: '12345a',
        newPassword: 'new-password',
        unexpected: true,
      })
      .expect(200)
      .expect(({ body }: { body: { success: boolean } }) => {
        expect(body.success).toBe(false)
      })

    expect(authService.resetPassword).not.toHaveBeenCalled()
  })

  it('PATCH /auth/password 应该要求有效访问令牌', async () => {
    await request(app.getHttpServer())
      .patch('/api/auth/password')
      .send({ currentPassword: 'password', newPassword: 'new-password' })
      .expect(401)

    expect(authService.changePassword).not.toHaveBeenCalled()
  })

  it('PATCH /auth/password 应该使用令牌中的用户 ID 修改密码', async () => {
    jwtService.verifyAsync.mockResolvedValue({ sub: 7, type: 'access' })
    authService.changePassword.mockResolvedValue(null)

    await request(app.getHttpServer())
      .patch('/api/auth/password')
      .set('Authorization', 'Bearer valid-access-token')
      .send({ currentPassword: 'password', newPassword: 'new-password' })
      .expect(200)
      .expect({
        success: true,
        data: null,
        message: ResponseMessageEnum.PASSWORD_CHANGE_SUCCESS,
      })

    expect(authService.changePassword).toHaveBeenCalledWith(7, {
      currentPassword: 'password',
      newPassword: 'new-password',
    })
  })

  it('POST /auth/register 不应该接受客户端设置 isEnabled', async () => {
    await request(app.getHttpServer())
      .post('/api/auth/register')
      .send({
        username: 'new-user',
        nickname: '新用户',
        email: 'new-user@example.com',
        password: 'password123',
        verificationCode: '123456',
        isEnabled: false,
      })
      .expect(200)
      .expect(({ body }: { body: { success: boolean } }) => {
        expect(body.success).toBe(false)
      })

    expect(authService.register).not.toHaveBeenCalled()
  })

  it('POST /auth/login 应该规范化邮箱并返回双令牌', async () => {
    authService.login.mockResolvedValue({
      accessToken: 'access-token',
      refreshToken: 'refresh-token',
    })

    await request(app.getHttpServer())
      .post('/api/auth/login')
      .set('User-Agent', 'kethe-e2e-agent')
      .set('X-Device-Model', 'iPhone16,1')
      .send({ email: ' USER@Example.com ', password: 'password123' })
      .expect(200)
      .expect({
        success: true,
        data: {
          accessToken: 'access-token',
          refreshToken: 'refresh-token',
        },
        message: ResponseMessageEnum.LOGIN_SUCCESS,
      })

    expect(authService.login).toHaveBeenCalledWith(
      {
        email: 'user@example.com',
        password: 'password123',
      },
      'kethe-e2e-agent',
      'iPhone16,1',
    )
    const anyString: unknown = expect.any(String)
    const uuid: unknown = expect.stringMatching(
      /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/,
    )
    expect(authService.notifyLoginSuccess).toHaveBeenCalledWith({
      email: 'user@example.com',
      event: 'user_login',
      ip: anyString,
      message: '用户登录成功',
      requestId: uuid,
      userAgent: 'kethe-e2e-agent',
    })
  })

  it('POST /auth/login 应该拒绝非法请求参数', async () => {
    await request(app.getHttpServer())
      .post('/api/auth/login')
      .send({
        email: 'invalid-email',
        password: '',
        username: 'unexpected',
      })
      .expect(200)
      .expect(({ body }: { body: { success: boolean } }) => {
        expect(body.success).toBe(false)
      })

    expect(authService.login).not.toHaveBeenCalled()
    expect(authService.notifyLoginSuccess).not.toHaveBeenCalled()
  })

  it.each([
    ['邮箱不存在', ResponseMessageEnum.USER_NOT_FOUND],
    ['密码错误', ResponseMessageEnum.PASSWORD_INCORRECT],
  ])(
    'POST /auth/login %s时应该返回 HTTP 200 逻辑错误',
    async (_case, message) => {
      authService.login.mockResolvedValue({ error: true, message })

      await request(app.getHttpServer())
        .post('/api/auth/login')
        .send({ email: 'user@example.com', password: 'password123' })
        .expect(200)
        .expect({ success: false, data: null, message })

      expect(authService.notifyLoginSuccess).not.toHaveBeenCalled()
    },
  )

  it('POST /auth/login 禁用用户应该返回 HTTP 403 标准失败响应', async () => {
    authService.login.mockRejectedValue(
      new ForbiddenException(ResponseMessageEnum.USER_DISABLED),
    )

    await request(app.getHttpServer())
      .post('/api/auth/login')
      .send({ email: 'user@example.com', password: 'password123' })
      .expect(403)
      .expect(({ body }: { body: Record<string, unknown> }) => {
        expect(body).toMatchObject({
          success: false,
          data: null,
          message: ResponseMessageEnum.USER_DISABLED,
        })
      })
    expect(authService.notifyLoginSuccess).not.toHaveBeenCalled()
  })

  it('POST /auth/refresh 应该以 HTTP 200 返回新的双令牌', async () => {
    authService.refresh.mockResolvedValue({
      accessToken: 'new-access-token',
      refreshToken: 'new-refresh-token',
    })

    await request(app.getHttpServer())
      .post('/api/auth/refresh')
      .set('X-Device-Model', 'iPhone17,2')
      .send({ refreshToken: 'valid-refresh-token' })
      .expect(200)
      .expect({
        success: true,
        data: {
          accessToken: 'new-access-token',
          refreshToken: 'new-refresh-token',
        },
        message: ResponseMessageEnum.REFRESH_TOKEN_SUCCESS,
      })

    expect(authService.refresh).toHaveBeenCalledWith(
      'valid-refresh-token',
      'iPhone17,2',
    )
  })

  it.each([
    ['空令牌', { refreshToken: '' }],
    ['缺少令牌', {}],
    ['非字符串令牌', { refreshToken: 123 }],
    ['未知字段', { refreshToken: 'refresh-token', unexpected: true }],
  ])('POST /auth/refresh 应该拒绝%s', async (_case, body) => {
    await request(app.getHttpServer())
      .post('/api/auth/refresh')
      .send(body)
      .expect(200)
      .expect(({ body }: { body: { success: boolean } }) => {
        expect(body.success).toBe(false)
      })

    expect(authService.refresh).not.toHaveBeenCalled()
  })

  it('POST /user/page 参数校验失败时应该返回 HTTP 200 失败响应', async () => {
    jwtService.verifyAsync.mockResolvedValue({ sub: 7, type: 'access' })

    await request(app.getHttpServer())
      .post('/api/user/page')
      .set('Authorization', 'Bearer valid-access-token')
      .send({
        currentPage: '1',
        pageSize: 10,
        rangeDate: [],
      })
      .expect(200)
      .expect(({ body }: { body: Record<string, unknown> }) => {
        expect(body).toMatchObject({
          success: false,
          data: null,
        })
      })

    expect(userService.findPage).not.toHaveBeenCalled()
  })

  it('POST /auth/refresh 无效令牌应该返回 HTTP 401', async () => {
    authService.refresh.mockRejectedValue(
      new UnauthorizedException(
        ResponseMessageEnum.REFRESH_TOKEN_INVALID_OR_EXPIRED,
      ),
    )

    await request(app.getHttpServer())
      .post('/api/auth/refresh')
      .send({ refreshToken: 'invalid-refresh-token' })
      .expect(401)
      .expect(({ body }: { body: Record<string, unknown> }) => {
        expect(body).toMatchObject({
          success: false,
          data: null,
          message: ResponseMessageEnum.REFRESH_TOKEN_INVALID_OR_EXPIRED,
        })
      })
  })

  it('POST /auth/refresh 禁用用户应该返回 HTTP 403', async () => {
    authService.refresh.mockRejectedValue(
      new ForbiddenException(ResponseMessageEnum.USER_DISABLED),
    )

    await request(app.getHttpServer())
      .post('/api/auth/refresh')
      .send({ refreshToken: 'disabled-user-refresh-token' })
      .expect(403)
      .expect(({ body }: { body: Record<string, unknown> }) => {
        expect(body).toMatchObject({
          success: false,
          data: null,
          message: ResponseMessageEnum.USER_DISABLED,
        })
      })
  })

  it('GET /user 缺少 access token 应该返回统一 HTTP 401 响应', async () => {
    await request(app.getHttpServer())
      .get('/api/user')
      .expect(401)
      .expect(({ body }: { body: Record<string, unknown> }) => {
        expect(body).toMatchObject({
          success: false,
          data: null,
          message: ResponseMessageEnum.ACCESS_TOKEN_INVALID_OR_EXPIRED,
        })
      })

    expect(userService.findAll).not.toHaveBeenCalled()
  })

  describe('登录会话', () => {
    const sid = '239531b4-a2ea-4ffc-92af-67a4de25e2c1'
    const otherSid = '118fa3cf-b3aa-473b-82be-3cb08023c91e'
    const authorization = 'Bearer valid-access-token'

    beforeEach(() => {
      jwtService.verifyAsync.mockResolvedValue({ sub: 7, type: 'access', sid })
      sessions.checkAccess.mockResolvedValue(true)
      sessions.revoke.mockResolvedValue(null)
    })

    it('列出会话并传递当前设备标记', async () => {
      const data = { currentSessionId: sid, sessions: [] }
      sessions.list.mockResolvedValue(data)

      await request(app.getHttpServer())
        .get('/api/auth/sessions')
        .set('Authorization', authorization)
        .expect(200)
        .expect({ success: true, data, message: '请求成功' })
      expect(sessions.list).toHaveBeenCalledWith(7, sid)
    })

    it('已失效会话不能读取设备列表', async () => {
      sessions.checkAccess.mockResolvedValue(false)

      await request(app.getHttpServer())
        .get('/api/auth/sessions')
        .set('Authorization', authorization)
        .expect(401)
      expect(sessions.list).not.toHaveBeenCalled()
    })

    it('只按当前账号撤销指定设备并返回包装后的 null', async () => {
      await request(app.getHttpServer())
        .delete(`/api/auth/sessions/${otherSid}`)
        .set('Authorization', authorization)
        .expect(200)
        .expect({ success: true, data: null, message: '请求成功' })
      expect(sessions.revoke).toHaveBeenCalledWith(7, otherSid)
    })

    it.each([sid.toUpperCase(), 'invalid'])(
      '拒绝删除当前设备或无效 UUID %s',
      async (id) => {
        await request(app.getHttpServer())
          .delete(`/api/auth/sessions/${id}`)
          .set('Authorization', authorization)
          .expect(200)
          .expect(({ body }: { body: unknown }) => {
            expect(body).toMatchObject({ success: false, data: null })
          })
        expect(sessions.revoke).not.toHaveBeenCalled()
      },
    )

    it.each([true, false])(
      '登出支持有无 sid 的访问令牌 %s',
      async (managed) => {
        jwtService.verifyAsync.mockResolvedValue({
          sub: 7,
          type: 'access',
          ...(managed ? { sid } : {}),
        })

        await request(app.getHttpServer())
          .post('/api/auth/logout')
          .set('Authorization', authorization)
          .expect(200)
          .expect({ success: true, data: null, message: '请求成功' })
        if (managed) {
          expect(sessions.revoke).toHaveBeenCalledWith(7, sid)
        } else {
          expect(sessions.revoke).not.toHaveBeenCalled()
        }
      },
    )
  })

  it('GET /user 携带有效 access token 应该继续执行', async () => {
    jwtService.verifyAsync.mockResolvedValue({ sub: 7, type: 'access' })
    userService.findAll.mockResolvedValue([])

    await request(app.getHttpServer())
      .get('/api/user')
      .set('Authorization', 'Bearer valid-access-token')
      .expect(200)
      .expect({ success: true, data: [], message: '请求成功' })

    expect(jwtService.verifyAsync).toHaveBeenCalledWith('valid-access-token', {
      issuer: 'kethe-test',
    })
    expect(userService.findAll).toHaveBeenCalledTimes(1)
  })

  it('GET /user/me 应该根据 access token 返回当前用户信息', async () => {
    const user = {
      id: 7,
      username: 'current-user',
      nickname: '当前用户',
      email: 'current-user@example.com',
    }
    jwtService.verifyAsync.mockResolvedValue({ sub: 7, type: 'access' })
    userService.findOne.mockResolvedValue(user)

    await request(app.getHttpServer())
      .get('/api/user/me')
      .set('Authorization', 'Bearer valid-access-token')
      .expect(200)
      .expect({ success: true, data: user, message: '请求成功' })

    expect(userService.findOne).toHaveBeenCalledWith(7)
  })

  it('GET /user/me 缺少 access token 时不应该查询用户', async () => {
    await request(app.getHttpServer())
      .get('/api/user/me')
      .expect(401)
      .expect(({ body }: { body: Record<string, unknown> }) => {
        expect(body).toMatchObject({
          success: false,
          data: null,
          message: ResponseMessageEnum.ACCESS_TOKEN_INVALID_OR_EXPIRED,
        })
      })

    expect(userService.findOne).not.toHaveBeenCalled()
  })

  afterEach(async () => {
    await app.close()
  })
})
