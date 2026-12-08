# Task Plan: Kiko 攀岩社区改造与交付

## Goal
2026-12-07 用户再次改为攀岩社区，以 `/Users/shangbao666/Desktop/图库-37/海外A面20 2/` 全部32张PNG为准。保留Kiko、现有8商品及原用户数据，取消直播；发布成功99 Coins，失败不扣。旧AI方向已由本轮取代。2026-12-08用户为Apple ID 6844414912确认Bundle ID为com.kiko.travelcommunity，取代此前工程com.kiko.app。

## Next Step
用户已推送 codex/foundation-auth 的 2df80b3；已导入 Kiko 描述文件。后续 Kiko.log 显示工程遗留推送权限与该 profile 冲突；按既定不做推送范围已移除签名要求并同步生成配置、禁用 APNs 注册，结构／语法／隔离再生检查通过。需用户提交推送本次修改再构建，助手未重跑 CI，归档导出上传尚未通过验证。继续保留原生新版暂不安装要求；后端包名变更仅本地源码，真实 Apple 验单启用时需部署并配置 APPLE_APP_ID 6844414912。

## Current Phase
Phase25 complete within source fix/static validation scope; no native build/run/install or assistant-triggered CI build/upload.

## Phases

### Phase25: Codemagic 归档推送权限冲突（2026-12-08）
- [x] 读取用户 Kiko.log，定位 704–705 行 Push capability／aps-environment 冲突。
- [x] 按用户已确定不做推送，移除签名权限、环境配置并同步生成脚本；未配置时不触发 APNs 注册或推送后端请求。
- [x] 结构检查先红后绿，plist／Ruby／Swift 语法通过；隔离再生工程检查通过且 target build settings 保持。
- **Status:** complete for local fix/static validation. Source push and a new CI build are still needed; no native build/run/install.

### Phase24: Codemagic 原生打包与上传配置（2026-12-08）
- [x] 识别原文件为 Unison／Runner 模板；核对 Kiko 共享 scheme、Release、签名与版本信息。
- [x] 用户确认 Apple ID 6844414912 对应 com.kiko.travelcommunity；同步工程、生成／检查脚本、URL类型和本地服务端标识。
- [x] 完成 Kiko 集成、原生工程路径、匹配签名资料、构建号、IPA 与 auth: integration 上传配置。
- [x] 官方 Schema、4脚本语法、项目／plist检查通过；隔离元数据副本5构建号情况、受影响后端29回归通过。8商品逐项不变。
- **Status:** complete for local configuration. No local native build/run/install, remote CI build/upload or backend deployment.

### Phase23: 内容文案与素材署名分离（2026-12-08）
- [x] 用户截图定位，22资料／26作品／83评论备份；当前个人简介用户已手改，保留。
- [x] 公开静态privacyv12部署，现有Support入口可读，协议字节保持。
- [x] 事务更新26正文／11简介，媒体／钱包／83评论／92赞／45关注不变。
- [x] 全字段回读完成；不改原生、不换素材、不构建安装。
- **Status:** complete for current database copy cleanup.


### Phase22: 会话返回列表刷新与延迟（2026-12-08）
- [x] 定位 appearance、实时事件与读取状态的刷新入口。
- [x] RED2失败→最终168/0/0原生；最终UI5次进入返回／新消息／筛选／重启通过。
- [x] 新16文件产物匹配最终UI构建，原安装不变；2QA purged，22资料钱包不变；恢复工程并交付。
- **Status:** complete for authorized Message-return scope; installation held.


### Phase21: 首页与通话历史反馈（2026-12-08）
- [x] 源码与线上数据根因核对。
- [x] 首页局部点赞及实时重查；新增聊天点击／消息事件后台重查与头像复用，无持久内容缓存。
- [x] 通话历史持久化与取消／未接状态，语音／视频／45秒超时／重启读回实际通过。
- [x] 四话题及本人3作品，正常结算297 Coins，余额203。
- [x] 11 Edge、16 SQL、163 native、三个针对性 UI 用例通过；清理QA、普通构建与16文件绑定，暂不安装。

### Phase20: 清理后新版运行与聊天验收（2026-12-08）
- [x] 当前源码／历史证据／工具核对，运行授权明确。
- [x] 初始159回归通过；真实图片发送闪退修复后最终160回归通过。
- [x] 新登录、消息去重、通话授权、聊天双向与主要功能实际操作／API回读。
- [x] 清理QA、保留22账号、最终产物绑定及交付。


- **Status:** complete for authorized native/API scope; final build installed,22retained accounts preserved,2QA purged; safety tail remains.

