import type { Response } from 'express'
import type { DataSource, EntityManager } from 'typeorm'
import { ExportService } from './export.service'
import type { LedgerService } from './ledger.service'

const query = {
  ledgerId: '2',
  startTime: '2024-01-01T00:00:00Z',
  endTime: '2025-01-01T00:00:00Z',
}

function setup(total: number) {
  const findOne = jest.fn().mockResolvedValue({ id: '2', name: '家庭' })
  const manager = { getRepository: () => ({ findOne }) }
  const dataSource = {
    manager,
    transaction: (
      _isolation: string,
      run: (manager: EntityManager) => Promise<void>,
    ) => run(manager as unknown as EntityManager),
  }
  const transactionQuery = jest
    .fn()
    .mockReturnValue({ getCount: () => Promise.resolve(total) })
  const service = new ExportService(
    { transactionQuery } as unknown as LedgerService,
    dataSource as unknown as DataSource,
  )
  return { service, findOne, transactionQuery }
}

it('接受完整闰年并按用户和账本预览', async () => {
  const { service, findOne, transactionQuery } = setup(50000)
  await expect(service.preview(1, query, '2')).resolves.toEqual({
    total: 50000,
  })
  expect(findOne).toHaveBeenCalledWith({ where: { userId: 1, id: '2' } })
  expect(transactionQuery).toHaveBeenCalledWith(
    expect.anything(),
    1,
    query,
    '2',
  )
})

it('拒绝并发和超限导出，失败后释放用户占用', async () => {
  const { service } = setup(50001)
  const run = () => service.download(1, query, {} as Response, 'xlsx')
  const first = run()
  await expect(run()).rejects.toThrow('已有导出任务')
  await expect(first).rejects.toThrow('50000')
  await expect(run()).rejects.toThrow('50000')
})

it('无数据或金额条件错误时不开始下载', async () => {
  const { service } = setup(0)
  await expect(
    service.download(1, query, {} as Response, 'xlsx'),
  ).rejects.toThrow('暂无流水')
  await expect(
    service.preview(1, { ...query, minAmount: '100', maxAmount: '90' }, '2'),
  ).rejects.toThrow('最低金额')
})
