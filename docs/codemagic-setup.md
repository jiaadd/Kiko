# Kiko Codemagic 配置

更新日期：2026-12-10。适用项目：`/Users/shangbao666/Desktop/Project/Kiko`。

## 配置值

| 项目 | 值 |
|---|---|
| 工作流 | `kiko-ios-app-store` |
| 应用名称／App Store Connect 集成名称 | `Kiko` |
| App Store Connect Apple ID | `6844414912` |
| Bundle ID | `com.kiko.travelcommunity`（用户确认与苹果记录一致） |
| Xcode 工程 | 根目录 `Kiko.xcodeproj` |
| 共享 Scheme／归档配置 | `Kiko App Store`／`Release` |
| 签名类型 | `app_store` |
| 发布认证 | `publishing.app_store_connect.auth: integration` |
| IPA 产物 | `build/ios/ipa/*.ipa` |

## 构建及上传

1. 检查原生工程、共享 Scheme 和 Bundle ID。
2. 从 Codemagic 已配置的签名资料中匹配 App Store 证书及描述文件，通过 `xcode-project use-profiles` 应用于构建环境。
3. 通过 `Kiko` 集成读取 App Store 与 TestFlight 构建号，递增并取与 Codemagic 构建计数的较大值。首包成功查询但结果为空时从 1 开始；认证或权限错误直接中止，不静默吞掉。
4. 使用 `--project Kiko.xcodeproj --scheme "Kiko App Store"` 归档、导出签名 IPA，收集 IPA、dSYM 与构建日志。
5. 使用 `auth: integration` 上传 App Store Connect。`submit_to_testflight: false` 与 `submit_to_app_store: false` 表示不自动送审，不禁用上传。

根目录 YAML 进入远端仓库后，在 Codemagic 选择该分支与 `kiko-ios-app-store`。Codemagic 后台需有名为 `Kiko` 的有效 App Store Connect 集成，以及匹配 `com.kiko.travelcommunity` 的有效 App Store 证书和描述文件。证书／私钥继续保存在 Codemagic 后台，不写入工程。

Xcode 常用方案直接命名为 `Kiko`，使用 Debug 配置及 `im.seex.sao2`；Codemagic 使用 `Kiko App Store` 的 Release 归档配置及 `com.kiko.travelcommunity`。本次仅调整方案名称与引用，已有签名团队保持原值。

### 2026-12-08 后台签名资料核对

用户首轮 Codemagic 构建已读取 `codex/foundation-auth` 的 `2df80b3` 和 `Kiko iOS App Store`，在准备签名资料时提示 `No matching profiles found`。实际后台已有 Kiko 分发证书，但尚未导入 Kiko 描述文件。已通过 Kiko 集成拉取苹果已有的 App Store 描述文件，并以引用名 `Kiko` 保存到同一 Codemagic 个人账号。导入后页面显示 `app_store`、`com.kiko.travelcommunity`、到期日 2027-12-08，Certificate 为绿色匹配标记。

此项修正位于 Codemagic 后台，无需为其重新推送源码。助手未重跑构建；完整归档、导出与上传是否成功仍需下一轮构建日志确认。

### 2026-12-08 归档推送权限冲突修正

后续用户提供 `/Users/shangbao666/Downloads/Kiko.log`。第 704–705 行显示已识别描述文件 `Kiko`，但工程仍要求 Push Notifications／`aps-environment`，现有描述文件未包含该权限，导致归档失败。此错误取代前序“尚未匹配描述文件”的诊断。

按用户已明确的“推送不用做”范围，移除应用 entitlements 中的 `aps-environment`、工程 Push capability、Debug／Release 的推送环境变量和 Info 中的推送环境。同步生成脚本及结构检查；未配置推送环境时，推送运行模块直接返回，不再调用 APNs 注册。站内消息及红点使用独立社交数据链路。

静态结构检查先因遗留推送权限失败，修正后通过（65 应用源码／16 测试源码）；plist、Ruby 语法与修改的 Swift 语法解析通过。隔离副本重新生成工程后再次通过结构检查，全部 target build settings 与修正后的原工程一致。未进行原生编译、运行、安装或重新触发 CI。这次涉及源码和工程改动，需提交推送到 `codex/foundation-auth` 后重新构建，不能仅重跑旧提交。

## Bundle ID 同步

本轮同步主程序和单元测试目标的 Debug／Release 标识、工程生成／检查脚本、URL 类型名称、商品配置中的 Bundle ID 及本地后端验单／推送 Topic 标识。已有 8 个内购商品 ID、价格、Coins 数量不变；包含旧包名前缀的 `com.kiko.app.diamonds.1499` 仍是原商品 ID，不应随 Bundle ID 改写。Keychain 的既有 service 字符串也不是签名 Bundle ID，保留以减少无关身份存储变化。

商品配置中的 `app_id: 38404916` 由 `app_id_kind` 明确标记为历史配置编号，不作为苹果 Apple ID 使用；本次 CI 唯一采用用户给出的 `6844414912`。后续启用真实 Apple 验单时，服务端 `APPLE_APP_ID` 应配置为此值，并部署同步后的 `commerce`／`commerce-notifications` 源码。推送不在本轮启用。

## 验证范围

- 官方 YAML Schema、4段 Shell 脚本语法、原生工程预检查通过。
- `scripts/check_project.rb`：65个应用源码、16个测试源码结构通过；工程／Info／Entitlements 的 plist 检查及生成脚本语法通过。
- 首包、已有构建、CI计数领先、API认证失败和无效返回，共5种构建号情况通过；Apple查询使用替身，`agvtool` 实际修改隔离副本的元数据。失败场景保持版本不变。
- 受影响的 commerce 17项和 push 12项现有回归通过，共29／0失败，使用注入传输，不发真实订单或推送。8个商品记录与原始Git版本完全相同。

未本地编译、运行或安装 iOS，未触发 Codemagic 构建、上传 IPA、送审或读取远端签名私钥。后端标识源码同步不代表已部署。详细结果在 `.planning/2026-12-02-kiko-framework-review/codemagic/`。

## 官方依据

- [原生 iOS 工程](https://docs.codemagic.io/yaml-quick-start/building-a-native-ios-app/)
- [App Store Connect 上传及送审选项](https://docs.codemagic.io/yaml-publishing/app-store-connect/)
- [iOS 签名资料配置](https://docs.codemagic.io/yaml-code-signing/signing-ios/)
- [YAML Schema 校验](https://docs.codemagic.io/partials/yaml-validate/)
