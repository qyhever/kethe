# Kethe iOS 页面重构分阶段实施方案

2026-12-25 · 阶段 5 已开始开发，阶段 1–5 待 iOS 验收

[原型与截图](../mvps/ios-2026-12-25/README.md) · [H5 路由](../../kethe-frontend-h5/src/App.tsx) · [iOS 工程说明](../../kethe-ios/README.md) · [既有产品路线](./2026-12-24-ios-app-roadmap.md)

## 目标和范围

保留 H5 的信息顺序、字段语义与来源页返回关系，用 SwiftUI 实现系统导航、弹层、手势和辅助功能。延续现有 iOS 17 最低版本、会话、账本隔离、缓存、待同步队列、小组件及隐私保护。首轮复用现有接口，逐项记录缺口，再决定是否需要接口变更。

H5 的 48 条路由声明扣除两个重定向、Toast 演示和兜底页后有 44 条业务路由。将记账通配路径中的编辑流水、选择分类单独审核，共 46 个状态。统计按审核入口计算，原生端可共享表单和组件。

| 范围 | 数量 | 主要跳转 | 实施阶段 |
| --- | ---: | --- | --- |
| 首页、图表、记账、账单、我的 | 5 | 4 个常驻标签，中间加号打开记账 | 1、2、4、5 |
| 流水与统计 | 5 | 流水、搜索、编辑、选择分类、账户交易笔数 | 2–4 |
| 账本与分类 | 4 | 账本列表、新建、编辑、两级分类 | 2、5 |
| 账户 | 5 | 列表、类型、资料、详情、编辑 | 5 |
| 成员、项目、商家 | 10 | 列表、新增、编辑，项目含详情 | 5 |
| 个人资料与安全 | 9 | 资料、昵称、用户名、头像、设置、安全、通行密钥、设备、重置密码 | 5 |
| 其他设置 | 5 | 导出、主题、货币、关于、反馈 | 5 |
| 认证 | 3 | 登录、注册、忘记密码 | 5 |

## 阶段 1　导航与首页

从 `kethe-ios/Kethe/` 下的 `App/KetheApp.swift`、`DesignSystem/Components.swift`、`Features/Home/HomeView.swift` 开始。保留现有启动、登录和失败分支，在登录后的根视图接入四个独立导航栈。先让旧功能通过新入口可达，后续逐页替换。

- 底部按首页、图表、加号、账单、我的排列。加号使用独立按钮打开记账 Sheet，记录当前标签和导航路径。先在目标 SDK 验证中置按钮与系统标签栏的布局可行性。若需要自定义容器，优先保留系统材质、标签语义及安全区。
- iOS 26 及以上优先使用系统 Liquid Glass，低版本使用系统 Material。对新增 API 做可用性隔离，验证现有工具链与新版 SDK 的编译路径。金额、列表保持实底，深色模式及降低透明度时仍能区分选中状态。
- 首页按账本切换、搜索与流水入口、本月支出与环比、收入和结余、今日与本周、按日分组的最近流水排列。确认概览响应是否覆盖周期统计与环比，缺失时显示占位，避免用零替代未知值。

**验收**　各标签独立保留滚动位置。取消记账后回到原位置。切换账本清空旧筛选和旧详情，延迟返回的旧账本数据不能覆盖新页面。归档账本只读。

### 阶段 1 验收记录

- 已接入四个导航栈和自定义浮动底栏。图表、账单分别以月、年为初始周期复用原报表，记账与个人中心继续使用原有表单。首页图标使用 SF Symbols。
- `dashboard/overview` 提供 `month.trends.expense`、`today` 和 `week`。上月基数为零或旧缓存缺失时显示「—」。本周按上海时区从周一开始。最近流水展示返回列表中的前三个日期，日收支仅合计返回的记录，转账不计入。
- Windows 本地已检查 Swift 语法树和 Git 差异。未连接生产接口。尚未进行 Apple SDK 类型检查、构建或设备验证。
- [单元测试](../../kethe-ios/KetheTests/HomeTests.swift) 覆盖环比、缺失周期、跨年周界、按日分组与转账。延迟返回场景沿用 [SessionTests](../../kethe-ios/KetheTests/SessionTests.swift)。
- [UI 测试](../../kethe-ios/KetheUITests/RecordingUITests.swift) 使用 Debug 内存账本。执行阶段 6 的共享方案后，在测试报告查看 `Home-Light`、`Home-Dark` 附件，与最终 HTML 核对。待验证 iOS 17 和 iOS 26 的中置按钮、滚动位置、取消返回、归档只读、降低透明度及小屏安全区。

## 阶段 2　两级分类与记账闭环

