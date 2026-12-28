import ExcelJS from 'exceljs'
import type { Writable } from 'node:stream'
import { finished, pipeline } from 'node:stream/promises'

type Row = Record<string, string | Date | number | null>
type Source = AsyncIterable<Row>

const headers = [
  '记账日期',
  '记账时间',
  '流水类型',
  '金额',
  '币种',
  '一级分类',
  '二级分类',
  '账户',
  '转入账户',
  '成员',
  '商家',
  '消费项目',
  '备注',
  '账本',
  '创建时间',
  '流水ID',
]
const legacyHeaders =
  '流水ID,类型,金额最小单位,币种,一级分类,二级分类,账户,目标账户,备注,记账时间,时间精度,创建时间'

function shanghai(date: Date) {
  return new Date(date.getTime() + 8 * 3600000)
    .toISOString()
    .slice(0, 19)
    .replace('T', ' ')
}

function cells(row: Row, ledger: string, legacy = false) {
  const type = ['', '支出', '收入', '转账'][Number(row.transactionType)]
  const category = [
    row.parentCategoryName ?? row.categoryName,
    row.parentCategoryName ? row.categoryName : '',
  ]
  const date = new Date(row.transactionTime!)
  const created = new Date(row.createdAt!)
  const local = shanghai(date)
  const day = local.slice(0, 10)
  const dateOnly = Number(row.timePrecision) === 1
  if (legacy)
    return [
      row.id,
      type,
      row.amount,
      row.currency,
      ...category,
      row.accountName,
      row.targetAccountName,
      row.remark,
      dateOnly ? day : date.toISOString(),
      dateOnly ? '仅日期' : '日期和时刻',
      created.toISOString(),
    ]
  const cents = String(row.amount).padStart(3, '0')
  const amount = cents.slice(0, -2) + '.' + cents.slice(-2)
  return [
    day,
    dateOnly ? '' : local.slice(11),
    type,
    amount,
    row.currency,
    ...category,
    row.accountName,
    row.targetAccountName,
    row.memberName,
    row.merchantName,
    row.expenseProjectName,
    row.remark,
    ledger,
    shanghai(created),
    String(row.id),
  ]
}

function csvCell(value: Row[string]) {
  const text = String(value ?? '')
  const prefix = /^[\s]*[=+@\-＝＋＠－]|^[\t\r\n]/u.test(text) ? "'" : ''
  return '"' + prefix + text.replaceAll('"', '""') + '"'
}

export function writeCsv(
  rows: Source,
  output: Writable,
  ledger: string,
  legacy: boolean,
) {
  async function* lines() {
    yield '\ufeff' + (legacy ? legacyHeaders : headers.join(',')) + '\r\n'
    for await (const row of rows)
      yield cells(row, ledger, legacy).map(csvCell).join(',') + '\r\n'
  }
  return pipeline(lines(), output)
}

export async function writeExcel(
  rows: Source,
  output: Writable,
  ledger: string,
) {
  const book = new ExcelJS.stream.xlsx.WorkbookWriter({
    stream: output,
    useStyles: true,
    // ExcelJS 4.4's deflater produces invalid ZIP checksums on Node 24.18.
    zip: { store: true },
  })
  const sheet = book.addWorksheet('流水明细', {
    views: [{ state: 'frozen', ySplit: 1 }],
  })
  const widths = [15, 12, 12, 18, 9, 16, 16, 20, 20, 14, 20, 20, 36, 18, 23, 24]
  sheet.columns = headers.map((header, i) => ({ header, width: widths[i] }))
  sheet.autoFilter = 'A1:P1'
  const head = sheet.getRow(1)
  head.font = { bold: true, color: { argb: 'FFFFFFFF' } }
  head.fill = {
    type: 'pattern',
    pattern: 'solid',
    fgColor: { argb: 'FF176BF3' },
  }
  head.commit()
  for await (const row of rows) {
    const values = cells(row, ledger)
    // Excel retains only 15 significant digits. Preserve larger amounts as text.
    if (String(row.amount).length <= 15) values[3] = Number(values[3])
    const line = sheet.addRow(values)
    line.getCell(4).numFmt = '#,##0.00'
    line.getCell(13).alignment = { wrapText: true }
    if (Number(row.transactionType) !== 3)
      line.getCell(3).font = {
        color: {
          argb: Number(row.transactionType) === 1 ? 'FF1D1D1F' : 'FF176BF3',
        },
      }
    line.commit()
  }
  // ExcelJS waits only for finish/error. Also observe early client disconnects.
  await Promise.race([
    finished(output, { readable: false, cleanup: true }),
    book.commit(),
  ])
}
