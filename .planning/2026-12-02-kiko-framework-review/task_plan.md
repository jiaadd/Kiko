# Task Plan: Kiko 攀岩社区改造与交付

## Goal
2026-12-07 用户再次改为攀岩社区，以 `/Users/shangbao666/Desktop/图库-37/海外A面20 2/` 全部32张PNG为准。保留Kiko、现有8商品及原用户数据，取消直播；发布成功99 Coins，失败不扣。旧AI方向已由本轮取代。2026-12-08用户为Apple ID 6844414912确认Bundle ID为com.kiko.travelcommunity，取代此前工程com.kiko.app。

## Next Step
2026-12-14 Phase53: User is preparing to repackage/resubmit and explicitly requested version 1.1. Updated all four app/test Debug/Release MARKETING_VERSION values and the project generator to `1.1`; Codemagic guide synced. The restored pre-B product source remains unchanged. Codemagic still increments build numbers and publishes with auth integration. Structure/Ruby/plist/version/YAML/archive/diff static checks passed; no build/upload/commit/push. This supersedes Phase52 version 1.0.0 only.

2026-12-14 Phase52: User requested rollback to BEFORE the initial B integration message. The exact pre-B commit is `bddbc55` (2026-12-08 16:28 +08:00). A complete project/Git/private-evidence backup is verified. Local source/project/resources/config/scripts/backend source restored; preserve planning history, private payment evidence and Git history. No cloud/platform/device mutation. Current local version is 1.0.0; both app configurations use com.kiko.travelcommunity with the original unset development team. All later B-integration phase entries remain historical and do not describe the restored local version.

### Phase52: Restore the pre-B project (2026-12-14)
- [x] Verify actual root, HEAD and exact pre-B commit.
- [x] Full archive at `/Users/shangbao666/Desktop/Project/Kiko-backups/20261214-181606-before-b-rollback/`; 418 current source/plan/Git files match the readable archive.
- [x] Restored 376 non-planning files byte-identical to the target and removed 35 post-target additions; retained eight private ignore patterns in local Git excludes.
- [x] Exact target comparison, 65 app / 16 test memberships, 81 Swift syntax parses, five plist checks, Ruby syntax, Codemagic YAML/scheme/publishing and diff checks passed. No build/run/install/tests executed.
- [x] Updated current plan, findings, progress, backup verification and non-sensitive project memory.
- **Status:** complete for local pre-B rollback and static verification. Cloud/platform/device and Git history untouched.

2026-12-11 Phase51：B面完整测试清单已整理为`docs/B面完整测试清单-2026-12-11.md`，69条/7组，含全部历史反馈映射和后续结果模板。只交付文档，不执行复测；Phase49/50用户已验收结论保留。

2026-12-11 Phase50：用户确认最新版A面冷启动和卸载重装“都测了，都过了”，这两项按用户验收通过收口，无独立计时数值。当前只需回答B面尚未单独确认的额外边界场景，保留Phase49所有用户验收结论；不主动构建、安装或修改产品。

2026-12-11 Phase49：用户明确确认“这些我都验收了”，承接上一条B面剩余清单。上述项目按用户本轮真机验收结果收口；Phase48暂停排查不再继续。无新的开发任务，不主动追加构建、安装、支付或平台修改。详细证据类型见progress/findings Phase49；不能把用户验收确认写成新增实现或助手独立测试。

2026-12-11 Phase48：用户再次要求修复B换号报错，并说明当前屏幕已复现、B身份按设备码识别。保留安装UUID和原上游字段；先用独立真机XCUITest读取当前画面（activate、不launch、不重置会话），对应非暂停日志定位原生Socket或远端网页来源，再按原因最小修复。当前日志13:36已有一次真实新登录/启动B/订阅/内容就绪，无native socket failure；不能据此认定正常或报错已修好。