对照 [分类设置](../../kethe-frontend-h5/src/pages/CategorySettingsPage.tsx) 和 [记账页](../../kethe-frontend-h5/src/pages/TallyPage.tsx)，改造 `Features/Management/DirectoryView.swift`、`DirectoryEditor.swift`、`Features/Entries/EntryEditor.swift` 和 `EntryEditorModel.swift`。

- 以账本、收支类型和分类 ID 组织两级树，分类设置、记账选择、筛选共享数据，分别维护展开和选中状态。一级展示图标、名称、有效子分类数与展开箭头。二级缩进并缩小图标。原型默认展开餐饮和交通，实际账本不按示例名称匹配。
- 点名称编辑，点箭头展开。新增可指定上级，已有子分类的一级分类不可降级。管理模式支持同级排序及移除确认。校验禁用、历史关联、空分类、排序失败恢复。
- 支出、收入、转账切换时同步更新可见字段。转账校验转入与转出账户不同。选择分类或账户后保留金额和备注。支持保存、再记一笔、编辑和删除，未保存内容下滑关闭前确认。
- 统一底栏、流水新增和快捷记账的表单逻辑。保留登录、解锁、账本核对、提交结果未知时的核对流程与离线待提交状态。

**验收**　从账单录入一笔二级分类支出，返回账单后从月份进入流水，编辑再删除，核对账户余额和汇总恢复。转账只影响账户余额与笔数。重复点击保存只提交一次。

### 阶段 2 开发与验收记录

- [分类树](../../kethe-ios/Kethe/Models/CategoryTree.swift) 按当前账本返回的数据构建，过滤停用节点与类型不匹配的子项。分类设置和记账选择独立展开前两个有有效子项的分组。筛选沿用单选，展示父子路径，多选和半选留在阶段 3。
- 管理模式在同级菜单中上移或下移，服务端成功后刷新顺序。移除前确认，默认分类、关联历史流水或已有子分类时由服务端判定停用。编辑历史流水时，失效的账户或分类须重新选择。
- [接口差异](../../kethe-backend/src/ledger/ledger.service.ts) 原型中工资有子分类。现有服务只允许支出分类指定上级，列表仅返回启用项。iOS 可展示返回的收入子项，新增收入分类限一级。隐藏的停用子项仍可能阻止父分类降级，此时保留表单并显示服务端原因。
- 底栏、流水新增、快捷记账复用[记账表单](../../kethe-ios/Kethe/Features/Entries/EntryEditor.swift)。普通新增支持连续记账，快捷记账仍须联网核对。账单按月进入流水，编辑、删除后刷新原账本。图标沿用 SF Symbols，日期和选项用原生 Sheet。
- [单元测试](../../kethe-ios/KetheTests/CategoryTreeTests.swift) 增加分类过滤、父级限制、连续记账、编辑删除、转账和重复保存用例。[UI 测试](../../kethe-ios/KetheUITests/RecordingUITests.swift) 增加账单下钻、取消、排序失败和截图采集。运行阶段 6 的共享方案后查看 Tally-Light、Tally-Dark、Categories-Light、Categories-Dark。
- Windows 仅检查变更文件的 Swift 语法树与 Git 差异，未访问生产服务。待 Xcode 构建和运行测试，核对原型截图、下滑放弃、键盘与小屏安全区。在隔离账本验证分类写入、停用与排序、实际余额和月汇总恢复、断网重试与跨端结果。

## 阶段 3　流水、搜索和右侧筛选抽屉

以 [H5 流水](../../kethe-frontend-h5/src/pages/FlowPage.tsx) 和 [抽屉截图](../mvps/ios-2026-12-25/filter.png) 为排版基准，改造 `Features/Entries/EntryList.swift`、`EntryFilters.swift` 和 `Repositories/Entries.swift`。

1. 流水顶部保留搜索、筛选、新增和四种流水类型。列表按月汇总、按日分组，左滑编辑或删除。搜索和筛选可组合，返回保留关键词、列表位置及来源。
2. 抽屉从右侧进入，参考 H5 宽度 73%，最窄 290 pt，最宽 525 pt，并限制在可用宽度内。顶部筛选与重置，中部依次为日期范围、流水类型、分类、账户、成员、消费项目、商家、金额范围，底部固定应用按钮。小屏与键盘弹起时中间区域可滚动。
3. 分开维护已应用条件和抽屉草稿。进入子页可多选，返回展示摘要。分类支持父选、子选、半选及全部清空。转账禁用分类，收入和转账禁用项目及商家，清理无效条件。重置仅修改草稿，应用时校验日期及金额上下限，重置页码并刷新。点遮罩取消不影响原结果。
4. 当前 `EntryFilter` 的关联字段是单个可选字符串，`EntryQuery` 已支持 ID 数组。改为集合选择并稳定序列化，核对 H5 与后端对父分类、子分类、未指定项目和商家的查询语义。沿用 `Money.cents` 和 `LedgerTime`，界面日期含首尾两天，查询截止到次日零点之前。列表、汇总和导出共用条件。

