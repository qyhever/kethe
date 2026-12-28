import ExcelJS from 'exceljs'
import { PassThrough, Readable } from 'node:stream'
import { buffer } from 'node:stream/consumers'
import { writeCsv, writeExcel } from './transaction-export'

const row = {
  id: '1000000000000000001',
  amount: '2850',
  currency: 'CNY',
  transactionType: 1,
  transactionTime: new Date('2024-02-29T16:00:01Z'),
  createdAt: new Date('2024-03-01T11:00:00Z'),
  categoryName: '午餐',
  parentCategoryName: '餐饮',
  accountName: '现金',
  memberName: '本人',
  merchantName: '商家',
  expenseProjectName: '出行',
  remark: '=1+2,"备注"\n下一行',
}

async function render(format: 'xlsx' | 'csv' | 'legacy') {
  const rows = Readable.from([
    row,
    { ...row, timePrecision: 1, amount: '1000000000000000001' },
  ])
  const stream = new PassThrough()
  const bytes = buffer(stream)
  if (format === 'xlsx') await writeExcel(rows, stream, '日常')
  else await writeCsv(rows, stream, '日常', format === 'legacy')
  return bytes
}

it('生成可读取的流水明细，保留大额金额和流水 ID 的精度', async () => {
  const book = new ExcelJS.Workbook()
  await book.xlsx.load(await render('xlsx'))
  const sheet = book.getWorksheet('流水明细')!
  expect(sheet.rowCount).toBe(3)
  expect(sheet.getCell('A2').value).toBe('2024-03-01')
  expect(sheet.getCell('B2').value).toBe('00:00:01')
  expect(sheet.getCell('D2').value).toBe(28.5)
  expect(sheet.getCell('M2').value).toBe(row.remark)
  expect(sheet.getCell('P2').value).toBe(row.id)
  expect(sheet.getCell('B3').value).toBeNull()
  expect(sheet.getCell('D3').value).toBe('10000000000000000.01')
})

it('新版 CSV 转义公式、引号、换行，并保留旧版表头与分单位', async () => {
  const csv = (await render('csv')).toString()
  expect(csv.startsWith('\ufeff记账日期,记账时间,流水类型,')).toBe(true)
  expect(csv).toContain('"支出","28.50","CNY","餐饮","午餐"')
  expect(csv).toContain('"本人","商家","出行","\'=1+2,""备注""\n下一行","日常"')
  const legacy = (await render('legacy')).toString()
  expect(legacy.startsWith('\ufeff流水ID,类型,金额最小单位,币种,')).toBe(true)
  expect(legacy).toContain('"支出","2850"')
})
