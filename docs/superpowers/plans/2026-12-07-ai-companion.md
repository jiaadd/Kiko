# Kiko AI Companion Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** 将现有Kiko改为原型中的AI陪伴应用，接通角色/性格/记忆、聊天、相册权益、语音及账户设置。

**Architecture:** UIKit原生页面由CompanionCoordinator管理，复用AccountStore、WalletRuntime及账户删除。新增companion Edge和私有SQL域，以服务端会话、共享版本、上下文修订与请求ID控制所有付费操作。静态品牌/角色展示图片随包，用户内容、受保护相册和余额实时读取服务器。

**Tech Stack:** Swift5/UIKit/iOS16；Foundation/AVFoundation/Speech；Supabase Postgres/Storage/Edge；StoreKit1；Node内置测试。

**Spec:** `docs/superpowers/specs/2026-12-07-ai-companion-design.md`

## Global Constraints

- 用户已批准直接开发、逐模块继续；本计划直接在当前会话实施。
- 英文、Lifestyle、名称Kiko、实际BID com.kiko.app、iOS16不变。
- 账号/钱包/8档商品ID/原旅游数据保留；无用户内容本地持久缓存。
- 3位原创成年虚拟角色；切换外观保留陪伴关系和记忆。
- 相册匹配解锁，单张11钻；完整有效AI回复5钻；失败释放、重复请求不重复收费。
- 不增加实时生图、实时通话、TTS或推送。不主动构建/启动模拟器/付款/打包/提交/发布；原生测试代码可编写但运行需用户明确授权。
- 现仓库无HEAD、所有源码untracked；不为技能创建空提交或复制空worktree。使用当前codex/foundation-auth分支和独立源码快照，保留签名设置。仅文档快照/静态检查，不称为隔离worktree。
- Supabase CLI不在PATH；先用可用CLI帮助或MCP迁移工具确定迁移版本，不手编时间戳。公司项目dmbxaalmrqnypjprlwbx。

## Review Focus

- 共享撤回、记忆删除、外观/性格切换期间旧AI请求：释放额度，不把旧上下文结果写回。
- 相册并发单张与整包购买：请求ID与权益去重，集合变化需重新报价，不能多扣。
- 断网/响应丢失后重试：先查原请求，不生成第二笔订单或AI回复。
- 跨账号/退出/删除：取消在途渲染、私有媒体读取归属、删除后台音频和新域数据。
- 麦克风/Speech拒绝、长文字及键盘：文字仍可用、固定操作栏可见、临时音频清除。

## Shared Interfaces

`POST functions/v1/companion` 使用现有apikey+Bearer；只接受精确允许的JSON字段。

- `bootstrap` → `{settings, roles, wallet, pending, ready}`。
- `age {is_adult}`；`consent {accept, version}`；`preferences {changes}` → 最新`settings`。
- settings字段：`age_state, consent_version, role_id, display_name, time_zone, appearance, personality, memory_enabled, context_version, memory_version`。
- role字段：`id, name, age, description, tags, hero_asset`（静态资源名）。
- `new_chat {request_id}` → `conversation`；`conversations {before?}` → `items,next_before`；`history {conversation_id,before?}` → `items,conversation`。
- `submit {request_id,conversation_id,question,audio_path?,audio_duration?}`、`status {request_id}` → `{request,wallet}`；request字段`id,conversation_id,status,question,answer,error,created_at`。
- `memories`、`delete_memory {memory_id}`、`clear_memories`、`delete_chat {conversation_id}`、`report {entry_id,reason}`。
- `photos {criteria}`、`photo {photo_id}`、`offers`、`unlock {request_id,photo_id?,quote_id?}` → `items`/`photo`/`wallet`；照片字段`id,role_id,title,tags,preview_asset,unlocked,url?`。私有路径只在Edge内部转短时签名地址。
- `prepare_audio {request_id}` → `{path,upload_url}`，完成上传后submit绑定；`discard_audio {path}`用于放弃清理；`audio {entry_id}`重新验证归属并返回新的短时播放地址。

服务端：`public.companion_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb,p_provider_ready bool,p_token_expires timestamptz)`；`public.companion_finish(p_user_id uuid,p_request_id uuid,p_fence uuid,p_result jsonb,p_error text)`，仅service_role可执行。前者返回私有`_work`供Edge执行模型调用，后者用版本围栏结算。bootstrap不把历史旅游对话混入。

## Task 1: 角色基础、入口与原型视觉

**Files:** 新建`Kiko/Features/Companion/{CompanionModels,CompanionService,CompanionState,CompanionUI,CompanionCoordinator,CompanionOnboardingViewControllers}.swift`；修改`Kiko/App/AppCoordinator.swift`、账号画布、LaunchScreen、资源目录；新建`supabase/schema/companion.sql`和companion Edge目录。

**Interfaces:** 产出上述bootstrap/age/consent/preferences及CompanionCoordinator；接收AccountStore与Profile，向AppCoordinator沿用删除回调。

- [x] 写Node请求验证与bootstrap权限测试，确认缺实现时失败。
- [x] 增加角色/设置表、严格会话边界、bootstrap与版本化18+/共享/偏好接口；保持原数据。
- [x] 实现主题、年龄/共享/角色选择页面和新登录根入口；无网络时显示重试。
- [x] 应用原型Logo并生成3位成年虚拟角色展示素材；修改登录文案与样式，保留账户行为。
- [x] 跑Node专项测试，执行Ruby工程成员检查、plist lint；原生不构建。

## Task 2: AI文字、记忆、历史与5钻结算

**Files:** `supabase/functions/companion/{core,provider,logic}.js`、schema增量；`CompanionChatViewController.swift`、State与Service；Node/SQL回归。

