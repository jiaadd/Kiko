# Kiko 全项目视觉还原 Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans inline. Reuse this task directory; final independent review only.

**Goal:** 按用户明确的23张海外A面20原型还原当前AI陪伴产品的所有可达界面，并运行实际截图核验。

**Architecture:** 保持UIKit/Swift5/iOS16。以共享的原型背景、字体、导航、设置行、按钮、输入与Sheet组件统一当前Companion、Auth和Wallet页面；业务调用、状态和权限链路沿用。原图是用户已经批准的设计规范，不另做风格提案。

**Tech Stack:** UIKit / Auto Layout / Foundation REST / existing Supabase and StoreKit1.

**Spec:** /Users/shangbao666/Desktop/图库-37/海外A面20/ 全23PNG，prototype-index.json和本计划的逐页记录；既有 docs/AI女友改造-2026-12-07.md 的产品范围。

## Global Constraints

- Kiko、com.kiko.app、English、Lifestyle、UIKit、Swift5、iOS16和工程签名不变。
- 现有3个原创成年角色、6张真实私有图库素材及真实钻石数字沿用；原型Lily名/OpenAI训练声明/占位余额不能冒充本项目事实。
- 全项目指当前AI陪伴可达界面；旧旅游源码不重新开放，不新增真人聊天/拉黑。
- 无本机持久化用户内容缓存；不改Supabase部署、Apple商品ID、账本及计费语义。
- 原型交互必须是实际控件，不能把整张图当可操作页面或伪造未接入功能。
- 继续此前明确授权的iOS运行验收。独立UI快照/QA隔离；不消耗Alex475，不发起Apple购买。
- UnbornGit：保留全部未跟踪源码，以before副本+哈希绑定版本，不创建初始提交/新worktree/擅自发布。

## Review Focus

1. UIKit导航隐藏/恢复与Sheet返回后，真实Back、History、Newchat、Account仍可达。
2. 深色原型是首次体验默认视觉；已有Light/Dark/System选择应保持可用、服务端保存。
3. 小屏/键盘/长正文不能遮挡Agree、发送、Save和购买确认；必要滚动与固定操作保留。
4. 设置与照片样式改造不改变真实权限、报价、重试、上下文围栏和生命周期清理。
5. 原型图只用于装饰资产；文本/金额/选项/状态必须来自实际数据，空失败态可用。

## Tasks

### Task1: 视觉规范与基础/首次体验
Files: CompanionUI.swift, CompanionOnboardingViewControllers.swift, LoginViewController.swift, Theme.swift, AppCoordinator.swift, CompanionCoordinator.swift, LaunchScreen.storyboard, Companion.xcassets.
- [ ] 查看全部原图，保存每页差异；before副本与基线哈希。
- [ ] 对可见的真实风险写必要回归：首次体验深色/协议可达、共享同意与拒绝、主按钮不裁字/动作仍可触发。纯色彩间距不编镜像测试。
- [ ] 黑色启动居中原型Logo；18+插图/标题/确认/行内协议/未成年链接；居中须知与同意/拒绝；全屏角色与设置角色布局分别匹配原型。
- [ ] 统一背景/导航字体/细线设置/圆角输入，邮箱密码流程保持。
- [ ] 结构检查、必要原生回归；期望通过并有实际屏幕证据。

### Task2: 聊天/语音/照片
Files: CompanionChatViewController.swift, CompanionVoice.swift, CompanionPhotosViewControllers.swift, CompanionUI.swift.
- [ ] 还原首页人物背景、固定头部图标与头像/姓名、白粉气泡、紧凑输入和话筒/相机；保留History/Newchat实际入口。
- [ ] 录音/转写确认采用原型的底部面板风格，权限/失败/费用/确认发送保持。
- [ ] 相机筛选白色Sheet、原型标签与可换行选项；真实照片结果与确认/权益。
- [ ] 相册双列/锁标记，照片原图与照片包确认按原型布局；已有报价/私有加载/重试保持。
- [ ] 小屏/长选项/键盘和固定操作必要回归，之后实际UI核验。

### Task3: Account及所有设置/钱包
Files: CompanionAccountViewControllers.swift, CompanionCoordinator.swift, WalletViewController.swift, WalletHistoryViewController.swift, WalletUI.swift, AccountDeletionViewController.swift, LegalDocumentViewController.swift.
- [ ] Account分隔行、后退和标题、性格双端滑杆、记忆开关+列表、资料表单、登录信息、主题radio、Howto排版。
- [ ] 无原图的隐私/客服/账号删除/注册恢复/历史等沿用相同组件，并保持真实数据与行为。
- [ ] 钱包全深紫背景、标题下余额、单列紧凑真实档位/价格、底部Continue与说明；History单独可达，不复用旅游白色大卡。原图核对后纠正初稿“两列”推断。
- [ ] 必要回归：数据加载/选择、真实SKProduct仍是支付前置；不测真实付款。

### Task4: 运行、审查和交付
- [ ] 完整原生测试，记录实际数量/失败；冻结最终源文件与完整.app并绑定运行UUID。
- [ ] 启动/首次进入/须知/角色/聊天/照片/所有Account子页/钱包逐页截图；与23原图记录并列核对，修复真实剩余遮挡。
- [ ] 一个独立最终审查；重要问题单次修复并针对性回归。
- [ ] 交付当前视觉报告、截图索引、允许差异与未验证硬件边界；清理隔离QA并还原原模拟器。

## Rulings and errors

- 用户已批准原型及此前“可以直接开始”，本轮明确要求全项目视觉还原；不存在需要重复审批的新产品方案。
- 沿用inline，不生成基于不存在HEAD的提交/merge区间；本轮before快照是差异依据。
- 系统python3无PIL：第一次只读contactsheet失败，未执行任何源码修改；使用隔离临时媒体依赖，避免改全局环境。
- 首次PWF_PLAN_ROOT误设为.planning导致空结果；按脚本定义改为项目根目录后，准确解析既有任务目录。
