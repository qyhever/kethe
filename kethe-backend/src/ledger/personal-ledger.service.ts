import { DefaultUserDataService } from '../user/default-user-data.service'
import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common'
import { DataSource, EntityManager, QueryFailedError } from 'typeorm'
import { PositiveBigIntIdPipe } from '../common/pipes/positive-bigint-id.pipe'
import { UpdatePersonalLedgerDto } from './dto/personal-ledger.dto'
import {
  DEFAULT_LEDGER_KEY,
  PersonalLedger,
} from './entities/personal-ledger.entity'

import { LEDGER_TEMPLATES, type LedgerTemplateId } from './ledger-templates'

const idPipe = new PositiveBigIntIdPipe()

export async function resolveLedger(
  manager: EntityManager,
  userId: number,
  ledgerId?: string,
  lock = false,
) {
  const where =
    ledgerId === undefined
      ? { userId, systemKey: DEFAULT_LEDGER_KEY }
      : { userId, id: idPipe.transform(ledgerId) }
  const ledger = await manager.getRepository(PersonalLedger).findOne({
    where,
    ...(lock ? { lock: { mode: 'pessimistic_write' } } : {}),
  })
  if (!ledger) throw new NotFoundException('账本不存在')
  return ledger
}

export function ensureWritableLedger(ledger: PersonalLedger) {
  if (ledger.isArchived) throw new ConflictException('归档账本仅可查看')
}

export async function resolveLedgerId(
  manager: EntityManager,
  userId: number,
  ledgerId?: string,
) {
  return String((await resolveLedger(manager, userId, ledgerId)).id)
}

export async function resolveWritableLedgerId(
  manager: EntityManager,
  userId: number,
  requestedLedgerId?: string,
) {
  const ledger = await resolveLedger(manager, userId, requestedLedgerId, true)
  ensureWritableLedger(ledger)
  return String(ledger.id)
}

function view(ledger: PersonalLedger) {
  return {
    id: String(ledger.id),
    name: ledger.name,
    templateId: ledger.templateId,
    isDefault: ledger.systemKey === DEFAULT_LEDGER_KEY,
    isArchived: ledger.isArchived,
  }
}

function ledgerName(value: string) {
  const name = value.trim()
  if (!name || [...name].length > 32)
    throw new BadRequestException('账本名称须为 1 至 32 个字符')
  return name
}

async function saveLedger(manager: EntityManager, ledger: PersonalLedger) {
  try {
    return view(await manager.getRepository(PersonalLedger).save(ledger))
  } catch (error) {
    if (
      error instanceof QueryFailedError &&
      (error.driverError as { code?: string }).code === 'ER_DUP_ENTRY'
    )
      throw new ConflictException('账本名称已存在')
    throw error
  }
}

@Injectable()
export class PersonalLedgerService {
  constructor(
    private readonly dataSource: DataSource,
    private readonly defaults: DefaultUserDataService,
  ) {}

  async list(userId: number) {
    const items = await this.dataSource.getRepository(PersonalLedger).find({
      where: { userId },
      order: { isArchived: 'ASC', id: 'ASC' },
    })
    return items.map(view)
  }

  listTemplates() {
    return Object.entries(LEDGER_TEMPLATES).map(
      ([id, { name, description }]) => ({ id, name, description }),
    )
  }

  create(userId: number, value: string, templateId: LedgerTemplateId) {
    const name = ledgerName(value)
    return this.dataSource.transaction(async (manager) => {
      const ledger = manager.getRepository(PersonalLedger).create({
        userId,
        name,
        systemKey: null,
        templateId,
        isArchived: false,
      })
      const result = await saveLedger(manager, ledger)
      await this.defaults.initializeLedger(
        userId,
        result.id,
        manager,
        templateId,
      )
      return result
    })
  }

  update(userId: number, id: string, dto: UpdatePersonalLedgerDto) {
    return this.dataSource.transaction(async (manager) => {
      const ledger = await resolveLedger(manager, userId, id, true)
      if (dto.isArchived && ledger.systemKey === DEFAULT_LEDGER_KEY)
        throw new ConflictException('默认账本不能归档')
      if (dto.name !== undefined) ledger.name = ledgerName(dto.name)
      if (dto.isArchived !== undefined) ledger.isArchived = dto.isArchived
      return saveLedger(manager, ledger)
    })
  }
}