2026-12-11 Phase47：用户要求退出登录直接回登录表单，不回欢迎页。保留首次无会话的欢迎入口及删除/会话失效专属通知页。已新增真实导航回归，真机RED2项中首次欢迎通过、退出根不是Login而失败；再补退出后冷启RED1项失败，复用现有安全清除标记修正冷启落点；AppCoordinator现在记住本进程已认证/明确退出意图，A/B退出均用新Login作为唯一根，复用忘记密码接线；重复render不会回欢迎，重设密码成功也不再叠加第二个Login。沿用当前已授权真机验证，最终AccountStore/Deletion/EntryLifecycle相关67项真机全部通过（0失败/跳过），新包已安装并由devicectl无暂停启动；未改变认证接口、平台分流、支付、签名或Bundle ID，不新增本地业务缓存。

2026-12-11 Phase46：继续完成 A/B 启动约3秒目标及 Phase45 换号连接定位。已复用仍有效的 Keychain 令牌、并行身份与删除状态校验，并将客户端分流+启动合成一次请求；启动中转 local-entry-start v4 ACTIVE 已上线且三文件回读逐字相同。A 仍按真实服务端路由，B 上游请求/原文和支付确认权限保持；不新增用户内容本地缓存。新增 DEBUG 单调时钟阶段日志及 Socket 数字错误码，不暂停UI、不输出账号/令牌/URL/消息。当前48项受控Node与真机64项原生回归全部通过（0失败/跳过），10文件Swift语法、73/18工程结构和diff通过。真机构建并启动新版；首个B样本从AppDelegate到页面显示4.462秒，尚未达3秒，A计时/换号底层原因/侧滑实测仍待后续。用户现已明确授权构建、安装并运行真机验证；已构建当前快照并以devicectl console采集非暂停日志；已向用户一次请求换号+侧滑操作，等待真实错误及交互结果。

2026-12-11 Phase45 纠正：临时接收断点曾命中，但未取得原始错误；自动继续配置及CUA工具失败导致诊断暂停影响手机操作。已承认此问题并删除本轮所有临时断点，最后Xcode为Finished running，无可用本次错误捕获。用户已完成复现，不再在无捕获机制时重复要求操作。B在线WebKit边缘历史返回代码已完成；不能据已知调试暂停宣称业务卡死已修复。

2026-12-11 Phase44：用户要求原生B设置在商店/评分开关开启时才显示商店评论链接、关闭隐藏。已确认当前设置固定两项Support/Log out，无商店入口。通过CUA原生Chrome实际读取Kiko配置及参数说明：推广开启，但现有文档/冻结启动三字段没有商店评分开关或地址字段，不能将推广状态或openBrowser瞬时事件擅当评分开关。用户回复“我去问一下”，等待平台提供开关状态接口/字段与取值、评论链接字段或接口。收到后再接条件菜单和系统跳转；本轮未改产品源码、后台、模板或平台开关，未构建运行。Phase43误退出修复及Phase42移除12秒等待保持。

2026-12-11 Phase43：用户澄清为跳转App Store评论失败、回欢迎/登录页，非视频评论区。B首页复用网页适配器默认允许Close且onClose绑定logout，网页关闭会注销会话并销毁齿轮所在B根。已在首页传入既有allowsClose:false并移除该logout绑定；客服弹层正常关闭、显式退出和Socket外链原合同保留。新增一个首页关闭不销毁文档/不调用关闭回调的原生回归源码，未执行。Swift语法、73/18结构和6项源链路静态检查通过；无构建/运行/安装。后台仅只读核对分流正常、健康无warning。需更新手机复验评论真实跳转、返回B和设置再次打开；未把App Store拉起标为通过。浏览器自动化超时，备用只读元数据可达但Chrome禁止脚本，未修改浏览器安全设置或平台配置。

