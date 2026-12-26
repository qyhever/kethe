import { recordLogin } from './record-login'
import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Req,
} from '@nestjs/common'
import {
  ApiBearerAuth,
  ApiHeader,
  ApiOperation,
  ApiTags,
} from '@nestjs/swagger'
import type {
  AuthenticationResponseJSON,
  RegistrationResponseJSON,
} from '@simplewebauthn/server'
import { Public } from '../common/decorators/public.decorator'
import type { RequestWithContext } from '../common/types/request-with-context'
import { AuthService } from './auth.service'
import { PasskeyService } from './passkey.service'
import {
  PasskeyNameDto,
  PasskeyPasswordDto,
  PasskeyResponseDto,
} from './dto/passkey.dto'

@ApiTags('通行密钥')
@Controller('auth/passkeys')
export class PasskeyController {
  constructor(
    private readonly keys: PasskeyService,
    private readonly auth: AuthService,
  ) {}

  @Public()
  @Post('login/options')
  @HttpCode(200)
  @ApiOperation({ summary: '获取免邮箱登录挑战' })
  loginOptions() {
    return this.keys.loginOptions()
  }

  @Public()
  @Post('login')
  @ApiHeader({ name: 'X-Device-Model', required: false, example: 'iPhone16,1' })
  @HttpCode(200)
  @ApiOperation({ summary: '验证通行密钥并创建登录会话' })
  async login(
    @Body() dto: PasskeyResponseDto<AuthenticationResponseJSON>,
    @Req() req: RequestWithContext,
  ) {
    const user = await this.keys.authenticate(dto)
    const tokens = await this.auth.createLoginSession(
      user.id,
      req.get('user-agent'),
      req.get('x-device-model'),
    )
    recordLogin(this.auth, user.email, req)
    return tokens
  }

  @Get()
  @ApiBearerAuth()
  @ApiOperation({ summary: '查看当前账号的通行密钥' })
  list(@Req() req: RequestWithContext) {
    return this.keys.list(req.user!)
  }

  @Post('register/options')
  @ApiBearerAuth()
  @ApiOperation({ summary: '验证身份并获取添加挑战' })
  options(@Req() req: RequestWithContext, @Body() dto: PasskeyPasswordDto) {
    return this.keys.registrationOptions(req.user!, dto.password)
  }

  @Post('register')
  @ApiBearerAuth()
  @ApiOperation({ summary: '绑定通行密钥' })
  register(
    @Req() req: RequestWithContext,
    @Body() dto: PasskeyResponseDto<RegistrationResponseJSON>,
  ) {
    return this.keys.register(req.user!, dto)
  }

  @Patch(':id')
  @ApiBearerAuth()
  @ApiOperation({ summary: '重命名通行密钥' })
  rename(
    @Req() req: RequestWithContext,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: PasskeyNameDto,
  ) {
    return this.keys.rename(req.user!.id, id, dto.name)
  }

  @Delete(':id')
  @ApiBearerAuth()
  @ApiOperation({ summary: '移除通行密钥' })
  remove(
    @Req() req: RequestWithContext,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: PasskeyPasswordDto,
  ) {
    return this.keys.remove(req.user!, id, dto.password)
  }
}
