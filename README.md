# Kiko

English climbing and Lifestyle community. **Kiko** / **com.kiko.travelcommunity** / UIKit / Swift 5 / iOS 16 / Supabase.

## Codemagic App Store build - 2026-12-08

Root `codemagic.yaml` uses the `kiko-ios-app-store` workflow, `Kiko.xcodeproj`, the shared `Kiko` scheme, App Store Connect integration `Kiko` and Apple ID `6844414912`. Its `publishing.app_store_connect.auth: integration` uploads the signed IPA; review submission remains manual. [Configuration and validation scope](docs/codemagic-setup.md).

## Current product - 2026-12-08

Latest Message-return fix supersedes the163-test feedback snapshot: **168 native tests passed, zero failures/skips**. Inbox return retains visible rows and avatars while revalidating concurrently, coalesces overlapping events and preserves loaded pages; privacy changes still redact. Final two-account UI case passed five enter/back cycles with fresh previews, stable list and no loading footer, plus restart/filter checks. Ordinary16-file build matches final UI build. **Installation remains held**; new artifact `build/acceptance-20261208-inbox-return/Kiko.app`, original installed16files unchanged.22retained profiles/wallets preserved; temporary QA purged. See [Message-return report](/Users/shangbao666/Desktop/Project/Kiko/docs/会话返回刷新修复-2026-12-08.md).

Latest feedback repair supersedes the following 160-test snapshot: **163 native tests passed, zero failures/skips**. Home likes and chat message/read events revalidate without clearing the whole screen; no persistent content cache added. Four topics now have content and Avery has three licensed posts, charged297Coins as approved (203remaining). Typed voice/video cancellation and missed/no-answer history persists; actual45-second timeout/relaunch tested. Targeted native UI checks passed, including real two-account chat/keyboard/read/send and call history. Ordinary build succeeds and all16 files match the QA-tested installation. Original project/signing restored; two QA users purged,22retained users preserved. **Final installation is held at the user's latest request**; original installed app remains unchanged since that instruction. See [feedback repair report](/Users/shangbao666/Desktop/Project/Kiko/docs/首页话题与通话记录修复-2026-12-08.md).

December 8 final runtime acceptance: **160 native tests passed, 0 failed or skipped**. Actual new-email automatic registration, existing-email wrong-password/relogin, bidirectional text/photo chat, Message deduplication/unread, remarks, report/Blacklist, native mic/camera prompts and call UI, photo/video publishing, Saved, wallet/legal and deletion were exercised. A real photo-send stale-row crash was fixed and retested. Final normal build is installed/running on the original simulator; all16 app files and loaded business UUID match.22retained profiles/wallets and8SKUs preserved; two temporary QA accounts purged. See [latest runtime acceptance](/Users/shangbao666/Desktop/Project/Kiko/docs/新版运行验收-2026-12-08.md). Earlier unexecuted/no-build statements below describe their historical stages and are superseded for this tested snapshot.

Earlier December 8 cleanup stage: removed obsolete travel AI, Trip Planner, companion and replaced native screens plus their dedicated assets/tests/scripts.90old files removed,6087net Swift lines removed; active shared controls extracted.65app/16test files remain, all81Swift syntax parses/project membership pass.159current XCTest cases retained **but not run**; no new iOS build/run. Signing/products/current message-call fixes preserved; backend compatibility/migrations and hosted data untouched. See [dead code cleanup](/Users/shangbao666/Desktop/Project/Kiko/docs/无用代码清理-2026-12-08.md).

Earlier December 8 implementation: Message ALL now shows one row per chat peer while preserving the full Notification tab. Call entry preflights native microphone/camera access with refresh and cancellation protection. Main reviewer is now Avery Quinn with original fictional avatar/bio/cover; same login,10friends/500Coins. Six Swift syntax parses/plist/static review passed;4newXCTest cases remain unexecuted. **No new iOS build/run; earlier210native tests do not cover these edits.** See [message and permission fixes](/Users/shangbao666/Desktop/Project/Kiko/docs/消息去重与通话权限修复-2026-12-08.md).

December 8 content follow-up:10additional fictional acceptance personas,10licensed Instagram-origin photo posts,39comments,10friends/30messages/3private remarks and3saved posts for Kiko Reviewer. All images and API records verified; main500/Alex475 preserved, now22retainedprofiles. No native code/build/run change. See [content and social data](/Users/shangbao666/Desktop/Project/Kiko/docs/内容与社交验收数据-2026-12-08.md).