2026-12-11 Phase42：用户要求进入B面压缩到5秒内。已删除网页成功后完整等待12秒的固定停留、截止时间和计时任务，更新现有就绪/重试/取消用例。当前明确目标取代技能原12–20秒停留要求，内容真实就绪后立即显示；保留认证、Socket订阅确认及原12秒失败超时、在线文档成功回调、会话隔离及失败重试，不新增用户本地缓存。Swift语法、73应用/18测试工程结构和6项源链路静态检查通过；未构建、运行或安装，现有XCTest未执行。更新版实际真机从启动/登录到可用页面是否小于5秒仍须计时，不将移除固定等待当成整体5秒实测通过。

2026-12-11 Phase41：用户要求删除B独立登录、统一A入口，并明确A必须登录后看内容。已删除AppCoordinator.signedOut中usesLocalEntry直接建登录表单的分支，所有包首次无会话/退出后共用原A引导页→showLogin→同一邮箱登录/新邮箱自动注册。A社区根仅在signedIn构建，B仅在entryAuthenticated后的有效身份分流中构建；无游客入口，协议及找回密码可在未登录阅读/使用。原有有效会话恢复继续使用。Swift语法与73应用/18测试工程成员检查通过；未构建、运行、安装，真机新入口待下一次Xcode运行验证。本次统一登录取代早期B未登录入口需与A视觉分开的要求，登录后B内容仍按原分流。Phase40后端即时投递与真实0.794秒/用户自动余额更新证据保持，不据本轮静态修改扩大原生运行结论。

59项Node受控回归、14项真实角色SQL回滚检查、3条隔离出站请求及Swift/工程/元数据静态检查通过。新增12项原生用例未执行，历史结果不覆盖本次源码。原订单/Keychain归属、签名、构建BID、商品和双模板字段保持。详见.private/fulu/38404916/promotion-routing-20261210/README.md。

## Current Phase
Phase51 complete: delivered the B-side test checklist with 69 uniquely numbered cases across 7 groups, historical issue mapping, execution order and evidence template. Documentation only; no new runtime tests, purchase or code/configuration changes. Phase49 B acceptance and Phase50 A cold-launch/reinstall acceptance remain user-confirmed passes.

## Phases

### Phase49: 用户确认本轮B面验收（2026-12-11）
- [x] 用户确认此前所列项目均已实际验收，按用户结果收口。
- [x] 唤醒已由用户确认正常，换号报错不继续排查。
- [x] 明确为用户验收证据，未新增源码/后台更改或独立运行测试。
- **Status:** complete by user acceptance; no further work requested.

### Phase47: 退出直接回登录页（2026-12-11）
- [x] 追踪A社区、B设置/Socket/加载层和账号不可用退出入口；根路由统一signedOut欢迎页是当前原因。
- [x] 新增真实导航栈回归并真机RED：初次欢迎通过，退出Login根断言失败（2项/1失败）。
- [x] 已登录或明确退出时建立单Login根，保留Forgot password接线和首次欢迎；重设密码不叠加Login。
- [x] 两Swift语法、73/18工程结构及diff静态通过；冻结141文件新快照。
- [x] 中间GREEN66项全部通过（0失败/跳过）；补充冷启RED1项实际失败，读取现有退出标记修正。
- [x] 最终67项真机GREEN全部通过（0失败/跳过），141源/55产物文件摘要一致，新包已安装并无暂停启动。
- **Status:** complete for logout → login, first-launch welcome and cold post-logout entry; final device67/0/0, built/installed/launched. Earlier connection root cause and speed/edge-back acceptance remain separate.

