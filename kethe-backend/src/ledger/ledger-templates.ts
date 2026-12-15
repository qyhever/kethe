import {
  DEFAULT_EXPENSE_CATEGORIES,
  DEFAULT_INCOME_CATEGORIES,
  type DefaultExpenseCategory,
} from '../user/default-user-data.constants'

export interface LedgerTemplate {
  name: string
  description: string
  expenses: ReadonlyArray<DefaultExpenseCategory>
  incomes: ReadonlyArray<{ name: string; systemKey: string; iconKey: string }>
}

type CategorySeed = [key: string, name: string, iconKey: string]

type ExpenseSeed = [...CategorySeed, children?: CategorySeed[]]

function preset(
  name: string,
  description: string,
  expenses: ExpenseSeed[],
  incomes: CategorySeed[],
): LedgerTemplate {
  const other: ExpenseSeed = ['other', '其他支出', 'other']
  return {
    name,
    description,
    expenses: [...expenses, other].map(
      ([key, name, iconKey, children = []]) => ({
        name,
        systemKey: 'expense_' + key,
        iconKey,
        children: children.map(([childKey, name, iconKey]) => ({
          name,
          systemKey: `expense_${key}_${childKey}`,
          iconKey,
        })),
      }),
    ),
    incomes: [...incomes, ['other', '其他收入', 'other']].map(
      ([key, name, iconKey]) => ({ name, systemKey: 'income_' + key, iconKey }),
    ),
  }
}

export const STANDARD_LEDGER_TEMPLATE = 'standard'

