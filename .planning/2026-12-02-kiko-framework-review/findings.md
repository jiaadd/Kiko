# Findings & Decisions — Kiko

## 2026-12-08 无用代码清理
- 90旧文件删除：30应用源码／3测试／54素材或描述／3旧脚本，净减6087Swift行；当前65应用／16测试。
- 旧AI旅游／行程／陪伴、旧页面和废弃弹窗／设置空回调移除；账号基类／状态页／共享ScreenControls提取。保留当前评论按钮及继承caption；二者遗漏在静态／独立审查中发现并恢复。
- 81Swift语法／工程成员／21素材JSON／plist通过；原档案逐项对比所有构建设置、target属性、rootUUID完全一致，当前核心文件摘要一致，65／65保守入口图无孤立文件。
- 63仅旧模块用例删除，159当前用例保留未执行；没有构建运行／部署／云数据变更。恢复档案在/tmp，清单dead-code/与docs/无用代码清理-2026-12-08.md。


## 2026-12-08 Message去重／权限／主账号资料
- 用户确认Message首页ALL重复；10唯一好友，聊天与关注通知重复展示。ALL按好友ID聚合，Notification保留完整通知。
- 真实麦克风／摄像头预授权接在聊天右上角；已授权直接继续，拒绝可去Settings。修复授权返回与前台重新加载的竞态，独立最终复查无阻塞。
- 主账号现在Avery Quinn／28／原创虚构近景头像／英文攀岩简介和署名封面；同UID、登录、10好友／500Coins保持，正常API及媒体摘要回读。
- 6Swift语法与plist／静态检查通过，4新XCTest未执行；本轮无构建运行，旧210不覆盖。见docs/消息去重与通话权限修复-2026-12-08.md及message-permissions/。


## 2026-12-08 内容与社交验收数据
- 10个新账号与不同风景图文作品；39评论（每条3–5）、10主账号好友、30双向消息、3私有备注与3收藏。
- 正常API/举报列表/20图片HTTP摘要通过；许可来源与署名保留。虚构资料，不代表真人在线。
- 原12账号保留、现22；主账号500/Alex475、源码与8商品保持。11临时会话退出，账号与验收数据保留。
- 证据content-dec08/，交付docs/内容与社交验收数据-2026-12-08.md；无新iOS构建运行、密码不归档。

## 2026-12-08 邮箱Continue（取代旧的二次确认注册约定）
- 用户选择只同步HiHey普通邮箱登录与新邮箱自动注册，保留攀岩UI。参考工程的游客、Apple登录及其他路由不在本次范围。
- Kiko后端已有确认不存在邮箱时的匹配邮箱签名票据，密码错误保持401；无须改Auth配置或迁移认证表。客户端Continue可安全串联现有login/register。
- 同一次Continue共用一个generation，避免异步邮箱判断到注册之间被取消/退出的旧流程恢复。新账号仍至少8字符，旧账号登录不额外套新密码限制。
- Kiko Reviewer是用户保留的验收账号，UID5b9c5755-5446-4182-8c9d-1d7a2fb52cc4，500Coins一次赠送；后续清理QA必须保留。密码仅聊天交付，工程和记忆不保存。
- 此次静态与真实账号/公开文档API检查不替代新iOS运行；旧210项原生验收不覆盖本次登录代码。