### Phase46: A/B启动目标约3秒与非暂停诊断（2026-12-11）
- [x] 找到有效令牌仍强制刷新、分流和启动重复请求/认证的额外等待；首页数据请求已并行，不做推测性重构。
- [x] 复用有效令牌、并行身份/删除状态检查；原生会话代次和删除门禁保留。
- [x] 启动中转合并服务端路由；A精确marker，B冻结上游原文；支付确认默认仍严格只接受B。
- [x] 48项Node受控测试通过；local-entry-start v4 ACTIVE部署且三源文件回读逐字一致。
- [x] 添加无个人数据的DEBUG单调时钟阶段及Socket错误日志；10Swift语法、73/18结构、diff静态通过。
- [x] 本轮已授权并真机构建/安装/运行新版，64项相关原生回归全部通过，0失败/跳过；无暂停断点。
- [ ] 当前日志持续采集；按用户新纠正的B直接退出→另一个账号登录B捕获真实失败/返回结果，A启动仍须计时。
- [ ] 实测首个B样本4.462秒（恢复0.522/启动0.956/Socket1.433/网页1.548）；A与不同条件样本待验，不能声称达到3秒。
- **Status:** source/backend/static + device build/64 native tests complete; first B runtime sample 4.462s. Active non-pausing capture awaits live switch/swipe results; A timing and ~3s target pending.

### Phase45: B 面边缘返回与换号连接中断（2026-12-11）
- [x] 确认侧滑指左边缘返回，并取得连接错误原文。
- [x] 核对在线页复用适配器及 A 登出、新登录、会话快照、Socket 代次隔离链路。
- [x] 在线 B 文档开启 WebKit 历史手势；不增加原生路由退出或脚本返回入口。
- [ ] 捕获换号后实际底层网络错误/协议错误，按原因修复并检查。
- [x] 静态核查完成；新版边缘返回与换号真机回归转 Phase46，尚未执行。
- **Status:** edge-back source/static complete; breakpoint capture failed and was removed. Non-pausing diagnosis continues in Phase46; no new native build or install.

### Phase44: 设置商店评论入口按后台开关显隐（2026-12-11）
- [x] 确认原生设置固定两项且未接商店入口；用户明确只在开启时显示。
- [x] 原生Chrome只读核对Kiko当前配置、参数说明及冻结启动回包；未找到商店/评分状态和评论地址字段。
- [ ] 平台补充实际开关状态接口/完整字段路径、开关取值、评论链接来源；用户已表示去询问。
- [ ] 据真实契约接入条件菜单、点击系统商店跳转和返回保留会话，静态核对并按授权验收。
- **Status:** waiting for actual platform field/API documentation; no product code or platform configuration change in this scope.

### Phase43: 商店评论后误退出及设置齿轮消失（2026-12-11）
- [x] 确认用户操作为商店评论，错误落点为欢迎/登录页；追踪关闭、外链、前后台和认证分流。
- [x] 只读核对Supabase分流enabled/defaultB/双BID、健康检查及最近路由/注销请求。
- [x] 首页关闭事件不再注销；客服关闭、显式退出和Socket外链原合同保留。
- [x] 添加首页关闭不销毁文档的回归源码并静态检查；未授权构建运行。
- [ ] 更新版真机商店评论→返回B→设置再打开验收。
- **Status:** code/static complete; device review navigation, B return and Settings reopening pending. No backend/platform/payment changes.

### Phase42: B面进入速度目标5秒（2026-12-11）
- [x] 追踪认证、分流、启动、Socket订阅、网页就绪及固定等待链路。
- [x] 删除页面已成功后的12秒固定等待及对应计时任务，更新现有就绪状态用例。
- [x] 静态核对无额外成功延迟、会话/失败/重试条件及工程结构。
- [ ] 更新版真机实际计时；未授权构建运行，本轮不据静态检查宣称已达到5秒。
- **Status:** code/static complete; actual under-5-second device latency pending. No build/run/install authorized in this scope.

### Phase41: 统一A登录，未登录不可浏览内容（2026-12-11）
- [x] 核对Scene/AppCoordinator/AccountStore真实链路及引导、找回密码、退出/会话失效路径。
- [x] 删除B分支直接显示表单的入口，统一原A引导和登录/自动注册流程。
- [x] 确认A根仅signedIn、B根仅有效已认证身份后分流构建，无游客/深链绕过入口。
- [x] Swift frontend语法与73应用/18测试结构检查通过；未构建或运行。
- **Status:** code/static complete; new device UI entry requires a later Xcode run. No backend/payment/signing changes.