The approved climbing prototype is the active entry: three intro pages, email Continue with automatic registration for a confirmed new email, Home / Message / Me, photo/video posts, featured topics, four learning categories, playable tutorials with server progress and achievements, social messaging, reporting/blacklist, profile editing, Coin store, support and account deletion. New published posts cost 99 Coins; old ledger entries retain their original fee. No live-streaming entry. The 8 existing StoreKit1 products, signing and original 11 profiles are preserved. A separate user-retained review account was added on December 8 with a recorded 500-Coin promotional grant.

December 8 login changes preserve the climbing layout and replace the second registration screen with one Continue action. Wrong passwords stay errors; new-account password rules, signed challenges and cancellation fences remain. Four changed Swift files passed syntax parsing; eight new XCTest cases were added but not executed. Public legal tests passed13/13, six public HTTP checks passed, and normal hosted login/profile/wallet reads verified the retained review account. No iOS build or run was performed for this revision. See [email Continue delivery](/Users/shangbao666/Desktop/Project/Kiko/docs/邮箱登录同步-2026-12-08.md).

The December 7 climbing snapshot passed on Xcode26.0.1 / iPhone17Pro / iOS26: **210 native regressions, 0 failed or skipped**, plus21 actual hosted business checks. Friends/remarks/private messages, reporting, Blacklist persistence/unblock, photo/video99Coin reservations/retry/rejection release and actual tutorial playback/progress were checked. All32 prototype PNGs were compared with native screens/components. That earlier artifact has been replaced by the December 8 final build;243 source/resource/config entries and49 installed files bind that historical result. It does not certify the December 8 login changes. Original11profiles/Alex475/8SKUs/signing were preserved, and disposable QA accounts/media were purged. See [December 7 runtime and prototype acceptance](/Users/shangbao666/Desktop/Project/Kiko/docs/攀岩社区运行验收-2026-12-07.md).

Earlier implementation checks remain separate:37 Node tests,32 cloud SQL rollback checks, media Range/public legal checks,111 Swift grammar/project-membership checks. Native rendering and API checks are identified separately in the runtime report; visual comparison does not claim pixel-perfect matching.

[32-page mapping and implementation details](/Users/shangbao666/Desktop/Project/Kiko/docs/攀岩社区改造-2026-12-07.md). Private text/photo chats are connected; calls retain the agreed permission/camera-preview interface scope. Purchases retain the agreed Apple system-sheet scope. Current English User Agreement is Version3.1; Privacy Policy remains Version3.0.

One independent source review and one fix pass restored the wallet wire fields, separated detail refresh from comment/play operations, bound upload IDs to selected photo bytes and bounded feed/profile image retention. Feed and profile lists load fresh20-item pages with Previous/Next; no persistent content cache was added. Native navigation visibility was also checked across Me, member lists and Message.

## Previous AI companion direction (superseded)

Historical evidence only. Its retired native module was removed on December8; earlier source paths below may no longer exist.

2026-12-07：按用户批准的「海外A面20」方案完成 AI 陪伴改造。新入口为18+确认 → 邮箱登录/注册 → AI数据共享 → 角色选择 → 聊天；Account 提供外观、性格、记忆、照片、钱包、资料、主题和账号管理。3位原创成年虚拟角色，6张私有角色照片；有效回复5钻、单张照片11钻，实际两张照片包18钻。

公司项目 companion v2 / privacy v8 已部署并回读源码一致。前一阶段35项 Node、5组回滚 SQL、7项公开HTTP及临时账号业务验证完成。随后获准 iOS 运行验收：最终199项原生测试通过、0失败，实际问答/扣钻/历史/记忆/照片/主题/账号恢复已检查，并按原型修正界面。169个源码文件冻结、49个安装文件一致，实际业务/测试UUID均核对。QA已正常清除，原11账号、Alex475钻及8档商品保持。成功语音转写仍需真机补验，充值沿用既定弹窗范围。新版有AI回复举报，未开放真人聊天和拉黑入口；原模拟器已运行新版。详见 [iOS运行验收](/Users/shangbao666/Desktop/Project/Kiko/docs/AI陪伴iOS运行验收-2026-12-07.md)，实现与23张原型映射见 [AI女友改造](/Users/shangbao666/Desktop/Project/Kiko/docs/AI女友改造-2026-12-07.md)。