### Phase19: 无用代码清理（2026-12-08）
- [x] 当前攀岩入口／工程／历史依赖核对。
- [x] 删除无入口模块，保留共享组件，移除废弃测试与素材。
- [x] 最小工程引用更新及全量Swift语法／工程静态检查。
- [x] 清单与边界交付。

- **Status:** complete for source/resource cleanup and static verification; no native build/run.

### Phase18: Message去重、通话权限与主账号资料（2026-12-08）
- [x] 用户确认Message首页重复；实际10唯一好友，ALL聊天／人物通知按用户ID聚合，完整Notification保留。
- [x] 语音麦克风／视频麦克风后摄像头真实授权入口；重复点击、退出、刷新及迟到回调保护。
- [x] 独立审查发现1处授权与刷新竞态并修复，最终复查无可操作阻塞。
- [x] Avery Quinn原创虚构头像／简介／攀岩封面／28岁更新，正常API与图片摘要回读，10好友／500Coins保持。
- [x] 6Swift语法／plist／静态路径通过；4新XCTest已写未运行，证据message-permissions/。
- **Status:** complete for implementation/static/hosted profile scope; no native build/run.


### Phase17: 内容与社交验收数据（2026-12-08）
- [x] 新增10个虚构人物验收账号及自然英文资料，保留原12账号。
- [x] 核对10个Instagram来源的公开许可，正常发布10条不同图文作品、39评论及点赞。
- [x] 主账号新增10好友、30消息、3私有备注及3收藏；普通API逐项回读。
- [x] 实际举报入库/列表回查，20张头像/作品图片下载及摘要一致。
- [x] 原Alex475/主账号500/8商品及源码保持；11临时操作会话退出，账号数据保留，密码不归档。
- **Status:** complete for hosted data preparation/API verification; no new native build/run.


### Phase16: 邮箱Continue与用户验收账号（2026-12-08）
- [x] 只读核对HiHey真实邮箱分流；用户确认只同步邮箱逻辑、保留攀岩UI。
- [x] 正常认证创建用户保留的Kiko Reviewer账号；赠送500 Coins，单独记赠送账，不影响原用户。
- [x] 取消二次确认页面，统一Continue；新增8项新旧账号、失败及取消保护用例，未执行。
- [x] 同步账号FAQ与协议说明，公开页面6次GET/HEAD内容回读一致；privacyv11源码一致。
- [x] 静态检查、正常账号资料/钱包回读，交付凭据及非敏感记录；独立只读审查无阻塞或其他可操作问题。
- **Status:** complete for implementation/static/hosted verification; no new native build/run.

### Phase15: 攀岩iOS运行与原型验收（2026-12-07，用户明确授权）
- [x] 当前源码构建、安装、启动；243项源码／49安装文件与实际业务UUID绑定，测试包仅记录构建UUID。
- [x] 原生回归执行，修复真实编译或运行问题；最终210／0失败／0跳过。
- [x] 独立QA实际验证好友／互关／备注／私信、举报、拉黑→Blacklist持久化→解除。
- [x] 对照全部32PNG，修正布局／资源／导航／控件；逐项区分原生操作、在线渲染、组件和模板，保留细节差异。
- [x] 照片／视频99币上传审核扣返、实际教程播放进度；QA正常purged，原11profiles／Alex475／8SKU／签名保持。
- [x] 当前运行报告、证据与非敏感记忆交付；通话及充值按既定界面／系统弹窗验收范围。
- **Status:** complete for authorized climbing Simulator acceptance and32-reference visual comparison; not pixel-perfect or physical-device certification.

### Phase14: 攀岩社区改造（2026-12-07）
- [x] 查看全部32张PNG，用户确认Kiko及发布99 Coins。
- [x] 保存索引/4联系图和171源码基线，写新设计与实施计划。
- [x] 清理旧方向专用QA，保留原11用户、Alex475及原模拟器。
- [x] 完成新主题/入口/导航/服务与全部页面和操作链路。
- [x] 静态及后端验证、独立最终审查、逐页映射和非敏感记忆。
- **Status:** complete (implementation/backend/static scope; new iOS build/run unexecuted)

### Phase13: 全项目视觉还原（2026-12-07）
- [x] 对照23张原图，记录全部新版可达页面和弹窗的布局/配色/字体/图标/间距。
- [x] 统一原型视觉组件、启动、18+、须知、邮箱表单与角色。
- [x] 还原聊天、录音、相机筛选、相册及解锁。
- [x] 还原Account、性格、记忆、资料、登录信息、主题、帮助/协议及钱包（实屏末轮修正中）。
- [ ] 必要原生回归、完整构建测试、逐页实际截图和独立最终审查。
- [ ] 更新差异/证据/报告与记忆；保留原用户/钱包/商品与原模拟器。
- **Status:** superseded_by_user (旧源码203项通过，剩余旧方向实屏工作停止)

