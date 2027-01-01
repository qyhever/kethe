# Kethe iOS v1.1 开发版

Swift 6、SwiftUI、iOS 17+，使用 Xcode 16 的同步目录。打开 `Kethe.xcodeproj`，App 目标为 `Kethe`，Swift Testing 目标为 `KetheTests`。当前只使用系统框架，无第三方依赖。

## 快速记账与隐私

- 为 Kethe 和 KetheWidget 选择同一开发团队，扩展的 Bundle ID 保持为主应用 ID 加 `.widget`。两个目标均需启用 App Groups，注册项目级 `WIDGET_GROUP` 对应的组。Debug 默认使用 `group.com.qyhever.kethe.debug`，Release 使用 `group.com.qyhever.kethe`。
- 桌面和锁屏小组件通过 `kethe-debug://record`（Release 为 `kethe://record`）进入应用。Siri、快捷指令和操作按钮可使用“记一笔”快捷指令。入口仅打开表单，需登录、解锁、选择账本并核对后确认。选择账本会同步切换首页账本。
- 在个人页的“隐私与提醒”配置设备级应用锁、桌面金额和每日提醒。金额默认隐藏，主动开启后共享本月收入、支出与更新时间，切换账本或退出时清除旧快照。WidgetKit 的刷新时间由系统调度。提醒按设备当地时间重复，不包含账务信息，退出后仍按设备设置提醒。
- 真机回归需覆盖关闭应用锁时多任务预览显示当前页面、开启应用锁时后台遮挡（含弹窗）、验证取消、冷启动、归档账本、停用账户、切换用户、跨月快照和关闭提醒。Windows 上未进行 Apple 平台构建和运行验证。

## 接口配置

在 Kethe 目标的 Build Settings 中分别设置 Debug 和 Release 的 `API_BASE_URL`。当前两种配置均连接生产接口 `https://kethe.qyhever.com/kethe/api`，调试写入会影响真实数据。填写真机能访问的完整 HTTPS 根地址，包含网关前缀，例如 `https://<测试域名>/kethe/api`。直连 NestJS 的 HTTPS 反向代理使用实际映射的前缀，例如 `/api`。无需 H5 的 Vite 代理。真机签名需选择自己的 Team 和可用的 Bundle Identifier。

## 打包与使用无签名 IPA

在 macOS 上安装完整的 Xcode 和 iOS SDK，确保终端能运行 `xcodebuild -version`。脚本已在 Xcode 16.4 上验证。打包时无需连接设备或配置签名证书。