### Phase40: 充值到账延迟（2026-12-11）
- [x] 真实单前后时间定位分钟cron首次投递延迟，非平台处理耗时。
- [x] 两BID即时派发测试有效RED，最小受理函数修正及原回归在回滚事务GREEN。
- [x] 管理迁移上线，版本由服务器分配；两BID/旧回归线上再次通过，源码逐字节/ACL/合成数据清理核对通过。
- [x] 新真实沙盒购买0.096秒开始投递、0.794秒平台确认；用户确认余额很快自动增加。
- **Status:** complete for reported first-dispatch latency and this real purchase's automatic balance update. No App source/build/install or wallet/manual-credit changes; existing failure recovery remains intact.

### Phase39: 平台开启沙盒后的真实原单复验（2026-12-11）
- [x] 用户报告开启后，实查最新登记首次worker投递HTTP200/code0/confirmed，10:06:01北京时间。
- [x] 三笔历史unknown原冻结封包各单次补验（pg_net75/76/77），全部HTTP200/code0/pay success；不改原业务单/Apple交易/完整收据/版本/安装号。
- [x] 仅在实际对应HTTP200及整数code0证据存在时，调用既有operator reconciliation/CAS登记三单provider confirmed，审计引用保留；回读四笔confirmed，原失败attempt不覆盖。
- [x] 用户重新进入B钱包确认钻石增加；本次支付验单与实际到账完成。未取得逐单精确前后余额，不冒称四笔逐单对账或幂等/卸载/换号全面通过。
- **Status:** complete for current real Sandbox purchase/provider confirmation and user-confirmed balance increase. Adverse recovery cases remain separate. No app source/build/install/deploy/platform-save changes or manual credits.

### Phase38: 继续平台验单与沙盒要求核对（2026-12-11）
- [x] 实查当前测试绑定、域名/缓存健康、操作日志分类和版本开关；无支付验单日志或沙盒状态入口。
- [x] 阅读平台测试内购公告，确认沙盒模式需测试人员另行开启，绑定本身不自动开启；未推断当前开关状态。
- [x] 原冻结封包单次诊断（pg_net 72）仍HTTP400 / Invalid parameters，未改字段、原单或归属。
- [x] 跟踪本轮新登记收据从pending到首次投递unknown/HTTP400；与两笔旧单分别记录，未主动发起Apple购买。
- [ ] 平台确认App38404916沙盒状态并提供具体拒绝日志，随后核对原单实际到账。
- **Status:** accessible platform testing complete; provider-side Sandbox confirmation / validation evidence required. No source/build/install/deploy/config-save or credit-ledger changes.

### Phase37: 用户购买成功但钻石未到账（2026-12-10）
- [x] 读取公司 Kiko 两笔真实持久收据及上游投递结果；只输出脱敏元数据。
- [x] 核对 live 商品覆盖、五字段映射、验单路径和域名；未保存平台配置。
- [x] Apple 只读验证两笔均 Sandbox status0，同条交易/SKU/数量匹配；生产端21007符合沙盒收据。
- [x] 原始业务单/Apple交易/收据/安装号/版本五字段不变，单次诊断重报取得 HTTP400 / Invalid parameters；无新增Apple购买或本地赠币。
- [ ] 平台提供拒绝参数的具体日志，依已确认契约修复或协调，再核对原单平台确认和实际钻石余额。
- **Status:** blocked on specific upstream validation evidence, not on receipt availability. No source/build/install/deployment/platform-save changes; no receipt or transaction identifiers exported to files.

### Phase36: 真机 $4.99 点击无响应（2026-12-10）
- [x] 只读核对当前平台测试内购映射及用户运行包。
- [x] 初始0命中后捕获真实业务消息、原生入口及Apple有效商品，取代“未到receive”的中间判断。
- [x] 实际收据同条匹配却被空取消日期误拒；修正1712完整IA5STRING解析并补回归源码。
- [x] 清理全部本轮临时断点并确认Running；静态语法、iOS类型检查、工程及冻结契约核对通过。
- [ ] 新版真机旧单恢复、系统弹窗与取消重试、平台受理及真实到账分别验收。
- **Status:** source/static correction complete; device acceptance pending. No new app build/install, platform edits, credential export or payment; new XCTest assertions not executed.