### Phase12: AI陪伴 iOS 运行验收（2026-12-07）
- [x] 构建当前源码并解决编译问题；169源文件/49产物/实际加载的业务及测试UUID绑定。
- [x] 最终199项原生测试通过、0失败；补证运行仍为同一199项，不累加。
- [x] 从启动/18+/邮箱注册/共享/角色进入聊天，对照原型实屏检查并修正。
- [x] 聊天/语音权限/历史/记忆/照片权益/性格/资料/主题/钱包/账号恢复已检查；成功转写待真机。
- [x] 必要回归与QA正常purged清理完成；原11账号/Alex475/8商品保持，独立模拟器删除，原模拟器更新。
- [x] 完成运行报告、证据和记忆，明确删除RPC与原生状态回读分工及充值/语音边界。
- **Status:** complete (this Simulator acceptance scope; live successful Speech requires physical-device follow-up)

### Phase11: AI 女友应用改造（2026-12-07，新方向）
- [x] 收到新原型并逐一查看23张PNG，核对当前入口、AI文字服务、账号和商品目录。
- [x] 用户明确照片采用角色相册匹配并解锁。
- [x] 形成完整改造设计及原型/工程事实记录。
- [x] 完成独立设计检查，无重要未决问题，方案交用户审阅。
- [x] 用户确认整体改造范围并明确“可以直接开始吧”。
- [x] 用户批准设计，实施计划已写；完成6项实施任务。
- [x] 新入口/10个Companion Swift文件、3角色、6私有照片、语音/记忆/历史/账户和钻石链路。
- [x] 部署与回读、35Node/5SQL/7公开HTTP、临时账号正向验证及清理、静态检查和一次独立审查修复。
- [x] 交付原型逐页映射、证据与非敏感项目记忆，明确未构建/未运行边界。
- **Status:** complete (authorized implementation/static/cloud scope; native runtime acceptance not performed)

以下为旅游社区阶段的历史记录。

### Phase 1: 确认工程与用户范围
- [x] 读取 workflow.md，按 memory_summary.md 索引检查项目历史；无 Kiko 索引命中。
- [x] 确认当前根路径为空 Git 仓库，没有 Xcode 工程或源码。
- [x] 确认本轮先做框架与功能盘点，业务开发等待用户反馈。
- **Status:** complete

### Phase 2: 原型与后端能力盘点
- [x] 实际查看全部 42 张原型图，区分图中事实、推断和建议。
- [x] 核对 Supabase 官方文档及外部依赖。
- **Status:** complete

### Phase 3: 交付框架建议
- [x] 整理导航、模块、核心链路、数据域和首版取舍。
- [x] 收到并纳入用户的两轮功能意见，以及英文/实时加载意见。
- [x] 另一代理审阅需求覆盖，修正过期 Live 待选措辞。
- [x] 完成最终静态核查并交付框架。
- **Status:** complete

### Phase 4: 按模块工程开发（用户已批准）
- [x] 钱包充值方式已指定为 StoreKit 1 消耗型，用户授权制定钻石档位与消费价。
- [x] 目标 Supabase 公司账号、Thingtill Org、Kiko 新加坡项目已由用户确认并创建。
- [x] 用户确认正式软件名称 Kiko。
- [x] 细化 foundation-auth-plan.md，创建 Swift/UIKit Xcode 工程和邮箱账号客户端。
- [x] 完成账号后端审查、迁移/函数部署和权限回读，account最终version4 ACTIVE。
- [x] 完成原生账号静态审查及修正，记录实际验证边界；6项服务端专项检查通过，无账号/会话创建或邮件发送，未构建运行iOS或执行单元测试。
- [x] 第二模块短视频：首页/播放/上传发布/互动/目的地/Saved/My videos，以及最小签到钱包；community v1、迁移20261202101335、7项负向边界检查、静态审查修正交付。
- [x] 第三模块社交消息/封面/关系/黑名单举报/Realtime/通话UI，原型恢复和独立审查修正；socialv1/communityv2部署，10项负向检查。
- [x] 第四模块完整签到钱包/StoreKit1源码与后端、12项匿名检查；Apple及真实购买后配验收。
- [x] 第五模块OpenAI旅行助手源码与后端、14项匿名检查、权限/定时任务/源码回读；密钥和真实回复后配验收。
- [x] 第六模块Help & Support/My Reports与受限管理处理源码/后端，客服邮箱已配置；11项匿名拒绝检查、源码和权限回读完成，正向/原生/邮件仍未验收。
- [x] 账号删除/APNs源码与后端交付（推送关闭）；第七模块提示缺口及协议/外部配置/正向验收另列。
- **Status:** in_progress

