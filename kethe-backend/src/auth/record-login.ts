import { Logger } from '@nestjs/common'
import type { RequestWithContext } from '../common/types/request-with-context'
import type { AuthService } from './auth.service'

const logger = new Logger('AuthController')
export function recordLogin(
  auth: AuthService,
  email: string,
  request: RequestWithContext,
) {
  const context = {
    email,
    event: 'user_login' as const,
    ip: request.ip,
    message: '用户登录成功',
    requestId: request.requestId,
    userAgent: request.get('user-agent'),
  }
  logger.log(context)
  void auth.notifyLoginSuccess(context)
}