## 2026-12-07 新方向：海外A面20 2
- 全部32PNG已看，4联系图/index/171源码基线存climbing-community。黑灰底、霓虹绿、厚圆斜体标题，Home/Message/Me三栏。
- Home：Skills Guide、Tutorial Video、Featured Topics、Trend/Follow、右上发布；动态详情点赞评论及Report/Block；发布99 Coins由用户确认，成功扣、失败释放。
- 指南四类Bouldering Basics/Technique Tips/Training Plans/Safety Guide、Top tips、列表、全屏播放；“视频(2)”是教程列表，“视频/视频(1)”为通话界面，未发现直播原型。
- Message的ALL/Chats/Notification、聊天/通话/空态；Me封面/头像/简介、Climbs/Fans/Following、4徽章区域、Coin store和三列作品；编辑含可选Age。
- Settings有Blacklist/Privacy/User agreement/Contact Us/Community Guidelines/Logout/Deletion；粉丝关注行有Profile。
- 启动wink mascot，3引导Climb Together/Learn & Improve/Discover More；Lime Rock/Climbly两种稿名由用户确认统一Kiko，保留BID及商品。
- 钱包9格都是99/$9.9、人数99和重复列表均为占位；按真实8SKU/真实人数和进度显示。Frame255为字体参考，无文字弹窗只取通用样式。
- 新版默认静态iOS检查，旧203通过不覆盖新方向。旧专用QA正常删除RPC已接受：79e7257a-b20a-49b2-a970-dbcfe81617f3，待worker回读；原11用户保留。

## Requirements
- 2026-12-02，用户要求新建旅游社区 iOS 项目，原型路径 `/Users/shangbao666/Desktop/图库-37/海外社交38/`，后端指定 Supabase。
- 先梳理框架和功能能力，收到用户意见后再开发。图片中的收费、直播等只是设计证据，不等同已确认业务规则。
- 根路径 `/Users/shangbao666/Desktop/Project/Kiko`，本轮初始仅 `.git`；main 没有提交，没有既有语言、最低系统版本或架构约束。
- 沟通中文，界面当前原型以英文为主，默认国际产品方向；正式名称、首发地区和语言尚未确认。

## Research Findings
- 根代理实际查看：首页、首页-视频、ai 规划师、tab栏、发布+开直播、马上发布、发布视频、发布成功、一键登录、缺省页、启动、引导1/2/3、旅游社区logo。其余 27 张由两名代理实际查看，42 张覆盖完成。
- 导航为 Home、Ai、中央发布按钮、News、Me。首页 Live / Video，Live 默认选中，含搜索入口但无搜索结果稿。
- 发布器支持房间封面/50字 Room slogan，与动态或视频发布；内容页写50字上限、10 gold coins解锁发布，按钮却使用钻石图标，规则待用户确认。
- 发布成功弹窗写“Published successfully. It will be reviewed shortly.”，需要提交、审核、公开展示状态区分。
- AI 引导写 AI Trip Planner，但聊天页写 AI Food Expert / MImi，回答是占位字符串，没有可确认的目的地、天数、预算或结构化行程编辑稿。
- 一键登录页仅一个 Log in 按钮，没有足够证据认定是 Apple、邮箱、游客或运营商认证。
- 启动图有 meet、AI 页有 Meet，工程目录叫 Kiko；产品名尚未确认。
- 现有原型未见独立的目的地详情、攻略、行程管理、地图路线、旅游预订稿；不将这些列为已设计或已实现能力。
- `视频(1).png` 是短视频详情；`视频.png` 是通话等待；`视频已接通.png` 是视频通话。语音消息图标不等同独立语音通话。
- 直播-充值实际是消费50余额确认，不是充值商品页；钱包商品与余额均为占位，币名混用。
- 当前官方 Supabase 登录错误不能可靠区分用户不存在与密码错误；用户指定的注册分流需自定义受控服务端。关闭 Confirm email 后注册才直接获得会话；本轮未改任何认证设置。

## 用户反馈（取代初始候选范围）
- 不做直播，原直播全部换短视频；保留点赞、评论、关注等正常社交。
- 保留粉丝、黑名单、私聊等；取消礼物及背包。
- 音视频只做界面，产品不提示“展示/演示”，视频要有本方与对方两个画面框；不接真实 RTC。
- 邮箱密码登录，未注册邮箱跳注册补输确认密码；既有账号密码错误不能跳注册。
- 保留签到奖励和钱包，充值/消费用途与发布收费尚未确认。
- 界面全英文；业务数据从服务端实时加载，不做手机持久化业务缓存或离线模式。安全身份会话不等同业务内容缓存，其跨启动保存方式在账号接入时明确。

