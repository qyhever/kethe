**推荐。如果 Kethe 接下来只考虑增加 iPhone 客户端，并且准备长期维护，我建议直接采用 Swift + SwiftUI 开发原生 iOS App。**

看了当前项目的技术栈和业务功能，我认为 Kethe 这类记账应用非常适合原生开发。

## 一、技术方案对比

目前主要有四种选择。

| 对比项 | Swift + SwiftUI | React Native | Flutter | Capacitor |
|---|---|---|---|---|
| 开发语言 | Swift | TypeScript | Dart | TypeScript |
| 原生体验 | ⭐⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐⭐ |
| 性能 | ⭐⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐⭐⭐⭐ | ⭐⭐⭐ |
| 现有代码复用 | 低 | 中 | 低 | 高 |
| iOS 系统能力集成 | 优秀 | 良好 | 良好 | 一般 |
| Android 支持 | 不支持 | 支持 | 支持 | 支持 |
| 初期开发成本 | 较高 | 中等 | 较高 | 低 |
| 个人推荐程度 | **首选** | 次选 | 备选 | 快速落地 |

结合当前项目：

- **只做 iOS，追求长期体验**，选择 Swift + SwiftUI。
- **未来明确要做 Android**，优先考虑 React Native。
- **希望尽快将现有 H5 打包成 App**，选择 Capacitor。
- **希望重新建立统一的跨平台客户端**，可以考虑 Flutter。

## 二、为什么 Kethe 特别适合 Swift

记账应用属于高频、短时间操作的工具类应用，原生开发可以在很多细节上提升使用体验。

### 1. 更好的记账体验

- 原生自定义金额键盘
- 数字输入触感反馈
- 流畅的流水列表滚动
- 左滑编辑、删除流水
- 原生底部弹窗
- 原生日期选择器
- 深色模式
- 原生页面切换动画

这些功能使用 SwiftUI 实现都比较自然。

### 2. 可以充分利用 iPhone 系统能力

这是我最推荐原生开发的原因。

| 功能 | Apple 技术 | Kethe 应用场景 |
|---|---|---|
| 桌面小组件 | WidgetKit | 展示今日支出、本月结余 |
| 锁屏小组件 | WidgetKit | 快速进入记账 |
| 快捷指令 | App Intents | 自动化记账 |
| Siri | App Intents | 语音记录支出 |
| 面容识别 | LocalAuthentication | 打开账本时验证身份 |
| 本地安全存储 | Keychain | 保存登录凭证 |
| 原生统计图表 | Swift Charts | 收支趋势、分类统计 |
| 本地数据库 | SwiftData | 离线记账、数据缓存 |
| 操作按钮 | App Shortcuts | 一键进入快速记账 |
| 消息通知 | UserNotifications | 每日记账提醒 |

例如，后续可以实现这样的使用流程：

> 长按 iPhone 操作按钮 → 弹出快速记账页面 → 输入金额 → 选择分类 → 保存。

甚至可以通过 Siri 说：

> 用 Kethe 记一笔午餐支出 35 元。

这些功能对于记账应用有很高的实际价值。

## 三、推荐的 iOS 技术栈

如果现在从零开始开发，我建议采用以下方案。

| 技术领域 | 推荐方案 |
|---|---|
| 开发语言 | Swift 6 |
| UI 框架 | SwiftUI |
| 最低系统版本 | iOS 17.0 |
| 架构 | MVVM + Repository |
| 状态管理 | Observation（`@Observable`） |
| 网络请求 | URLSession |
| 异步处理 | async/await |
| 数据解析 | Codable |
| 本地数据库 | SwiftData |
| 登录凭证 | Keychain |
| 统计图表 | Swift Charts |
| 路由管理 | NavigationStack |
| 依赖管理 | Swift Package Manager |
| 单元测试 | Swift Testing |
| 国际化 | String Catalog |

优先采用 Apple 官方框架，减少第三方依赖。最低支持 iOS 17 是我的初步建议，主要考虑 SwiftData 和 Observation 的可用性，后续可以根据实际用户设备分布调整。

## 四、现有项目如何扩展

建议继续保持当前仓库结构，新增一个独立的 iOS 子项目。

```text
kethe/
├── kethe-backend/             # NestJS 后端
├── kethe-frontend-h5/         # React H5
├── kethe-ios/                 # Swift 原生客户端
│   ├── Kethe.xcodeproj
│   ├── Kethe/
│   │   ├── App/
│   │   ├── Core/
│   │   │   ├── Network/
│   │   │   ├── Storage/
│   │   │   ├── Auth/
│   │   │   └── Extensions/
│   │   ├── DesignSystem/
│   │   ├── Models/
│   │   ├── Repositories/
│   │   ├── Features/
│   │   │   ├── Login/
│   │   │   ├── Home/
│   │   │   ├── Transaction/
│   │   │   ├── Statistics/
│   │   │   ├── Account/
│   │   │   ├── Category/
│   │   │   ├── Member/
│   │   │   └── Settings/
│   │   └── Resources/
│   ├── KetheWidgets/
│   └── KetheTests/
├── docs/
├── DESIGN.md
└── AGENTS.md
```

