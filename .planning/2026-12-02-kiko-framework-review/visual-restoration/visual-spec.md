# 原图实际观察与实施准则

23图已实际查看，四组索引见prototype-index.json和prototype-group-1..4.jpg。2026-12-07本轮用户明确全项目视觉还原；原图是已批准的视觉规范，不另创风格。

| 页面 | 原图事实 / 当前需修正 |
|---|---|
| 启动 | 纯黑，圆角Logo约屏宽19%，水平垂直居中；现是100pt方图+近黑紫 |
| logo | 紫粉心形星球；不更改品牌图形，启动使用同款圆角表现 |
| 首页进入 | 深蓝→右下紫，18+图无硬矩形边界，居中重圆标题，粉渐变主按钮，下面行内Terms/Privacy，再下未成年文字链接 |
| 未满18 | 同背景/插图/居中标题和简短说明，无登录主按钮；保留实际返回与支持可达 |
| 用户须知 | 大留白，居中Before you start、灰色居中段落、宽粉按钮和Not now文字；按用户本轮纠正，不出现SiliconFlow/Supabase名称，说明第三方AI实际数据用途与选择，不照抄训练声明 |
| 首选角色/切换 | 全屏人物、侧边半透明圆切换、下方中心姓名/三色小标签/短简介/宽CTA、顶部小圆Back |
| How she looks | 左上小Back、左对齐大标题+说明、居中圆角竖向人物卡、下方Her face/Her manner二行设置卡；现错误直接跳全屏角色 |
| How she looks(1) | 紫灰面板，Her face行，Her manner标题/说明，五个滑杆与两端标签，Save，Close；现独立大页 |
| 记忆 | 左对齐重圆标题/简短状态/Talk to her；保留真实开关、管理/清理，降低大段说明干扰 |
| 首页/首页1 | 顶部头像姓名+右侧青/粉圆图标、下边圆角深紫头部，人物满背景，左白右粉小圆角气泡，锁图/已解锁图为小卡；底部细条话筒/输入/相机 |
| 语音 | 同聊天页，底部输入显示Listening与蓝色录音图标，右侧小粉语音气泡/播放；保留真实转写确认与费用 |
| 相机 | 白色Sheet近全屏，黑色Ask for a photo标题，Wearing/Where/When/Mood/Hair小灰标题，浅灰胶囊多列换行/粉色选中，最下其他偏好输入与粉色Ask her |
| 相册 | 深紫背景、双列圆角照片、底部固定Purchased photos数量+Get more photos；现单张竖列表+大标题+按钮不符 |
| 购买照片 | Get more photos标题，Purchased photos计数，单列紫灰平行行、左数量右钻石与价；保留真实当前报价和具体照片确认 |
| 我的 | Account居中、小Back、细分隔行+右箭头，行序Howto/looks/photos/store/memory/profile/signin/privacy/appearance/support/signout；现部分标题/行序与额外项不同。合法额外协议/删除入口并入同风格 |
| 名片 | Profile居中，What she calls you标签+灰紫输入，Your time zone灰紫选择，Save贴底；现大问句+直接时区输入+大辅助按钮不符 |
| 登录账号 | Don't lose her大标题，标签+灰紫表单、粉色主按钮；仍为已批准邮箱/密码，不新增原图验证码/Apple按钮假入口 |
| 主题 | 居中Appearance，三条紫灰矩形Light/Dark/System，右侧radio对号，下方System follows your device |
| 如何使用 | What you can do here居中，01/02/03三张紫色光晕图文卡、右人物装饰；真实内容对应Chat/Photos/Personality&memory，避免伪称未做Create stories |
| 购买金币 | 深紫背景、Balance一行、七个紧凑紫灰单列行，左钻石/数量右价格；不是两列，不是白底旅游卡。8个真实商品均保留，Continue/History仍可达 |
| Frame234 | 仅黑色重圆数字字体参考，不独立业务页 |

## 跨页约定

- 深色原型为首次体验外观；已有Light/Dark/System实际主题选择继续支持，系统浅色是同布局的可读变体。
- Kiko名、3原创角色/6图、5回复/11照片/18实际包及8SKU真值优先于原图占位；所有控制/文案为原生，禁止截图当页面。
- Chat固定History/Newchat保持可达，采用小图标/细条处理，避免此前大胶囊工具条抢占人物区域。
- 无独立稿的注册/恢复/历史/隐私/客服/协议/删除页面用相同导航/设置/输入/CTA，不重新开放旧旅游入口。
- 对纯视觉低风险间距/颜色使用实屏比对，不写镜像测试。对新增导航/Sheet/键盘/固定按钮可达和数据绑定写必要回归。

## 已知工具情况

- XcodeBuildMCP不可用，沿用xcodebuild/simctl+CUA原生操作。构建授权沿用当前iOS验收目标。
- PIL隔离安装到/tmp/kiko-visual-media；非项目/全局依赖，无SDK升级。
- 两次zsh探索错误（command -v -a、无匹配glob）无源码副作用；已换which和限定路径，勿再全量打印/tmp清单。
