import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common'
import { ConfigService } from '@nestjs/config'
import { InjectRepository } from '@nestjs/typeorm'
import {
  generateAuthenticationOptions,
  generateRegistrationOptions,
  verifyAuthenticationResponse,
  verifyRegistrationResponse,
  type AuthenticationResponseJSON,
  type RegistrationResponseJSON,
} from '@simplewebauthn/server'
import { compare } from 'bcryptjs'
import { randomBytes, randomUUID } from 'node:crypto'
import {
  LessThanOrEqual,
  MoreThan,
  Repository,
  QueryFailedError,
} from 'typeorm'
import type { EnvironmentVariables } from '../config/environment.validation'
import type { RequestWithContext } from '../common/types/request-with-context'
import { UserService } from '../user/user.service'
import { AuthSessionService } from './auth-session.service'
import { Passkey, PasskeyChallenge } from './entities/passkey.entity'
import type { PasskeyResponseDto } from './dto/passkey.dto'

// AAGUID 仅用于默认显示名称，不作为认证依据。
const providers = new Map([
  ['ea9b8d66-4d01-1d21-3ce4-b6b48cb575d4', 'Google 密码管理工具'],
  ['dd4ec289-e01d-41c9-bb89-70fa845d4bf2', 'iCloud 钥匙串'],
  ['fbfc3007-154e-4ecc-8c0b-6e020557d7bd', 'iCloud 钥匙串'],
])

type Account = NonNullable<RequestWithContext['user']>
const invalid = () =>
  new BadRequestException('通行密钥验证失败，请重试或使用邮箱密码登录')

@Injectable()
export class PasskeyService {
  private readonly origin?: string
  constructor(
    @InjectRepository(Passkey) private readonly keys: Repository<Passkey>,
    @InjectRepository(PasskeyChallenge)
    private readonly challenges: Repository<PasskeyChallenge>,
    private readonly users: UserService,
    private readonly sessions: AuthSessionService,
    config: ConfigService<EnvironmentVariables, true>,
  ) {
    this.origin =
      config.get('PASSKEY_ORIGIN', { infer: true }) ??
      (config.get('NODE_ENV', { infer: true }) === 'development'
        ? 'http://localhost:5173'
        : undefined)
  }

  private relyingParty() {
    if (!this.origin) throw new BadRequestException('当前站点未启用通行密钥')
    return {
      expectedOrigin: this.origin,
      expectedRPID: new URL(this.origin).hostname,
      requireUserVerification: true,
    }
  }

  private async activeUser(id: number) {
    const user = await this.users.findOne(id)
    if ('error' in user || !user.isEnabled)
      throw new ForbiddenException('账号不可用')
    return user
  }

  private async authorize(account: Account, password?: string) {
    const user = await this.activeUser(account.id)
    if (
      !(await this.sessions.recentlyAuthenticated(
        account.id,
        account.sessionId,
      ))
    ) {
      const stored =
        password && (await this.users.findPasswordUserById(account.id))
      if (!stored || !password || !(await compare(password, stored.password)))
        throw new ForbiddenException('请验证当前登录密码')
    }
    return user
  }

  private async remember(
    challenge: string,
    scope: string,
    userHandle?: string,
  ) {
    await this.challenges.delete({ expiresAt: LessThanOrEqual(new Date()) })
    await this.challenges.insert({
      challenge,
      scope,
      userHandle,
      expiresAt: new Date(Date.now() + 300000),
    })
  }

  // 通过条件删除保证并发请求中仅有一次能消费挑战。
  private async consume(challenge: string, scope: string) {
    const where = { challenge, scope, expiresAt: MoreThan(new Date()) }
    const record = await this.challenges.findOneBy(where)
    if (!record || (await this.challenges.delete(where)).affected !== 1)
      throw new BadRequestException('验证已过期，请重试')
    return record
  }

  private scope({ id, sessionId }: Account) {
    return `register:${id}:${sessionId ?? 'legacy'}`
  }