## 旅游版历史记录（截至2026-12-04）

以下入口、功能和测试结果仅描述旅游版历史快照。已下线的原生模块于12月8日清理，线上历史数据保留；当前产品为上方攀岩社区。

2026-12-04最新：新增 **Trip Planner**，Ai页进入生成1–7天行程，完整保存消费20钻，失败释放；Me → My Trips查看、免费编辑和打包清单。AI页History/New chat/Data sharing已固定在顶部。原生完整187项测试通过、0失败，实际在线生成、20钻幂等结算、免费编辑、删除及长对话/软件键盘已验收。公司trip-plannerv1/privacyv5已部署，临时QA已物理清理；原有11个账号、13条作品、44条评论、Alex475钻/3好友/6收藏保持。见[Trip Planner与AI界面优化](/Users/shangbao666/Desktop/Project/Kiko/docs/Trip-Planner与AI界面优化-2026-12-04.md)和[当前证据](/Users/shangbao666/Desktop/Project/Kiko/.planning/2026-12-02-kiko-framework-review/trip-planner/README.md)。

2026-12-04前序验收：评论举报/拉黑、严重公开文字过滤及受限后台处理闭环已补齐；公开支持网址已上线并接入Help & Support。当时原生176项测试通过、0失败；安装后评论表单、举报进度返回和手机支持页已检查。邮件按用户确认的收到/点击范围验收，完整重设与新密码登录未验证。详见[审核前三项补齐](/Users/shangbao666/Desktop/Project/Kiko/docs/审核前三项补齐-2026-12-04.md)及[前序证据](/Users/shangbao666/Desktop/Project/Kiko/.planning/2026-12-02-kiko-framework-review/submission-three-items/README.md)。以下2026-12-03数字为历史快照。

八个模块的原生代码和Supabase后端已接入，已完成本轮用户授权的模拟器测试与原型纠正。2026-12-03已实际构建、安装、运行现有模拟器并执行测试；详细结果和截图见[运行验收与原型对照](/Users/shangbao666/Desktop/Project/Kiko/docs/运行验收与原型对照-2026-12-03.md)。早期模块文档的“未构建/未运行/业务数据为零”仅描述当时阶段。

原型主要页面已逐页核对，修正引导背景遮挡与接缝、黑色五栏导航、AI会话布局、评论SEND截断、个人主页资料压缩及钱包密度。最后一轮签到立体插图与提示首屏布局已实际复查，完整132项测试通过；少量字体/图标细节仍与原型不同，不宣称逐像素一致。

2026-12-03历史：公司账号新加坡项目 `dmbxaalmrqnypjprlwbx` 当时为community v3、social v1及其他模块服务；10条数据库迁移（新增5处非空读取类型修正）。10个Kiko官方内容号发布10条不同许可素材，35条评论、40个赞、21条关注。独立原生账号完成注册、签到、聊天、账号删除，删除本人消息并保留对方只读历史。账号删除任务实际purged，迟到上传保护期内不声称finished。当前community v6、privacy v4及数据状态以上方最新验收为准。

2026-12-03旧132项与前序176项测试已由当前187项测试取代，现包含协议、AI、加载优化、评论安全及Trip Planner相关修改。公开协议和支持网址已部署。用户本轮明确不做推送、自行打包，内购按原生Apple登录弹窗范围验收；不据此声称完成支付结算。邮件已实际收到并点击，不扩展为完整密码重设通过。用户已要求模块完成后直接继续，无需重复确认。

工程入口：[Kiko.xcodeproj](/Users/shangbao666/Desktop/Project/Kiko/Kiko.xcodeproj)，Swift 5 / UIKit / iOS 16，Bundle ID `com.kiko.travelcommunity`（2026-12-08按用户确认的苹果记录统一，取代旧工程 `com.kiko.app`）。本地Automatic签名未指定Team/手动描述文件；Codemagic由匹配的App Store签名文件配置工程。

