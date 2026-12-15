import {
  type EnvironmentVariables,
  environmentValidationSchema,
} from './environment.validation'

const requiredEnvironment = {
  DB_DATABASE: 'kethe',
  DB_HOST: '127.0.0.1',
  DB_PORT: '3306',
  DB_USERNAME: 'root',
  DB_PASSWORD: 'root123',
  JWT_SECRET: 'testsecret',
  JWT_ACCESS_EXPIRE: '600s',
  JWT_REFRESH_EXPIRE: '72h',
  JWT_ISSUER: 'kethe',
  LOG_DIRNAME: 'logs',
  LOG_FILENAME: 'application-%DATE%.log',
  LOG_DATE_PATTERN: 'YYYY-MM-DD',
  LOG_MAX_SIZE: '1m',
  LOG_MAX_FILES: '30d',
  POSTAL_SMTP_SERVER: 'smtp.example.com',
  POSTAL_FROM_EMAIL: 'no-reply@example.com',
  POSTAL_FROM_PASS: 'smtp-password',
  POSTAL_FROM_NAME: 'Kethe',
  EMAIL_VERIFICATION_SECRET: 'a-secure-test-secret-with-32-characters',
  ATTACH_VIEW_BASE_URL: 'http://localhost:6308/public/uploads',
  ATTACH_UPLOAD_DIR_PATH: './public/uploads',
  ATTACH_VIEW_LARGE_FILE_BASE_URL: 'http://localhost:6308/public/larges',
  ATTACH_UPLOAD_LARGE_FILE_PATH: './public/larges',
  ATTACH_CHUNK_DIR_PATH: './public/chunks',
  ATTACH_CHUNK_DIR_SALT: 'kethe-test-chunk-salt',
  WX_WORK_WEBHOOK_SEND_URL: 'https://qyapi.weixin.qq.com/cgi-bin/webhook/send',
  WX_WORK_WEBHOOK_SEND_KEY: 'webhook-test-key',
}

