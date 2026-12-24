# Kethe iOS v0.1

Swift 6、SwiftUI、iOS 17+，使用 Xcode 16 的同步目录。打开 `Kethe.xcodeproj`，App 目标为 `Kethe`，Swift Testing 目标为 `KetheTests`。当前只使用系统框架，无第三方依赖。

## 接口配置

在 Kethe 目标的 Build Settings 中分别设置 Debug 和 Release 的 `API_BASE_URL`。默认的 `.invalid` 域名仅作占位，客户端会拒绝发送请求。填写真机能访问的完整 HTTPS 根地址，包含网关前缀，例如 `https://<测试域名>/kethe/api`。直连 NestJS 的 HTTPS 反向代理使用实际映射的前缀，例如 `/api`。无需 H5 的 Vite 代理。真机签名需选择自己的 Team 和可用的 Bundle Identifier。

## 接口与状态

- `POST /auth/login` 提交邮箱和密码。Keychain 仅保存令牌对，按 API 地址隔离。`GET /user/me` 确认当前用户，`GET /ledgers` 返回可选账本。按 API 地址和用户 ID 记住上次选择，找不到时回退到默认或首个未归档账本。
- `GET /dashboard/overview?ledgerId=…` 返回月、周、日汇总。CNY 金额由整数字符串（分）转为 Decimal（元）。下拉刷新会重新获取账本列表和概览。
- 受保护请求遇到 401 时共享 `POST /auth/refresh`，每个请求最多重试一次。刷新返回 401 或 403 时清除会话，网络异常保留凭证。退出先清空内存并删除本地令牌，异步尝试 `POST /auth/logout`，离线时无法保证服务端会话已撤销。

## OpenAPI 评估

登录控制器通过 `ApiWrappedOkResponse` 声明 `AuthTokensDto`，可作为模型生成候选。当前首页控制器没有为 `overview` 声明完整的包装响应和嵌套汇总 DTO。v0.1 手写所需字段，忽略 `trends` 和 `recent`。后端补齐定义后，可用 `KetheTests/SessionTests.swift` 的登录和概览样例对照生成模型，检查业务失败的空 data 和金额字符串。

## 待在 macOS 验收

用 Kethe scheme 运行单元测试，然后在模拟器和真机核对登录、重启恢复、连续切换账本、会话撤销及换用户登录。与 H5 对照同一账本的月结余，例如接口返回 `"6480"` 应显示 64.80 元。