  async registrationOptions(account: Account, password?: string) {
    const { expectedRPID } = this.relyingParty()
    const user = await this.authorize(account, password)
    const keys = await this.keys.findBy({ userId: user.id })
    const handle = keys[0]?.userHandle ?? randomBytes(32).toString('base64url')
    const options = await generateRegistrationOptions({
      rpID: expectedRPID,
      rpName: '刻合 Kethe',
      userName: user.email,
      userID: Uint8Array.from(Buffer.from(handle, 'base64url')),
      authenticatorSelection: {
        residentKey: 'required',
        userVerification: 'required',
      },
      excludeCredentials: keys.map((key) => ({ id: key.credentialId })),
      attestationType: 'none',
    })
    await this.remember(options.challenge, this.scope(account), handle)
    return options
  }

  async register(
    account: Account,
    { challenge, credential }: PasskeyResponseDto<RegistrationResponseJSON>,
  ) {
    const { userHandle } = await this.consume(challenge, this.scope(account))
    if (!userHandle) throw invalid()
    await this.activeUser(account.id)
    const result = await verifyRegistrationResponse({
      ...this.relyingParty(),
      expectedChallenge: challenge,
      response: credential,
    }).catch(() => {
      throw invalid()
    })
    if (!result.verified) throw invalid()
    const { credential: key } = result.registrationInfo
    const names = await this.keys.find({
      where: { userId: account.id },
      select: { name: true },
    })
    const label = providers.get(result.registrationInfo.aaguid) ?? '通行密钥'
    let index = 1
    while (names.some((item) => item.name === `${label} ${index}`)) index++
    try {
      await this.keys.insert({
        id: randomUUID(),
        userId: account.id,
        userHandle,
        credentialId: key.id,
        publicKey: Buffer.from(key.publicKey).toString('base64url'),
        counter: key.counter,
        name: `${label} ${index}`,
        createdAt: new Date(),
      })
    } catch (error) {
      if (
        error instanceof QueryFailedError &&
        'code' in error &&
        error.code === 'ER_DUP_ENTRY'
      )
        throw new ConflictException('此通行密钥已添加')
      throw error
    }
    return null
  }

  async loginOptions() {
    if (!this.origin) return null
    const options = await generateAuthenticationOptions({
      rpID: this.relyingParty().expectedRPID,
      userVerification: 'required',
    })
    await this.remember(options.challenge, 'login')
    return options
  }

  async authenticate({
    challenge,
    credential,
  }: PasskeyResponseDto<AuthenticationResponseJSON>) {
    await this.consume(challenge, 'login')
    if (
      typeof credential.id !== 'string' ||
      !/^[\w-]{1,1400}$/.test(credential.id)
    )
      throw invalid()
    const key = await this.keys.findOneBy({ credentialId: credential.id })
    if (!key || credential.response?.userHandle !== key.userHandle)
      throw invalid()
    const result = await verifyAuthenticationResponse({
      ...this.relyingParty(),
      expectedChallenge: challenge,
      response: credential,
      credential: {
        id: key.credentialId,
        publicKey: Uint8Array.from(Buffer.from(key.publicKey, 'base64url')),
        counter: key.counter,
      },
    }).catch(() => {
      throw invalid()
    })
    if (!result.verified) throw invalid()
    const user = await this.activeUser(key.userId)
    const updated = await this.keys.update(
      { id: key.id, counter: key.counter },
      { counter: result.authenticationInfo.newCounter, lastUsedAt: new Date() },
    )
    if (updated.affected !== 1) throw invalid()
    return user
  }

  async list(account: Account) {
    const items = await this.keys.find({
      where: { userId: account.id },
      select: { id: true, name: true, createdAt: true, lastUsedAt: true },
      order: { createdAt: 'DESC' },
    })
    return {
      items,
      origin: this.origin ?? null,
      requiresPassword: !(await this.sessions.recentlyAuthenticated(
        account.id,
        account.sessionId,
      )),
    }
  }

  async rename(userId: number, id: string, name: string) {
    if (!(await this.keys.update({ userId, id }, { name })).affected)
      throw new NotFoundException('通行密钥不存在')
    return null
  }

  async remove(account: Account, id: string, password?: string) {
    await this.authorize(account, password)
    if (!(await this.keys.delete({ userId: account.id, id })).affected)
      throw new NotFoundException('通行密钥不存在')
    return null
  }
}
