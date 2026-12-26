// iOS 17+ 硬件标识，参考 https://github.com/devicekit/DeviceKit/blob/master/Source/Device.generated.swift
const models = new Map<string, string>([
  ['iPhone11,2', 'iPhone XS'],
  ['iPhone11,4', 'iPhone XS Max'],
  ['iPhone11,6', 'iPhone XS Max'],
  ['iPhone11,8', 'iPhone XR'],
  ['iPhone12,1', 'iPhone 11'],
  ['iPhone12,3', 'iPhone 11 Pro'],
  ['iPhone12,5', 'iPhone 11 Pro Max'],
  ['iPhone12,8', 'iPhone SE (第 2 代)'],
  ['iPhone13,1', 'iPhone 12 mini'],
  ['iPhone13,2', 'iPhone 12'],
  ['iPhone13,3', 'iPhone 12 Pro'],
  ['iPhone13,4', 'iPhone 12 Pro Max'],
  ['iPhone14,2', 'iPhone 13 Pro'],
  ['iPhone14,3', 'iPhone 13 Pro Max'],
  ['iPhone14,4', 'iPhone 13 mini'],
  ['iPhone14,5', 'iPhone 13'],
  ['iPhone14,6', 'iPhone SE (第 3 代)'],
  ['iPhone14,7', 'iPhone 14'],
  ['iPhone14,8', 'iPhone 14 Plus'],
  ['iPhone15,2', 'iPhone 14 Pro'],
  ['iPhone15,3', 'iPhone 14 Pro Max'],
  ['iPhone15,4', 'iPhone 15'],
  ['iPhone15,5', 'iPhone 15 Plus'],
  ['iPhone16,1', 'iPhone 15 Pro'],
  ['iPhone16,2', 'iPhone 15 Pro Max'],
  ['iPhone17,1', 'iPhone 16 Pro'],
  ['iPhone17,2', 'iPhone 16 Pro Max'],
  ['iPhone17,3', 'iPhone 16'],
  ['iPhone17,4', 'iPhone 16 Plus'],
  ['iPhone17,5', 'iPhone 16e'],
  ['iPhone18,1', 'iPhone 17 Pro'],
  ['iPhone18,2', 'iPhone 17 Pro Max'],
  ['iPhone18,3', 'iPhone 17'],
  ['iPhone18,4', 'iPhone Air'],
  ['iPhone18,5', 'iPhone 17e'],
  ['iPhone19,2', 'iPhone 18 Pro'],
  ['iPhone19,3', 'iPhone 18 Pro Max'],
  ['iPhone19,7', 'iPhone 18 Pro Max'],
  ['iPhone19,4', 'iPhone Duo'],
])

function registerIPad(name: string, ...variants: string[]) {
  for (const variant of variants) models.set('iPad' + variant, 'iPad ' + name)
}

registerIPad('(第 6 代)', '7,5', '7,6')
registerIPad('(第 7 代)', '7,11', '7,12')
registerIPad('(第 8 代)', '11,6', '11,7')
registerIPad('(第 9 代)', '12,1', '12,2')
registerIPad('(第 10 代)', '13,18', '13,19')
registerIPad('(A16)', '15,7', '15,8')
registerIPad('mini (第 5 代)', '11,1', '11,2')
registerIPad('mini (第 6 代)', '14,1', '14,2')
registerIPad('mini (A17 Pro)', '16,1', '16,2')
registerIPad('Air (第 3 代)', '11,3', '11,4')
registerIPad('Air (第 4 代)', '13,1', '13,2')
registerIPad('Air (第 5 代)', '13,16', '13,17')
registerIPad('Air 11-inch (M2)', '14,8', '14,9')
registerIPad('Air 13-inch (M2)', '14,10', '14,11')
registerIPad('Air 11-inch (M3)', '15,3', '15,4')
registerIPad('Air 13-inch (M3)', '15,5', '15,6')
registerIPad('Air 11-inch (M4)', '16,8', '16,9')
registerIPad('Air 13-inch (M4)', '16,10', '16,11')
registerIPad('Pro 10.5-inch', '7,3', '7,4')
registerIPad('Pro 12.9-inch (第 2 代)', '7,1', '7,2')
registerIPad('Pro 11-inch (第 1 代)', '8,1', '8,2', '8,3', '8,4')
registerIPad('Pro 12.9-inch (第 3 代)', '8,5', '8,6', '8,7', '8,8')
registerIPad('Pro 11-inch (第 2 代)', '8,9', '8,10')
registerIPad('Pro 12.9-inch (第 4 代)', '8,11', '8,12')
registerIPad('Pro 11-inch (M1)', '13,4', '13,5', '13,6', '13,7')
registerIPad('Pro 12.9-inch (M1)', '13,8', '13,9', '13,10', '13,11')
registerIPad('Pro 11-inch (M2)', '14,3', '14,4')
registerIPad('Pro 12.9-inch (M2)', '14,5', '14,6')
registerIPad('Pro 11-inch (M4)', '16,3', '16,4')
registerIPad('Pro 13-inch (M4)', '16,5', '16,6')
registerIPad('Pro 11-inch (M5)', '17,1', '17,2')
registerIPad('Pro 13-inch (M5)', '17,3', '17,4')

export function resolveAppleDeviceModel(model?: string) {
  if (model === 'Simulator') return 'iOS 模拟器'
  if (!model) return undefined
  const match = /^(iPhone|iPad)(?:\d{1,3},\d{1,3})?$/.exec(model)
  if (!match) return undefined
  return models.get(model) ?? match[1]
}