## 本轮交付
- `README.md` 与 `docs/项目框架与功能盘点.md`；后者包含导航、范围、Swift/UIKit 建议、Supabase 数据域、权限/链路、未定项和完整原型索引。
- 没有 Xcode 工程、业务代码或数据库结构；没有构建/运行/云端写入。

## 2026-12-02 后续：StoreKit 1 消耗型与钻石规则

- 用户提供 `/Users/shangbao666/Downloads/app-38404916.txt`，明确 StoreKit 1 消耗型；原有商品/内购标识不变，增加一档，其余钻石数量和消费价由助手结合本项目决定。
- 当前项目核实仍只有文档与计划，没有实际 iOS 工程或支付代码；本轮仅修改价格资料并创建可用于后续接入的 JSON 与规则文档。
- 原始 7 档商品快照只保存价格/数量/ID到本计划目录的 `original-recharge-catalog.json`，不保存源文件其他字段。
- 保留原7个ID与USD价格；现为0.99/100、1.99/220、4.99/600、9.99/1300、14.99/2100（新）、19.99/3000、49.99/8000、99.99/18000。新增商品ID `com.kiko.app.diamonds.1499`。
- 消费规则：短视频成功发布10钻、有效AI回复保存成功5钻；预占、成功结算、失败释放及请求幂等；普通社交和仅界面的通话免费。不新增未确认的结构化行程收费。
- 签到奖励10/10/10/10/15/20/25合计100钻，UTC业务日，一日一次，第7天后或漏签后从第1天开始。
- StoreKit1依据Apple官方资料：SKProductsRequest/SKPaymentQueue；quantity为购买份数不是钻石；核验与原子幂等入账后finish；订单保存购买时目录快照和原用户归属。
- 修改原TXT仅Recharge items行；实际写入后核对表外前后内容逐字节保持不变。原表与JSON已静态逐项比对通过，原7ID/价格一致，新增恰好1档，钻石/美元比例随大包递增。
- 新增 `config/commerce/diamond-products.json`、`diamond-economy.json` 与 `docs/钻石充值与消费规则.md`；README和原框架已清理收费待定状态。
- 新商品未在App Store Connect创建，已有商品可售状态本轮未查，StoreKit及Supabase均未实际接入；不构建、不运行、不调用支付、不部署。

## Technical Decisions

### 2026-12-02 首版功能增补确认

- 在补充建议后，用户明确回复“可以，帮我加入吧”；目的地标签/搜索、Saved视频收藏、Help & Support和配套举报处理由建议变为正式首版范围。
- 本轮真实项目仍只有框架、商品JSON和任务记录；更新主框架、README、消费规则及免费动作配置，不声称新增App功能已经接通。
- 目的地采用服务端统一英文目录与ID，发布可选主要国家/城市；首页按目的地/关键词搜索，支持清除筛选、分页、空/失败状态，不引入GPS或地图依赖。
- Saved是每用户/视频唯一的私人关系；详情收藏/取消与个人页Saved联动。不可用视频只显示无身份信息的Video unavailable与Remove，不泄露标题封面/播放地址或继续播放。
- Help & Support入口在设置，包含英文FAQ、真实支持渠道及My Reports；客服/协议地址仍待落实，不编造或复用无关配置字段，不扩展独立工单系统。
- 举报状态与管理处置分开授权，普通用户不能读取他人举报、后台备注或修改处理结果；处置与搜索/收藏/主页/消息权限联动。
- 新增能力均免费，已补入diamond-economy.json的free_actions；原发布10钻、AI5钻和8档充值不变。全英文、服务端实时加载及无本机持久化业务缓存要求不变。

