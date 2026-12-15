import {
  browserSupportsWebAuthnAutofill,
  startAuthentication,
  WebAuthnAbortService,
  type PublicKeyCredentialRequestOptionsJSON,
} from '@simplewebauthn/browser'
import { loginOptions, loginWithPasskey, passkeyError, supportsPasskeys } from '../api/passkeys'
import type { AuthTokens } from '../api/types'
import { useEffect, useEffectEvent, useRef, useState } from 'react'
import type { FormEvent } from 'react'
import { Link, useLocation, useNavigate } from 'react-router-dom'
import { KeyRound, LockKeyhole, Mail } from 'lucide-react'
import { login } from '../api/auth'
import { AuthField } from '../components/Auth/AuthField'
import { AuthScaffold } from '../components/Auth/AuthScaffold'
import { useToast } from '../components/Toast'
import { useAuthStore } from '../stores/auth'

function getErrorMessage(error: unknown) {
  return error instanceof Error ? error.message : '登录失败，请稍后重试'
}

export function LoginPage() {
  const navigate = useNavigate()
  const location = useLocation()
  const toast = useToast()
  const signIn = useAuthStore((state) => state.signIn)
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [passwordVisible, setPasswordVisible] = useState(false)
  const [pending, setPending] = useState<'password' | 'passkey' | null>(null)
  const [options, setOptions] = useState<PublicKeyCredentialRequestOptionsJSON | null>(null)
  const submitting = pending !== null
  const attempt = useRef(0)

  const finishLogin = async (tokens: AuthTokens, passwordLogin: boolean) => {
    await signIn(tokens)
    const from = (location.state as { from?: { pathname?: string; search?: string; hash?: string } } | null)?.from
    const destination = from?.pathname ? `${from.pathname}${from.search || ''}${from.hash || ''}` : '/home'
    navigate(destination, { replace: true, state: { suggestPasskey: passwordLogin } })
  }

  const handleLogin = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (submitting) return
    ++attempt.current
    WebAuthnAbortService.cancelCeremony()
    setPending('password')
    try {
      await finishLogin(await login({ email, password }), true)
    } catch (error) {
      toast.error(getErrorMessage(error))
      setPending(null)
    }
  }

  const authenticate = async (optionsJSON: PublicKeyCredentialRequestOptionsJSON, autofill: boolean) => {
    const current = ++attempt.current
    let verifying = false
    if (!autofill) setPending('passkey')
    try {
      const credential = await startAuthentication({ optionsJSON, useBrowserAutofill: autofill })
      if (current !== attempt.current) return
      verifying = true
      setPending('passkey')
      const tokens = await loginWithPasskey(optionsJSON.challenge, credential)
      if (current === attempt.current) await finishLogin(tokens, false)
    } catch (error) {
      if (current !== attempt.current || (autofill && !verifying)) return
      const message = passkeyError(error)
      if (message) toast.error(message)
      setPending(null)
    }
  }

  const startAutofill = useEffectEvent((value: PublicKeyCredentialRequestOptionsJSON) => {
    if (!submitting) void authenticate(value, true)
  })

  useEffect(() => {
    if (!supportsPasskeys || submitting) return
    const controller = new AbortController()
    const { signal } = controller
    const prepare = async () => {
      const value = await loginOptions(signal)
      if (signal.aborted || !value || value.rpId !== window.location.hostname) return
      setOptions(value)
      if ((await browserSupportsWebAuthnAutofill()) && !signal.aborted) startAutofill(value)
    }
    const refresh = () => {
      if (!document.hidden)
        void prepare().catch(() => {
          /* 保留邮箱密码登录 */
        })
    }
    document.addEventListener('visibilitychange', refresh)
    window.addEventListener('online', refresh)
    refresh()
    const timer = window.setInterval(refresh, 240000)
    return () => {
      document.removeEventListener('visibilitychange', refresh)
      window.removeEventListener('online', refresh)
      controller.abort()
      window.clearInterval(timer)
    }
  }, [submitting])

  useEffect(
    () => () => {
      ++attempt.current
      WebAuthnAbortService.cancelCeremony()
    },
    [],
  )

  return (
    <AuthScaffold variant="login">
      <form className="auth-form" onSubmit={handleLogin}>
        <div className="auth-form__fields">
          <AuthField
            icon={Mail}
            id="email"
            type="email"
            autoComplete="username webauthn"
            aria-label="邮箱"
            placeholder="请输入邮箱"
            onChange={(event) => setEmail(event.target.value)}
            required
            value={email}
          />
          <AuthField
            icon={LockKeyhole}
            id="password"
            type={passwordVisible ? 'text' : 'password'}
            autoComplete="current-password"
            aria-label="密码"
            placeholder="请输入密码"
            onChange={(event) => setPassword(event.target.value)}
            onTogglePassword={() => setPasswordVisible((visible) => !visible)}
            passwordVisible={passwordVisible}
            required
            value={password}
          />
        </div>
        <Link className="auth-form__forgot" to="/forgot-password">
          忘记密码？
        </Link>
        <button className="auth-form__submit" disabled={submitting} type="submit">
          {pending === 'password' ? '登录中…' : '登录'}
        </button>
        {options && (
          <button
            className="auth-form__passkey"
            type="button"
            disabled={submitting}
            onClick={() => authenticate(options, false)}
          >
            <KeyRound size={20} aria-hidden="true" />
            {pending === 'passkey' ? '正在验证…' : '使用通行密钥登录'}
          </button>
        )}
        <p className="auth-form__switch">
          还没有账号？
          <Link to="/register">立即注册</Link>
        </p>
      </form>
    </AuthScaffold>
  )
}
