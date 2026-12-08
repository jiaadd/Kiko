# 内容文案整理 — 2026-12-08

已按用户截图，直接在公司Kiko数据库事务更新26条作品正文、11份生硬简介。英文改为贴合图片／视频的自然表达，不捏造拍摄所有权或账号真人认证。Avery用户已手改的简介原样保留，其余自然简介和83条评论保持。正文里Frame／Film／Photo／License／长链接与mood board等模板文本归零。

更新前备份before.json，乐观事务apply.sql要求旧文案完全匹配，否则回滚；after.json与verification.json回读全部字段，媒体路径、作品状态／费用／时间、头像封面、22钱包、22Auth、92赞、45关注均不变。

署名在替换正文前已单独公开，现有Me > Setting > Contact Us > Support website包含完整Media credits，也有privacy/media-credits独立地址。仅隐私Edge公开静态文档v12部署，协议正文保持原字节；14Node测试／0失败，8GET/HEAD检查通过。用户随后表示只需相关文案，已停止扩展署名工作。

本轮未改原生源码、未构建／运行／安装。之前的168原生验收及暂缓安装要求保持。现有App下拉刷新／重新进入页面即读新内容，不需要新包。证据content-copy/，不记录密码或私钥。