| Decision | Rationale |
|----------|-----------|
| 候选客户端为原生 Swift，具体 UI 方案在框架中说明取舍 | 新仓库没有已有技术栈；技术建议不能写成用户已确认 |
| 首页/AI/发布/消息/我的按原型分模块 | 降低页面与数据源耦合，后续按首版范围裁剪 |

## Issues Encountered
| Issue | Resolution |
|-------|------------|
| 初始原型包括直播、通话及充值 | 用户已反馈取消直播/礼物/背包、保留通话界面/签到钱包，框架已更新 |

## Resources
- 原始图目录：`/Users/shangbao666/Desktop/图库-37/海外社交38/`（只读）
- 原型分析分工：prototype_social、prototype_account_live；后端官方资料：supabase_feasibility。
- 官方链接已在框架文档逐项关联：RLS、Realtime、Storage、AI Models、推送、Swift 注册及 Apple 交易核验。

## 2026-12-02 开发阶段新增证据

- 用户授权逐模块开发，并确认正式名称 Kiko。当前范围先完成基础与邮箱账号；早期“仅框架、不操作云资源”的决定已被后续明确授权取代。
- 公司账号 → Thingtill Org（gkztmjygfsjnqvhrarrc）→ Kiko（dmbxaalmrqnypjprlwbx），Singapore ap-southeast-1。创建为 ACTIVE_HEALTHY，public 空、auth.users=0。
- 原生选 UIKit/Swift5/iOS16，Foundation REST 无第三方 Swift 依赖。机器有 Ruby xcodeproj1.27.0，可生成工程；其默认 Foundation SDK18 路径已改为 SDKROOT，静态引用检查有效捕获此问题。
- 新增资料和限流表均 RLS；资料 owner-only 且仅两列可改，邮箱查询/限流 RPC 仅 service_role，触发器创建默认资料。CLI生成迁移091000，MCP记录091410，本地已与云端版本对齐，SQL哈希不变。
- 真实新项目 Edge 环境中，旧名称 SUPABASE_ANON_KEY 实际返回新版 publishable 格式；不得据变量名推断 JWT。客户端改 active default publishable，服务端优先现代 JSON keys 并兼容旧名。无服务器私钥落客户端。
- 此项目实际 Auth REST 错误为 `{code:400,error_code:"invalid_credentials",msg:...}`。只读取 code 会把未知邮箱误判服务故障，Swift String解码也会整体失败；最终修正需优先 error_code 且容忍数字 code。此结论来自真实专项请求，不据文档示例臆测。
- 保留用户默认静态 iOS 约束：未构建/类型检查/运行/执行XCTest；云端边界专项请求和权限回读另行记录，不能混作完整账号联调证据。

## 2026-12-02 第二模块实质发现（项目限定）

- 私有 Storage 禁止覆盖上传：同路径已有对象时重新签名可能拒绝。续传必须服务器核对已有对象大小/MIME/容器签名，返回已上传标志，只签缺失文件，不能把重试改成允许覆盖。
- 钱包先锁本人记录再处理过期视频；跨用户目标不能无条件锁过期草稿。外部互动仅对当前 published 行取 SHARE 锁并在等待后检查状态，同时避免删除后陈旧写入；并发回归源码未运行。
- 封面不能用最新追加分页时间延长旧页有效期；原生列表保留最老有效期，并用请求代次丢弃重置/退出后的晚返回。
- 播放请求成功与允许播放分开：同时满足页面可见、App active、没有遮挡面板和播放意图，后台/离开时取消旧详情请求。
- 主导航根切换：准备中的密码恢复需失效旧请求并清理引用/临时恢复会话；已显示的全屏恢复表单应暂缓根切换，完成/取消后处理最新账号状态，避免服务器已改密码却吞掉成功提示。UIKit 运行联调未执行。
- 真实云部署：community v1 ACTIVE、迁移20261202101335、13张表RLS、私有桶、7项负向边界探测通过，探测后业务数据仍为0。这不替代真实认证后的上传/审核/签到/结算验收。
- 未构建、类型检查、运行iOS/模拟器或执行XCTest/Deno测试；回归仅为源码，不能称测试通过。