### Phase34: hnopen推广开关与两个App Bundle ID（2026-12-10）
- [x] 用户明确以hnopen推广开关为准，两个真实App BID为im.seex.sao2和com.kiko.travelcommunity；.tests仅单元测试目标。
- [x] 用户选择平台未放行都进A；使用已保存默认H5精确marker，网络/鉴权错误不冒充关闭。
- [x] 原生及服务端支持两个真实App BID，历史订单/Keychain按原Bundle隔离；正式签名/商品未改。
- [x] 59Node、14真实角色SQL回滚检查、Swift/工程/元数据及线上源码回读通过；新增12原生用例未执行，无构建/安装/实付。
- **Status:** complete for code/backend/platform setting; device/native off/on and real purchase acceptance pending. Platform switch remains ON; no live off/on toggle was performed.

### Phase33: 按当前技能补齐全部代码遗漏（2026-12-10）
- [x] 核实当前技能v2.10.0、项目/分支/未提交改动并冻结本轮源码哈希。
- [x] 核对支付、启动/Socket/WebView、后端/模板和Git交付全部条款。
- [x] 对真实偏差做最小修复，保留原合同与已授权用户体验。
- [x] 8项静态命令、3条生产中转实际离线捕获、模板/ZIP/映射/Git核对通过；18原生回归源码未执行。
- **Status:** complete for code/static/offline work; no new native build/run/device/payment/remote change. Current runtime/device/real receipt/provider credit remain pending.

### Phase32: 方案命名与退出防重、支付遮罩核对（2026-12-10）
- [x] 常用方案改名Kiko，App Store归档独立方案，生成器/检查器/CI/说明同步；逐字节核对原XML与pbxproj不变。
- [x] 追踪B设置、加载页、网页关闭、Socket及A设置退出路径；网页/Socket既有防重保持。
- [x] B退出点击即禁用、复用加载控件恢复、原会话身份约束；A确认前防重、确认时再核对账号。
- [x] 新增2个退出重复点击/重试覆盖，Swift parse/工程73+18/diff静态通过；用例未执行。
- [x] 独立只读审查证明Socket/网页/中转均无B权威到账信号；2xx及deliveryStatus=confirmed都不能当作到账。已向用户解释技能第67行定义，不改支付成功条件。
- [x] 用户后续明确按技能执行，Phase33保留落盘解除；此处不再是代码交付阻塞。实际到账仍需独立验收证据。
- **Status:** current source/static checks complete; the former credit-gating choice is superseded by Phase33. Physical purchase and actual provider-credit acceptance remain pending. No build/run/install/remote changes.

### Phase31: 按接入技能核对购买事件（2026-12-10）
- [x] 读取安装技能v2.10.0及购买、Socket参考，对照真实入口和当前冻结契约。
- [x] 找到等待实际到账的UI／finish门槛、后台继续按钮、2xx后的额外JSON受理判定以及附加错误弹窗。
- [x] 以技能行为更新有效回归；保留原账号、精确交易绑定、原包持久化、既定退避和幂等收尾。
- [x] 修改偏差并移除无约定120秒解锁计时器；完整231/0/0（支付47、入口11），Swift parse／工程／差异／冻结契约检查通过。268源与51文件模拟器产物绑定，未安装真机。
- [x] 更新说明与记忆，列出实际检查和留给用户的购买验证范围；详见本机 skill-payment-audit-20261210/README.md。
- **Status:** complete for requested code audit and regression. Physical purchase behavior remains for the user.

