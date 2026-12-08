# 社区互动独立真实验收 — 2026-12-04

项目dmbxaalmrqnypjprlwbx，公司connector。本轮独立于此前AI/chat和UI验收，只新建发布者/互动者两个QA并上传一个现有授权视频。

## 结果

**27/27项业务检查通过，未发现产品失败。** 另保留2条错误预期断言，见下节。

| 链路 | 实际结果 |
| --- | --- |
| 头像/封面 | 真实JPEG更新、本人及对方重新读取200；两份签名文件均200、26707字节，SHA与现有授权源一致 |
| 发布 | 本地既有Alps MP4/cover按原SHA核对，真实准备/上传/提交，精确staff approve；对方feed/detail读取published |
| 点赞 | 重复true计数1/1，取消false计数0；重新点赞未重复生成通知 |
| 收藏 | save后Saved含可用视频；取消后Saved空 |
| 评论 | 创建/重试仅1条，发布者读取正常；非本人删除403；本人删除后列表及计数0，评论通知随目标隐藏 |
| 拉黑 | 对方feed排除视频；detail/like/save/comments/create_comment均404；发布者侧被拉黑人点赞/评论/通知隐藏 |
| Saved隐私 | 拉黑后仅{id,available:false}；不可用视频仍可取消收藏 |
| 解封 | 视频恢复可读，真实1赞2评论恢复显示；没有伪造丢失互动 |
| 通知 | 实际点赞和评论各1条；likes筛选1条；本人单条read、全部read、unread递减/归零、delete及重读均通过 |
| 通知隔离 | 别人通知ID的read/delete返回200无操作；目标仍未读且存在；本人操作随后确实生效 |
| 清理 | 两账号正常DELETE，由自然分钟worker依次purge；精确回读Auth/会话/资料/钱包/签到/账本/视频/评论/赞/收藏/通知/事件/上传记录/黑名单/Storage全部0 |

## 真实断言差异

最初两条通知隔离断言错误地期待403，实际为200/ok。源码social_typed_row_reads.sql:111–112使用WHERE user_id=u，故不存在跨账号修改。原失败断言保留为incorrect_test_expectation。随后新建未读通知，跨账号read后本人未读仍1且is_read=false；跨账号delete后记录仍存在。再以本人read→未读0、delete→记录消失，已验证实际隔离和正常读写。

## 未覆盖

未重复AI/chat；未测同时并发、分页边界、跨设备Realtime或APNs送达、reject/expiry结算。两个任务为purged；三小时迟到上传保护期内不声称finished或未来迟到对象永远不存在。

特权仅精确调用一次community_moderate approve本轮新视频；其余变更均走真实产品API和正常删除worker。未触碰root/peer/官方内容账号，未直接改业务表、构建或操作模拟器。

逐项脱敏证据：community-interaction-review.json。未保存密码、token、注册票据及签名URL。
