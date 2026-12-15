import { useEffect, useState } from 'react'
import { fetchPasskeys } from '../api/passkeys'
import { SettingsHeader } from '../components/SettingsHeader'
import { ChevronRight, KeyRound, LockKeyhole, MonitorSmartphone, ShieldCheck } from 'lucide-react'
import type { LucideIcon } from 'lucide-react'
import { Link } from 'react-router-dom'
import './SettingsPage.css'

interface SettingsMenuItem {
  label: string
  description: string
  to: string
  status?: string
  icon: LucideIcon
}

interface SettingsMenuPageProps {
  title: string
  backTo: string
  backLabel: string
  items: SettingsMenuItem[]
}

function SettingsMenuPage({ title, backTo, backLabel, items }: SettingsMenuPageProps) {
  return (
    <main className="settings-page settings-layout" aria-labelledby="settings-title">
      <SettingsHeader title={title} titleId="settings-title" backTo={backTo} backLabel={backLabel} />
      <nav className="settings-page__menu" aria-label={title}>
        {items.map(({ label, description, to, status, icon: Icon }) => (
          <Link className="settings-page__item" to={to} key={to}>
            <span className="settings-page__icon"><Icon aria-hidden="true" size={23} /></span>
            <span className="settings-page__copy">
              <strong>{label}</strong>
              <span>{description}</span>
            </span>
            {status && <small>{status}</small>}
            <ChevronRight aria-hidden="true" size={21} />
          </Link>
        ))}
      </nav>
    </main>
  )
}

export function SettingsPage() {
  return (
    <SettingsMenuPage
      title="设置"
      backTo="/profile"
      backLabel="返回我的页面"
      items={[{
        label: '账号与安全',
        description: '管理登录账号与密码安全',
        to: '/profile/settings/security',
        icon: ShieldCheck,
      }]}
    />
  )
}

export function AccountSecurityPage() {
  const [count, setCount] = useState<number>()
  useEffect(() => {
    const controller = new AbortController()
    fetchPasskeys(controller.signal).then(({ items }) => setCount(items.length)).catch(() => {})
    return () => controller.abort()
  }, [])

  return (
    <SettingsMenuPage
      title="账号与安全"
      backTo="/profile/settings"
      backLabel="返回设置"
      items={[
        {
          label: '通行密钥',
          description: '使用面容、指纹或锁屏密码登录',
          status: count === undefined ? undefined : count ? `已添加 ${count} 个` : '未添加',
          to: '/profile/settings/security/passkeys',
          icon: KeyRound,
        },
        {
          label: '重置密码',
          description: '通过绑定邮箱验证码重置密码',
          to: '/profile/settings/security/reset-password',
          icon: LockKeyhole,
        },
        {
          label: '登录设备',
          description: '查看和退出已登录的设备',
          to: '/profile/settings/security/devices',
          icon: MonitorSmartphone,
        },
      ]}
    />
  )
}
