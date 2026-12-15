import { IsBoolean, IsIn, IsString, ValidateIf } from 'class-validator'
import { LEDGER_TEMPLATE_IDS, type LedgerTemplateId } from '../ledger-templates'

export class LedgerQueryDto {
  @ValidateIf((_, value) => value !== undefined)
  @IsString()
  ledgerId?: string
}

export class CreatePersonalLedgerDto {
  @IsString()
  name!: string

  @IsIn(LEDGER_TEMPLATE_IDS, { message: '请选择有效的账本模板' })
  templateId!: LedgerTemplateId
}

export class UpdatePersonalLedgerDto {
  @ValidateIf((_, value) => value !== undefined)
  @IsString()
  name?: string

  @ValidateIf((_, value) => value !== undefined)
  @IsBoolean()
  isArchived?: boolean
}