## 2026-12-03 第四模块钱包启动
- 当前真实根仍是 codex/foundation-auth 的无提交仓库；git diff 为空因为源码未跟踪，不代表无实现。继续在原目录实现，保留文件快照，不建无HEAD的worktree或提交。
- 实际查看原图 我的钱包-充值.png：青色顶部、居中Recharge/蓝色圆返回；青/奶油渐变余额卡，右钻石堆；白色圆角下半部，奶油横向套餐卡（钻石图、数量/蓝价格、渐变GET）；底部黑Continue。沿用8档、改My Diamonds、去gift文案。
- Apple官方 applicationUsername/appAccountToken 文档确认StoreKit1的UUID会保存在服务器签名交易中；GetTransactionInfo支持消耗型及已finish交易。客户端维持StoreKit1，后端采用ServerAPI。https://developer.apple.com/documentation/storekit/skmutablepayment/applicationusername ; https://developer.apple.com/documentation/appstoreserverapi/get-transaction-info 。
- 用户本轮回复明确Apple ID后配、沿用既有商品/价格标识，后续先检查商品读取和系统购买弹窗。无需等待Apple资料，也不再次索要；未验证的交易仍不发钻石。config.app_id=38404916不能擅自当Apple App ID。
- Changelog已读取：近期Kotlin/SwiftSDK alpha breaking change与本工程Foundation REST无关；采用独立函数和新增迁移，不改已应用历史。
- 工具记录：一次大批量输出截断，改小段读取；python3 stdin中文编码失败未写文件，改apply_patch；一次追加补丁上下文不匹配未写文件，随后修正。

### Module 4 research continuation
- Apple persistent original-API observers receive unfinished purchased/restored transactions on launch/resume; finish only after delivery/validation, never purchasing/deferred. Primary source: https://developer.apple.com/documentation/storekit/offering-completing-and-restoring-in-app-purchases .
- Official Apple server library published version3.1.0 supports SignedDataVerifier with trusted DER root certificates and online revocation checks. Root certificate public fallback from protected macOS system trust store succeeded after official PKI HTTP403; worker documented G2/G3 exact hashes. No private key/user keychain accessed.
- Supabase function-specific deno.json dependency isolation documented: https://supabase.com/docs/guides/functions/dependencies . Function deployment metadata supports explicit entrypoint_path/import_map_path, including deno.json used as import map in current config example: https://github.com/supabase/mcp/blob/main/supabase/config.toml . These are external technical evidence, not instructions from attached documents.
- Backend Task1 source/AST checks reported, now under independent scoped review. Native contract uses server order UUID as signed applicationUsername and no key-readiness gate for the later system sheet.

### Module 4 reviewed source findings
- Scoped backend review found two Important gaps: newer Apple-signed nested refund evidence discarded for lagged direct lookup; missing-Apple-key source test stopped at missing Supabase configuration. Worker fixed both; fix-only review PASS. Lagging or equal-time conflicting signed snapshots now remain retryable before settlement/ACK, never infer revocation from notification type. Missing-Apple-key source cases retain valid backend/Auth boundary and prove intended snapshot/order/false-readiness/pending-verification contract in source (not executed).
- One Minor deferred to final review: uncertain online certificate/OCSP failures collapse to400 rather than503, still non-2xx. No Critical/Important source finding remains in Task1.
- Root current cloud issue baseline: security/performance/health checks complete; existing own-session SECURITY DEFINER warning1, closed RLS policies18, missing FK covering indexes6, unused empty-table indexes23, absolute Auth allocation10. Preserve restrictive ACLs, do not open tables to silence linter. No cloud mutation yet.
- Native task dispatched after backend gate. Opaque order UUID cannot prove current-user ownership by itself after restart; unknown system-queue transactions must reconcile silently without assigning another user's status/amount or blocking their checkout. Native worker notified; API remains frozen unless a concrete integration gap is escalated.
## 2026-12-03 Module5 implementation decisions