**验收**　执行原型索引中的午餐筛选样例，再覆盖跨月、两账户多选、半选恢复、取消、重置、空结果和金额倒置。用同一测试账本核对 H5 与 iOS 返回的流水 ID 和金额。CSV 保留现有最长 366 天限制。

### 阶段 3 开发与验收记录

- [流水与搜索](../../kethe-ios/Kethe/Features/Entries/EntryList.swift) 共用四种类型、月汇总和按日分组。搜索继承来源条件，返回恢复来源列表。左滑编辑或删除复用流水详情的写入校验和删除确认。月汇总读取同一查询的 summaries[].months，缺失时显示「—」。分页末日有后续数据时，标明日合计只覆盖已加载记录。
- [右侧抽屉](../../kethe-ios/Kethe/Features/Entries/EntryFilters.swift) 独立维护草稿。点遮罩或右滑取消，重置保留搜索词，应用从第一页重新查询。日期支持快捷范围及自定义单边起止，CSV 需要完整范围且最多 366 天。
- [筛选模型](../../kethe-ios/Kethe/Models/EntryFilter.swift) 按 ID 排序，列表传数组，导出重复同名参数。父分类匹配自身和子分类，全选发送父子 ID，半选只发送选中的子 ID。项目和商家选「不限」时省略字段，可包含未指定的流水。勾选全部具名选项仍排除未指定记录。现有接口不支持仅查未指定。
- [单元测试](../../kethe-ios/KetheTests/EntryFilterTests.swift) 覆盖跨月、多账户、父子联动、类型限制、日期金额校验及月汇总。[UI 测试](../../kethe-ios/KetheUITests/RecordingUITests.swift) 用内存账本检查最低 20 元的午餐、半选恢复、遮罩取消和重置。运行后查看 Flow、Filters、Category-Partial 的 Light 和 Dark 附件。
- Windows 已检查 Swift 语法树与 Git 差异，后端 ledger.service.spec.ts、ledger.dto.spec.ts 共 105 个测试通过。未连接生产服务。待 Xcode 编译并执行单元与 UI 测试，核对原型、键盘与安全区、分页编辑返回及归档只读，使用同一隔离账本对比 H5 和 iOS 的流水 ID、金额、汇总与 CSV。

## 阶段 4　图表与账单

拆分 `Features/Home/ReportView.swift` 的展示层，复用 `Repositories/Reports.swift`。图表按收支、周月年、账户、趋势、分类占比、排行排列，提供账户笔数入口。账单先显示年度结余和收支，再列月收入、支出、结余。用系统图表及可读数字标签表达趋势，保留无数据和加载失败状态。

**验收**　分类、账户笔数、月份均可带条件进入流水，返回保留统计周期、账户及年份。核对年度结余等于各月结余之和。转账不计收支，转出和转入账户各计一笔。记账成功后刷新受影响的统计数据。

### 阶段 4 开发与验收记录

- [图表和账户笔数](../../kethe-ios/Kethe/Features/Home/ReportView.swift) 默认显示本月支出，两个页面共享周、月、年周期。账户笔数不受图表账户和收支类型限制。[趋势、占比与排行](../../kethe-ios/Kethe/Features/Home/ReportCharts.swift) 按选中账户统计，点选趋势查看金额，分类及排行带周期、类型、账户和分类进入流水。
- [年度账单](../../kethe-ios/Kethe/Features/Home/AnnualBillView.swift) 按原型提供当年及前两年，校验全年收支和结余后倒序显示 12 个月。全年收支为零时查询流水总数，保留仅有转账年份的月份入口。记账、编辑与删除沿用账本变更通知刷新报表。
- [接口适配](../../kethe-ios/Kethe/Repositories/Reports.swift) 复用趋势、分类、年账单和月年账户笔数接口。账户笔数接口不支持周，按北京时间周一至下周一查询流水，逐页汇总两端。大账本需验证分页耗时。趋势按完整自然周期显示，保留无流水日期的零值。
- [单元测试](../../kethe-ios/KetheTests/ReportTests.swift) 增加跨年周、年度核算、仅转账年份及跨页计数用例。[UI 测试](../../kethe-ios/KetheUITests/RecordingUITests.swift) 增加选择账户、分类和笔数下钻、返回、年份及记账刷新断言，运行阶段 6 的共享方案后查看 Chart-Light、Chart-Dark、Bill-Light、Bill-Dark 附件。
- Windows 已运行后端 report.service.spec.ts 和 ledger.dto.spec.ts，64 个测试通过。Swift 语法树对比未发现新增解析错误，未连接生产服务。待 Xcode 编译和执行测试，核对原型截图、窄屏、大字体、滑动选点及失败重试，并在隔离账本核对收支与流水。

