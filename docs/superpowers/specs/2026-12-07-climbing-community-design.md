# Kiko 攀岩社区设计范围

日期：2026-12-07。根路径：/Users/shangbao666/Desktop/Project/Kiko。

## 用户已确定

- 新原型为 `/Users/shangbao666/Desktop/图库-37/海外A面20 2/`，32张PNG全部已查看；本范围取代AI女友方向。
- 按新原型逐页还原功能和黑绿视觉，不做直播。
- 保留Kiko、com.kiko.app、现有StoreKit1商品ID和USD价格；发布成功收费99 Coins，失败不扣。
- 沿用英文、Supabase公司账号现有Kiko项目、无手机持久化用户内容缓存；邮箱密码登录，未知邮箱补输确认密码注册。
- 沿用此前已确认的语音/视频通话界面范围及相机/麦克风授权，不将其宣传为接通真人RTC。

## 页面与完整交互

1. 启动Logo、三页攀岩引导、登录选择、邮箱登录/注册/找回密码；替换AI18+与角色、共享须知入口。
2. Home / Message / Me三栏，发布由Home右上角进入。Home包含Skills Guide、Tutorial Video、Featured Topics、Trend/Follow动态。
3. 动态卡片、详情、图片/短视频预览、点赞、评论、关注、分享发布、本人编辑/删除；他人内容Report/Block可达。
4. 发布文字说明和照片/短视频；保持现有上传、审核、请求幂等、失败释放；确认前明确99 Coins。不把99占位复制成充值档位。
5. Skills Guide包含Bouldering Basics、Technique Tips、Training Plans、Safety Guide；分类列表→详情→真实视频播放、观看进度。真实时长/观看量，不伪造重复教程和数值。
6. Featured Topics列表和话题动态流；发布选题、查看同题内容，Follow只显示关注成员内容。
7. Message的All/Chats/Notification、会话、未读、一级通知页批量清除红点、私信请求、文本/图片、私人备注、举报拉黑。保留原有隐私与对方删除后的只读历史保护。
8. Me封面/头像/名称/简介、Climbs/Fans/Following、实际成就、Coin store、Trend/Follow作品；Edit profile含昵称/年龄/简介与头像。年龄为可选资料，不编造现有用户年龄。
9. 成就从真实发布、学习和互动记录判定；未达成展示锁定状态，详情说明条件，不能直接填四个已获奖杯。
10. Setting包含Blacklist、Privacy agreement、User agreement、Contact Us、Community Guidelines、Log out、Deletion of account；举报进度和钱包历史继续可达。
11. Coin store按原型三列卡片，显示现有8个真实档位/余额/价格，StoreKit价格优先。保留真实SKProduct前置及现有验单/未完成交易隔离。

## 原型事实与实施判断

- 名称冲突：登录图Lime Rock、首页Climbly；用户已明确统一Kiko。
- 视频.png及视频(1).png/视频(2).png实际是通话界面/教程列表，不是直播；聊天栏相机入口保留通话界面。
- 弹窗.png只画无文字的通用卡片，作为发布/不足余额/确认的视觉样式，不新增无业务弹窗。
- Frame255仅字体参考，不单独开发页面。
- 原型未给教程原视频、后台规则和成就条件；采用可审核的攀岩内容数据、实际播放和简洁可解释条件，资料/授权来源入账。原型静态装饰可裁取，文字/金额/按钮始终原生。
- 不继续开发AI女友、旅行AI、Trip Planner、直播、礼物或背包入口；历史源码及用户数据保留，不删除或迁移用户余额。

## 实现方式及取舍

采用现有UIKit/Swift5/iOS16工程和既有服务，新增攀岩页面与受限内容接口。复用已验收的身份、私有媒体、社交安全和支付，避免重建账号和账本。只改旧页面样式无法实现教程/话题/成就；新建另一工程则不能自然保留当前身份和商品，均不符合本轮范围。

## 验证边界

本次新方向默认静态检查，不依据上一方向的运行授权启动新构建。后端必要Node/SQL/HTTP检查可执行，测试数据仅独立QA；不发起真实Apple交易，不改原用户余额。新版本运行验收在用户明确要求时进行。旧方向203项通过只证明其冻结源码。