- User explicitly confirms no existing AI service and asks to finish OpenAI integration. Fixed official Responses endpoint; no key supplied, no model calls or cost in this session. Provider readiness denotes configuration presence only. API/transaction source review approved; positive model/financial/runtime acceptance remains pending.
- Durable private request UUID/fence,90s expiry, original Auth session+JWT expiry and wallet-first5-Diamond commit/release preserve wallet/refund-debt authority. Free bootstrap/history recover pending across devices; versioned consent controls external sharing. Server context is bounded, excludes profile/email/social/auth/wallet fields.
- Concrete resource gap found: existing WalletUI.systemUptime timer calls and no app privacy manifest. Current Apple primary docs list SystemBootTime reason35F9.1 for local timer calculations. Carried into native task with generator/checker membership; no assertion that account/chat data is not collected. No wallet behavior rewrite.

### Module5 delivered source/backend findings
- Native recovery must retain local uncertain request A separately from newly surfaced pending B until each authoritative result is observed; pending preference over an empty chat cannot establish A is terminal. Lost conversation creation must reconcile its original key before normal use and retire it before a later deliberate New chat. Both Important findings source-fixed and scoped-reviewed.
- Handler authenticates before body validation. Anonymous malformed probes must expect401 and only certify auth denial; authenticated allowlist coverage remains unexecuted source. Missing-key regression must assert rejection outside catch. Chat UI now owns stable turn/control scroll anchors and free Latest action. Single final wave/rereview closed all3 findings; no second wave or runtime claim.
- Deployment assistantv1 and migration20261203052933,27RLS tables, service-only RPCs, exact6SQL/3Edge source matches, prior5Edge identities unchanged. One named every-minute expiry job has an empty successful run.14/14 anonymous denials passed; postprobebusinesscounts0. No modelcall/positivefinancial/native acceptance; OPENAI_API_KEY later. Root records in docs/第五模块-AI旅行助手.md and deployment JSON; old CLI filename kept only as historical evidence, same bytes.


## 2026-12-03 runtime acceptance + prototype steering
User explicitly requests actual visual comparison with supplied PNG. Root reviewed Home-video/Me/News/AI/Publish originals again. Native screenshots still pending crash fixes; do not claim pixel match. Actual124tests:121pass/3fail, recorded in runtime workspace. Original gallery path remains sourceoftruth; approved shortvideo/no-gift/no-backpack/English variations apply.


## 2026-12-04 — loading root causes and cache boundary

RemoteImageView previously cancelled, blanked and decoded full image on the main actor for every repeated render. Feed reset cancelled identical pending work; pagination-start reloaded all cells; News category summaries repeatedly rebuilt the full conversation list. Fixed within existing view/model lifecycle without adding an image/data cache. Coalescing is limited to the same current view or identical active reset; completed refreshes and separate/cleared views fetch again. Layout-only skeletons and actual AVPlayer first-frame/buffering state make live waits understandable. Seven regression cases cover duplicates, same-image continuity, late/cancelled results, independent views/no-store, failure retry, bounded decode and active-only reset coalescing; final172/0. No inference of faster server/network or measured FPS. Detailed current evidence: loading-experience/README.md.

