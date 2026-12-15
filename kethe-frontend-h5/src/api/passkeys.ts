import {
  browserSupportsWebAuthn,
  startRegistration,
  type AuthenticationResponseJSON,
  type PublicKeyCredentialCreationOptionsJSON,
  type PublicKeyCredentialRequestOptionsJSON,
} from '@simplewebauthn/browser'
import { ApiError, del, get, patch, post } from '../utils/request'
import type { AuthTokens } from './types'

export interface Passkey {
  id: string
  name: string
  createdAt: string
  lastUsedAt: string | null
}

export interface PasskeyList {
  items: Passkey[]
  origin: string | null
  requiresPassword: boolean
}

const path = '/auth/passkeys'
export const supportsPasskeys = window.isSecureContext && browserSupportsWebAuthn()

export function fetchPasskeys(signal?: AbortSignal) {
  return get<PasskeyList>(path, undefined, { signal })
}

export function loginOptions(signal?: AbortSignal) {
  return post<PublicKeyCredentialRequestOptionsJSON | null>(path + '/login/options', undefined, { signal })
}

export function loginWithPasskey(challenge: string, credential: AuthenticationResponseJSON) {
  return post<AuthTokens>(path + '/login', { challenge, credential })
}

export async function addPasskey(password?: string) {
  const optionsJSON = await post<PublicKeyCredentialCreationOptionsJSON>(path + '/register/options', { password })
  const credential = await startRegistration({ optionsJSON })
  await post<null>(path + '/register', { challenge: optionsJSON.challenge, credential })
}

export function deletePasskey(id: string, password?: string) {
  return del<null>(path + '/' + id, { data: { password } })
}

export function renamePasskey(id: string, name: string) {
  return patch<null>(path + '/' + id, { name })
}

export function passkeyError(error: unknown) {
  if (error instanceof ApiError) return error.message
  if (error instanceof Error) {
    if (error.name === 'AbortError') return null
    if (error.name === 'InvalidStateError') return '此通行密钥已添加'
  }
  return '未完成通行密钥验证，请重试或使用邮箱密码登录'
}
