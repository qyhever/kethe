import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Transform } from 'class-transformer'
import {
  IsNotEmpty,
  IsObject,
  IsOptional,
  IsString,
  Length,
  Matches,
} from 'class-validator'
import type {
  AuthenticationResponseJSON,
  RegistrationResponseJSON,
} from '@simplewebauthn/server'

export class PasskeyPasswordDto {
  @ApiPropertyOptional({ description: '当前会话登录已满 5 分钟时必填' })
  @IsOptional()
  @IsString()
  @IsNotEmpty()
  password?: string
}

export class PasskeyNameDto {
  @ApiProperty({ maxLength: 40 })
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() : value,
  )
  @IsString()
  @Length(1, 40)
  name: string
}

export class PasskeyResponseDto<
  T extends AuthenticationResponseJSON | RegistrationResponseJSON,
> {
  @ApiProperty({ description: '对应 options 返回的 challenge' })
  @Matches(/^[A-Za-z0-9_-]{43}$/)
  challenge: string

  @ApiProperty({
    type: 'object',
    additionalProperties: true,
    description: '浏览器返回的 WebAuthn 凭据',
  })
  @IsObject()
  credential: T
}
