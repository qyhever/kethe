import { ConfigService } from '@nestjs/config'
import { Test } from '@nestjs/testing'
import { getRepositoryToken } from '@nestjs/typeorm'
import {
  verifyAuthenticationResponse,
  verifyRegistrationResponse,
  type AuthenticationResponseJSON,
  type RegistrationResponseJSON,
} from '@simplewebauthn/server'
import { hash } from 'bcryptjs'
import { MoreThan } from 'typeorm'
import { UserService } from '../user/user.service'
import { AuthSessionService } from './auth-session.service'
import { Passkey, PasskeyChallenge } from './entities/passkey.entity'
import { PasskeyService } from './passkey.service'

jest.mock('@simplewebauthn/server', () => ({
  ...jest.requireActual<typeof import('@simplewebauthn/server')>(
    '@simplewebauthn/server',
  ),
  verifyAuthenticationResponse: jest.fn(),
  verifyRegistrationResponse: jest.fn(),
}))

describe('PasskeyService', () => {
  const account = { id: 7, sessionId: 'session' }
  const key = {
    id: 'key',
    userId: 7,
    credentialId: 'abc',
    userHandle: 'handle',
    publicKey: 'YWJj',
    counter: 2,
  }
  const input = {
    challenge: 'challenge',
    credential: {
      id: 'abc',
      response: { userHandle: 'handle' },
    } as AuthenticationResponseJSON,
  }
  const keys = {
    findBy: jest.fn(),
    findOneBy: jest.fn(),
    update: jest.fn(),
    delete: jest.fn(),
    find: jest.fn(),
    insert: jest.fn(),
  }
  const challenges = {
    delete: jest.fn(),
    insert: jest.fn(),
    findOneBy: jest.fn(),
  }
  const users = { findOne: jest.fn(), findPasswordUserById: jest.fn() }
  const sessions = { recentlyAuthenticated: jest.fn() }
  let service: PasskeyService
  beforeEach(async () => {
    jest.resetAllMocks()
    const module = await Test.createTestingModule({
      providers: [
        PasskeyService,
        { provide: getRepositoryToken(Passkey), useValue: keys },
        { provide: getRepositoryToken(PasskeyChallenge), useValue: challenges },
        { provide: UserService, useValue: users },
        { provide: AuthSessionService, useValue: sessions },
        {
          provide: ConfigService,
          useValue: { get: () => 'https://app.example.org' },
        },
      ],
    }).compile()
    service = module.get(PasskeyService)
    users.findOne.mockResolvedValue({
      id: 7,
      email: 'demo@example.org',
      isEnabled: true,
    })
    sessions.recentlyAuthenticated.mockResolvedValue(true)
    challenges.findOneBy.mockResolvedValue({ userHandle: 'handle' })
    challenges.delete.mockResolvedValue({ affected: 1 })
    keys.findOneBy.mockResolvedValue(key)
    keys.find.mockResolvedValue([])
    keys.findBy.mockResolvedValue([key])
    keys.update.mockResolvedValue({ affected: 1 })
    jest.mocked(verifyAuthenticationResponse).mockResolvedValue({
      verified: true,
      authenticationInfo: { newCounter: 3 },
    } as Awaited<ReturnType<typeof verifyAuthenticationResponse>>)
  })
  it('issues discoverable, verified credentials and binds the challenge to the session', async () => {
    const options = await service.registrationOptions(account)
    expect(options).toMatchObject({
      rp: { id: 'app.example.org' },
      authenticatorSelection: {
        residentKey: 'required',
        userVerification: 'required',
      },
      excludeCredentials: [{ id: 'abc' }],
    })
    expect(challenges.insert).toHaveBeenCalledWith(
      expect.objectContaining({
        challenge: options.challenge,
        scope: 'register:7:session',
      }),
    )
    const credential = {} as RegistrationResponseJSON
    jest.mocked(verifyRegistrationResponse).mockResolvedValue({
      verified: true,
      registrationInfo: {
        credential: { id: 'other', publicKey: Uint8Array.of(1), counter: 0 },
      },
    } as Awaited<ReturnType<typeof verifyRegistrationResponse>>)
    await service.register(account, {
      challenge: options.challenge,
      credential,
    })
    expect(challenges.delete).toHaveBeenCalledWith(
      expect.objectContaining({
        scope: 'register:7:session',
        challenge: options.challenge,
      }),
    )
    expect(keys.insert).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 7,
        credentialId: 'other',
        publicKey: 'AQ',
      }),
    )
  })
  it('requires a fresh password for older sessions including legacy tokens', async () => {
    sessions.recentlyAuthenticated.mockResolvedValue(false)
    await expect(service.registrationOptions({ id: 7 })).rejects.toThrow(
      '请验证',
    )
    users.findPasswordUserById.mockResolvedValue({
      password: await hash('example', 4),
    })
    await expect(service.remove(account, 'key', 'wrong')).rejects.toThrow(
      '请验证',
    )
    expect(keys.delete).not.toHaveBeenCalled()
    keys.delete.mockResolvedValue({ affected: 1 })
    await service.remove(account, 'key', 'example')
    expect(keys.delete).toHaveBeenCalledWith({ userId: 7, id: 'key' })
  })
  it('requires the correct origin, RP, handle, verified user and counter', async () => {
    const options = await service.loginOptions()
    expect(options?.userVerification).toBe('required')
    expect(options?.allowCredentials).toBeUndefined()
    await expect(service.authenticate(input)).resolves.toMatchObject({ id: 7 })
    expect(verifyAuthenticationResponse).toHaveBeenCalledWith(
      expect.objectContaining({
        expectedChallenge: input.challenge,
        expectedOrigin: 'https://app.example.org',
        expectedRPID: 'app.example.org',
        requireUserVerification: true,
      }),
    )
    expect(keys.update).toHaveBeenCalledWith(
      { id: key.id, counter: 2 },
      expect.objectContaining({ counter: 3 }),
    )
  })
  it('rejects expired or concurrently consumed challenges before verification', async () => {
    challenges.findOneBy.mockResolvedValueOnce(null)
    challenges.delete.mockResolvedValueOnce({ affected: 0 })
    await expect(service.authenticate(input)).rejects.toThrow('过期')
    await expect(service.authenticate(input)).rejects.toThrow('过期')
    expect(challenges.delete).toHaveBeenCalledWith({
      challenge: input.challenge,
      scope: 'login',
      expiresAt: MoreThan(expect.any(Date)),
    })
    expect(verifyAuthenticationResponse).not.toHaveBeenCalled()
  })
  it('rejects a different handle, invalid signatures and disabled accounts', async () => {
    keys.findOneBy.mockResolvedValueOnce({ ...key, userHandle: 'other' })
    await expect(service.authenticate(input)).rejects.toThrow('验证失败')
    jest.mocked(verifyAuthenticationResponse).mockRejectedValueOnce(new Error())
    await expect(service.authenticate(input)).rejects.toThrow('验证失败')
    users.findOne.mockResolvedValueOnce({ isEnabled: false })
    await expect(service.authenticate(input)).rejects.toThrow('账号不可用')
    expect(keys.update).not.toHaveBeenCalled()
  })
  it('scopes changes to the signed-in user', async () => {
    keys.update.mockResolvedValue({ affected: 0 })
    keys.delete.mockResolvedValue({ affected: 0 })
    await expect(service.rename(8, 'key', 'new')).rejects.toThrow('不存在')
    await expect(service.remove({ id: 8 }, 'key')).rejects.toThrow('不存在')
    expect(keys.update).toHaveBeenCalledWith(
      { userId: 8, id: 'key' },
      { name: 'new' },
    )
    expect(keys.delete).toHaveBeenCalledWith({ userId: 8, id: 'key' })
  })
  it('lists only display fields for the current account', async () => {
    sessions.recentlyAuthenticated.mockResolvedValue(false)
    await expect(service.list(account)).resolves.toEqual({
      items: [],
      origin: 'https://app.example.org',
      requiresPassword: true,
    })
    expect(keys.find).toHaveBeenCalledWith({
      where: { userId: 7 },
      order: { createdAt: 'DESC' },
      select: { id: true, name: true, createdAt: true, lastUsedAt: true },
    })
  })

  it('rejects a credential removed during verification', async () => {
    keys.update.mockResolvedValueOnce({ affected: 0 })
    await expect(service.authenticate(input)).rejects.toThrow('验证失败')
  })
})

describe('AuthSessionService.recentlyAuthenticated', () => {
  it('checks active session creation time independently of token rotation or activity', async () => {
    const existsBy = jest
      .fn<Promise<boolean>, [Record<string, unknown>]>()
      .mockResolvedValue(true)
    const sessions = new AuthSessionService({
      existsBy,
    } as unknown as ConstructorParameters<typeof AuthSessionService>[0])
    expect(await sessions.recentlyAuthenticated(7)).toBe(false)
    expect(existsBy).not.toHaveBeenCalled()
    expect(await sessions.recentlyAuthenticated(7, 'session')).toBe(true)
    const criteria = existsBy.mock.calls[0][0]
    expect(criteria).toMatchObject({ id: 'session', userId: 7 })
    expect(criteria.revokedAt).toBeDefined()
    expect(criteria.expiresAt).toBeDefined()
    expect(criteria.createdAt).toBeDefined()
    expect(criteria.lastActiveAt).toBeUndefined()
  })
})
