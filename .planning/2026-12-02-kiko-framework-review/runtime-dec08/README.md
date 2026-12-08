# 2026-12-08 运行验收证据

完整说明：[新版运行验收](/Users/shangbao666/Desktop/Project/Kiko/docs/新版运行验收-2026-12-08.md)。

- native01：初始 159 项通过；native02：修复后 160 项通过，0 失败／跳过。
- photo-send-crash.json、chat-red02：真实照片发送越界与有效失败回归；chat-red01 是测试辅助代码未编译，不计有效 RED。
- ui02 / host02：原生自动注册、账号与双向聊天；ui03：实际麦克风／摄像头权限；ui04：重登、举报、Blacklist／解除。
- ui07：原生图文／视频发布完整通过；qa-posts / api05：99 币预占、审核结算／释放、重试幂等与社交写入。
- ui08：真实照片发送闪退；ui09 / host09：修复后原生照片发送与对方真实 JPEG 回读通过。ui09 后续旧 400 币预期错误属于脚本，当前首档 100。
- ui10：Saved、8 档钱包、协议、DELETE 原生流程完整通过。
- api03 / api04 / api05：23 项普通登录在线断言。
- qa-cleanup-request / preservation-after：本人消息删除、对方 3 条保留；两个 QA 已 purged，22 保留账号资料／余额及商品摘要不变，迟到上传安全窗口未结束。
- source-before / source-after / source-delta：132 文件，仅生产 Chat 与现有回归测试变化；临时工程设置完全恢复。
- final-build-exit / final-app-manifest / runtime-identity：原 scheme 构建成功，原模拟器安装全部 16 文件一致，实际业务 UUID 匹配。
- review：最终独立只读复核无可操作问题。screenshots/ 保存 33 张原生截图；final-installed-screen.png 是最终用户模拟器画面。

UI 原始失败含脚本适配与真实问题，按上述原因区分，不能把所有 ui*.log 都视为通过。已归档日志清除了密码输入文本；含临时凭据的原始 UI 结果和环境不保留。无真实扣款／发布。
