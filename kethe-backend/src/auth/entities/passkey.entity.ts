import { Column, Entity, PrimaryColumn } from 'typeorm'

@Entity({ name: 'auth_passkeys', synchronize: false })
export class Passkey {
  @PrimaryColumn({ type: 'char', length: 36 })
  id: string

  @Column({ name: 'user_id', type: 'int' })
  userId: number

  @Column({ name: 'user_handle', length: 64 })
  userHandle: string

  @Column({ name: 'credential_id', length: 1400 })
  credentialId: string

  @Column({ name: 'public_key', type: 'text' })
  publicKey: string

  @Column({ name: 'sign_count', type: 'int', unsigned: true })
  counter: number

  @Column({ length: 40 })
  name: string

  @Column({ name: 'created_at', type: 'datetime' })
  createdAt: Date

  @Column({ name: 'last_used_at', type: 'datetime', nullable: true })
  lastUsedAt: Date | null
}

@Entity({ name: 'auth_passkey_challenges', synchronize: false })
export class PasskeyChallenge {
  @PrimaryColumn({ length: 128 })
  challenge: string

  @Column({ length: 100 })
  scope: string

  @Column({ name: 'user_handle', type: 'varchar', length: 64, nullable: true })
  userHandle: string | null

  @Column({ name: 'expires_at', type: 'datetime' })
  expiresAt: Date
}