export const LEDGER_TEMPLATES = {
  [STANDARD_LEDGER_TEMPLATE]: {
    name: '标准账本',
    description: '生活、家庭、个人',
    expenses: DEFAULT_EXPENSE_CATEGORIES,
    incomes: DEFAULT_INCOME_CATEGORIES,
  },
  simple: preset(
    '简单账本',
    '日常、极简',
    [
      ['food', '餐饮', 'food'],
      ['shopping', '购物', 'shopping'],
      ['transport', '交通', 'transport'],
      ['housing', '居家', 'housing'],
    ],
    [['salary', '工资', 'salary']],
  ),
  renovation: preset(
    '装修账本',
    '硬装、软装、家居',
    [
      [
        'design',
        '设计',
        'drafting-compass',
        [
          ['plan', '设计费', 'pencil-ruler'],
          ['measure', '量房费', 'ruler'],
          ['render', '效果图', 'image'],
          ['supervision', '监理费', 'clipboard-check'],
        ],
      ],
      [
        'labor',
        '人工',
        'hammer',
        [
          ['demolition', '拆除', 'hammer'],
          ['utility', '水电工', 'utilities'],
          ['masonry', '泥瓦工', 'brick-wall'],
          ['carpentry', '木工', 'axe'],
          ['painting', '油漆工', 'paint-roller'],
          ['installation', '安装费', 'repair'],
        ],
      ],
      [
        'materials',
        '建材',
        'brick-wall',
        [
          ['cement', '水泥沙石', 'construction'],
          ['tile', '瓷砖', 'grid2x2'],
          ['floor', '地板', 'panels-top-left'],
          ['board', '板材', 'layers'],
          ['paint', '油漆涂料', 'paint-bucket'],
          ['utilities', '水电材料', 'plug'],
          ['waterproof', '防水材料', 'droplets'],
        ],
      ],
      [
        'doors',
        '门窗',
        'door-open',
        [
          ['entrance', '入户门', 'door-closed'],
          ['interior', '室内门', 'door-open'],
          ['window', '窗户', 'grid2x2'],
          ['hardware', '五金配件', 'key-round'],
        ],
      ],
      [
        'custom',
        '定制',
        'pencil-ruler',
        [
          ['kitchen', '橱柜', 'cooking-pot'],
          ['wardrobe', '衣柜', 'clothes'],
          ['shoes', '鞋柜', 'footprints'],
          ['whole', '全屋定制', 'housing'],
        ],
      ],
      [
        'furniture',
        '家具',
        'furniture',
        [
          ['sofa', '沙发', 'furniture'],
          ['bed', '床', 'bed-double'],
          ['mattress', '床垫', 'layers'],
          ['table', '桌椅', 'armchair'],
          ['cabinet', '成品柜', 'archive'],
        ],
      ],
      [
        'appliances',
        '家电',
        'appliances',
        [
          ['kitchen', '厨房电器', 'cooking-pot'],
          ['ac', '空调', 'air-vent'],
          ['fridge', '冰箱', 'refrigerator'],
          ['washer', '洗衣机', 'washing-machine'],
          ['tv', '电视', 'tv'],
          ['smart', '智能家居', 'house-wifi'],
        ],
      ],
      [
        'bathroom',
        '卫浴',
        'bath',
        [
          ['toilet', '马桶', 'toilet'],
          ['shower', '花洒', 'shower-head'],
          ['cabinet', '浴室柜', 'archive'],
          ['enclosure', '淋浴房', 'bath'],
        ],
      ],
      [
        'decor',
        '软装',
        'lamp',
        [
          ['curtain', '窗帘', 'blinds'],
          ['light', '灯具', 'lamp'],
          ['rug', '地毯', 'grid2x2'],
          ['ornament', '装饰品', 'image'],
          ['plant', '绿植', 'sprout'],
        ],
      ],
    ],
    [
      ['subsidy', '装修补贴', 'bonus'],
      ['recycling', '废品回收', 'recycle'],
    ],
  ),
  car: preset(
    '汽车账本',
    '用车、养护、出行',
    [
      [
        'purchase',
        '购车',
        'private-car',
        [
          ['price', '购车款', 'private-car'],
          ['deposit', '首付', 'finance'],
          ['loan', '车贷', 'interest'],
          ['tax', '购置税', 'tax'],
          ['plate', '上牌费', 'id-card'],
        ],
      ],
      [
        'energy',
        '能源',
        'charging',
        [
          ['fuel', '加油', 'fuel'],
          ['charging', '充电', 'charging'],
          ['swap', '换电', 'battery-charging'],
        ],
      ],
      [
        'parking_travel',
        '停车过路',
        'parking',
        [
          ['temporary', '临时停车', 'parking'],
          ['fixed', '固定车位', 'warehouse'],
          ['highway', '高速费', 'toll'],
          ['bridge', '过桥费', 'tickets'],
        ],
      ],
      [
        'maintenance',
        '保养',
        'settings',
        [
          ['routine', '常规保养', 'settings'],
          ['oil', '机油', 'droplet'],
          ['filter', '滤芯', 'funnel'],
          ['tire', '轮胎', 'disc'],
          ['battery', '电瓶', 'battery'],
        ],
      ],
      [
        'repair',
        '维修',
        'repair',
        [
          ['fault', '故障维修', 'repair'],
          ['accident', '事故维修', 'triangle-alert'],
          ['paint', '钣金喷漆', 'paint-bucket'],
          ['parts', '零件更换', 'cog'],
        ],
      ],
      [
        'insurance_tax',
        '保险税费',
        'insurance',
        [
          ['compulsory', '交强险', 'insurance'],
          ['commercial', '商业险', 'shield-check'],
          ['tax', '车船税', 'tax'],
          ['inspection', '年检费', 'clipboard-check'],
        ],
      ],
      [
        'beauty',
        '美容装饰',
        'sparkles',
        [
          ['wash', '洗车', 'droplets'],
          ['wax', '打蜡', 'sparkles'],
          ['film', '贴膜', 'layers'],
          ['interior', '车内用品', 'cart'],
          ['modification', '改装', 'cog'],
        ],
      ],
    ],
    [
      ['subsidy', '用车补贴', 'bonus'],
      ['claim', '保险理赔', 'insurance'],
      ['operation', '运营收入', 'taxi'],
      ['sale', '车辆出售', 'handshake'],
    ],
  ),
  education: preset(
    '儿童教育',
    '学习、兴趣、成长',
    [
      [
        'tuition',
        '学费',
        'tuition',
        [
          ['kindergarten', '幼儿园', 'baby'],
          ['primary', '小学', 'backpack'],
          ['middle', '初中', 'school'],
          ['high', '高中', 'books'],
          ['university', '大学', 'education'],
        ],
      ],
      [
        'childcare',
        '托育',
        'baby',
        [
          ['early', '早教', 'blocks'],
          ['nursery', '托儿所', 'baby'],
          ['noon', '午托', 'lunch'],
          ['evening', '晚托', 'moon'],
          ['vacation', '寒暑假托管', 'calendar-days'],
        ],
      ],
      [
        'courses',
        '课程培训',
        'training',
        [
          ['tutoring', '学科辅导', 'training'],
          ['language', '外语', 'languages'],
          ['programming', '编程', 'code'],
          ['online', '线上课程', 'software'],
        ],
      ],
      [
        'interests',
        '兴趣培养',
        'palette',
        [
          ['music', '音乐', 'music'],
          ['art', '美术', 'palette'],
          ['dance', '舞蹈', 'footprints'],
          ['sports', '体育', 'fitness'],
          ['chess', '棋类', 'chess-knight'],
        ],
      ],
      [
        'supplies',
        '书本文具',
        'books',
        [
          ['textbook', '教材', 'books'],
          ['reading', '课外书', 'book-open'],
          ['stationery', '文具', 'pencil'],
          ['devices', '学习设备', 'phone'],
        ],
      ],
      [
        'campus',
        '校园生活',
        'school',
        [
          ['meals', '餐费', 'food'],
          ['uniform', '校服', 'clothes'],
          ['dormitory', '住宿费', 'accommodation'],
          ['bus', '校车费', 'bus'],
        ],
      ],
      [
        'activities',
        '研学活动',
        'travel',
        [
          ['summer', '夏令营', 'tent'],
          ['winter', '冬令营', 'snowflake'],
          ['travel', '研学旅行', 'travel'],
          ['practice', '社会实践', 'handshake'],
        ],
      ],
      [
        'exams',
        '考试竞赛',
        'exams',
        [
          ['registration', '报名费', 'exams'],
          ['grading', '考级费', 'award'],
          ['competition', '竞赛费', 'trophy'],
        ],
      ],
    ],
    [
      ['scholarship', '奖学金', 'trophy'],
      ['grant', '助学金', 'charity'],
      ['subsidy', '教育补贴', 'bonus'],
    ],
  ),
  business: preset(
    '生意账本',
    '开店、零售、经营',
    [
      [
        'stock',
        '进货采购',
        'shopping',
        [
          ['goods', '商品采购', 'cart'],
          ['materials', '原材料', 'boxes'],
          ['packing', '包装材料', 'package'],
          ['supplies', '辅助耗材', 'shopping'],
        ],
      ],
      [
        'premises',
        '房租水电',
        'rent',
        [
          ['rent', '租金', 'rent'],
          ['property', '物业费', 'property'],
          ['water', '水费', 'droplet'],
          ['power', '电费', 'zap'],
          ['gas', '燃气费', 'gas'],
          ['internet', '网络费', 'internet'],
        ],
      ],
      [
        'payroll',
        '员工薪酬',
        'salary',
        [
          ['wage', '基本工资', 'salary'],
          ['bonus', '奖金', 'bonus'],
          ['commission', '提成', 'percent'],
          ['social', '社保', 'insurance'],
          ['benefits', '员工福利', 'present'],
        ],
      ],
      [
        'shipping',
        '物流运输',
        'truck',
        [
          ['express', '快递费', 'delivery'],
          ['freight', '货运费', 'truck'],
          ['distribution', '配送费', 'bike'],
          ['storage', '仓储费', 'warehouse'],
        ],
      ],
      [
        'marketing',
        '营销推广',
        'megaphone',
        [
          ['ads', '广告投放', 'megaphone'],
          ['promotion', '平台推广', 'trending-up'],
          ['discount', '活动促销', 'tags'],
          ['materials', '宣传物料', 'newspaper'],
        ],
      ],
      [
        'platform',
        '平台费用',
        'software',
        [
          ['commission', '平台佣金', 'percent'],
          ['payment', '支付手续费', 'fee'],
          ['service', '软件服务费', 'software'],
        ],
      ],
      [
        'equipment',
        '设备办公',
        'monitor',
        [
          ['purchase', '设备采购', 'monitor'],
          ['repair', '设备维修', 'repair'],
          ['office', '办公用品', 'pencil'],
          ['supplies', '低值耗材', 'cart'],
        ],
      ],
      [
        'tax',
        '税费',
        'tax',
        [
          ['vat', '增值税', 'tax'],
          ['income', '所得税', 'finance'],
          ['additional', '附加税', 'fee'],
          ['accounting', '代理记账费', 'calculator'],
        ],
      ],
      [
        'operations',
        '日常经营',
        'store',
        [
          ['travel', '差旅费', 'travel'],
          ['reception', '业务招待', 'treat'],
          ['cleaning', '清洁费', 'brush'],
          ['communication', '通讯费', 'communication'],
        ],
      ],
    ],
    [
      ['sales', '销售收入', 'store'],
      ['service', '服务收入', 'part-time'],
      ['commission', '佣金收入', 'percent'],
      ['rent', '租赁收入', 'rent'],
    ],
  ),
  pet: preset(
    '宠物账本',
    '喂养、医疗、护理',
    [
      [
        'food',
        '主粮零食',
        'soup',
        [
          ['staple', '主粮', 'soup'],
          ['canned', '罐头', 'cylinder'],
          ['snack', '零食', 'bone'],
          ['freeze_dried', '冻干', 'snowflake'],
          ['nutrition', '营养品', 'healthcare'],
        ],
      ],
      [
        'supplies',
        '日常用品',
        'pet',
        [
          ['litter', '猫砂尿垫', 'layers'],
          ['toys', '玩具', 'volleyball'],
          ['bed', '窝垫', 'bed-double'],
          ['tableware', '食具', 'utensils'],
          ['leash', '牵引用品', 'link'],
        ],
      ],
      [
        'medical',
        '医疗',
        'medical',
        [
          ['vaccine', '疫苗', 'syringe'],
          ['deworming', '驱虫', 'bug-off'],
          ['checkup', '体检', 'stethoscope'],
          ['consultation', '看病', 'outpatient'],
          ['medicine', '药品', 'medicine'],
          ['surgery', '手术', 'hospital'],
          ['neutering', '绝育', 'medical'],
        ],
      ],
      [
        'grooming',
        '洗护美容',
        'bath',
        [
          ['bath', '洗澡', 'shower-head'],
          ['trimming', '美容修剪', 'scissors'],
          ['supplies', '洗护用品', 'soap-dispenser-droplet'],
          ['dental', '口腔护理', 'brush'],
        ],
      ],
      [
        'boarding',
        '寄养照料',
        'homestay',
        [
          ['boarding', '宠物寄养', 'homestay'],
          ['feeding', '上门喂养', 'pet'],
          ['transport', '宠物托运', 'truck'],
        ],
      ],
      [
        'devices',
        '智能设备',
        'settings',
        [
          ['feeder', '自动喂食器', 'soup'],
          ['fountain', '饮水机', 'droplets'],
          ['litter', '智能猫砂盆', 'settings'],
        ],
      ],
    ],
    [
      ['subsidy', '宠物补贴', 'bonus'],
      ['claim', '保险理赔', 'insurance'],
    ],
  ),
} satisfies Record<string, LedgerTemplate>

export type LedgerTemplateId = keyof typeof LEDGER_TEMPLATES
export const LEDGER_TEMPLATE_IDS = Object.keys(LEDGER_TEMPLATES)
