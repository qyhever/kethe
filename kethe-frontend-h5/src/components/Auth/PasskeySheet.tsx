import { useEffect, useRef, useState, type ReactNode } from 'react'
import { KeyRound } from 'lucide-react'
import { addPasskey, fetchPasskeys, passkeyError, supportsPasskeys } from '../../api/passkeys'
import { useAuthStore } from '../../stores/auth'
import { useToast } from '../Toast'
import './PasskeySheet.css'

interface SheetProps {
  title: string
  children: ReactNode
  cancelText?: string
  busy: boolean
  error?: string
  onClose: () => void
}

export function PasskeySheet({ title, children, busy, error, cancelText = '取消', onClose }: SheetProps) {
  const ref = useRef<HTMLDialogElement>(null)
  useEffect(() => {
    const dialog = ref.current!
    if (typeof dialog.showModal !== 'function') {
      dialog.setAttribute('open', '')
      return
    }
    dialog.showModal()
    return () => dialog.close()
  }, [])

  return (
    <dialog
      className="passkey-sheet"
      aria-label={title}
      ref={ref}
      onCancel={(event) => {
        event.preventDefault()
        if (!busy) onClose()
      }}
    >
      <h2>{title}</h2>
      {children}
      {error && <p role="alert">{error}</p>}
      <button type="button" disabled={busy} onClick={onClose}>
        {cancelText}
      </button>
    </dialog>
  )
}

export function PasskeySuggestion() {
  const userId = useAuthStore((state) => state.user?.id)
  const [open, setOpen] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const toast = useToast()
  const storageKey = 'kethe.passkey.remind.' + userId

  useEffect(() => {
    if (!userId || !supportsPasskeys) return
    try {
      if (Number(localStorage.getItem(storageKey)) > Date.now()) return
    } catch {
      /* 本地存储不可用时仍可添加 */
    }
    const controller = new AbortController()
    fetchPasskeys(controller.signal)
      .then(({ items, origin, requiresPassword }) => {
        if (!controller.signal.aborted && !items.length && origin === window.location.origin && !requiresPassword)
          setOpen(true)
      })
      .catch(() => {
        /* 引导失败不影响登录 */
      })
    return () => controller.abort()
  }, [storageKey, userId])

  const dismiss = () => {
    setOpen(false)
    try {
      localStorage.setItem(storageKey, String(Date.now() + 30 * 86400000))
    } catch {
      /* 仅关闭本次引导 */
    }
  }

  const create = async () => {
    setBusy(true)
    try {
      await addPasskey()
      setOpen(false)
      toast.success('通行密钥已创建，下次可直接使用')
    } catch (reason) {
      setError(passkeyError(reason) ?? '')
    } finally {
      setBusy(false)
    }
  }

  if (!open) return null
  return (
    <PasskeySheet title="下次登录，免输密码" busy={busy} error={error} cancelText="暂时不用" onClose={dismiss}>
      <p>创建通行密钥后，可使用面容、指纹或设备锁屏密码快速登录。请仅在你信任的设备上创建。</p>
      <button className="passkey-primary" disabled={busy} onClick={create}>
        <KeyRound size={20} />
        {busy ? '正在创建…' : '创建通行密钥'}
      </button>
    </PasskeySheet>
  )
}
