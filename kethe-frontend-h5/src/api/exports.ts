import { get, post } from '../utils/request'
import type { TransactionQuery } from './types'

export type ExportFormat = 'xlsx' | 'csv'

export function previewExport(
  ledgerId: string,
  query: TransactionQuery,
  signal: AbortSignal,
) {
  return post<{ total: number }>('/exports/transactions/preview', query, {
    params: { ledgerId },
    signal,
  })
}

export async function downloadExport(
  ledgerId: string,
  query: TransactionQuery,
  format: ExportFormat,
  signal: AbortSignal,
) {
  const blob = await get<Blob>(
    '/exports/transactions.' + format,
    { ...query, ledgerId, template: '2' },
    { signal, timeout: 120000, responseType: 'blob' },
  )
  const valid =
    blob instanceof Blob &&
    (format === 'csv'
      ? blob.type.startsWith('text/csv') &&
        (await blob.slice(-2).text()) === '\r\n' &&
        (await blob.slice(0, 64).text()).startsWith(
          '记账日期,记账时间,流水类型,',
        )
      : blob.type ===
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' &&
        (await blob.slice(0, 4).text()) === 'PK\x03\x04' &&
        (await blob.slice(-22, -18).text()) === 'PK\x05\x06')
  if (!valid) throw new Error('文件格式异常，请重试')
  return blob
}
