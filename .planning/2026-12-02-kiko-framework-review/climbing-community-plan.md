# Kiko Climbing Community Implementation Plan

> **For agentic workers:** Execute inline with superpowers:executing-plans; one independent final review. User-supplied32PNG plus explicitKiko/99Coin decisions are this task's design authority.

**Goal:** 将当前Kiko按32张新原型改为攀岩社区，去掉直播，完成页面、操作和真实数据链路。

**Architecture:** UIKit新增Climbing模块，复用AccountStore、CommunityService、SocialService/Realtime/Router、Support和StoreKit1；新增受限climbing内容接口和必要现有发布99Coin扩展。历史旅游和AI记录保留，入口只呈现当前产品。

**Tech Stack:** UIKit / Swift5 / iOS16 / REST / existing companySupabase / StoreKit1 consumables.

**Spec:** docs/superpowers/specs/2026-12-07-climbing-community-design.md。

## Global constraints

- Kiko / com.kiko.app / English / Lifestyle，保留项目签名及8SKU实际价格/数量/ID。
- 发布成功99Coins，失败释放；账本原子/审核/幂等/会话隔离不退化。不消费原Alex475。
- 不新增直播/AI/礼物；真人音视频沿用界面范围，麦克风/相机实际授权。
- 不做持久化用户内容缓存；保留原11用户和历史数据，不伪装假人/假播放/假成就。
- UnbornGit使用before和哈希，不初始化提交、不push、Archive或新worktree。不重生成会覆盖签名的工程。
- 新方向默认不构建、不启动模拟器；编译/运行结论不沿用旧203。

## Tasks

### 1. 原型、入口、主题、账号与导航
- [x] 查看32图，记录命名、三栏导航、发布99、教程/成就以及无直播事实。
- [x] 保存原型索引和当前源码/服务基线，结束旧方向任务并清理其独立QA。
- [x] ClimbUI.swift统一黑绿背景、重圆字体、原生按钮/表单/行/空状态；模块装饰素材分类命名。
- [x] AppCoordinator切换三栏Climb主入口；三页引导、Kiko登录选择、邮箱流程保留现有安全和恢复/删除生命周期。
- [x] 静态检查登录注册入口、返回/密码显隐、协议入口与导航实际回调。

### 2. 后端内容与99Coin发布
- [x] 核对现有函数/表/ACL；SupabaseCLI migration new创建扩展迁移，不覆盖历史迁移。
- [x] 攀岩话题、教程分类/视频/进度、资料年龄及成就；本人读写、已发布可读、有效会话、举报/删除约束。
- [x] 发布采用服务端99实际快照，预占/成功提交/审核拒绝失败释放、并发重试幂等兼容旧10预约。
- [x] 新Edge输入白名单/限量/签名媒体、永久内容与用户内容独立；部署和权限/源码回读。
- [x] Node/SQL/HTTP验证匿名拒绝、别人的数据隔离、实际分页/99扣返/原账号余额保持。

### 3. Home动态/话题/发布/详情
- [x] ClimbHome/ClimbPost页面；头图、入口、Topic条、Trend/Follow单列卡片，与真实feed分页/刷新/媒体。
- [x] 详情图片/短视频、点赞、评论、Report/Block、本人编辑删除；拉黑后隐藏并入Blacklist。
- [x] 发布页按原型：文字、媒体选择、选题、99Coins主按钮；上传/审核/失败/成功刷新闭环。
- [x] 话题列表和详情筛选，真实数据与空态。

### 4. 技能指南和教程
- [x] 四类指南/Top tips/教程列表/详情视频播放/真实时长和观看进度。
- [x] 有效攀岩媒体及授权/出处记录，不拿旅游视频冒充攀岩教程。
- [x] 进度成功回读、错误可重试；真实学习成就联动。

### 5. Message/Me/安全与钱包
- [x] All/Chats/Notification、聊天、角色头像与泡泡、通话界面按新稿；原消息请求、未读清除、备注/举报/拉黑和会话围栏保留。
- [x] Me3列作品、Climbs/Fans/Following、封面编辑、可选年龄/简介、成就状态与明细、Trend/Follow联动。
- [x] Settings/Blacklist/协议/支持/社区规范/登出/删除及举报进度真实可达。
- [x] Coin store3列真实8档/Continue/历史，实际StoreKit前置保持。当前生效协议和商店资料更新为攀岩范围。

### 6. 审查与交付
- [x] 必要静态/资源/JSON/项目成员/Node/SQL/HTTP检查，记录实际边界；未经授权不跑iOS。
- [x] 一次独立最终审查，重要问题修复；32原图映射与闭环矩阵交付。
- [x] QA清理、保留用户/账本/商品证据、更新README/计划/非敏感记忆。

交付边界：37项Node、32项真实SQL回滚检查通过；111个Swift文件仅语法解析，92应用／19测试成员与改造前target设置已核对。5个新增原生回归用例未运行。本轮代码、后台和静态交付完成，尚无新版iOS编译、运行或实屏一致性结论。

## Rulings

- 用户“先看新原型然后功能一比一改”及两项直接答复授权本轮实现；不重复要求确认整套已指定原型。
- 将原型没提供的业务补齐为实际数据/可解释规则，不凭占位值创造真实用户/数量。
- 仅静态检查的iOS不得声称203或任何运行通过；旧方向停在其既有源码和验收记录。