[打包脚本](./build-unsigned-ipa.sh) 使用 Release 配置构建 iOS 真机包，包含主应用和小组件。当前 Release 默认连接生产接口。如需使用测试环境，请先按 [接口配置](#接口配置) 修改 Release 的 `API_BASE_URL`。

在仓库根目录执行以下命令。

```bash
./kethe-ios/build-unsigned-ipa.sh
```

如果已进入 `kethe-ios/` 目录，直接执行 `./build-unsigned-ipa.sh` 即可。

脚本会检查主应用和小组件的可执行文件、签名状态及 IPA 压缩包完整性。全部通过后，终端会显示产物路径 `kethe-ios/build/Kethe-unsigned.ipa`。再次打包成功后会覆盖同名文件。

**无签名 IPA 不能直接安装到普通 iPhone。** 请使用支持应用扩展的签名工具，为 `KetheWidget.appex` 和 `Kethe.app` 分别配置匹配的描述文件，先签小组件，再签主应用。两个目标需使用同一开发团队和同一个 App Group。若要使用通行密钥，还需为主应用配置 [关联域名](#通行密钥)。签名完成后，将重签名后的 IPA 安装到符合描述文件要求的 iOS 17 或更高版本设备上。

## 接口与状态

- `POST /auth/login` 提交邮箱和密码。Keychain 仅保存令牌对，按 API 地址隔离。`GET /user/me` 确认当前用户，`GET /ledgers` 返回可选账本。按 API 地址和用户 ID 记住上次选择，找不到时回退到默认或首个未归档账本。
- `GET /dashboard/overview?ledgerId=…` 返回月、周、日汇总和近期流水。CNY 金额由整数字符串（分）转为 Decimal（元）。首页下拉刷新会重新获取账本、概览和用户共用的账户余额。归档账本可手动切换查看，启动时优先恢复未归档账本。
- 通过 `POST /transactions/query` 默认按北京时间查询本年流水，每页 30 笔。年、月均可折叠，年度结余和月度收支、结余按筛选范围汇总，包含尚未加载的流水。仅日期的记录按北京时间中午 12 点提交。
- 支持收支、转账的新增、查看、编辑和确认删除。转账选择两个不同的可用账户，不关联分类、成员、商家或消费项目。归档账本只读，写入前重新检查账本状态。无可用账户时可创建零余额现金账户，无对应分类时可创建一级分类。
- 提交结果未知时保留当前表单。新增按同一分钟、账户、收支类型和金额查询候选记录，编辑和删除按原流水 ID 核对。相同条件可能对应多笔流水，需人工核对后决定是否重试。关闭表单或退出应用不会持久化草稿。
- 受保护请求遇到 401 时共享 `POST /auth/refresh`，每个请求最多重试一次。刷新返回 401 或 403 时清除会话，网络异常保留凭证。退出先清空内存并删除本地令牌，异步尝试 `POST /auth/logout`，离线时无法保证服务端会话已撤销。

## v0.3 管理入口

- 首页「管理 → 账本管理」支持按服务端模板建账、改名、切换、归档和恢复。新建后自动切换，归档当前账本后切回默认账本。
- 「资金账户」使用用户级接口。服务端的 `hasTransactions` 覆盖所有账本的转入、转出和已删除流水。已使用的账户不能删除，也不能更改类型、性质和初始金额。负债初始欠款填写正数，提交时转换为负分值。
- 分类、成员、商家和消费项目按账本隔离。「流水」分页查询当前账本全部日期的关联记录。账户和同级分类的顺序保存到服务端，其他资料支持在当前页面按名称排序。商家接口仅支持新增和修改。已有流水的消费项目可归档，受保护的分类删除后会停用。
- 登录页可用邮箱验证码注册或重置密码。首页右上角「个人中心」支持修改用户名、昵称、头像，查看登录设备、撤销其他会话、提交反馈和退出登录。

## v1.0 账单、筛选与导出

- 「图表」按北京时间切换本周、本月、今年，按收支类型及账户查看趋势、分类占比和排行，使用 `/reports/trend` 和 `/reports/categories`。账户笔数按月或年使用 `/reports/account-transactions`，按周分页查询流水汇总。转账不计入收支，两个账户各计一笔。
- 「账单」使用 `/bills/yearly` 展示年度汇总和各月收支结余。点月份、分类或账户笔数可查看对应流水，月份和账户笔数包含转账。流水筛选可调整日期、关键词、金额、类型及关联资料。
- 从「我的 → 数据导出」或流水页进入，选择账本、日期和筛选条件，核对笔数后生成 Excel 或 CSV 文件。系统分享面板支持「存储到文件」。分享前请确认接收方。
- 新版导出按元展示人民币金额，单次最多 366 天、50,000 笔。文件下载到临时目录，分享结束后清理。先部署支持预览、Excel 和 CSV 新模板的后端，无数据库变更。详见 [数据导出需求](../docs/requirements/2026-12-28-data-export.md)。

## 通行密钥

使用免费 Personal Team 真机调试时，在 Xcode 的 Product → Scheme → Edit Scheme → Run → Info 选择 Debug，并为 Kethe 和 KetheWidget 选择同一个团队，开启自动签名。Debug 使用 `KetheDebug.entitlements`，仅保留 App Groups。`PASSKEY_RP_ID` 为空时，登录页和个人中心隐藏通行密钥入口。

Release 需要支持 Associated Domains 的开发团队。

1. Release 的 `PASSKEY_RP_ID` 为 `kethe.qyhever.com`。生产后端设置 `PASSKEY_ORIGIN=https://kethe.qyhever.com`，使用标准 HTTPS 端口。API 地址单独配置。
2. 在 App ID 和签名配置中启用 Associated Domains。`Kethe.entitlements` 使用 `webcredentials:$(PASSKEY_RP_ID)`。在对应域名的 `/.well-known/apple-app-site-association` 提供以下 JSON，替换为真实的 App ID 前缀与该环境 Bundle ID。参考 [Apple 通行密钥文档](https://developer.apple.com/documentation/authenticationservices/supporting-passkeys)。

```json
{"webcredentials":{"apps":["<APP_ID_PREFIX>.<BUNDLE_ID>"]}}
```

3. 邮箱登录后在「个人中心 → 通行密钥」添加或移除密钥。服务端要求时输入当前密码。退出后测试通行密钥登录、系统取消、无可用凭据、错误域名、密码回退及 H5 共用凭据。每次重试重新获取挑战。移除只解绑服务端记录。

## OpenAPI 评估

登录控制器通过 `ApiWrappedOkResponse` 声明 `AuthTokensDto`，可作为模型生成候选。当前首页控制器没有为 `overview` 声明完整的包装响应和嵌套汇总 DTO。客户端手写所需字段，读取 `recent.list`，忽略 `trends` 和分组明细。后端补齐定义后，可用 `KetheTests/SessionTests.swift` 的登录和概览样例对照生成模型，检查业务失败的空 data 和金额字符串。

## 待在 macOS 验收

共享 Kethe scheme 的 Debug 测试包含 KetheTests 和 KetheUITests。UI 测试通过 `-KetheUITesting` 使用单独的内存账本和凭据，覆盖新增 35.20 元支出、编辑为 30.00 元、确认删除。Release 不包含此测试数据源。

### v1.0 发布前检查

- [ ] 在同一用户的两个账本准备跨月收支、转账、子分类和中文备注。逐一核对 H5、iOS、Excel 和 CSV 的流水 ID、笔数、金额、日期边界及账本。核对年度结余等于各月之和，测试过期令牌、导出失败、切换用户和归档只读。
- [ ] 真机覆盖通行密钥、深色模式、动态字体、弱网中断、后台恢复和从 v0.3 升级。测试大账本周笔数分页耗时和年度 CSV 的内存占用。
- [ ] 核对 Release 地址、签名、构建号、应用图标、隐私说明、账号删除流程、审核演示账号、截图和商店素材。当前个人中心未提供账号删除入口，公开发布前需补齐并验收。
- [ ] TestFlight 小范围分发，记录构建号、系统版本、复现步骤和脱敏反馈。发现账目差异、重复入账或跨用户数据泄露时停止分发，停用问题构建，切回已验证的构建或 H5。保留服务端账务记录，核对明细后再处理异常，避免重复提交。

### 早期版本回归

用 Kethe scheme 运行单元测试，然后在模拟器和真机核对登录、重启恢复、连续切换账本、会话撤销及换用户登录。与 H5 对照同一账本的月结余，例如接口返回 `"6480"` 应显示 64.80 元。

按[开发路线](../docs/plans/2026-12-24-ios-app-roadmap.md)核对 v0.2。在同一账本、月份和账户新增收入 100.00 元和支出 35.20 元，两端月结余和账户余额均应增加 64.80 元。将支出改为 30.00 元后增量应为 70.00 元，删除两笔后恢复原值。再从 H5 新增流水，在 iOS 下拉刷新核对。

v0.3 另用两个账本共用一张银行卡，核对分类、成员和流水隔离。转账 50 元后，转出账户减少 50 元、转入账户增加 50 元，收支汇总不变。修改金额并删除后核对两个账户的余额恢复。用 H5 归档 iOS 正在编辑的非默认账本，确认旧表单无法写入且自动切回默认账本。
