import {
  Column,
  CreateDateColumn,
  Entity,
  PrimaryGeneratedColumn,
  UpdateDateColumn,
} from 'typeorm'

import {
  STANDARD_LEDGER_TEMPLATE,
  type LedgerTemplateId,
} from '../ledger-templates'

export const DEFAULT_LEDGER_KEY = 'default'
export const DEFAULT_LEDGER_NAME = '默认账本'

@Entity({ name: 'ledgers', synchronize: false })
export class PersonalLedger {
  @PrimaryGeneratedColumn({ type: 'bigint', unsigned: true })
  id!: string

  @Column({ type: 'int' })
  userId!: number

  @Column({ type: 'varchar', length: 32 })
  name!: string

  @Column({ type: 'varchar', length: 16, nullable: true })
  systemKey!: string | null

  @Column({ type: 'varchar', length: 16, default: STANDARD_LEDGER_TEMPLATE })
  templateId!: LedgerTemplateId

  @Column({ type: 'boolean', default: false })
  isArchived!: boolean

  @CreateDateColumn({ type: 'datetime', precision: 3 })
  createdAt!: Date

  @UpdateDateColumn({ type: 'datetime', precision: 3 })
  updatedAt!: Date
}
