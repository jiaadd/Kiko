# Message 返回刷新修复

## 范围
进入会话再返回，保留当屏内容；后台实时重查，局部更新变化，无持久内容缓存。合并重复请求、独立加载聊天和通知，保留分页内容。拉黑／删除等权限失效仍清除。独立模拟器测试，原安装保持。

## 已确认
- SocialScreen 每次 viewWillAppear 调用 refresh；Message 强制 loading=false，导致重叠请求。
- 每次返回 showLoading(count>0) 添加44pt动画footer；updateStatus 全表 reload，avatar.load重复下载。
- conversations 与 notifications 两请求串行，等待叠加；任意 realtime 事件也会刷新列表。
- Router showChat 直接 push，无额外前置请求。

## 验证
待 RED / GREEN 与真实导航返回测试。前次163通过不代表本次。

## 实现／首轮证据
- RED 两项原生用例明确失败：返回出现44pt spinner footer；通知请求等待会话请求。
- GREEN 首轮168项／0失败；合并消息／返回请求，数据未变不重建行，内容改变只更新现有cell。
- 保留所有已载入页的服务端重查，权限事件清空＋版本围栏，旧响应不得恢复。
- 过滤器切换也保留 loading 状态，避免中途允许重叠请求；纳入相同合并用例后需重跑。
- 原安装16文件第一次回查完全不变；两个临时QA仅用于私有消息，暂无收费操作。

## 最终结果
- 最终current source168/0/0，UI02真实5次进退＋新消息＋筛选／重启通过。UI01先行测试亦通过。
- 普通构建16文件与最终UI构建一致，132项规范清单仅5Swift变化；工程签名恢复原字节。
- QA设备在Xcode结束测试后自动Shutdown，simctl容器读取405；后续原生测试已更换QA安装，未冒称拿到了先前UI安装哈希或运行时UUID。普通产物与UI构建16文件绑定。
- 原安装16文件不变；两临时QA purged，Auth/Profile／其消息0，22保留账号资料钱包摘要一致，安全尾窗继续。
- 新产物build/acceptance-20261208-inbox-return/Kiko.app暂不安装；文档会话返回刷新修复-2026-12-08.md。