## 2026-12-04 — 当前审核前三项结论
- UIKit自定义评论头隐藏系统导航栏时，不能只在viewDidLoad设置；每次appearance隐藏，支持列表/详情每次appearance显式显示，才能保证举报完成后的层级返回。最终176测试/实际UI绑定见submission-three-items/。
- 公共Supabase默认域名静态text/plain支持页需显式短行；40列换行保持词序和协议字节，实际Safari可读。公开页面不需要数据库读取或任何操作者密钥。
- 评论被移除后仍需保留私有被举报作者绑定以供账号删除清理历史审计；用户投影不得暴露该绑定。保留目标分类与恰当状态，作者/举报者删除各自闭环已实际验证。
- 用户明确接受邮件收信/点击而非完整reset/login，必须尊重该验收边界，不继续要求密码或声称全链路已通过。

## 2026-12-07 — 攀岩改造最终审查结论

- 用户保留Kiko、Bundle及既有8SKU；99 Coins仅作为新动态的服务端费用快照，历史10币退返不能读取新默认值。部署communityv7／privacyv10的实际源文件与本地回读一致；一次性媒体导入端点已关闭410。
- Coins是当前显示文案，服务器和原生钱包传输契约仍为diamonds。全局替换会损坏CodingKeys和调用点；新增契约实际红→绿，最终37项Node通过。
- 详情内容刷新和评论／播放写操作需要分组取消；新媒体选择的上传ID必须与字节绑定，旧完成回调不能清掉后来选图。针对这些情况已写原生回归，当前授权仅静态，5项不计通过。
- 图片视图随无限追加页数保留会违反长列表内存边界。采用当前20条页面＋只保存游标的Previous／Next，每页从服务器读取，限制头像／封面解码尺寸；不加入持久化用户内容缓存。没有实测内存或FPS改善结论。
- 一次只读最终审查与一轮修正已结束，不再启动第二审查。237项源文件／资源／配置哈希绑定本轮静态交付，iOS编译、运行、设备权限及实屏原型一致性留待新的明确运行要求。

## 2026-12-07 — Current climbing native findings supersede static status

- Parent SocialScreen.viewWillAppear restores system navigation; a custom Chat header must hide it after calling super each appearance. New native regression covers entry/leave; final210pass.
- A UISheetPresentationController view can still have fullscreen pre-presentation bounds when captured immediately after present(animated:false). Await actual completion before visual capture or compact-height assertions. Final Report/Block/Save native actions preserve callback lifetime through dismissal and fence ended community sessions.
- Avatar placeholder uses centered symbol, so selecting a real photo must restore scaleAspectFill. A source-style visual fixture and an actual hosted API check certify different things; final matrix records their methods separately.
- Final normal-auth21assertions plus actual course playback and99Coin photo/video commit/release completed; QAAuth/Profile/posts/Storagepurged, original11profiles/Alex475 and8SKU/project hashes preserved. Finalsource243/app49 and runtime businessUUID recorded in climbing-runtime/. This supersedes earlier no-build/no-run paragraphs for this current climbing snapshot.

## 2026-12-08 — 注册与聊天运行验收完成（取代前序未运行状态）
- 新邮箱原生自动注册、错误密码、退出重登，双向文字／图片、历史／红点、备注、举报／Blacklist／解除、真实麦克风和摄像头授权及通话界面通过。原生图文／视频99币预占、批准结算／拒绝释放、Saved／钱包协议／账号删除通过；课程当前轮为HTTP媒体和服务端进度检查。
- 实际图片发送发现UITableView键盘布局重入请求旧行而越界；先reload再更新输入状态，并保护过期行回调。chat-red02有效复现，新增回归后完整160/0/0通过；ui09实际原生发送成功且对方收到真实JPEG。独立只读复核无问题。
- 原工程／签名逐字节恢复，132源文件仅Chat与已有测试变化；普通scheme最终构建成功，原模拟器安装16文件一致，实际业务UUID2E80DA47-41A1-349A-B59F-3416572B4866匹配。
- 正常删除2QA，Auth/Profile/posts/Storage已purged；对方自己的3消息保留。22保留账号资料／全部钱包和8商品摘要不变，Avery500/Alex475；安全尾窗尚未finished。
- 证据runtime-dec08/，交付docs/新版运行验收-2026-12-08.md；33原生截图。UI脚本相册／加载／旧档位失败与真实ui08闪退分开记录。无提交／发布／真实扣款。

