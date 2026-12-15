import { LedgerQueryDto } from './personal-ledger.dto'
import { PartialType } from '@nestjs/mapped-types'
import { Transform } from 'class-transformer'
import {
  IsBoolean,
  IsDateString,
  IsIn,
  IsOptional,
  IsString,
  Length,
  Matches,
  MaxLength,
  ValidateIf,
} from 'class-validator'
export class CreateExpenseProjectDto {
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() : value,
  )
  @IsString()
  @Length(1, 30)
  name!: string
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @IsString()
  @Length(1, 64)
  @Matches(/^[a-z0-9]+(?:-[a-z0-9]+)*$/)
  iconKey?: string
  @IsOptional()
  @Matches(/^\d{4}-\d{2}-\d{2}$/)
  @IsDateString({ strict: true })
  startDate?: string | null
  @IsOptional()
  @Matches(/^\d{4}-\d{2}-\d{2}$/)
  @IsDateString({ strict: true })
  endDate?: string | null
  @IsOptional() @IsString() @MaxLength(500) remark?: string | null
}
export class UpdateExpenseProjectDto extends PartialType(
  CreateExpenseProjectDto,
  { skipNullProperties: false },
) {
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @IsBoolean()
  isArchived?: boolean
}
export class ExpenseProjectQueryDto extends LedgerQueryDto {
  @IsOptional() @IsIn(['active', 'archived', 'all']) status?:
    'active' | 'archived' | 'all'
}
export class ExpenseProjectCategoriesDto extends LedgerQueryDto {
  @IsOptional() @Matches(/^[1-9]\d*$/) parentCategoryId?: string
}