第七模块交付：详见account-deletion-plan.md Task3及模块记录；第八模块交付见push-plan.md；后续运行验收与授权素材/内容账号阶段另记。

### Phase 5: StoreKit 1 商品与钻石规则配置
- [x] 读取用户价格表，仅保留非敏感商品快照，不复制其他配置资料。
- [x] 核对 Apple 官方交易/消耗型行为；代理复核档位梯度与消费范围。
- [x] 修改源 TXT 的 Recharge items：保留原 7 档 ID/价格，调整数量并新增 14.99 USD 档。
- [x] 创建商品目录、消费配置与独立说明，更新原框架中已过期的待定项。
- [x] 最终静态验证与交付。
- **Status:** complete

### Phase 6: 用户同意的旅游与支持功能增补
- [x] 复核真实工程状态及当前计划，明确本轮更新范围/配置而非业务代码。
- [x] 将目的地标签与搜索、Saved收藏、Help & Support及举报处理写入正式范围。
- [x] 补齐英文入口、权限、实时加载/无缓存约束和验收链路，并同步免费动作配置。
- [x] 代理复核、静态检查与交付。
- **Status:** complete

## Decisions Made
| Decision | Rationale |
|----------|-----------|
| 本轮仅整理框架和功能文档 | 用户要求先看功能能力、给出意见后再开发 |
| 不创建或修改云资源 | Supabase 账号、项目及产品范围尚未确认 |
| 不构建、不运行 | 用户 iOS 默认工作约定 |
| 并行只读分析原型与后端资料 | 根代理统一写计划，避免共享文件冲突 |
| 直播全部改为短视频，取消礼物/背包 | 用户 2026-12-02 两轮明确反馈 |
| 音视频仅界面，视频双方区域，产品不写演示提示 | 用户明确要求；交付报告仍真实区分界面与传输能力 |
| 邮箱登录，新邮箱补输确认密码注册 | 用户明确；后端需区分不存在/密码错误，不能只按登录失败跳注册 |
| 保留签到奖励和钱包 | 用户明确；后续授权 StoreKit 1 消耗型、调整钻石数量并制定消费规则，取代原先待定状态 |
| 全英文、业务数据实时加载、不做本机持久化业务缓存 | 用户后续反馈；身份会话不等同内容缓存，不擅自增加强制重登行为 |
| 新增恰好一档 14.99 USD / 2100 钻 | 保留原有 7 个 ID 与价格，填补 9.99 至 19.99 间档位 |
| 发布 10 钻、AI 有效回复 5 钻，普通社交免费 | 用户授权根据现有项目决定消费价，不扩展礼物、通话收费或未实现行程功能 |
| 签到7日共100钻，10/10/10/10/15/20/25 | 首日可体验一次发布或两次AI；服务端UTC日、一日一次，第7天后和漏签后重置第1天 |
| 本轮修改范围为原价格表、商品JSON与规则文档 | 当前没有 iOS 工程；不把配置交付声称为 StoreKit/后端已接入，不操作云端或 App Store Connect |
| 目的地标签与搜索、Saved收藏、Help & Support和举报处理纳入首版 | 用户在补充建议后明确回复“可以，帮我加入吧” |
| 新增能力全部免费，收藏关系仅本人可见 | 普通社交保持免费，数据服务端存储且实时加载，不引入本机业务缓存 |
| 早期“仅框架/不创建云资源”决定由后续开发授权取代 | 用户明确按模块开发，并选择公司账号 Thingtill Org 新建 Kiko 新加坡 |
| 正式名称 Kiko，UIKit/Swift5/iOS16，Foundation REST | 避免预览 SDK 依赖，沿用原生 UIKit 规划；不构建运行 |

## Errors Encountered
| Error | Resolution |
|-------|------------|
| running summary 参数起初不符合工具格式 | 查工具声明后改用三个短 labels，已成功 |
| 系统 python3 没有 PIL，临时联系图脚本未执行 | 改为直接查看原 PNG，没有安装依赖或修改原图 |
| git log 无提交可读 | 核实为空仓库，按新项目处理 |
| 文档覆盖脚本首次按过窄的完整字串断言导致失败 | 实际内容已表达对应语义；改用精确对应文档的检查项重新运行，不据此声称功能测试通过 |
| 源表更新脚本首次将原快照价格键写成 reference_price | KeyError 在写源表前发生；改为 reference_price_usd 后重跑成功，已逐字节核对表外内容不变 |

