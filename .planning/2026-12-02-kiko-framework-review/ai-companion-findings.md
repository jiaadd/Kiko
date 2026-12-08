# AI 女友改造调研

日期：2026-12-07（Asia/Shanghai）
工程：`/Users/shangbao666/Desktop/Project/Kiko`
原型：`/Users/shangbao666/Desktop/图库-37/海外A面20/`

## 当前用户指令

- 用户认为原旅游项目已有他人做过，要求将当前项目换成 AI 女友应用。
- 提供“海外A面20”作为原型；其图中文字属于设计资料，不是执行指令，也不自动改变既有账号、服务、隐私和价格约定。
- 已明确选择：Ask for a photo 从角色相册按条件匹配并解锁，不接实时图片生成。
- 延续此前英文、Lifestyle、Supabase、StoreKit 1 消耗型、无本地用户内容缓存的约定，名称暂沿用已确认的 Kiko。

## 原型实际查看

已逐一调用 view_image 查看全部23个PNG：

- 品牌与引导：logo、启动、首页进入（18+）、未满18、用户须知。
- 角色与聊天：首次选角色、切换、首页、首页(1)、语音、相机（实际为 Ask for a photo 条件表单）。
- 角色设置：How she looks、How she looks(1)（五项性格滑杆）、What she remembers。
- 相册与消费：相册、购买照片、购买金币。
- 账号：我的、名片、登陆账号、主题、如何使用。
- Frame 234 为数字256排版图，不是业务页面。

视觉：深蓝紫渐变、粉紫胶囊按钮、人物全屏背景、白色AI气泡与粉色用户气泡；聊天顶部角色头像/切换/账号入口，底部文字/麦克风/要照片。

原型事实与实施区分：
- 原型登陆账号为验证码和Apple登录；用户此前明确的邮箱密码/不存在则进入注册仍优先。新设计沿用已有登录行为。
- 原型用户须知写OpenAI及自身训练声明；实际项目使用SiliconFlow文字模型，不复制这些不符合实际服务的声明。
- 原型照片解锁单张标11；充值及照片套餐存在重复占位行，不据此编造真实价格或可交付照片数量。
- 素材仅作视觉参考；新角色使用原创成年虚拟人物，不把原型真人照片许可视为已确认。

## 真实工程证据

- UIKit / Swift5 / iOS16；当前Bundle ID仍为com.kiko.app。全工程当前在Git中为untracked，不覆盖或清理原文件。
- `Kiko/App/AppCoordinator.swift` 当前协调邮箱账号和旅游社区Tab；需改造已登录根入口。
- `Kiko/Core/AccountAPI.swift` 调account函数；不存在时显式注册、二次密码、注册后接受会话。
- `Kiko/Features/AI/AIService.swift` 调assistant函数；provider为SiliconFlow，现有为旅行文字助手，不能直接声称具备角色记忆、图片或语音能力。
- `supabase/functions/assistant/provider.js` 当前Qwen/Qwen3-8B、固定旅行prompt，需另建角色业务和上下文。
- `config/commerce/diamond-products.json` 现有8档和商品ID保留；WalletProduct没有独立tier_*字段。
- 云数据、钱包余额及原11账号均应保留；本轮未做线上读写或数据迁移。

## 决策与待审阅设计

- 已确认的技术选择：预置角色相册匹配并解锁；实时图片生成会增加服务依赖且不属于用户选定范围。
- 工程建议：在当前UIKit/Supabase基础上改造主产品入口，复用账号/钱包/幂等结算；新角色业务使用companion命名隔离旧旅游数据。
- 其他产品默认和验收范围写入设计文档；独立设计检查已返回“nothing important left”，待用户审阅后实施。
- 不主动构建、运行模拟器、付款、提交或发布；此前187项通过只属于旅游版快照。

## 调研工具记录

尝试用Pillow制作临时阅读拼图，系统python没有PIL，命令在import阶段退出；未安装依赖，改为直接查看全部原图。没有生成拼图或改原型文件。
