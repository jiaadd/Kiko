# Alex Rivers 账号资料与内容

完成日期：2026-12-04。项目：`/Users/shangbao666/Desktop/Project/Kiko`；公司 Supabase Kiko `dmbxaalmrqnypjprlwbx`。

用户保留账号 `2e35f25f-6335-4600-a7ee-7fadb22631e8`，继续使用之前交付的账号密码。不能作为临时 QA 删除。不记录密码、令牌或签名地址。

## 资料

昵称：Alex Rivers。

英文简介：Slow mornings, mountain trails and city sunsets. Collecting places for the next adventure. Sharing travel inspiration with creator credits.

头像为原创虚构人物，通过内置 `image_gen.imagegen` 生成，不冒用具体真实人物。原始图片 `alex-avatar-original.png`，上传 JPEG `alex-avatar.jpg`；原图保留，上传前仅编码为 JPEG 并缩小至 720px。完整生成提示和路径见 `avatar-generation.json`。封面为纽约日落视频截图 `new-york-cover.jpg`。

## 作品及授权

三条实际 MP4，分别是卡帕多奇亚热气球（15 秒）、京都塔（6.57 秒）和纽约日落（10 秒）。均为此前十个官方账号未使用的不同原素材。授权来源按 [Pexels License](https://www.pexels.com/license/) 核对；作品正文保留作者、来源页、许可证链接及静音/缩放/节选说明，不声称素材是该虚构人物亲自拍摄。

- [卡帕多奇亚：hayriyenur .](https://www.pexels.com/video/majestic-hot-air-balloons-over-cappadocia-31911761/)
- [京都塔：Duco Videos](https://www.pexels.com/video/kyoto-tower-against-clear-blue-sky-40692168/)
- [纽约日落：Shane Richards](https://www.pexels.com/video/stunning-timelapse-of-new-york-city-skyline-at-sunset-33027616/)

通过正常 prepare_upload → 私有 Storage 上传 → submit → 授权后台审核 approve 完成，均 published。完整清单、作者、字幕、来源、文件 SHA256 和作品 ID 见 `licensed-media.json`。

## 好友与互动

已与用户现有的 Kiko Alps、Kiko Bali、Kiko Paris 三个官方内容号互关。不是独立自然人用户的真实性背书。通过实际社交/社区 RPC 完成关系、评论和点赞，未编造 UI 数字。每条有三个账号分别评论并点赞，未发送私信。回读时热气球视频另有账号本人点赞，保留此正常互动：当时点赞数为 4/3/3，评论均为 3。

## 钻石

用户明确批准赠送 20 钻。原无专用赠送种类，因此迁移 `20261204053853_promotional_ledger.sql` 仅增加 `promotional` 账本种类，不改变客户端权限。按账号和固定事件键 `promotion:profile-setup:2026-12-04` 在钱包行锁事务内入账 20 钻，重复执行不再次赠送。没有伪造 StoreKit 购买、订单或交易。

签到 10 钻 + 赠送 20 钻，三条审核通过作品各花费 10 钻；回读可用 0、预留 0、退款债务 0，赠送只有一条。源码新增 `Promotional diamonds received` 历史说明，静态 Swift 解析通过；当前已安装旧包可能仍显示通用 Wallet update，未重新构建/安装。

## 实际检查

`verification.json`：真实账号 API 回读头像/封面、作品详情/个人作品列表、双向关注/好友数、评论、钱包及账本。头像/封面和三条视频/封面均完整下载比对本地字节 SHA256 成功。钱包与账本的 RLS 仍启用，anon/authenticated 均不能直接 INSERT/UPDATE。

只撤销本次助手登录会话，保留用户会话和账号。本轮没有重新构建或运行 iOS；这些是后台/API 与真实资源检查结果。
