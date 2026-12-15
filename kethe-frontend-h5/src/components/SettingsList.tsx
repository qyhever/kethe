import type { CSSProperties, ReactNode } from 'react'
import { useIconStore } from '../stores/icons'
import { BusinessIcon } from './BusinessIcon'
import './SettingsList.css'

export function ListHeading({ title, count, children }: { title: string; count: number; children?: ReactNode }) {
  return <h2 className="list-heading">{title}<small>{count}</small>{children && <span>{children}</span>}</h2>
}

export function ListIcon({ scene, iconKey }: { scene: 'member' | 'merchant' | 'expense-project'; iconKey?: string | null }) {
  const color = useIconStore(state => state.items.find(item => item.scene === scene && item.iconKey === iconKey)?.color)
  return (
    <span className="list-icon" style={{ '--icon-color': color || 'var(--color-brand)' } as CSSProperties}>
      <BusinessIcon scene={scene} iconKey={iconKey} size={22} />
    </span>
  )
}