### Phase7: 本轮模拟器验收及实际原型对照（2026-12-03，取代早期运行状态）
- [x] 实际构建、安装、运行现有模拟器；最终132项测试132通过、0失败、0跳过，完整安装包和实际加载的业务/测试UUID匹配。
- [x] 原图42PNG与主要页面实屏对照；引导背景、底栏、AI、SEND、资料、钱包、签到及提示首屏已修正，少量视觉Minor记录。
- [x] 10个官方内容号、10段不同CC素材、每条3–4评论/4赞实际支持API回查；不冒称自然人。
- [x] 原生注册/签到/聊天/DELETE及服务端purge、对方自己消息保留验证；临时QA已清理；durablejob保护期未到finished不冒称完成。
- [x] 独立审查、一次最终修正/一次复查完成；最终证据、README和项目记忆更新。无提交、推送或发布。
- **Status:** complete for this authorized scoped simulator acceptance. Apple/OpenAI/APNs/正式协议及邮件服务的真实外部验收另待配置。


### Phase8: 免费AI供应商切换与真实托管验收（2026-12-04）
- [x] 用户要求免费；Groq控制台403后改用硅基流动国内站固定Qwen/Qwen3-8B，无付费备用模型。
- [x] 用户授权保存密钥，实际保存SILICONFLOW_API_KEY到公司KikoSecrets，摘要匹配；不保存明文到工程。
- [x] 新接收方授权/英文UI与协议1.1、SQL迁移及Edge完成；独立复核后SQL-first部署v3，源码/ACL回读一致。
- [x] Deno24、PGlite18通过；6Swift语法与工程成员检查通过，无新iOS构建运行。
- [x] 真实托管问答成功扣5钻，重复请求不再扣、历史/撤销闭环；临时QA已purged。证据在free-ai-evidence/。
- **Status:** complete for this provider and hosted acceptance scope; model事实准确性及最新原生运行不据此宣称通过。

### Phase9: 审核前三项补齐（2026-12-04）
- [x] 评论安全入口/过滤/受限处理/删除隐私闭环，communityv6部署及18项真实HTTP检查、SQL回读和QA清理。
- [x] 公开SupportURL、privacyv4部署、原协议字节保持、6项公开HTTP及实际手机排版检查。
- [x] 真实邮件收到/点击，按用户明确范围收口；完整重设/新密码登录未验证，不再要求配合。
- [x] 修复独立审查唯一Important导航问题；有效RED03→GREEN03，最终原生176/0、129源码/49安装文件一致、实际界面及复审完成。
- [x] 交付docs/审核前三项补齐-2026-12-04.md及证据README/计划/非敏感记忆。推送/打包不做、IAP按已认可范围，无提交发布。
- **Status:** complete for the three authorized acceptance boundaries.

### Phase10: Trip Planner 与 AI 固定操作栏（2026-12-04）
- [x] 用户批准单一20钻行程功能；新Trip后端/状态/界面与MyTrips完成，支持1–7天、免费编辑/清单/删除、失败释放、幂等和私有归属。
- [x] 公司SQL迁移、trip-plannerv1、privacyv5部署/源码/ACL回读；公开1.2协议与支持说明同步。
- [x] 修复独立审查3项Important：共享撤回再接受的旧请求围栏、未知A遇B时保留A、暂停清空表单。修复原生实际保存重复pop，回归有效RED→GREEN。
- [x] 实际在线2天/7天与原生1天行程、20钻一次结算、免费编辑与清单回读、幂等/删除/跨用户权限/共享撤回验证。
- [x] 按用户后续要求将History/Newchat/Datasharing固定于AI页顶部，24turn回归与4431字符回复/实际键盘界面通过。
- [x] 最终187native/0fail、Node21/0、SQL17/0、原AI+commerce41/0；135原生文件/49安装文件绑定、界面业务UUID一致、独立复审0Critical/Important。
- [x] 两个临时QA正常purged，行程/AI/钱包/会话等均0；删除QA模拟器，恢复原Alex475/3friends/6Saved。保留11profiles/13posts/44comments/原report1。
- [x] 交付docs/Trip-Planner与AI界面优化-2026-12-04.md、trip-planner/README、计划和非敏感记忆；无打包发布/签名变化/提交推送。
- **Status:** complete for the approved Trip Planner and queued AI viewport scope. 最大辅助字号未另行实屏操作；不将生成内容作为实时旅游事实保证。