### Phase30: 真机沙盒验收（2026-12-10）
- [x] 用户连接iPhone12并恢复真机配合；有线paired、开发者模式enabled、DDI可用。im.seex.sao2及正式Kiko在此机均未安装。
- [x] 既有JPTS6M4T5B开发描述文件涵盖该机与本地BID，现有私钥证书匹配；使用CLI覆盖签名，不改工程真实签名，不新增／撤销云端签名资源。
- [x] 构建真机本地包，使用现有Automatic开发签名CLI覆盖；签名BID为im.seex.sao2、get-task-allow为true、来源268项与上一轮一致。安装命令报连接中断后，devicectl实际成功启动本包；应用清单查询返回空，保留此工具异常，不重复覆盖安装。
- [ ] 原生与B实际商品入口、系统沙盒购买弹窗；用户澄清实际是选择支付渠道后退出出错，不能据此前表述记原生弹窗通过。设备设置已登录沙盒账号，环境确认前禁止付款。
- [ ] 复现并修复首次选择App Store、未付款退出后无法再次发起；先记录实际Socket／SKU／队列结果，写失败回归后修正，不放开未知或已付款订单自动重购。
- [x] 真机非敏感边界日志证明连续点击均重新查询商品，未被支付锁阻断；ddpfjppcryvuodbh在im.seex.sao2沙盒下无效。新增失败提示回归有效RED（2方法：取消重试通过，缺少UIAlert失败）。
- [x] 平台测试SKU占用已解决：用户明确授权恢复HiHey16491464的$4.99／2450钻原SKU htpgpussncayyktu，重新打开核对保存；共享管理器原其他App由外部操作先解绑，本轮未操作该App。Kiko38404916于14:26:02绑定im.seex.sao2及唯一$4.99覆盖neiku_30，其余6档及推广开关不变。解绑时平台自动恢复原bundle com.kiko.app和SKU ddpfjppcryvuodbh；测试进行中保持绑定。
- [x] 商品查询失败的可见提示修复：先释放遮罩，再仅在原账号／原窗口仍前台且没有其他支付或弹窗时显示；取消与旧订单重放不自动重购。44支付／227完整原生回归均0失败0跳过，73应用／18测试结构、Swift parse及diff通过。
- [x] 新268源快照冻结，Debug真机构建成功；19文件产物保留哈希，devicectl确认im.seex.sao2更新安装成功，未卸载或清理金融凭证。
- [x] 用户解锁后14:18成功启动新版（runtime-phone-unlocked.log，PID43211）；用户反馈Purchase unavailable，与旧SKU查询失败吻合。尚待新绑定SKU的实际Apple系统弹窗及取消重试结果。
- [x] 新SKU实际返回有效商品并提交Apple，14:31:05收到Sandbox purchased；没有将其等同平台到账。后台只读查询无新登记，保存待确认状态。
- [x] 修复真机重启后Apple省略applicationUsername时，使用已存精确交易号／商品／数量／环境／原账号恢复；RED有效，签名模拟器229/0/0，14:44真机queueMatched=true并实际取票完成，收据仍未匹配、无封包。后续实际购买按Phase31交还用户，未知交易／冲突／他账号仍隔离。
- [ ] 真机首屏UI自动化：私有独立runner在与IDE建立连接前退出74，实际执行0用例；不能将构建或启动当作UI通过。
- [ ] 断网／杀进程／重复／换号补单，分别记录本地证据、中转受理、平台送达和实际余额，不能合并为通过。
- **Status:** in_progress. User authorization supersedes earlier phone deferral; authoritative provider credit contract still unavailable.