**Interfaces:** 消费Task1设置/角色，产出submit/status/history/memories及report。

- [x] 先写provider输出、围栏取消、未知请求和幂等测试（5钻值固定）。
- [x] 复用钱包锁/ledger权限及会话期限；完整保存才扣5钻，超时Cron释放；旧上下文不提交。
- [x] provider用现有SiliconFlow文字服务；角色/性格/称呼/授权记忆进入受控提示词，JSON回复附候选记忆；候选提取失败不另收费。
- [x] 固定聊天头和输入栏、历史/新对话、请求恢复、举报、可管理记忆；所有回调检查账号与generation。
- [x] 验证同ID重试、空回复、共享撤回、删除记忆和新会话不混数据。

## Task 3: 相册匹配与11钻权益

**Files:** `CompanionPhotosViewControllers.swift`；Edge签名媒体支持；schema照片/报价/权益；独立图库素材与上传脚本。

**Interfaces:** 消费Task1角色与钱包，产出photos/photo/offers/unlock。

- [x] 先写标签匹配、重复解锁、报价变化、账号归属测试。
- [x] 为每个角色准备实际不同照片；原图私有，公开预览为独立模糊资源。
- [x] 单张11钻原子入账/权益；整包明确具体未拥有照片、数量、有效期及价格，无库存不出售。
- [x] 实现Ask for a photo条件、实际候选标签、锁定/已购照片、Her photos、照片包与余额不足转充值。
- [x] 验证重复购买不扣、并发变化重新报价、不可越权下载。

## Task 4: 原型Account、性格、资料、主题与钱包

**Files:** `CompanionAccountViewControllers.swift`、`CompanionUI.swift`；复用WalletViewController/LegalDocumentViewController/AccountDeletionViewController。

**Interfaces:** 消费bootstrap/preferences，Coordinator提供充值/协议/删除路由。

- [x] 实现Account所有行、五滑杆、称呼/时区、明暗系统主题；保存成功后刷新AI上下文。
- [x] 接既有8档充值和订单观察；改钱包视觉不改价格/ID或验收边界。
- [x] 隐私页管理共享、聊天、记忆，支持邮件与使用说明；退出清除当前页面和媒体。
- [x] 静态检查入口、返回和保存失败恢复，不扩大旧社交测试范围。

## Task 5: 语音与数据删除闭环

**Files:** `CompanionVoice.swift`、聊天/Edge/SQL音频适配；Info.plist/隐私清单；account-deletion清理与公开协议。

**Interfaces:** 消费prepare_audio/discard_audio/submit，音频私有路径与request_id绑定。

- [x] 先写音频路径/大小/时长/归属和清理行为测试；补原生录音载荷契约用例并静态核对权限拒绝分支。原生用例及系统权限未运行。
- [x] iOS Speech+AVAudioRecorder录制并识别，用户确认文本再上传与发送；回放本人私有录音；取消/退出清临时文件。
- [x] 权限拒绝和识别不可用保留文字操作；每次AI回复仍只扣5钻。
- [x] 新域profile外键cascade和删除工作器清理companion音频；新隐私/共享许可列明实际数据及处理方，不复制原型训练声明。

## Task 6: 部署、完整静态验收与独立代码审查

**Files:** 迁移、Edge部署证据、`docs/AI女友改造-2026-12-07.md`、当前计划记录。

- [x] 在公司Kiko项目部署追加迁移/新Edge/协议；先回读当前表、函数/存储和身份，不触及原账号余额。
- [x] Node权限/请求/计费逻辑专项通过，SQL用事务回滚验证幂等和RLS，匿名HTTP拒绝验证；保存命令与数量。
- [x] 工程成员、Info/隐私plist、资源JSON、Swift静态语法与引用检查；没有授权不调用xcodebuild/Simulator。
- [x] 对照23原型逐页核对实现入口、读取/提交/刷新/错误恢复；运行UI一致性留待明确授权，不能用静态检查称视觉验收通过。
- [x] 用requesting-code-review做一次独立整体验证，修复重要问题并记录回归证据。
- [x] 更新计划/项目记忆并交付实际完成项与未运行边界；不提交Git或发布安装包。

## Pre-flight / Rulings

- 账号授权：新CompanionService沿用AccountStore.authorized及用户UUID围栏，不另存token。
- 结算：Task2/3同一private.wallets/diamond_ledger，保留refund_debt触发器及已有order逻辑。
- 生命周期：Task1协调器必须向AppCoordinator提供updateProfile/shutdown/刷新与删除回调，避免密码恢复或删除时遗留页面。
- Ruling：无HEAD而当前全部源码untracked，按用户当前项目路径直接改造并保存快照；技能中的Git提交/worktree脚本不适用，不制造空基线提交。
- Ruling：用户已确认设计并说“直接开始”，不再追加计划审批回合；执行本计划直到当前授权范围完成。

## Completion — 2026-12-07

- Six implementation tasks delivered; final handover is docs/AI女友改造-2026-12-07.md. Companion v2 / privacy v8 deployed and eight returned runtime files read back exactly.
- Final35Node/0fail,5rollbackSQLsuites,7publicHTTPchecks. One disposable account verified real model/media/charge/report and was purged; original11profiles/Alex475/0reserved/8SKUs retained.
- One independent final review and one fix pass completed. Four Important plus audio expiry addressed, native regression contracts authored but unexecuted. No second review requested.
- Static103Swift grammar/85app+18test members/3plists/30assetJSON/1launchXML. Eight native test methods authored; no build/typecheck/Simulator/XCTest/system-permission or visual acceptance. Earlier travel187 results do not apply.
- No Git HEAD:199file snapshot used instead of fake initial commit/worktree. No commit/push/archive/submission.