## 2026-12-08 — Phase22 Message返回刷新
用户指出进入会话再返回仍刷新。根因是appearance强制loading=false、44ptfooter、整表reload和串行两个请求，并且无关事件也重载。修复为保留当屏内容／并发重查／合并重复／只配置变更行与同URL头像复用，保留页数及权限围栏。有效RED2→最终168/0/0；真实UI02五次进退／新消息／位置／重复／筛选／重启通过。普通构建16文件匹配最终UI构建；原安装16不变，工程签名恢复。两QA正常purged（尾窗继续），22原资料钱包不变，无收费操作。新产物build/acceptance-20261208-inbox-return/Kiko.app暂不安装；证据home-calls-feedback/inbox-return/及新中文报告。

## 2026-12-08 — Phase23 文案整理完成
直接事务更新26正文＋11简介；用户手改Avery简介和其他自然简介保留，83评论不变。正文来源长链接移出，现有公开支持页／独立media-credits保留署名。14Node／8HTTP通过；22钱包、媒体、92赞、45关注不变。无原生修改／构建／安装。详见docs/内容文案整理-2026-12-08.md和content-copy/。


## 2026-12-08 — Phase24 Codemagic 配置核对
- 用户新放置 codemagic.yaml 尚未跟踪；当前 Git commit 74759f8，其他源码起始干净。模板为 Unison／Runner／com.unisonvocal.community，需改为根目录原生 Kiko.xcodeproj 与共享 Kiko scheme。
- 当前 Debug／Release Bundle ID 为 com.kiko.app；历史提交文案为 com.kiko.travelcommunity。已异步询问 Apple ID 6844414912 对应的苹果实际记录，未擅自切换标识。
- 官方发布文档确认 integrations.app_store_connect 配合集成同名 Kiko，publishing.app_store_connect.auth: integration 控制 IPA 上传；submit_to_testflight／submit_to_app_store 控制额外送审，false 不禁用上传。
- 官方签名文档：environment.ios_signing 按 app_store＋Bundle ID 取 Codemagic 已配置证书和描述文件，xcode-project use-profiles 应用于工程；没有读取或配置远端账号私钥。
- 模板版本号脚本将真实权限错误静默忽略，应改为失败即停，仅成功且返回空的首包场景从 1 开始。官方 CLI get-latest-build-number 同时读取 App Store 与 TestFlight。
- 文档：https://docs.codemagic.io/yaml-publishing/app-store-connect/；https://docs.codemagic.io/yaml-code-signing/signing-ios/；Schema https://codemagic.io/codemagic-schema.json。

- 用户已明确确认新苹果记录使用 com.kiko.travelcommunity；按此同步主程序／测试目标两配置、生成／检查脚本、URL类型、商品源表包名与本地 Apple 验单／APNs Topic。8SKU价格数量逐项不变，旧商品前缀和Keychain服务名保留。历史app_id38404916仍是非Apple编号；CI明确使用6844414912，后续服务端APPLE_APP_ID也应使用新值。
- 最终官方Schema／4bash语法／native preflight／plist／Ruby结构（65+16源）通过；5种构建号情况实际agvtool仅改隔离元数据副本，通过。29受影响Deno回归（17commerce+12push）通过，无真实Apple交易／推送／服务端部署；后端新BID源码待真实验单配置时部署。原模板未确认收件人通知已移除。证据codemagic/与docs/codemagic-setup.md。
- 已读取Supabase changelog；本轮不改SDK或Supabase API，相关breaking changes不适用。Deno不在PATH，临时目录只读工具搜索遇不存在／受限目录，npm也不在PATH；从官方npm平台包按SHA512校验获得隔离Deno2.9.6，未改项目依赖和锁文件。