## 阶段 5　我的、管理与登录

调整 `Features/Personal/`、`Features/Management/`、`Features/Login/`。按 H5 分组组织头像资料、账本、分类、账户、成员、项目、商家以及设置入口。账户新增先选类型再填资料。成员和项目可进入关联流水。设置进入账号与安全，保留通行密钥、设备管理及重置密码。

原型里的数据导出、主题和货币沿用 H5 占位状态。保留 iOS 已有流水 CSV 分享、隐私与提醒、应用锁等功能，避免入口迁移造成回退。反馈、认证与管理表单逐项核对实际接口和权限，演示按钮不能作为已实现依据。

**验收**　验证登录失效、取消通行密钥、退出及切换用户。已使用账户的编辑限制、账本归档、资料隔离、后台遮挡和小组件隐私行为与现有版本一致。

### 阶段 5 开发与验收记录

- [我的](../../kethe-ios/Kethe/Features/Personal/PersonalView.swift) 按最终 HTML 分组，资料页分别修改头像、昵称和用户名。系统默认用户只读。设置保留隐私与提醒、应用锁，账号与安全包含通行密钥、绑定邮箱重置密码和登录设备。退出需确认。关于产品和我的共用真实反馈表单。导出、主题、货币仍为占位，流水页继续提供 CSV 分享。
- [管理](../../kethe-ios/Kethe/Features/Management/DirectoryView.swift) 将账本列表与新建、编辑分开。账户先从服务端选类型再填资料，已使用账户锁定一级类型、性质与初始金额。净资产只统计启用且计入的账户，负债使用 outstandingDebt。账户详情保留关联流水，长按列表可排序。成员和项目从累计支出进入本账本全部日期的支出流水，项目详情读取分类占比，支持归档与恢复。
- [登录](../../kethe-ios/Kethe/Features/Login/LoginView.swift) 沿用现有接口。[登录 DTO](../../kethe-backend/src/auth/dto/login.dto.ts) 只接受邮箱，[注册 DTO](../../kethe-backend/src/auth/dto/register.dto.ts) 额外要求昵称。已登录重置密码成功后退出，未配置关联域名时不发起通行密钥授权。新建账本仍需选择模板。未修改服务端接口。
- [单元测试](../../kethe-ios/KetheTests/ManagementTests.swift) 增加净资产、账户类型默认值和关联查询断言。[UI 测试](../../kethe-ios/KetheUITests/RecordingUITests.swift) 使用内存账本覆盖资料、安全、账户、项目下钻、退出取消和认证导航。执行阶段 6 共享方案后核对 Personal、Accounts、Project、Login 的 Light 和 Dark 附件。
- Windows 已检查 Swift 语法树和 Git 差异。设置 NODE_OPTIONS=--experimental-vm-modules 后，后端认证、资料、账本及反馈相关 27 组共 371 个用例通过。未访问生产服务。待 Xcode 编译、运行单元与 UI 测试并对照原型截图。隔离环境和真机仍需验证资料写入、验证码、取消通行密钥、过期与跨用户切换、归档只读、后台遮挡和小组件隐私。

## 阶段 6　回归与交付

每阶段单独提交，附浅色、深色截图和验收记录。先验证模拟数据，再在隔离测试环境联调。工程现有配置可能指向生产服务，写入前核对 `API_BASE_URL`。旧入口在对应新流程验证通过后再移除。若出现跨账本数据、重复提交或隐私遮挡失败，停止发布，回退对应阶段的界面改动，保留凭证、缓存和待同步记录。

在 macOS 的 `kethe-ios/` 目录执行。第一条命令列出可用设备，第二条使用所选模拟器运行共享方案中的单元和 UI 测试。

```sh
xcodebuild -project Kethe.xcodeproj -scheme Kethe -showdestinations
xcodebuild test -project Kethe.xcodeproj -scheme Kethe -destination 'platform=iOS Simulator,id=<模拟器 UDID>'
```

- [ ] 扩展 `KetheTests`，覆盖金额、日期、多选参数、父子分类、报表、会话与缓存隔离。
- [ ] 扩展 `KetheUITests/RecordingUITests.swift`，覆盖四标签返回、连续记账、筛选取消和报表下钻。
- [ ] 在最低支持系统与支持玻璃材质的系统上检查小屏、大字体、VoiceOver、降低动态效果、键盘及安全区。交互热区至少 44 × 44 pt。
- [ ] 真机验证玻璃材质、侧滑返回、触觉、Face ID、桌面快捷入口、离线恢复和隐私遮挡。记录系统版本、账本样例、预期与实际结果、遗留问题。
