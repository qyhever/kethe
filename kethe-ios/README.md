# Kethe iOS v0.2

Swift 6、SwiftUI、iOS 17+，使用 Xcode 16 的同步目录。打开 `Kethe.xcodeproj`，App 目标为 `Kethe`，Swift Testing 目标为 `KetheTests`。当前只使用系统框架，无第三方依赖。

## 接口配置

在 Kethe 目标的 Build Settings 中分别设置 Debug 和 Release 的 `API_BASE_URL`。默认的 `.invalid` 域名仅作占位，客户端会拒绝发送请求。填写真机能访问的完整 HTTPS 根地址，包含网关前缀，例如 `https://<测试域名>/kethe/api`。直连 NestJS 的 HTTPS 反向代理使用实际映射的前缀，例如 `/api`。无需 H5 的 Vite 代理。真机签名需选择自己的 Team 和可用的 Bundle Identifier。

## 接口与状态

- `POST /auth/login` 提交邮箱和密码。Keychain 仅保存令牌对，按 API 地址隔离。`GET /user/me` 确认当前用户，`GET /ledgers` 返回可选账本。按 API 地址和用户 ID 记住上次选择，找不到时回退到默认或首个未归档账本。
- `GET /dashboard/overview?ledgerId=…` 返回月、周、日汇总和近期流水。CNY 金额由整数字符串（分）转为 Decimal（元）。首页下拉刷新会重新获取账本、概览和用户共用的账户余额。归档账本可手动切换查看，启动时优先恢复未归档账本。
- 通过 `POST /transactions/query` 按北京时间查询当月流水，每页 30 笔，结束时间为下月 1 日零点（不含）。仅日期的记录按北京时间中午 12 点提交。
- 支持查看详情、新增收支、编辑和确认删除。已有转账和归档账本只读。无可用账户时可创建零余额现金账户，无对应分类时可创建一级分类。
- 提交结果未知时保留当前表单。新增按同一分钟、账户、收支类型和金额查询候选记录，编辑和删除按原流水 ID 核对。相同条件可能对应多笔流水，需人工核对后决定是否重试。关闭表单或退出应用不会持久化草稿。
- 受保护请求遇到 401 时共享 `POST /auth/refresh`，每个请求最多重试一次。刷新返回 401 或 403 时清除会话，网络异常保留凭证。退出先清空内存并删除本地令牌，异步尝试 `POST /auth/logout`，离线时无法保证服务端会话已撤销。

## OpenAPI 评估

登录控制器通过 `ApiWrappedOkResponse` 声明 `AuthTokensDto`，可作为模型生成候选。当前首页控制器没有为 `overview` 声明完整的包装响应和嵌套汇总 DTO。v0.2 手写所需字段，读取 `recent.list`，忽略 `trends` 和分组明细。后端补齐定义后，可用 `KetheTests/SessionTests.swift` 的登录和概览样例对照生成模型，检查业务失败的空 data 和金额字符串。

## 待在 macOS 验收

用 Kethe scheme 运行单元测试，然后在模拟器和真机核对登录、重启恢复、连续切换账本、会话撤销及换用户登录。与 H5 对照同一账本的月结余，例如接口返回 `"6480"` 应显示 64.80 元。

按[开发路线](../docs/plans/2026-12-24-ios-app-roadmap.md)核对 v0.2。在同一账本、月份和账户新增收入 100.00 元和支出 35.20 元，两端月结余和账户余额均应增加 64.80 元。将支出改为 30.00 元后增量应为 70.00 元，删除两笔后恢复原值。再从 H5 新增流水，在 iOS 下拉刷新核对。