2026-12-04充值弹窗按用户标准验收通过：隔离测试包`im.seex.sao2`实际加载`neiku_30`（本次价格$4.99），成功拉起Apple账号/密码系统弹窗。正式商品表、包名和签名保持原配置；此记录仅覆盖弹窗范围，详见[充值弹窗验收](/Users/shangbao666/Desktop/Project/Kiko/docs/apple-commerce-setup.md)。

开发顺序：基础与邮箱账号 → 旅游短视频 → 社交与消息 → 签到与钱包 → AI 与支持。

## 旅游版框架草案（历史）

见 [项目框架与功能盘点](/Users/shangbao666/Desktop/Project/Kiko/docs/项目框架与功能盘点.md)。

当前主导航：Home / Ai / 中央发布+ / News / Me，黑色五栏按原型恢复；独立子页面隐藏底栏。采用原生Swift/UIKit，Supabase Auth、Postgres/RLS、Storage、Edge Functions和仅收件人可读的Realtime刷新信号。AI已接通原生聊天/历史与服务端硅基流动国内站适配；免费Qwen3-8B密钥已保存，真实接口英文回复已验证，云端真实问答、5钻结算、重复请求和撤销授权已验证，见[本轮AI验收](/Users/shangbao666/Desktop/Project/Kiko/.planning/2026-12-02-kiko-framework-review/free-ai-evidence/README.md)。

首版确定为旅游短视频社交：邮箱登录与新邮箱转注册、点赞评论关注、粉丝、私聊、黑名单、个人中心、签到奖励和钱包；保留旅行 AI 入口。原直播改为短视频，取消礼物与背包。音视频仅做界面，视频页包含双方画面区域，产品界面不加“演示”提示；不接真实 RTC。

用户已确认加入：发布目的地标签、按国家/城市搜索视频、个人页 `Saved` 视频收藏，以及设置中的 `Help & Support` 和配套举报处理流程。以上全部免费，数据保存在 Supabase 并实时加载；收藏不下载或缓存视频。完整入口、权限与验收要求见框架文档。

充值采用 StoreKit 1 消耗型；原 7 档商品 ID 和 USD 价格不变，新增 $14.99 / 2,100 钻档。短视频提交审核预留 10 钻、审核通过结算及连续 7 天签到合计 100 钻已写入服务端；普通社交免费。钱包源码接通服务器订单/验单/流水，AI完整有效回复保存后消费5钻已通过真实云端问答和账本验证；充值资金结算仍待Apple配置。详见 [钻石充值与消费规则](/Users/shangbao666/Desktop/Project/Kiko/docs/钻石充值与消费规则.md)。真实购买尚未验收，新商品尚未在 App Store Connect 创建，实际本地货币价格只使用 SKProduct。

Supabase目标项目：`dmbxaalmrqnypjprlwbx`，区域 `ap-southeast-1`。AI按用户免费要求接硅基流动国内站Qwen3-8B，专用密钥仅在Supabase Secrets；siliconflow-v1授权、英文协议1.1及AI18+自我声明已同步。见[AI配置](/Users/shangbao666/Desktop/Project/Kiko/docs/ai-provider-setup.md)。客服邮箱yhxy@kiko.com已由用户确认可收找回邮件；公开[Kiko Support](https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/support)已接入。User Agreement/Privacy Policy支持内置正文与公开HTTPS实时阅读，见[协议说明](/Users/shangbao666/Desktop/Project/Kiko/docs/用户协议与隐私政策-2026-12-04.md)。Apple配置及既定验收边界见[apple-commerce-setup.md](/Users/shangbao666/Desktop/Project/Kiko/docs/apple-commerce-setup.md)，客户端不包含服务私钥。

界面统一英文，移除语言切换。业务数据实时从服务端加载，不做手机端持久化内容缓存或离线业务模式；安全身份会话与内容缓存分开设计，不保存用户密码。

## 任务记录

当前计划目录：`.planning/2026-12-02-kiko-framework-review/`。项目内的计划记录只反映本轮进度，不代表相关能力已实现。

## 静态检查

`ruby scripts/check_project.rb` 检查文件引用与 target 成员；`plutil -lint` 检查 plist/pbxproj。`scripts/generate_project.rb` 可重新生成工程，不进行构建。当前工程没有第三方 Swift 依赖，Supabase 通过 Foundation REST 适配层连接；网络使用 ephemeral URLSession，钥匙串仅保存身份凭证。