describe('environmentValidationSchema', () => {
  it('should provide defaults and convert PORT to a number', () => {
    const result = environmentValidationSchema.validate({
      ...requiredEnvironment,
      PORT: '8301',
    })
    const value = result.value as EnvironmentVariables

    expect(result.error).toBeUndefined()
    expect(value).toMatchObject({
      NODE_ENV: 'development',
      PORT: 8301,
      DB_TYPE: 'mysql',
      DB_DATABASE: 'kethe',
      DB_HOST: '127.0.0.1',
      DB_PORT: 3306,
      DB_USERNAME: 'root',
      DB_PASSWORD: 'root123',
      DB_SYNC: false,
      JWT_SECRET: 'testsecret',
      JWT_ACCESS_EXPIRE: '600s',
      JWT_REFRESH_EXPIRE: '72h',
      JWT_ISSUER: 'kethe',
      BCRYPT_ROUNDS: 10,
      LOG_FILE_ENABLED: false,
      POSTAL_SMTP_PORT: 465,
      POSTAL_SMTP_TIMEOUT_MS: 10000,
    })
  })

  it('should reject an invalid PORT', () => {
    const { error } = environmentValidationSchema.validate({
      ...requiredEnvironment,
      PORT: 'invalid',
    })

    expect(error).toBeDefined()
  })

  it('should convert database values to their declared types', () => {
    const result = environmentValidationSchema.validate({
      ...requiredEnvironment,
      DB_PORT: '3307',
      DB_SYNC: 'true',
    })
    const value = result.value as EnvironmentVariables

    expect(result.error).toBeUndefined()
    expect(value.DB_PORT).toBe(3307)
    expect(value.DB_SYNC).toBe(true)
  })

  it('should convert LOG_FILE_ENABLED to a boolean', () => {
    const result = environmentValidationSchema.validate({
      ...requiredEnvironment,
      LOG_FILE_ENABLED: 'false',
    })
    const value = result.value as EnvironmentVariables

    expect(result.error).toBeUndefined()
    expect(value.LOG_FILE_ENABLED).toBe(false)
  })

  it('should convert POSTAL_SMTP_PORT to a number', () => {
    const result = environmentValidationSchema.validate({
      ...requiredEnvironment,
      POSTAL_SMTP_PORT: '587',
    })
    const value = result.value as EnvironmentVariables

    expect(result.error).toBeUndefined()
    expect(value.POSTAL_SMTP_PORT).toBe(587)
  })

  it('should convert POSTAL_SMTP_TIMEOUT_MS to a number', () => {
    const result = environmentValidationSchema.validate({
      ...requiredEnvironment,
      POSTAL_SMTP_TIMEOUT_MS: '5000',
    })
    const value = result.value as EnvironmentVariables

    expect(result.error).toBeUndefined()
    expect(value.POSTAL_SMTP_TIMEOUT_MS).toBe(5000)
  })

  it.each(['999', '60001', 'invalid'])(
    'should reject an invalid POSTAL_SMTP_TIMEOUT_MS value: %s',
    (timeout) => {
      const { error } = environmentValidationSchema.validate({
        ...requiredEnvironment,
        POSTAL_SMTP_TIMEOUT_MS: timeout,
      })

      expect(error).toBeDefined()
    },
  )

  it('should reject a short EMAIL_VERIFICATION_SECRET', () => {
    const { error } = environmentValidationSchema.validate({
      ...requiredEnvironment,
      EMAIL_VERIFICATION_SECRET: 'too-short',
    })

    expect(error).toBeDefined()
  })

  it.each(['WX_WORK_WEBHOOK_SEND_URL', 'WX_WORK_WEBHOOK_SEND_KEY'] as const)(
    'should require %s',
    (key) => {
      const environment = { ...requiredEnvironment }
      delete environment[key]

      const { error } = environmentValidationSchema.validate(environment)

      expect(error).toBeDefined()
    },
  )

  it.each(['not-a-url', 'http://qyapi.weixin.qq.com/cgi-bin/webhook/send'])(
    'should reject an invalid or non-HTTPS webhook URL: %s',
    (url) => {
      const { error } = environmentValidationSchema.validate({
        ...requiredEnvironment,
        WX_WORK_WEBHOOK_SEND_URL: url,
      })

      expect(error).toBeDefined()
    },
  )

  it('should reject an empty webhook key', () => {
    const { error } = environmentValidationSchema.validate({
      ...requiredEnvironment,
      WX_WORK_WEBHOOK_SEND_KEY: '   ',
    })

    expect(error).toBeDefined()
  })

  it('should convert BCRYPT_ROUNDS to a number', () => {
    const result = environmentValidationSchema.validate({
      ...requiredEnvironment,
      BCRYPT_ROUNDS: '12',
    })
    const value = result.value as EnvironmentVariables

    expect(result.error).toBeUndefined()
    expect(value.BCRYPT_ROUNDS).toBe(12)
  })

  it.each(['9', '16', 'invalid'])(
    'should reject an invalid BCRYPT_ROUNDS value: %s',
    (bcryptRounds) => {
      const { error } = environmentValidationSchema.validate({
        ...requiredEnvironment,
        BCRYPT_ROUNDS: bcryptRounds,
      })

      expect(error).toBeDefined()
    },
  )
})

describe('PASSKEY_ORIGIN', () => {
  it.each(['http://localhost:5173', 'https://app.example.org'])(
    'allows %s',
    (origin) => {
      expect(
        environmentValidationSchema.validate({
          ...requiredEnvironment,
          PASSKEY_ORIGIN: origin,
        }).error,
      ).toBeUndefined()
    },
  )
  it.each([
    'http://app.example.org',
    'https://app.example.org/api',
    'https://app.example.org/',
  ])('rejects %s', (origin) => {
    expect(
      environmentValidationSchema.validate({
        ...requiredEnvironment,
        PASSKEY_ORIGIN: origin,
      }).error,
    ).toBeDefined()
  })
})