### Phase28: B 历史风险逐项模拟器验收（2026-12-10）
- [x] 记录25项历史问题／配置反馈／审查／追加支付测试；不把外部项目问题直接当作Kiko已复现。
- [x] 当前源码真实构建；独立 iOS26 模拟器214原生测试通过，BID／两个唤醒地址及重装安装标识核对。
- [x] 实际登录／B／WSS／H5／设置／冷启／后台返回／退出返回重登与真实WebContent进程终止恢复通过；外链及设备媒体授权记录待真机。
- [x] 支付31原生、后端49Node及真实数据库回滚验证；区分本地封包／中转受理／Apple和实际到账。
- [x] 最终267源文件／51 app文件绑定；实际UI5次通过；临时QA删除，22资料／钱包摘要保留，凭据副本清理。
- **Status:** complete for Simulator execution/report, not all25 external/payment requirements. One 0-test UI result was rejected and superseded by a real1-test pass. See b-entry-acceptance.md.

### Phase29: 支付缺口及真机／上游验收（2026-12-10）
- [x] 支付恢复证据改为独立钥匙串原子快照，旧文件成功迁移并回读后清理；错误fail-closed。模拟器真实卸载重装原账号原收据逐字节恢复；未履约成功交易不再提前finish。
- [x] 本地遮罩不再因封包／受理／超时提前放行；显式后台继续只保存选择并保留补单。42支付／225原生全过，新268源／51安装文件一致。
- [ ] 平台实际到账的权威回执：用户确认暂无文档，需要向平台确认。生产适配器仅accepted，真实到账后自动解除与finish仍未闭环。
- [ ] 用户配合真机后验证实际SKU／系统弹窗、真实沙盒付款及断网／杀进程／重复／换号补单。
- [ ] 实际商店／UPI指令往返、WSS短断网、播放声音及相机／麦克风授权释放。
- **Status:** local fixes verified and handed off; provider-credit integration and physical acceptance pending. New results payment-fixes-20261210; no real payment, provider credit proof, backend deployment or release in this round.

### Phase26: 本地账号分组及包标识（2026-12-10）
- [x] 核对干净源码 `bddbc55`、当前 Supabase 项目、无测试分支、指定账号 UUID 与现有登录入口。
- [x] 独立 QA 接口／私有配置表：指定账号 A，其他账号默认 B；鉴权、有效会话及禁止客户端改分组。
- [x] Debug／Kiko Local 本地归档标识 `im.seex.sao2`，同步生成器与静态检查；沿用产品文案，Release 不变。
- [x] 11 Node／10线上SQL回归、未登录HTTP拒绝／原函数版本比较、工程静态与隔离再生检查通过。
- [x] 冻结映射、双模板／嵌套JSON／离线启动与两订单样本校验；平台导入保存版本1，推广已开状态只读核对。
- [x] 记录 B 页面尚待接线；用户明确 B 不显示任何 A 页面且失败不回落 A。
- **Scope:** 详见 `qa-routing.md`；不改已有登录接口，不创建付费分支，不构建或发布。

### Phase27: 独立 B 客户端接线（2026-12-10）
- [x] 读取随包第二阶段参考并盘点原生入口／WebView／购买服务。
- [x] 本地登录／恢复会话调用分组；A/B 独立根页与清理，迟到回调不串号，B 失败停留并重试；B 不读取社区 Profile。
- [x] 两个认证中转 v2 ACTIVE、安装UUID、会话绑定配置快照、Socket与独立B导航／客服；协议由B网页提供。
- [x] 复用StoreKit1观察者与支付服务，订单归属／持久化／收据精确匹配／恢复投递；两处专项复审问题修正。
- [x] 按实际授权验证：48项Node、线上SQL及两中转v2部署、Swift语法／工程／plist／ZIP／模板确定性及独立复审；28项新增原生用例未运行。
- **Scope:** source/backend/static handoff complete; device permissions, live WSS/H5, installation UUID reinstall stability and Apple/upstream credit are unverified. No iOS build/run/install.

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
| 2026-12-11恢复时running-summary工具不再可用 | 首次调用未执行任何工作；发现列表亦无该工具，改由本任务计划记录进度，不重复调用 |
| 2026-12-11临时断点/自动继续配置及CUA超时 | 曾暂停手机且未采到根因；已清除本轮全部临时断点，改用DEBUG非暂停数值日志；不将此当业务死锁证据 |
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