整体架构如下：

```mermaid
flowchart TD
    A[React H5] --> C[NestJS REST API]
    B[SwiftUI iOS App] --> C
    C --> D[(MySQL)]
    B --> E[(SwiftData 本地缓存)]
    B --> F[Keychain]
    B --> G[WidgetKit]
    B --> H[App Intents]
```

**现有后端可以继续复用，无需为 iOS 重新开发一套后端。**

建议通过 Swagger / OpenAPI 生成 Swift 接口模型和客户端，降低后续维护两套前端接口的成本。

当前项目中需要特别关注以下几点：

- H5 使用 `localStorage` 保存 Token，iOS 建议使用 Keychain。
- H5 使用 Vite 代理转发请求，iOS 需要配置可直接访问的 API 地址。
- 现有 WebAuthn 登录需要适配 iOS 原生 Passkey。
- 金额建议使用 `Decimal`，避免直接使用 `Double` 进行金额计算。
- 保持两端的金额精度、日期、时区和统计口径一致。

## 五、SwiftUI 对 React 开发者友好吗？

我认为比较友好。两者都是声明式 UI 开发方式，很多概念可以相互对应。

| React | SwiftUI |
|---|---|
| Function Component | `struct View` |
| JSX | `body` |
| `useState` | `@State` |
| Props | View 属性 |
| 双向状态传递 | `@Binding` |
| Context | `@Environment` |
| Zustand | `@Observable` |
| `useEffect` | `.task` / `.onAppear` |
| `map` | `ForEach` |
| React Router | `NavigationStack` |
| CSS Flexbox | `HStack` / `VStack` |
| Fetch | `URLSession` |

例如，一个简单的记账金额输入组件。

```swift
import SwiftUI

struct AmountInputView: View {
    @State private var amount = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("支出金额")
                .foregroundStyle(.secondary)

            HStack {
                Text("¥")

                TextField("0.00", text: $amount)
                    .keyboardType(.decimalPad)
            }
            .font(.system(size: 42, weight: .semibold))

            Button("保存记账") {
                // Save transaction
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}

#Preview {
    AmountInputView()
}
```

有 React 和 TypeScript 基础的话，SwiftUI 的页面开发相对容易上手。主要学习成本集中在 Swift 类型系统、并发模型、状态生命周期以及 Apple 平台机制上。

## 六、需要注意开发环境

我看到你当前使用的是 Windows 开发环境，这一点需要提前考虑。

| 开发条件 | 是否需要 |
|---|---|
| Mac 电脑或远程 macOS 环境 | 需要 |
| Xcode | 需要 |
| iPhone 真机 | 强烈建议 |
| Apple Developer 付费会员 | App Store 发布需要 |

Windows 可以编写 Swift 代码，但完整的 iOS 编译、模拟器调试和签名发布需要 macOS 与 Xcode 环境。[Apple 官方 Xcode 环境要求](https://developer.apple.com/support/xcode/)

如果准备长期开发，购买一台 Apple Silicon 的 Mac mini 也是比较合适的选择。

## 七、建议的开发路线

不建议第一版就把 H5 所有功能全部迁移过来。

### 第一阶段：核心记账闭环

- [ ] iOS 项目基础架构
- [ ] 设计系统与主题
- [ ] 网络请求与 Token 刷新
- [ ] 邮箱验证码登录
- [ ] 首页
- [ ] 新增收入与支出
- [ ] 流水列表
- [ ] 流水编辑与删除
- [ ] 基础统计

### 第二阶段：功能对齐

- [ ] 账户管理
- [ ] 分类管理
- [ ] 成员管理
- [ ] 消费项目管理
- [ ] 高级筛选
- [ ] 完整统计报表
- [ ] Passkey 登录

### 第三阶段：iOS 特色功能

- [ ] Face ID 应用锁
- [ ] 桌面小组件
- [ ] 锁屏快速记账
- [ ] 快捷指令记账
- [ ] Siri 语音记账
- [ ] 离线记账与同步
- [ ] 记账提醒

---

## 我的最终建议

结合 Kethe 当前的项目情况，我会选择：

| 端 | 技术方案 |
|---|---|
| H5 | 保持 React 19 + TypeScript |
| iOS | **Swift + SwiftUI** |
| 后端 | 保持 NestJS + MySQL |
| 接口规范 | OpenAPI |
| Android | 有明确需求后再决定 |

H5 继续承担跨平台访问的职责，iOS 专注于原生体验，两端共享业务规则、接口和设计规范。

**如果这是一个准备长期迭代的个人记账产品，并且你自己也是 iPhone 用户，我非常推荐直接上 SwiftUI。** 即使需要额外维护一套客户端，快捷记账、小组件、系统自动化这些能力也值得投入。