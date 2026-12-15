import { ApiError } from '../utils/request'
import { useEffect, useState, type FormEvent } from 'react'
import { Ellipsis, KeyRound, Plus } from 'lucide-react'
import {
  addPasskey,
  deletePasskey,
  fetchPasskeys,
  passkeyError,
  renamePasskey,
  supportsPasskeys,
  type Passkey,
  type PasskeyList,
} from '../api/passkeys'
import { PasskeySheet } from '../components/Auth/PasskeySheet'
import { SettingsHeader } from '../components/SettingsHeader'
import { useToast } from '../components/Toast'
import './SettingsPage.css'
import './LoginDevicesPage.css'

type Action = { type: 'add' } | { type: 'menu' | 'delete' | 'rename'; key: Passkey }
const date = new Intl.DateTimeFormat('zh-CN', { dateStyle: 'medium', timeStyle: 'short' })

export function PasskeysPage() {
  const [data, setData] = useState<PasskeyList | null>(null)
  const [failed, setFailed] = useState(false)
  const [attempt, setAttempt] = useState(0)
  const [action, setAction] = useState<Action | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const toast = useToast()

  useEffect(() => {
    const controller = new AbortController()
    fetchPasskeys(controller.signal)
      .then((result) => {
        if (!controller.signal.aborted) setData(result)
      })
      .catch(() => {
        if (!controller.signal.aborted) setFailed(true)
      })
    return () => controller.abort()
  }, [attempt])

  const reload = () => {
    setData(null)
    setFailed(false)
    setAttempt((value) => value + 1)
  }
  const close = () => {
    setAction(null)
    setError('')
  }

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (busy || !action || action.type === 'menu') return
    const form = new FormData(event.currentTarget)
    const password = form.get('password')?.toString()
    setBusy(true)
    setError('')
    try {
      if (action.type === 'add') {
        await addPasskey(password)
        toast.success('通行密钥已创建')
      } else if (action.type === 'delete') {
        await deletePasskey(action.key.id, password)
        toast.success('通行密钥已删除')
      } else {
        await renamePasskey(action.key.id, String(form.get('name')).trim())
        toast.success('名称已更新')
      }
      close()
      reload()
    } catch (reason) {
      const message = passkeyError(reason)
      if (reason instanceof ApiError && reason.status === 403)
        setData((current) => current && { ...current, requiresPassword: true })
      setError(message ?? '')
    } finally {
      setBusy(false)
    }
  }

  return (
    <main className="settings-page settings-layout passkeys-page" aria-labelledby="passkeys-title">
      <SettingsHeader
        title="通行密钥"
        titleId="passkeys-title"
        backTo="/profile/settings/security"
        backLabel="返回账号与安全"
      />
      {failed ? (
        <div className="settings-page__menu login-devices__state">
          <p role="status">通行密钥加载失败</p>
          <button onClick={reload}>重试</button>
        </div>
      ) : !data ? (
        <p className="login-devices__state" role="status">
          正在加载通行密钥…
        </p>
      ) : (
        <>
          {data.items.length ? (
            <ul className="settings-page__menu login-devices__list">
              {data.items.map((key) => (
                <li className="login-devices__item" key={key.id}>
                  <span className="settings-page__icon">
                    <KeyRound size={22} />
                  </span>
                  <div className="login-devices__copy">
                    <strong>{key.name}</strong>
                    <span>创建于 {date.format(new Date(key.createdAt))}</span>
                    <span>
                      {key.lastUsedAt ? '最近使用 ' + date.format(new Date(key.lastUsedAt)) : '尚未使用'}
                    </span>
                  </div>
                  <button aria-label={'管理 ' + key.name} onClick={() => setAction({ type: 'menu', key })}>
                    <Ellipsis size={20} />
                  </button>
                </li>
              ))}
            </ul>
          ) : (
            <section className="settings-page__menu login-devices__state">
              <KeyRound size={36} color="var(--color-brand)" />
              <h2>更便捷的登录方式</h2>
              <p>使用面容、指纹或设备锁屏密码登录。生物识别信息留在设备上，你仍可使用邮箱密码登录。</p>
            </section>
          )}
          {supportsPasskeys && data.origin === window.location.origin ? (
            <button className="passkey-primary" onClick={() => setAction({ type: 'add' })}>
              <Plus size={20} />
              添加通行密钥
            </button>
          ) : (
            <p className="login-devices__notice">当前环境暂不支持添加通行密钥。</p>
          )}
          <p className="login-devices__notice">
            通行密钥可能通过密码管理工具同步到其他设备。请仅在你信任的设备上添加。
          </p>
        </>
      )}
      {action && (
        <PasskeySheet
          key={action.type}
          busy={busy}
          onClose={close}
          error={error}
          title={
            action.type === 'menu'
              ? action.key.name
              : action.type === 'add'
                ? '添加通行密钥'
                : action.type === 'rename'
                  ? '重命名'
                  : '删除此通行密钥？'
          }
        >
          {action.type === 'menu' ? (
            <>
              <button onClick={() => setAction({ ...action, type: 'rename' })}>重命名</button>
              <button className="passkey-delete" onClick={() => setAction({ ...action, type: 'delete' })}>
                删除通行密钥
              </button>
            </>
          ) : (
            <form onSubmit={submit}>
              {action.type === 'delete' && (
                <p>
                  删除后，“{action.key.name}
                  ”将无法用于登录。你仍可使用邮箱密码登录。密码管理工具中的副本需自行移除。
                </p>
              )}
              {action.type === 'add' && <p>请按系统提示选择保存位置并完成身份验证。</p>}
              {action.type === 'rename' ? (
                <input
                  name="name"
                  aria-label="通行密钥名称"
                  required
                  pattern=".*\S.*"
                  maxLength={40}
                  defaultValue={action.key.name}
                />
              ) : (
                data?.requiresPassword && (
                  <input
                    name="password"
                    aria-label="当前登录密码"
                    placeholder="请验证当前登录密码"
                    type="password"
                    autoComplete="current-password"
                    required
                  />
                )
              )}
              <button disabled={busy} className={action.type === 'delete' ? 'passkey-delete' : 'passkey-primary'}>
                {busy
                  ? '处理中…'
                  : action.type === 'delete'
                    ? '确认删除'
                    : action.type === 'rename'
                      ? '保存'
                      : '继续创建'}
              </button>
            </form>
          )}
        </PasskeySheet>
      )}
    </main>
  )
}
