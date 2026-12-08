# Message duplication, call permissions and reviewer profile — 2026-12-08

Status: complete for implementation, static source review and hosted profile verification. Native build/run not performed.

## Message 首页去重

用户确认重复位于 Message 首页 ALL。后台实际为10位不同互关好友；重复来自同一人的聊天行和关注通知行同时出现在 ALL。现在已有会话的人仅保留聊天行，其余人物通知按用户ID保留最新一条；同名不同用户分别保留，无人物的系统通知不合并。Notification 页及服务器通知不删除。

## 语音／视频权限

从聊天右上角发起语音时请求麦克风；视频按麦克风、摄像头顺序请求真实系统权限。已授权时直接继续，拒绝后提供 Settings 入口。重复点击、离开页面、结束会话和迟到回调有保护。授权弹窗返回与聊天重新加载同时发生时，等待当前好友身份重新验证后继续，避免中断摄像头授权。

## 验收账号资料

原主验收账号更新为 Avery Quinn，28岁，英文攀岩简介、原创虚构成年人物圆形头像及有署名的攀岩封面；登录信息不变。正常接口读取并下载验证头像／封面，10位好友与500 Coins保持。头像是项目原创虚构人物，未冒用真实用户身份。素材来源见 content/profile-packaging/README.md，非敏感回执见 message-permissions/reviewer-profile.json。

## 实际检查与范围

6个修改Swift文件语法解析成功，Info.plist检查通过；ALL／Notification分流、权限用途说明、异步取消及刷新恢复路径静态核对通过。独立源码复查发现并修复1处授权返回与刷新竞态，最终复查无可操作阻塞。

新增4项XCTest回归，尚未执行。本轮未构建、安装或运行iOS，未实机操作权限弹窗；12月7日210项原生结果只适用于旧版本。源码修改需运行新版本后验收，云端资料刷新即可显示。未提交、推送或发布。

## Evidence

message-permissions/source-before.json, before/, source-after.json, verification.json, reviewer-profile.json.

## Encountered and resolved

Profile API rejected a multiline bio; used a single line within existing validation. Initial source review identified permission/foreground-refresh race; fixed and covered by new unexecuted regression.
