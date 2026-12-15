import { LEDGER_TEMPLATES } from '../ledger/ledger-templates'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { sanitizeSvg } from './sanitize-svg'

describe('图标迁移种子完整性', () => {
  const migration = readFileSync(
    resolve(__dirname, '../../sql/2026-10-26-unify-business-icons.sql'),
    'utf8',
  ).replace(/\r\n/g, '\n')
  const init = readFileSync(
    resolve(__dirname, '../../sql/init.sql'),
    'utf8',
  ).replace(/\r\n/g, '\n')
  const categoryMigration = readFileSync(
    resolve(__dirname, '../../sql/2026-12-15-ledger-category-icons.sql'),
    'utf8',
  ).replace(/\r\n/g, '\n')
  it('全新初始化包含统一图标迁移和专项分类图标', () => {
    expect(init).toContain(migration.trim())
    expect(init).toContain(
      categoryMigration.slice(categoryMigration.indexOf('-- 专项账本')).trim(),
    )
  })
  it('专项账本各级分类都有可用的图标资源和分类选项', () => {
    const keys = new Set(
      [
        ...init.matchAll(
          /^\s*\('([\w-]+)',\s*'[^']+',\s*(?:'[^']+',\s*)?'<svg/gm,
        ),
      ].map((match) => match[1]),
    )
    const resources = [
      ...categoryMigration.matchAll(
        /\('category:([\w-]+)', '[^']+', '(<svg.*?<\/svg>)'/g,
      ),
    ]
    const options = [...categoryMigration.matchAll(/SELECT '([\w-]+)'/g)]
      .map((match) => match[1])
      .filter((key) => key !== 'category')
    expect(resources.length).toBeGreaterThan(0)
    expect(resources.map((match) => match[1])).toEqual(options)
    for (const [, key, svg] of resources) {
      expect(keys.has(key)).toBe(false)
      keys.add(key)
      expect(sanitizeSvg(svg)).toMatch(
        /viewBox="0 0 24 24"[^>]*><(path|rect|circle|ellipse|line|polyline|polygon)\b/,
      )
    }
    for (const [id, template] of Object.entries(LEDGER_TEMPLATES)) {
      if (id === 'standard') continue
      const items = [
        ...template.incomes,
        ...template.expenses.flatMap((item) => [item, ...item.children]),
      ]
      expect(
        items.filter((item) => !item.iconKey || !keys.has(item.iconKey)),
      ).toEqual([])
    }
  })
  it('完整导入四类图标，且每个资源都有场景选项', () => {
    const resources = [
      ...migration.matchAll(
        /INSERT IGNORE INTO icon_resources .* VALUES \('([^']+)'/g,
      ),
    ].map((match) => match[1])
    expect(new Set(resources).size).toBe(resources.length)
    for (const [scene, count] of [
      ['account', 12],
      ['member', 9],
      ['expense-project', 8],
      ['merchant', 8],
    ] as const) {
      expect(
        resources.filter((key) => key.startsWith(scene + ':')),
      ).toHaveLength(count)
    }
    for (const resource of resources)
      expect(migration).toContain(`WHERE resourceKey='${resource}'`)
  })
  it('所有内置 SVG 在清洗后保留可见绘图，且使用 viewBox', () => {
    const images = [...migration.matchAll(/'(<svg[\s\S]*?<\/svg>)'/g)].map(
      (match) => match[1].replace(/''/g, "'"),
    )
    expect(images).toHaveLength(54)
    for (const svg of images) {
      const sanitized = sanitizeSvg(svg)
      expect(sanitized).toContain('viewBox=')
      expect(sanitized).toMatch(
        /<(path|rect|circle|ellipse|line|polyline|polygon)\b/,
      )
    }
  })
})
